import 'dart:async';
import 'dart:math' show min;

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_core/firebase_core.dart';
import 'package:flutter/material.dart';

import 'firebase_options.dart';
import 'models.dart';
import 'pages/admin/halaman_admin.dart';
import 'pages/gerbang_peran.dart';
import 'pages/pengajuan_page.dart';
import 'services/layanan_firestore.dart';
import 'utils/filter_riwayat.dart';

// Model ikut diekspor agar test lama (`package:mygarage/main.dart`) tetap jalan.
export 'models.dart';

// ============================================================
// Style guide — dari Figma "2201650002 - MyGarage - Wireframe"
// ============================================================
const Color kPrimer = Color(0xFF0D47A1);
const Color kTeksUtama = Color(0xFF212121);
const Color kTeksSekunder = Color(0xFF616161);
const Color kLatar = Color(0xFFFFFFFF);
const Color kCardBg = Color(0xFFF5F5F5);
const Color kGaris = Color(0xFFE0E0E0);
const Color kHijau = Color(0xFF2E7D32);
const Color kOranye = Color(0xFFEF6C00);
const Color kMerah = Color(0xFFC62828);
const Color kNonaktif = Color(0xFFBDBDBD);
const double kRadius = 10;
const double kTinggiTombol = 48;
const double kJarakS = 8;
const double kJarakM = 16;
const double kJarakL = 24;

// ============================================================
// Format (model 3 collection ada di lib/models.dart)
// ============================================================

const List<String> _bulan = [
  'Jan', 'Feb', 'Mar', 'Apr', 'Mei', 'Jun',
  'Jul', 'Agu', 'Sep', 'Okt', 'Nov', 'Des',
];

String formatTanggal(DateTime d) => '${d.day} ${_bulan[d.month - 1]} ${d.year}';

String _titikRibuan(int n) =>
    n.toString().replaceAllMapped(RegExp(r'\B(?=(\d{3})+(?!\d))'), (m) => '.');

String formatRupiah(int n) => 'Rp ${_titikRibuan(n)}';

String formatKilometer(int n) => _titikRibuan(n);

/// Aturan validasi catatan servis (urutan sesuai form):
/// jenis wajib → biaya wajib → angka > 0 → kilometer (opsional) angka >= 0.
/// Biaya servis tidak diberi plafon — nilai uang nyata tidak dibatasi.
String? periksaCatatan(String jenis, String biayaRaw,
    [String kilometerRaw = '']) {
  final jenisBersih = jenis.trim();
  if (jenisBersih.isEmpty) return 'Jenis perbaikan wajib diisi';
  final biayaStr = biayaRaw.trim().replaceAll('.', '');
  if (biayaStr.isEmpty) return 'Biaya wajib diisi';
  final biaya = double.tryParse(biayaStr);
  if (biaya == null || biaya <= 0) return 'Biaya harus angka lebih dari 0';
  final kmStr = kilometerRaw.trim().replaceAll('.', '');
  final km = int.tryParse(kmStr);
  if (kmStr.isNotEmpty && (km == null || km < 0)) {
    return 'Kilometer harus angka 0 atau lebih';
  }
  return null;
}

/// Validasi kendaraan (urutan sesuai form): nama → merek → tahun → plat.
String? periksaKendaraan(
    String nama, String merek, String tahunRaw, String plat) {
  if (nama.trim().isEmpty) return 'Nama kendaraan wajib diisi';
  if (merek.trim().isEmpty) return 'Merek wajib diisi';
  final tahun = int.tryParse(tahunRaw.trim());
  if (tahun == null || tahun < 1900 || tahun > 2100) {
    return 'Tahun harus angka 1900–2100';
  }
  if (plat.trim().isEmpty) return 'Nomor polisi wajib diisi';
  return null;
}

/// K4 — status pengingat: MERAH bila >= 3 bulan sejak servis terakhir.
/// `kosong` dipakai saat pemilik belum punya servis *rutin* (mis. baru ganti aki).
(bool waktunyaServis, String keterangan) statusPengingat(
    DateTime? terakhir, DateTime hariIni,
    {String kosong = 'Belum ada catatan servis'}) {
  if (terakhir == null) return (true, kosong);
  int bulan =
      (hariIni.year - terakhir.year) * 12 + hariIni.month - terakhir.month;
  if (hariIni.day < terakhir.day) bulan -= 1;
  if (bulan >= 3) {
    return (true,
        'Terakhir: ${formatTanggal(terakhir)} — sudah $bulan bulan');
  }
  return (false, 'Servis terakhir: ${formatTanggal(terakhir)}');
}

/// Tanggal servis rutin terakhir. Perbaikan lain (ganti aki, servis rem)
/// sengaja tidak mereset pengingat 3 bulan.
DateTime? tanggalRutinTerakhir(List<CatatanServis> catatan) {
  DateTime? terakhir;
  for (final c in catatan) {
    if (!c.rutin) continue;
    if (terakhir == null || c.tanggal.isAfter(terakhir)) terakhir = c.tanggal;
  }
  return terakhir;
}

// ============================================================
// Validasi login + terjemahan kode error Firebase Auth
// ============================================================
String? validasiEmail(String? nilai) {
  final email = nilai?.trim() ?? '';
  if (email.isEmpty) return 'Email wajib diisi';
  if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
    return 'Format email belum benar';
  }
  return null;
}

String? validasiPassword(String? nilai) {
  if (nilai == null || nilai.isEmpty) return 'Password wajib diisi';
  if (nilai.length < 6) return 'Password minimal 6 karakter';
  return null;
}

String pesanKesalahanAuth(String kode) {
  switch (kode) {
    // Disamakan agar orang lain tidak bisa menebak email mana yang terdaftar.
    case 'invalid-credential':
    case 'wrong-password':
    case 'user-not-found':
      return 'Email atau password salah';
    case 'invalid-email':
      return 'Format email belum benar';
    case 'email-already-in-use':
      return 'Email sudah terdaftar. Silakan masuk.';
    case 'weak-password':
      return 'Password terlalu lemah, minimal 6 karakter';
    case 'too-many-requests':
      return 'Terlalu banyak percobaan. Coba lagi nanti.';
    case 'network-request-failed':
      return 'Tidak dapat terhubung. Periksa koneksi internet.';
    case 'operation-not-allowed':
      return 'Login email/password belum diaktifkan di Firebase Console';
    default:
      return 'Terjadi kesalahan. Silakan coba lagi.';
  }
}

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await Firebase.initializeApp(options: DefaultFirebaseOptions.currentPlatform);
  runApp(const MyApp());
}

// ============================================================
// Komponen reusable (dari component Figma)
// ============================================================

/// App Bar Figma: navy, teks putih; varian dengan tombol kembali (←).
class MyAppBar extends StatelessWidget implements PreferredSizeWidget {
  const MyAppBar(
      {super.key, required this.judul, this.tampilkanKembali = false, this.actions});
  final String judul;
  final bool tampilkanKembali;
  final List<Widget>? actions;

  @override
  Size get preferredSize => const Size.fromHeight(kToolbarHeight);

  @override
  Widget build(BuildContext context) {
    return AppBar(
      backgroundColor: kPrimer,
      foregroundColor: Colors.white,
      automaticallyImplyLeading: false,
      leading: tampilkanKembali
          ? IconButton(
              key: const Key('kembali'),
              icon: const Icon(Icons.arrow_back),
              onPressed: () => Navigator.maybePop(context),
            )
          : null,
      centerTitle: false,
      actions: actions,
      title: Text(judul,
          style: const TextStyle(fontFamily: 'Roboto', 
              fontSize: 18, fontWeight: FontWeight.w600, color: Colors.white)),
    );
  }
}

/// Input Field Figma: LABEL 14 Semi Bold DI ATAS kolom; hint di dalam;
/// keadaan galat = border merah 2 px + pesan merah 12 px di bawah kolom.
class InputField extends StatelessWidget {
  const InputField({
    super.key,
    this.fieldKey,
    required this.controller,
    required this.label,
    this.hint,
    this.prefix,
    this.suffixIcon,
    this.keyboardType,
    this.textCapitalization = TextCapitalization.none,
    this.pesanGalat,
    this.readOnly = false,
    this.onTap,
    this.obscure = false,
    this.trailing,
    this.validator,
  });

  final Key? fieldKey;
  final TextEditingController controller;
  final String label;
  final String? hint;
  final String? prefix;
  final Icon? suffixIcon;
  final TextInputType? keyboardType;
  final TextCapitalization textCapitalization;
  final String? pesanGalat;
  final bool readOnly;
  final VoidCallback? onTap;
  final bool obscure;
  final Widget? trailing;
  final FormFieldValidator<String>? validator;

  OutlineInputBorder _border(Color c, double w) => OutlineInputBorder(
        borderRadius: BorderRadius.circular(kRadius),
        borderSide: BorderSide(color: c, width: w),
      );

  @override
  Widget build(BuildContext context) {
    final bool galat = pesanGalat != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(
              child: Text(label,
                  style: const TextStyle(fontFamily: 'Roboto', 
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: kTeksUtama)),
            ),
            if (trailing case final Widget t) t,
          ],
        ),
        const SizedBox(height: kJarakS),
        TextFormField(
          key: fieldKey,
          controller: controller,
          validator: validator,
          keyboardType: keyboardType,
          textCapitalization: textCapitalization,
          readOnly: readOnly,
          onTap: onTap,
          obscureText: obscure,
          style: const TextStyle(fontSize: 14, color: kTeksUtama),
          decoration: InputDecoration(
            isDense: true,
            contentPadding:
                const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
            hintText: hint,
            hintStyle: const TextStyle(fontSize: 14, color: kTeksSekunder),
            prefixText: prefix,
            prefixStyle: const TextStyle(fontSize: 14, color: kTeksUtama),
            errorStyle: const TextStyle(fontSize: 12, color: kMerah),
            filled: true,
            fillColor: kLatar,
            suffixIcon: suffixIcon,
            enabledBorder: _border(galat ? kMerah : kGaris, galat ? 2 : 1),
            focusedBorder: _border(galat ? kMerah : kPrimer, 2),
            errorBorder: _border(kMerah, 2),
            focusedErrorBorder: _border(kMerah, 2),
          ),
        ),
        if (galat)
          Padding(
            padding: const EdgeInsets.only(top: 4, left: 4),
            child: Text(
              pesanGalat!,
              key: const Key('pesan-galat'),
              style: const TextStyle(fontSize: 12, color: kMerah),
            ),
          ),
      ],
    );
  }
}

/// Tombol Utama: filled #0D47A1, teks putih 14 Semi Bold, radius 10, tinggi 48.
class TombolUtama extends StatelessWidget {
  const TombolUtama({super.key, required this.label, required this.onPressed});
  final String label;
  final VoidCallback? onPressed; // null = tombol nonaktif

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: kTinggiTombol,
      child: FilledButton(
        style: FilledButton.styleFrom(
          backgroundColor: kPrimer,
          foregroundColor: Colors.white,
          textStyle:
              const TextStyle(fontFamily: 'Roboto', fontSize: 14, fontWeight: FontWeight.w600),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius)),
        ),
        onPressed: onPressed,
        child: Text(label),
      ),
    );
  }
}

/// Tombol Sekunder: outline 2 px #0D47A1, teks #0D47A1, tinggi 48.
class TombolSekunder extends StatelessWidget {
  const TombolSekunder(
      {super.key, required this.label, required this.onPressed});
  final String label;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: kTinggiTombol,
      child: OutlinedButton(
        style: OutlinedButton.styleFrom(
          foregroundColor: kPrimer,
          side: const BorderSide(color: kPrimer, width: 2),
          textStyle:
              const TextStyle(fontFamily: 'Roboto', fontSize: 14, fontWeight: FontWeight.w600),
          shape:
              RoundedRectangleBorder(borderRadius: BorderRadius.circular(kRadius)),
        ),
        onPressed: onPressed,
        child: Text(label),
      ),
    );
  }
}

/// Bottom Nav Figma: Beranda | Riwayat Servis; aktif biru, tidak aktif abu.
class BottomNavMyGarage extends StatelessWidget {
  const BottomNavMyGarage(
      {super.key, required this.tab, required this.gantiTab});
  final int tab;
  final ValueChanged<int> gantiTab;

  @override
  Widget build(BuildContext context) {
    return BottomNavigationBar(
      currentIndex: tab,
      onTap: gantiTab,
      backgroundColor: kLatar,
      selectedItemColor: kPrimer,
      unselectedItemColor: kTeksSekunder,
      selectedFontSize: 12,
      unselectedFontSize: 12,
      type: BottomNavigationBarType.fixed,
      items: const [
        BottomNavigationBarItem(
            icon: Icon(Icons.home_outlined), label: 'Beranda'),
        BottomNavigationBarItem(
            icon: Icon(Icons.receipt_long_outlined), label: 'Riwayat Servis'),
      ],
    );
  }
}

/// Kartu Riwayat Figma: nama perbaikan + tanggal kiri, biaya kanan, aksi
/// Ubah/Hapus (dua tombol pada baris yang sama).
class KartuRiwayat extends StatelessWidget {
  const KartuRiwayat(
      {super.key,
      required this.catatan,
      required this.onUbah,
      required this.onHapus});
  final CatatanServis catatan;
  final VoidCallback onUbah;
  final VoidCallback onHapus;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: kCardBg,
        borderRadius: BorderRadius.circular(kRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(catatan.jenis,
                        style: const TextStyle(fontFamily: 'Roboto', 
                            fontSize: 14,
                            fontWeight: FontWeight.w600,
                            color: kTeksUtama)),
                    const SizedBox(height: 2),
                    Text(formatTanggal(catatan.tanggal),
                        style: const TextStyle(
                            fontSize: 12, color: kTeksSekunder)),
                  ],
                ),
              ),
              Text(formatRupiah(catatan.biaya),
                  style: const TextStyle(fontFamily: 'Roboto', 
                      fontSize: 14,
                      fontWeight: FontWeight.w600,
                      color: kTeksUtama)),
            ],
          ),
          const SizedBox(height: kJarakS),
          Row(
            children: [
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: OutlinedButton(
                    key: Key('ubah-${catatan.id}'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: kPrimer,
                      side: const BorderSide(color: kPrimer, width: 2),
                      textStyle: const TextStyle(fontFamily: 'Roboto', 
                          fontSize: 14, fontWeight: FontWeight.w600),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(kRadius)),
                    ),
                    onPressed: onUbah,
                    child: const Text('Ubah'),
                  ),
                ),
              ),
              const SizedBox(width: kJarakS),
              Expanded(
                child: SizedBox(
                  height: 40,
                  child: OutlinedButton(
                    key: Key('hapus-${catatan.id}'),
                    style: OutlinedButton.styleFrom(
                      foregroundColor: kMerah,
                      side: const BorderSide(color: kMerah, width: 2),
                      textStyle: const TextStyle(fontFamily: 'Roboto', 
                          fontSize: 14, fontWeight: FontWeight.w600),
                      shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(kRadius)),
                    ),
                    onPressed: onHapus,
                    child: const Text('Hapus'),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

// ============================================================
// Data awal (data simulasi, sesuai wireframe)
// ============================================================
// Demo indikator MERAH: SEMUA tanggal harus >= 3 bulan dari hari ini,
// karena indikator membaca tanggal servis yang PALING BARU.
// id eksplisit: CatatanServis() tanpa id memakai microsecondsSinceEpoch, dan
// tiga objek yang dibuat berurutan bisa jatuh di mikrodetik yang sama sehingga
// menulis ke dokumen Firestore yang sama.
final List<CatatanServis> seedDefault = [
  CatatanServis(
      id: 20260712,
      jenis: 'Ganti Oli Mesin',
      tanggal: DateTime(2026, 7, 12), // paling baru: sudah 3 bulan
      biaya: 250000),
  CatatanServis(
      id: 20260620,
      jenis: 'Balancing Ban',
      tanggal: DateTime(2026, 6, 20),
      biaya: 100000),
  CatatanServis(
      id: 20260505,
      jenis: 'Ganti Aki',
      tanggal: DateTime(2026, 5, 5),
      biaya: 900000),
];

// ============================================================
// MyApp — pemuatan state paling luar (login → shell 2 tab)
// ============================================================
/// uid pengganti di jalur test (sudahMasuk diisi), karena FirebaseAuth dilewati.
const String uidUji = 'pengguna-uji';

class MyApp extends StatefulWidget {
  const MyApp({super.key, this.seed, this.sudahMasuk, this.layanan});
  final List<CatatanServis>? seed;
  /// Hanya untuk test: lewati Firebase (true = Beranda, false = Login).
  final bool? sudahMasuk;
  /// null = LayananMemori di jalur test, Firestore saat aplikasi jalan.
  final LayananData? layanan;

  @override
  State<MyApp> createState() => _MyAppState();
}

class _MyAppState extends State<MyApp> {
  // GlobalKey: context State ini berada DI ATAS MaterialApp, jadi Navigator
  // dan ScaffoldMessenger harus diakses lewat key, bukan context.
  final _navigatorKey = GlobalKey<NavigatorState>();
  final _scaffoldKey = GlobalKey<ScaffoldMessengerState>();
  int _tab = 0;
  late final LayananData _layanan = widget.layanan ??
      (widget.sudahMasuk != null ? LayananMemori() : LayananFirestore());
  String? _uid;
  late Stream<Pengguna?> _streamPengguna;
  /// Stream peran terpisah: `.snapshots()` Firestore hanya satu listener,
  /// sedangkan `_streamPengguna` sudah dipakai SapaanBeranda.
  late Stream<Pengguna?> _streamPeran;
  late Stream<List<Kendaraan>> _streamKendaraan;
  late Stream<List<CatatanServis>> _streamCatatan;
  StreamSubscription<List<Kendaraan>>? _subKendaraan;
  /// Salinan terakhir daftar kendaraan: form dibuka tanpa await (tanpa jeda).
  List<Kendaraan> _kendaraanTerkini = const [];

  // build() terpanggil berulang (ganti tab, ubah ukuran jendela): cukup sekali per uid.
  void _siapkan(String uid) {
    if (uid == _uid) return;
    _uid = uid;
    _streamPengguna = _layanan.streamPengguna(uid: uid);
    _streamPeran = _layanan.streamPengguna(uid: uid);
    _streamKendaraan = _layanan.streamKendaraan(uid: uid);
    _streamCatatan = _layanan.streamCatatanSaya(uid: uid);
    _subKendaraan?.cancel();
    // Panggilan terpisah: .snapshots() Firestore hanya boleh satu listener,
    // sedangkan SapaanBeranda juga mendengarkan stream kendaraan.
    _subKendaraan = _layanan
        .streamKendaraan(uid: uid)
        .listen((k) => _kendaraanTerkini = k);
    _layanan.isiKendaraanAwalJikaKosong(uid: uid);
    _layanan.isiCatatanAwalJikaKosong(
        uid: uid, awal: widget.seed ?? seedDefault);
  }

  @override
  void dispose() {
    _subKendaraan?.cancel();
    super.dispose();
  }

  void _keluar() {
    _uid = null; // tab & stream diatur ulang oleh _siapkan saat login berikutnya
    _tab = 0;
    FirebaseAuth.instance.signOut();
  }

  void _bukaForm({CatatanServis? edit, String? jenis, DateTime? tanggal}) async {
    final hasil = await _navigatorKey.currentState!.push(
      MaterialPageRoute(
        builder: (_) => HalamanTambahCatatan(
          edit: edit,
          awalJenis: jenis,
          awalTanggal: tanggal,
          kendaraan: _kendaraanTerkini,
          simpan: (c) => edit == null
              ? _layanan.simpanCatatan(c, uid: _uid!)
              : _layanan.ubahCatatan(c, uid: _uid!),
        ),
      ),
    );
    if (!mounted || hasil is! CatatanServis) return;
    setState(() => _tab = 1); // prototipe Figma: Simpan → Riwayat Servis
    // Pesan status wajib UTS: SnackBar setelah Simpan
    _scaffoldKey.currentState!
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text(edit == null
            ? 'Catatan servis disimpan'
            : 'Catatan servis diperbarui'),
        backgroundColor: kHijau,
      ));
  }

  /// Stream baru (bukan _streamPengguna): .snapshots() hanya satu listener.
  Future<void> _bukaProfil(String? email) async {
    final uid = _uid;
    if (uid == null) return;
    await _navigatorKey.currentState!.push(MaterialPageRoute(
      builder: (_) => HalamanProfil(
        pengguna: _layanan.streamPengguna(uid: uid),
        kendaraan: _layanan.streamKendaraan(uid: uid),
        simpanKendaraan: (k) => _layanan.simpanKendaraan(k, uid: uid),
        email: email,
        kirimReset: (e) =>
            FirebaseAuth.instance.sendPasswordResetEmail(email: e),
      ),
    ));
  }

  /// Pengajuan servis (multi-role): form + status pengajuan di satu halaman.
  Future<void> _bukaPengajuan() async {
    final uid = _uid;
    if (uid == null) return;
    await _navigatorKey.currentState!.push(
      MaterialPageRoute(
        builder: (_) => HalamanPengajuan(
          layanan: _layanan,
          uid: uid,
          kendaraan: _kendaraanTerkini,
          onCatat: (p) => _bukaForm(jenis: p.jenis, tanggal: p.tanggal),
        ),
      ),
    );
  }

  /// Galat stream = stream itu mati; buat ulang lewat _siapkan (uid di-reset).
  void _muatUlang() => setState(() => _uid = null);

  void _pesan(String teks, Color warna) {
    _scaffoldKey.currentState
      ?..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(teks), backgroundColor: warna));
  }

  /// Hapus selalu lewat dialog konfirmasi (modul: tanggung jawab UI).
  Future<void> _hapus(CatatanServis c) async {
    final yakin = await showDialog<bool>(
      context: _navigatorKey.currentContext!,
      builder: (dialogContext) => AlertDialog(
        title: const Text('Hapus catatan servis?'),
        content: Text('${c.jenis} pada ${formatTanggal(c.tanggal)} '
            'akan dihapus permanen.'),
        actions: [
          TextButton(
            key: const Key('batal-hapus'),
            onPressed: () => Navigator.pop(dialogContext, false),
            child: const Text('Batal'),
          ),
          FilledButton(
            key: const Key('yakin-hapus'),
            onPressed: () => Navigator.pop(dialogContext, true),
            child: const Text('Hapus'),
          ),
        ],
      ),
    );
    if (yakin != true || !mounted) return;
    try {
      await _layanan.hapusCatatan(c, uid: _uid!);
      _pesan('Catatan servis dihapus', kHijau);
    } on OperasiDitolakException catch (e) {
      _pesan(e.pesan, kMerah);
    } on Exception {
      _pesan('Catatan servis gagal dihapus. Periksa koneksi lalu coba lagi.',
          kMerah);
    }
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MyGarage',
      debugShowCheckedModeBanner: false,
      navigatorKey: _navigatorKey,
      scaffoldMessengerKey: _scaffoldKey,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: kPrimer),
        scaffoldBackgroundColor: kLatar,
        useMaterial3: true,
      ),
      home: switch (widget.sudahMasuk) {
        true => _buildShell(uidUji, null),
        false => HalamanLogin(layanan: _layanan),
        null => _cekStatusLogin(),
      },
    );
  }

  /// Cek status login: halaman mengikuti authStateChanges(), tanpa Navigator.
  Widget _cekStatusLogin() {
    return StreamBuilder<User?>(
      stream: FirebaseAuth.instance.authStateChanges(),
      builder: (context, snapshot) {
        if (snapshot.connectionState == ConnectionState.waiting) {
          return const Scaffold(
              body: Center(child: CircularProgressIndicator()));
        }
        final user = snapshot.data;
        return user != null
            ? _buildShell(user.uid, user.email)
            : HalamanLogin(layanan: _layanan);
      },
    );
  }

  Widget _buildShell(String uid, String? email) {
    _siapkan(uid);
    // RBAC lapis pertama (UI): rute ditentukan peran di users/{uid}.
    return GerbangPeran(
      pengguna: _streamPeran,
      admin: HalamanAdmin(layanan: _layanan, uidAdmin: uid, onKeluar: _keluar),
      pemohon: _buildPemohon(uid, email),
    );
  }

  Widget _buildPemohon(String uid, String? email) {
    // Data servis dibaca dari stream (Firestore saat aplikasi jalan), bukan
    // list di memori — tiga keadaan wajib ditangani: loading, galat, kosong.
    return StreamBuilder<List<CatatanServis>>(
      stream: _streamCatatan,
      builder: (context, snap) {
        final Widget konten;
        if (snap.hasError) {
          konten = _PesanData(
              ikon: Icons.cloud_off,
              teks: 'Riwayat servis gagal dimuat. Periksa koneksi lalu coba lagi.',
              labelAksi: 'Coba Lagi',
              onAksi: _muatUlang);
        } else if (snap.connectionState == ConnectionState.waiting) {
          konten = const Center(child: CircularProgressIndicator());
        } else {
          final daftar = snap.data ?? const <CatatanServis>[];
          konten = _tab == 0
              ? KontenBeranda(
                  catatan: daftar,
                  onTambah: () => _bukaForm(),
                  onPengajuan: _bukaPengajuan,
                  sapaan: SapaanBeranda(
                      pengguna: _streamPengguna,
                      kendaraan: _streamKendaraan,
                      email: email),
                )
              : KontenRiwayat(
                  catatan: daftar,
                  onTambah: () => _bukaForm(),
                  onUbah: (c) => _bukaForm(edit: c),
                  onHapus: _hapus,
                );
        }
    return LayoutBuilder(builder: (context, kotak) {
      final bool mobile = kotak.maxWidth < 900;
      if (mobile) {
        return Scaffold(
          appBar: MyAppBar(
            judul: _tab == 0 ? 'MyGarage' : 'Riwayat Servis',
            actions: [
              IconButton(
                key: const Key('profil'),
                tooltip: 'Profil',
                icon: const Icon(Icons.person_outline),
                onPressed: () => _bukaProfil(email),
              ),
              IconButton(
                key: const Key('keluar'),
                tooltip: 'Keluar',
                icon: const Icon(Icons.logout),
                onPressed: _keluar,
              ),
            ],
          ),
          body: konten,
          bottomNavigationBar:
              BottomNavMyGarage(tab: _tab, gantiTab: (t) => setState(() => _tab = t)),
        );
      }
      // Web: sidebar kiri 240 px + judul area utama (frame web Figma)
      return Scaffold(
        body: Row(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              width: 240,
              decoration: const BoxDecoration(
                color: kLatar,
                border: Border(right: BorderSide(color: kGaris)),
              ),
              padding: const EdgeInsets.all(kJarakM),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('MyGarage',
                      style: TextStyle(fontFamily: 'Roboto', 
                          fontSize: 18,
                          fontWeight: FontWeight.w700,
                          color: kPrimer)),
                  const SizedBox(height: kJarakL),
                  _menuWeb(Icons.home_outlined, 'Beranda', _tab == 0,
                      () => setState(() => _tab = 0)),
                  _menuWeb(Icons.receipt_long_outlined, 'Riwayat Servis',
                      _tab == 1, () => setState(() => _tab = 1)),
                  _menuWeb(Icons.person_outline, 'Profil', false,
                      () => _bukaProfil(email)),
                  const Spacer(),
                  _menuWeb(Icons.logout, 'Keluar', false, _keluar),
                ],
              ),
            ),
            Expanded(
              child: LebarKonten(
                child: Column(
                  key: const Key('lebar-konten'),
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Padding(
                      padding: const EdgeInsets.all(kJarakL),
                      child: Text(_tab == 0 ? 'Beranda' : 'Riwayat Servis',
                          style: const TextStyle(
                              fontSize: 24,
                              fontWeight: FontWeight.bold,
                              color: kTeksUtama)),
                    ),
                    Expanded(child: konten),
                  ],
                ),
              ),
            ),
          ],
        ),
      );
    });
      },
    );
  }

  Widget _menuWeb(IconData ikon, String label, bool aktif, VoidCallback? onTap) {
    return Padding(
      padding: const EdgeInsets.only(bottom: kJarakS),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(kRadius),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
          decoration: BoxDecoration(
            color: aktif ? kCardBg : null,
            borderRadius: BorderRadius.circular(kRadius),
          ),
          child: Row(
            children: [
              Icon(ikon,
                  size: 20,
                  color: aktif ? kPrimer : kTeksSekunder),
              const SizedBox(width: kJarakS),
              Flexible(
                child: Text(label,
                    style: TextStyle(
                        fontSize: 14,
                        fontWeight: aktif ? FontWeight.w600 : FontWeight.w400,
                        color: aktif ? kPrimer : kTeksSekunder)),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class LebarKonten extends StatelessWidget {
  const LebarKonten({super.key, this.lebarMaks = 900, required this.child});

  final double lebarMaks;
  final Widget child;

  @override
  Widget build(BuildContext context) => Align(
        alignment: Alignment.topCenter,
        child: ConstrainedBox(
          constraints: BoxConstraints(maxWidth: lebarMaks),
          // shortcut: hanya dipakai di area shell yang tingginya terbatas
          child: LayoutBuilder(
            builder: (context, c) => SizedBox(
              width: min(c.maxWidth, lebarMaks),
              height: c.maxHeight,
              child: child,
            ),
          ),
        ),
      );
}

// ============================================================
// H1 — LOGIN
// ============================================================
class HalamanLogin extends StatefulWidget {
  const HalamanLogin({super.key, required this.layanan});
  final LayananData layanan;

  @override
  State<HalamanLogin> createState() => _HalamanLoginState();
}

/// Satu halaman, dua mode (Masuk/Daftar). Berhasil masuk tidak memanggil
/// Navigator: StreamBuilder di MyApp yang mengganti halaman.
class _HalamanLoginState extends State<HalamanLogin> {
  final _formKey = GlobalKey<FormState>();
  final _nama = TextEditingController();
  final _email = TextEditingController();
  final _sandi = TextEditingController();
  final _ulangi = TextEditingController();
  bool _modeDaftar = false;
  bool _sedangProses = false;

  @override
  void dispose() {
    _nama.dispose();
    _email.dispose();
    _sandi.dispose();
    _ulangi.dispose();
    super.dispose();
  }

  Future<void> _kirim() async {
    if (!_formKey.currentState!.validate()) return;
    final pesan = ScaffoldMessenger.of(context);
    pesan.hideCurrentSnackBar();
    setState(() => _sedangProses = true);
    final email = _email.text.trim();
    final password = _sandi.text;
    final nama = _modeDaftar ? _nama.text : null;
    try {
      final kredensial = _modeDaftar
          ? await FirebaseAuth.instance.createUserWithEmailAndPassword(
              email: email, password: password)
          : await FirebaseAuth.instance.signInWithEmailAndPassword(
              email: email, password: password);
      try {
        await widget.layanan.simpanPenggunaSaatLogin(
            uid: kredensial.user!.uid, email: email, namaLengkap: nama);
      } catch (_) {
        // Login tetap jalan bila profil gagal tersimpan; sapaan pakai awalan email.
      }
    } on FirebaseAuthException catch (e) {
      pesan.showSnackBar(SnackBar(
        content: Text(pesanKesalahanAuth(e.code)),
        backgroundColor: kMerah,
      ));
      if (mounted) setState(() => _sedangProses = false);
    }
  }

  /// Lupa kata sandi: kirim tautan reset ke email di kolom Email.
  Future<void> _lupaSandi() async {
    final pesan = ScaffoldMessenger.of(context);
    pesan.hideCurrentSnackBar();
    final email = _email.text.trim();
    final galat = validasiEmail(email);
    if (galat != null) {
      pesan.showSnackBar(SnackBar(
          content: Text('$galat untuk reset kata sandi'),
          backgroundColor: kMerah));
      return;
    }
    setState(() => _sedangProses = true);
    try {
      await FirebaseAuth.instance.sendPasswordResetEmail(email: email);
      // Pesan netral: tidak membocorkan apakah email terdaftar.
      pesan.showSnackBar(SnackBar(
          content: Text(
              'Jika $email terdaftar, tautan reset kata sandi sudah dikirim. '
              'Cek kotak masuk atau folder spam.'),
          backgroundColor: kHijau));
    } on FirebaseAuthException catch (e) {
      pesan.showSnackBar(SnackBar(
          content: Text(pesanKesalahanAuth(e.code)), backgroundColor: kMerah));
    }
    if (mounted) setState(() => _sedangProses = false);
  }

  void _gantiMode() {
    _formKey.currentState?.reset();
    _ulangi.clear();
    setState(() => _modeDaftar = !_modeDaftar);
  }

  Widget _isi(double lebar) {
    return Container(
      width: lebar,
      padding: const EdgeInsets.all(kJarakM),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(_modeDaftar ? 'Buat Akun' : 'Selamat Datang',
                style: const TextStyle(
                    fontSize: 24, fontWeight: FontWeight.bold, color: kTeksUtama)),
            const SizedBox(height: 4),
            Text(
                _modeDaftar
                    ? 'Daftar untuk mulai mencatat servis mobil Anda.'
                    : 'Masuk untuk mengelola catatan servis mobil Anda.',
                style: const TextStyle(fontSize: 14, color: kTeksSekunder)),
            const SizedBox(height: kJarakL),
            if (_modeDaftar) ...[
              InputField(
                fieldKey: const Key('nama'),
                controller: _nama,
                label: 'Nama Lengkap',
                hint: 'Boleh dikosongkan',
              ),
              const SizedBox(height: kJarakM),
            ],
            InputField(
              fieldKey: const Key('email'),
              controller: _email,
              label: 'Email',
              hint: 'nama@email.com',
              keyboardType: TextInputType.emailAddress,
              validator: validasiEmail,
            ),
            const SizedBox(height: kJarakM),
            InputField(
              fieldKey: const Key('sandi'),
              controller: _sandi,
              label: 'Kata Sandi',
              hint: 'Masukkan kata sandi',
              obscure: true,
              validator: validasiPassword,
              trailing: _modeDaftar
                  ? null
                  : TextButton(
                      key: const Key('lupa'),
                      onPressed: _sedangProses ? null : _lupaSandi,
                      style: TextButton.styleFrom(
                          padding: const EdgeInsets.symmetric(horizontal: 4),
                          minimumSize: const Size(48, 32),
                          tapTargetSize: MaterialTapTargetSize.shrinkWrap),
                      child: const Text('Lupa kata sandi?',
                          style: TextStyle(
                              fontFamily: 'Roboto',
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: kPrimer)),
                    ),
            ),
            if (_modeDaftar) ...[
              const SizedBox(height: kJarakM),
              InputField(
                fieldKey: const Key('ulangi'),
                controller: _ulangi,
                label: 'Ulangi Kata Sandi',
                hint: 'Ketik ulang kata sandi',
                obscure: true,
                validator: (v) {
                  if (v == null || v.isEmpty) return 'Ulangi password';
                  if (v != _sandi.text) return 'Password tidak sama';
                  return null;
                },
              ),
            ],
            const SizedBox(height: kJarakL),
            if (_sedangProses)
              const SizedBox(
                  height: kTinggiTombol,
                  child: Center(child: CircularProgressIndicator()))
            else
              TombolUtama(
                  key: const Key('masuk'),
                  label: _modeDaftar ? 'Daftar' : 'Masuk',
                  onPressed: _kirim),
            const SizedBox(height: kJarakM),
            Row(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                Text(_modeDaftar ? 'Sudah punya akun? ' : 'Belum punya akun? ',
                    style: const TextStyle(fontSize: 14, color: kTeksSekunder)),
                TextButton(
                  key: const Key('ganti-mode'),
                  onPressed: _sedangProses ? null : _gantiMode,
                  child: Text(_modeDaftar ? 'Masuk' : 'Daftar sekarang',
                      style: const TextStyle(
                          fontFamily: 'Roboto',
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: kPrimer)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(builder: (context, kotak) {
      if (kotak.maxWidth >= 900) {
        // Web: tanpa sidebar (pre-auth), kartu 480 px di tengah
        return Scaffold(
          backgroundColor: kCardBg,
          // Bisa digulir: mode Daftar (4 kolom) lebih tinggi dari layar laptop pendek.
          body: Center(
            child: SingleChildScrollView(
              child: Card(
                elevation: 0,
                color: kLatar,
                shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(kRadius),
                    side: const BorderSide(color: kGaris)),
                child: Padding(
                  padding: const EdgeInsets.all(kJarakL),
                  child: _isi(400),
                ),
              ),
            ),
          ),
        );
      }
      return Scaffold(
        backgroundColor: kLatar,
        appBar: const MyAppBar(judul: 'MyGarage'),
        body: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.all(kJarakM),
            child: _isi(double.infinity),
          ),
        ),
      );
    });
  }
}

// ============================================================
// H2 — BERANDA (indikator merah/hijau)
// ============================================================
class KontenBeranda extends StatelessWidget {
  const KontenBeranda(
      {super.key,
      required this.catatan,
      required this.onTambah,
      this.onPengajuan,
      this.sapaan});
  final List<CatatanServis> catatan;
  final VoidCallback onTambah;

  /// Multi-role: buka form pengajuan servis (diputuskan admin).
  final VoidCallback? onPengajuan;
  final Widget? sapaan;

  @override
  Widget build(BuildContext context) {
    final DateTime? terakhir = catatan.isEmpty
        ? null
        : catatan.map((c) => c.tanggal).reduce((a, b) => a.isAfter(b) ? a : b);
    final (waktunya, ket) = statusPengingat(
        tanggalRutinTerakhir(catatan), DateTime.now(),
        kosong: catatan.isEmpty
            ? 'Belum ada catatan servis'
            : 'Belum ada servis rutin');
    final bool web = MediaQuery.of(context).size.width >= 900;

    final kartuStatus = Container(
      padding: const EdgeInsets.all(kJarakM),
      decoration: BoxDecoration(
        color: kCardBg,
        borderRadius: BorderRadius.circular(kRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 48,
            decoration: BoxDecoration(
              color: waktunya ? kMerah : kHijau,
              borderRadius: BorderRadius.circular(kRadius),
            ),
            alignment: Alignment.center,
            child: Text(
              waktunya ? 'Waktunya Servis' : 'Sudah Servis',
              style: const TextStyle(fontFamily: 'Roboto', 
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Colors.white),
            ),
          ),
          const SizedBox(height: kJarakS),
          Text(ket,
              style: const TextStyle(fontSize: 12, color: kTeksSekunder)),
        ],
      ),
    );

    // Ringkasan: total biaya, jumlah, dan tanggal servis terakhir.
    final totalBiaya = catatan.fold<int>(0, (s, c) => s + c.biaya);
    Widget stat(String label, String nilai) => Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label,
                  style: const TextStyle(fontSize: 12, color: kTeksSekunder)),
              const SizedBox(height: 4),
              FittedBox(
                fit: BoxFit.scaleDown,
                alignment: Alignment.centerLeft,
                child: Text(nilai,
                    style: const TextStyle(
                        fontSize: 14,
                        fontWeight: FontWeight.w600,
                        color: kTeksUtama)),
              ),
            ],
          ),
        );
    final ringkasan = Container(
      key: const Key('ringkasan-beranda'),
      padding: const EdgeInsets.all(kJarakM),
      decoration: BoxDecoration(
        color: kCardBg,
        borderRadius: BorderRadius.circular(kRadius),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          stat('Total Biaya', formatRupiah(totalBiaya)),
          const SizedBox(width: kJarakS),
          stat('Jumlah Servis', '${catatan.length}'),
          const SizedBox(width: kJarakS),
          stat('Servis Terakhir',
              terakhir == null ? '—' : formatTanggal(terakhir)),
        ],
      ),
    );

    final langkahAktif = catatan.isEmpty ? 1 : (waktunya ? 3 : 2);
    const langkah = ['Catat servis', 'Lihat riwayat', 'Cek pengingat'];
    final panduan = Container(
      key: const Key('panduan-langkah'),
      padding: const EdgeInsets.all(kJarakM),
      decoration: BoxDecoration(
        color: kCardBg,
        borderRadius: BorderRadius.circular(kRadius),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text('Panduan langkah',
              style: TextStyle(fontWeight: FontWeight.w600, color: kTeksUtama)),
          for (var i = 1; i <= langkah.length; i++)
            Padding(
              padding: const EdgeInsets.only(top: kJarakS),
              child: Semantics(
                selected: i == langkahAktif,
                child: Row(
                  children: [
                    ExcludeSemantics(
                      child: CircleAvatar(
                        radius: 12,
                        backgroundColor: i == langkahAktif ? kPrimer : kGaris,
                        child: RichText(
                          text: TextSpan(
                            text: '$i',
                            style: TextStyle(
                              fontFamily: 'Roboto',
                              color: i == langkahAktif ? kLatar : kTeksUtama,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(width: kJarakS),
                    Expanded(child: Text('Langkah $i · ${langkah[i - 1]}')),
                  ],
                ),
              ),
            ),
        ],
      ),
    );

    if (web) {
      return SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(kJarakL),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    ?sapaan,
                    kartuStatus,
                    const SizedBox(height: kJarakM),
                    ringkasan,
                    const SizedBox(height: kJarakM),
                    TombolUtama(
                        key: const Key('tambah'),
                        label: 'Tambah Servis',
                        onPressed: onTambah),
                    if (onPengajuan != null) ...[
                      const SizedBox(height: kJarakS),
                      TombolSekunder(
                          key: const Key('pengajuan'),
                          label: 'Ajukan Servis',
                          onPressed: onPengajuan!),
                    ],
                    const SizedBox(height: kJarakM),
                    panduan,
                  ],
                ),
              ),
              const SizedBox(width: kJarakL),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(kJarakM),
                  decoration: BoxDecoration(
                    color: kCardBg,
                    borderRadius: BorderRadius.circular(kRadius),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('Servis Terbaru',
                          style: TextStyle(fontFamily: 'Roboto', 
                              fontSize: 14,
                              fontWeight: FontWeight.w600,
                              color: kTeksUtama)),
                      const SizedBox(height: kJarakS),
                      for (final c in catatan.take(3))
                        Padding(
                          padding: const EdgeInsets.only(bottom: kJarakS),
                          child: Row(
                            children: [
                              Expanded(
                                child: Text(c.jenis,
                                    style: const TextStyle(
                                        fontSize: 14, color: kTeksUtama)),
                              ),
                              Text(formatTanggal(c.tanggal),
                                  style: const TextStyle(
                                      fontSize: 12, color: kTeksSekunder)),
                              const SizedBox(width: kJarakM),
                              Text(formatRupiah(c.biaya),
                                  style: const TextStyle(fontFamily: 'Roboto', 
                                      fontSize: 14,
                                      fontWeight: FontWeight.w600,
                                      color: kTeksUtama)),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      );
    }

    return SingleChildScrollView(
      child: Padding(
        padding: const EdgeInsets.all(kJarakM),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            ?sapaan,
            kartuStatus,
            const SizedBox(height: kJarakM),
            ringkasan,
            const SizedBox(height: kJarakM),
            TombolUtama(
                key: const Key('tambah'), label: 'Tambah Servis', onPressed: onTambah),
            if (onPengajuan != null) ...[
              const SizedBox(height: kJarakS),
              TombolSekunder(
                  key: const Key('pengajuan'),
                  label: 'Ajukan Servis',
                  onPressed: onPengajuan!),
            ],
            const SizedBox(height: kJarakM),
            panduan,
          ],
        ),
      ),
    );
  }
}

/// Sapaan Beranda: nama dari users/{uid} (cadangan: awalan email) dan
/// kendaraan dari collection kendaraan.
class SapaanBeranda extends StatelessWidget {
  const SapaanBeranda(
      {super.key, required this.pengguna, required this.kendaraan, this.email});
  final Stream<Pengguna?> pengguna;
  final Stream<List<Kendaraan>> kendaraan;
  final String? email;

  @override
  Widget build(BuildContext context) {
    return StreamBuilder<Pengguna?>(
      stream: pengguna,
      builder: (context, snap) {
        final namaDoc = snap.data?.namaLengkap ?? '';
        final nama = namaDoc.isNotEmpty ? namaDoc : email?.split('@').first;
        // Jalur test tanpa akun: tidak ada nama, tata letak Beranda tetap.
        if (nama == null) return const SizedBox.shrink();
        return Padding(
          padding: const EdgeInsets.only(bottom: kJarakM),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text('Halo, $nama',
                  style: const TextStyle(
                      fontFamily: 'Roboto',
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                      color: kTeksUtama)),
              StreamBuilder<List<Kendaraan>>(
                stream: kendaraan,
                builder: (context, k) => Text(
                    [
                      for (final x in k.data ?? const <Kendaraan>[])
                        '${x.namaKendaraan} · ${x.merek} ${x.tahun} · ${x.platNomor}',
                    ].join('\n'),
                    style: const TextStyle(fontSize: 12, color: kTeksSekunder)),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// Keadaan loading/galat StreamBuilder untuk area konten.
class _PesanData extends StatelessWidget {
  const _PesanData(
      {required this.ikon, required this.teks, this.labelAksi, this.onAksi});
  final IconData ikon;
  final String teks;

  /// Aksi opsional (mis. "Coba Lagi") supaya layar tidak buntu saat galat.
  final String? labelAksi;
  final VoidCallback? onAksi;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.all(kJarakL),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(ikon, size: 48, color: kTeksSekunder),
            const SizedBox(height: kJarakM),
            Text(teks,
                textAlign: TextAlign.center,
                style: const TextStyle(fontSize: 14, color: kTeksSekunder)),
            if (labelAksi != null && onAksi != null) ...[
              const SizedBox(height: kJarakM),
              OutlinedButton(
                key: const Key('coba-lagi'),
                onPressed: onAksi,
                child: Text(labelAksi!),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

// ============================================================
// H4 — RIWAYAT SERVIS (+ keadaan kosong)
// ============================================================
class KontenRiwayat extends StatefulWidget {
  const KontenRiwayat(
      {super.key,
      required this.catatan,
      required this.onTambah,
      required this.onUbah,
      required this.onHapus});
  final List<CatatanServis> catatan;
  final VoidCallback onTambah;
  final ValueChanged<CatatanServis> onUbah;
  final ValueChanged<CatatanServis> onHapus;

  @override
  State<KontenRiwayat> createState() => _KontenRiwayatState();
}

class _KontenRiwayatState extends State<KontenRiwayat> {
  final _cari = TextEditingController();
  String _kunci = '';
  int? _bulanPilih; // bukan `_bulan`: nama itu dipakai daftar nama bulan global
  int? _tahun;

  @override
  void dispose() {
    _cari.dispose();
    super.dispose();
  }

  void _reset() => setState(() {
        _cari.clear();
        _kunci = '';
        _bulanPilih = null;
        _tahun = null;
      });

  @override
  Widget build(BuildContext context) {
    final catatan = widget.catatan;
    final onTambah = widget.onTambah;
    final onUbah = widget.onUbah;
    final onHapus = widget.onHapus;
    if (catatan.isEmpty) {
      return Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Icon(Icons.directions_car_outlined,
                size: 48, color: kTeksSekunder),
            const SizedBox(height: kJarakM),
            const Text('Belum ada catatan servis',
                style: TextStyle(fontFamily: 'Roboto', 
                    fontSize: 18,
                    fontWeight: FontWeight.w600,
                    color: kTeksUtama)),
            const SizedBox(height: 4),
            const Text('Catat servis pertamamu di sini',
                style: TextStyle(fontSize: 12, color: kTeksSekunder)),
            const SizedBox(height: kJarakL),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: kJarakM),
              child: TombolUtama(
                  key: const Key('tambah'),
                  label: 'Tambah Servis',
                  onPressed: onTambah),
            ),
          ],
        ),
      );
    }

    // Cari + filter di sisi klien atas daftar yang sudah dikirim stream.
    final jumlahPerTahun = hitungPerTahun(catatan);
    final daftarTahun = jumlahPerTahun.keys.toList()
      ..sort((a, b) => b.compareTo(a));
    // Tahun terpilih bisa hilang setelah catatan terakhirnya dihapus.
    final tahun = jumlahPerTahun.containsKey(_tahun) ? _tahun : null;
    final urutTerbaru = saringRiwayat(catatan,
        kataKunci: _kunci, bulan: _bulanPilih, tahun: tahun);

    final bool web = MediaQuery.of(context).size.width >= 900;

    final cari = TextField(
      key: const Key('cari-riwayat'),
      controller: _cari,
      onChanged: (v) => setState(() => _kunci = v),
      decoration: const InputDecoration(
        hintText: 'Cari perbaikan atau kendaraan',
        prefixIcon: Icon(Icons.search),
        isDense: true,
      ),
    );
    final filterBulan = DropdownButtonFormField<int>(
      key: const Key('filter-bulan'),
      initialValue: _bulanPilih,
      isExpanded: true,
      isDense: true,
      items: [
        const DropdownMenuItem(value: null, child: Text('Semua bulan')),
        for (var b = 1; b <= 12; b++)
          DropdownMenuItem(value: b, child: Text(_bulan[b - 1])),
      ],
      onChanged: (v) => setState(() => _bulanPilih = v),
    );
    Widget chipTahun(int? t, String label) => ChoiceChip(
          key: Key('chip-tahun-${t ?? 'semua'}'),
          label: Text(label),
          selected: tahun == t,
          onSelected: (_) => setState(() => _tahun = t),
        );
    final filterTahun = Wrap(
      spacing: kJarakS,
      children: [
        chipTahun(null, 'Semua (${catatan.length})'),
        for (final t in daftarTahun) chipTahun(t, '$t (${jumlahPerTahun[t]})'),
      ],
    );
    final filter = Padding(
      padding: EdgeInsets.fromLTRB(
          web ? kJarakL : kJarakM, web ? kJarakL : kJarakM,
          web ? kJarakL : kJarakM, 0),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (web)
            Row(
              children: [
                Expanded(child: cari),
                const SizedBox(width: kJarakM),
                SizedBox(width: 180, child: filterBulan),
              ],
            )
          else ...[
            cari,
            const SizedBox(height: kJarakS),
            filterBulan,
          ],
          const SizedBox(height: kJarakS),
          filterTahun,
        ],
      ),
    );

    final Widget? kosongFilter = urutTerbaru.isNotEmpty
        ? null
        : Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                const Icon(Icons.search_off, size: 48, color: kTeksSekunder),
                const SizedBox(height: kJarakM),
                const Text('Tidak ada catatan yang cocok',
                    key: Key('kosong-filter'),
                    style: TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: kTeksUtama)),
                const SizedBox(height: 4),
                const Text('Ubah kata kunci atau filter.',
                    style: TextStyle(fontSize: 12, color: kTeksSekunder)),
                const SizedBox(height: kJarakS),
                TextButton(
                    key: const Key('reset-filter'),
                    onPressed: _reset,
                    child: const Text('Reset filter')),
              ],
            ),
          );

    if (web) {
      // Web: kartu menjadi tabel (header #F5F5F5), data sama dengan mobile
      return Column(
        children: [
          filter,
          Expanded(
            child: kosongFilter ??
                SingleChildScrollView(
                  child: Padding(
                    padding: const EdgeInsets.all(kJarakL),
                    child: Table(
            border: TableBorder.all(color: kGaris),
            defaultVerticalAlignment: TableCellVerticalAlignment.middle,
            columnWidths: const {
              0: FlexColumnWidth(2),
              1: FlexColumnWidth(3),
              2: FlexColumnWidth(2),
              3: FlexColumnWidth(2),
            },
            children: [
              const TableRow(
                decoration: BoxDecoration(color: kCardBg),
                children: [
                  _SelHeader('Tanggal'),
                  _SelHeader('Nama Perbaikan'),
                  _SelHeader('Biaya'),
                  _SelHeader('Aksi'),
                ],
              ),
              for (final c in urutTerbaru)
                TableRow(children: [
                  _SelIsi(formatTanggal(c.tanggal)),
                  _SelIsi(c.jenis),
                  _SelIsi(formatRupiah(c.biaya)),
                  Padding(
                    padding: const EdgeInsets.all(kJarakS),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Wrap(
                        spacing: kJarakS,
                        children: [
                          _TombolAksi(
                            key: Key('ubah-${c.id}'),
                            label: 'Ubah',
                            warna: kPrimer,
                            onPressed: () => onUbah(c),
                          ),
                          _TombolAksi(
                            key: Key('hapus-${c.id}'),
                            label: 'Hapus',
                            warna: kMerah,
                            onPressed: () => onHapus(c),
                          ),
                        ],
                      ),
                    ),
                  ),
                ]),
            ],
          ),
                  ),
                ),
          ),
        ],
      );
    }

    return Column(
      children: [
        filter,
        Expanded(
          child: kosongFilter ??
              ListView.separated(
                padding: const EdgeInsets.all(kJarakM),
                itemCount: urutTerbaru.length,
                separatorBuilder: (_, _) => const SizedBox(height: kJarakM),
                itemBuilder: (_, i) => KartuRiwayat(
                    catatan: urutTerbaru[i],
                    onUbah: () => onUbah(urutTerbaru[i]),
                    onHapus: () => onHapus(urutTerbaru[i])),
              ),
        ),
      ],
    );
  }
}

class _SelHeader extends StatelessWidget {
  const _SelHeader(this.teks);
  final String teks;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(kJarakS),
        child: Text(teks,
            style: const TextStyle(fontFamily: 'Roboto', 
                fontSize: 14, fontWeight: FontWeight.w600, color: kTeksUtama)),
      );
}

class _SelIsi extends StatelessWidget {
  const _SelIsi(this.teks);
  final String teks;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.all(kJarakS),
        child: Text(teks,
            style: const TextStyle(fontSize: 14, color: kTeksUtama)),
      );
}

/// Tombol aksi ringkas pada tabel Riwayat versi web.
class _TombolAksi extends StatelessWidget {
  const _TombolAksi(
      {super.key,
      required this.label,
      required this.warna,
      required this.onPressed});
  final String label;
  final Color warna;
  final VoidCallback onPressed;

  @override
  Widget build(BuildContext context) => SizedBox(
        height: 32,
        width: 76,
        child: OutlinedButton(
          style: OutlinedButton.styleFrom(
            foregroundColor: warna,
            side: BorderSide(color: warna, width: 2),
            padding: const EdgeInsets.symmetric(horizontal: 8),
            textStyle:
                const TextStyle(fontFamily: 'Roboto', fontSize: 12),
            shape: RoundedRectangleBorder(
                borderRadius: BorderRadius.circular(kRadius)),
          ),
          onPressed: onPressed,
          child: Text(label),
        ),
      );
}

// ============================================================
// H3 — TAMBAH CATATAN SERVIS (frame Figma + varian kesalahan)
// ============================================================
/// H5 Profil Akun: profil, ubah data kendaraan, dan kirim reset kata sandi.
class HalamanProfil extends StatelessWidget {
  const HalamanProfil({
    super.key,
    required this.pengguna,
    required this.kendaraan,
    required this.simpanKendaraan,
    this.email,
    required this.kirimReset,
  });
  final Stream<Pengguna?> pengguna;
  final Stream<List<Kendaraan>> kendaraan;
  final Future<void> Function(Kendaraan) simpanKendaraan;
  final String? email;
  final Future<void> Function(String email) kirimReset;

  Future<void> _ubahKendaraan(BuildContext context, Kendaraan? awal) async {
    final target = awal ??
        Kendaraan(
          idKendaraan: 'mobil-utama',
          namaKendaraan: '',
          merek: '',
          tahun: 0,
          platNomor: '',
        );
    final hasil = await Navigator.push<Kendaraan>(
      context,
      MaterialPageRoute(
        builder: (_) =>
            HalamanUbahKendaraan(kendaraan: target, simpan: simpanKendaraan),
      ),
    );
    if (hasil != null && context.mounted) {
      ScaffoldMessenger.of(context)
        ..hideCurrentSnackBar()
        ..showSnackBar(const SnackBar(
            content: Text('Data kendaraan disimpan'), backgroundColor: kHijau));
    }
  }

  Future<void> _gantiSandi(BuildContext context, String email) async {
    final pesan = ScaffoldMessenger.of(context);
    void tampil(String teks, Color warna) => pesan
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(teks), backgroundColor: warna));
    if (email.isEmpty) return tampil('Email akun tidak ditemukan.', kMerah);
    try {
      await kirimReset(email);
      if (!context.mounted) return;
      tampil('Tautan reset kata sandi dikirim ke $email. Periksa kotak masuk.',
          kHijau);
    } catch (_) {
      if (!context.mounted) return;
      tampil('Gagal mengirim tautan reset. Periksa koneksi lalu coba lagi.',
          kMerah);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const MyAppBar(judul: 'Profil Akun', tampilkanKembali: true),
      body: StreamBuilder<Pengguna?>(
        stream: pengguna,
        builder: (context, snap) {
          final p = snap.data;
          final nama = (p?.namaLengkap ?? '').isEmpty ? '—' : p!.namaLengkap;
          final emailAkun =
              (p?.email ?? '').isNotEmpty ? p!.email : (email ?? '');
          final dibuat = p?.dibuatPada;
          return SingleChildScrollView(
            padding: const EdgeInsets.all(kJarakM),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Center(
                  child: CircleAvatar(
                    radius: 32,
                    backgroundColor: kPrimer,
                    child: Text(nama.characters.first.toUpperCase(),
                        style: const TextStyle(
                            fontSize: 24,
                            fontWeight: FontWeight.w600,
                            color: Colors.white)),
                  ),
                ),
                const SizedBox(height: kJarakM),
                Text(nama,
                    key: const Key('profil-nama'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(
                        fontSize: 18,
                        fontWeight: FontWeight.w600,
                        color: kTeksUtama)),
                const SizedBox(height: 4),
                Text(emailAkun,
                    key: const Key('profil-email'),
                    textAlign: TextAlign.center,
                    style: const TextStyle(fontSize: 12, color: kTeksSekunder)),
                if (dibuat != null)
                  Text('Bergabung sejak ${formatTanggal(dibuat)}',
                      key: const Key('profil-bergabung'),
                      textAlign: TextAlign.center,
                      style:
                          const TextStyle(fontSize: 12, color: kTeksSekunder)),
                const SizedBox(height: kJarakL),
                Container(
                  padding: const EdgeInsets.all(kJarakM),
                  decoration: BoxDecoration(
                    color: kCardBg,
                    borderRadius: BorderRadius.circular(kRadius),
                  ),
                  child: StreamBuilder<List<Kendaraan>>(
                    stream: kendaraan,
                    builder: (context, kSnap) {
                      final daftar = kSnap.data ?? const <Kendaraan>[];
                      final k = daftar.isEmpty ? null : daftar.first;
                      return Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text('Kendaraan',
                              style: TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                  color: kTeksUtama)),
                          const SizedBox(height: 4),
                          Text(
                            k == null
                                ? 'Belum ada data kendaraan'
                                : '${k.namaKendaraan} · ${k.merek} ${k.tahun} · ${k.platNomor}',
                            style: const TextStyle(
                                fontSize: 12, color: kTeksSekunder),
                          ),
                          const SizedBox(height: kJarakS),
                          Align(
                            alignment: Alignment.centerRight,
                            child: TextButton(
                              key: const Key('ubah-kendaraan'),
                              onPressed: () => _ubahKendaraan(context, k),
                              child: Text(k == null
                                  ? 'Isi Kendaraan'
                                  : 'Ubah Kendaraan'),
                            ),
                          ),
                        ],
                      );
                    },
                  ),
                ),
                const SizedBox(height: kJarakL),
                TombolUtama(
                  key: const Key('ganti-sandi'),
                  label: 'Ganti Kata Sandi',
                  onPressed: () => _gantiSandi(context, emailAkun),
                ),
              ],
            ),
          );
        },
      ),
    );
  }
}

class HalamanUbahKendaraan extends StatefulWidget {
  const HalamanUbahKendaraan({super.key, required this.kendaraan, this.simpan});
  final Kendaraan kendaraan;

  /// null = jalur test: form hanya mengembalikan kendaraan ke pemanggil.
  final Future<void> Function(Kendaraan)? simpan;

  @override
  State<HalamanUbahKendaraan> createState() => _HalamanUbahKendaraanState();
}

class _HalamanUbahKendaraanState extends State<HalamanUbahKendaraan> {
  final _nama = TextEditingController();
  final _merek = TextEditingController();
  final _tahun = TextEditingController();
  final _plat = TextEditingController();
  String? _galatNama;
  String? _galatMerek;
  String? _galatTahun;
  String? _galatPlat;
  bool _menyimpan = false;

  @override
  void initState() {
    super.initState();
    final k = widget.kendaraan;
    _nama.text = k.namaKendaraan;
    _merek.text = k.merek;
    _tahun.text = k.tahun == 0 ? '' : k.tahun.toString();
    _plat.text = k.platNomor;
  }

  @override
  void dispose() {
    _nama.dispose();
    _merek.dispose();
    _tahun.dispose();
    _plat.dispose();
    super.dispose();
  }

  Future<void> _simpan() async {
    final error =
        periksaKendaraan(_nama.text, _merek.text, _tahun.text, _plat.text);
    setState(() {
      _galatNama = error == 'Nama kendaraan wajib diisi' ? error : null;
      _galatMerek = error == 'Merek wajib diisi' ? error : null;
      _galatTahun = error == 'Tahun harus angka 1900–2100' ? error : null;
      _galatPlat = error == 'Nomor polisi wajib diisi' ? error : null;
    });
    if (error != null) return;
    final baru = Kendaraan(
      idKendaraan: widget.kendaraan.idKendaraan,
      namaKendaraan: _nama.text.trim(),
      merek: _merek.text.trim(),
      tahun: int.parse(_tahun.text.trim()),
      platNomor: _plat.text.trim().toUpperCase(),
    );
    final simpan = widget.simpan;
    if (simpan != null) {
      setState(() => _menyimpan = true);
      try {
        await simpan(baru);
      } catch (_) {
        if (!mounted) return;
        setState(() => _menyimpan = false);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(
              content: Text(
                  'Data kendaraan gagal disimpan. Periksa koneksi lalu coba lagi.'),
              backgroundColor: kMerah));
        return;
      }
    }
    if (mounted) Navigator.pop(context, baru);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: const MyAppBar(judul: 'Ubah Kendaraan', tampilkanKembali: true),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(kJarakM),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            InputField(
              fieldKey: const Key('nama-kendaraan'),
              controller: _nama,
              label: 'Nama Kendaraan',
              hint: 'cth: Mobil Harian / Motor Harian',
              pesanGalat: _galatNama,
            ),
            const SizedBox(height: kJarakM),
            InputField(
              fieldKey: const Key('merek-kendaraan'),
              controller: _merek,
              label: 'Merek',
              hint: 'cth: Toyota / Honda',
              pesanGalat: _galatMerek,
            ),
            const SizedBox(height: kJarakM),
            InputField(
              fieldKey: const Key('tahun-kendaraan'),
              controller: _tahun,
              label: 'Tahun',
              hint: 'cth: 2021',
              keyboardType: TextInputType.number,
              pesanGalat: _galatTahun,
            ),
            const SizedBox(height: kJarakM),
            InputField(
              fieldKey: const Key('plat-kendaraan'),
              controller: _plat,
              label: 'Nomor Polisi',
              hint: 'cth: B 1234 XYZ',
              textCapitalization: TextCapitalization.characters,
              pesanGalat: _galatPlat,
            ),
            const SizedBox(height: kJarakL),
            Row(
              children: [
                Expanded(
                  child: TombolUtama(
                      key: const Key('simpan-kendaraan'),
                      label: 'Simpan',
                      onPressed: _menyimpan ? null : _simpan),
                ),
                const SizedBox(width: kJarakM),
                Expanded(
                  child: TombolSekunder(
                      key: const Key('batal-kendaraan'),
                      label: 'Batal',
                      onPressed: () => Navigator.pop(context)),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class HalamanTambahCatatan extends StatefulWidget {
  const HalamanTambahCatatan(
      {super.key,
      this.edit,
      this.awalJenis,
      this.awalTanggal,
      this.kendaraan = const [],
      this.simpan});
  final CatatanServis? edit;

  /// Isian awal saat mencatat hasil pengajuan yang sudah disetujui.
  final String? awalJenis;
  final DateTime? awalTanggal;

  /// Pilihan kendaraan dari collection `kendaraan` (bukan isian bebas).
  final List<Kendaraan> kendaraan;

  /// null = jalur test: form hanya mengembalikan catatan ke pemanggil.
  final Future<void> Function(CatatanServis)? simpan;

  @override
  State<HalamanTambahCatatan> createState() => _HalamanTambahCatatanState();
}

class _HalamanTambahCatatanState extends State<HalamanTambahCatatan> {
  final _jenis = TextEditingController();
  final _kilometer = TextEditingController();
  final _biaya = TextEditingController();
  DateTime? _tanggal;
  String? _galatJenis;
  String? _galatBiaya;
  String? _galatKilometer;
  String? _idKendaraan;
  bool _rutin = true;
  bool _menyimpan = false;

  @override
  void initState() {
    super.initState();
    final e = widget.edit;
    if (e != null) {
      // Mode "Ubah Catatan": memakai ulang frame yang sama dengan data terisi.
      _jenis.text = e.jenis;
      _kilometer.text = e.kilometer == null ? '' : formatKilometer(e.kilometer!);
      _biaya.text = e.biaya.toString();
      _tanggal = e.tanggal;
    } else {
      // Dari pengajuan Disetujui: jenis & tanggal terisi, biaya diisi pemilik.
      _jenis.text = widget.awalJenis ?? '';
      _tanggal = widget.awalTanggal;
    }
    _idKendaraan = e?.idKendaraan ??
        (widget.kendaraan.isEmpty ? null : widget.kendaraan.first.idKendaraan);
    _rutin = e?.rutin ?? true;
  }

  @override
  void dispose() {
    _jenis.dispose();
    _kilometer.dispose();
    _biaya.dispose();
    super.dispose();
  }

  Future<void> _pilihTanggal() async {
    final kini = DateTime.now();
    final pilih = await showDatePicker(
      context: context,
      initialDate: _tanggal ?? kini,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (pilih != null) setState(() => _tanggal = pilih);
  }

  Future<void> _simpan() async {
    final error = periksaCatatan(_jenis.text, _biaya.text, _kilometer.text);
    setState(() {
      _galatJenis = error == 'Jenis perbaikan wajib diisi' ? error : null;
      _galatKilometer =
          error == 'Kilometer harus angka 0 atau lebih' ? error : null;
      _galatBiaya = (error == 'Biaya wajib diisi' ||
              error == 'Biaya harus angka lebih dari 0')
          ? error
          : null;
    });
    if (error != null) return; // tetap di form, persis frame kesalahan
    final biaya = int.parse(_biaya.text.trim().replaceAll('.', ''));
    final kendaraan = widget.kendaraan
        .where((k) => k.idKendaraan == _idKendaraan)
        .firstOrNull; // nama disalin (denormalisasi) supaya tanpa JOIN
    final catatan = CatatanServis(
      jenis: _jenis.text.trim(),
      tanggal: _tanggal ?? DateTime.now(),
      kilometer: int.tryParse(_kilometer.text.trim().replaceAll('.', '')),
      biaya: biaya,
      id: widget.edit?.id, // mode ubah: pertahankan identitas catatan
      idPengguna: widget.edit?.idPengguna,
      idKendaraan: kendaraan?.idKendaraan,
      namaKendaraan: kendaraan?.namaKendaraan,
      rutin: _rutin,
    );
    final simpan = widget.simpan;
    if (simpan != null) {
      setState(() => _menyimpan = true); // cegah tap ganda selagi menunggu jaringan
      try {
        await simpan(catatan);
      } on Exception catch (e) {
        if (!mounted) return;
        setState(() => _menyimpan = false);
        final pesan = switch (e) {
          CatatanDuplikatException() =>
            'Catatan servis untuk tanggal ini sudah ada',
          OperasiDitolakException(:final pesan) => pesan,
          _ => 'Catatan servis gagal disimpan. Periksa koneksi lalu coba lagi.',
        };
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(SnackBar(content: Text(pesan), backgroundColor: kMerah));
        return; // form tetap terbuka, isian tidak hilang
      }
    }
    if (mounted) Navigator.pop(context, catatan);
  }

  void _batal() => Navigator.pop(context); // kembali tanpa menyimpan

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: MyAppBar(
        judul: widget.edit == null
            ? 'Tambah Catatan Servis'
            : 'Ubah Catatan Servis',
        tampilkanKembali: true,
      ),
      body: SingleChildScrollView(
        child: Padding(
          padding: const EdgeInsets.all(kJarakM),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              InputField(
                fieldKey: const Key('jenis'),
                controller: _jenis,
                label: 'Nama Perbaikan',
                hint: 'cth: Ganti oli mesin',
                pesanGalat: _galatJenis,
              ),
              const SizedBox(height: kJarakM),
              if (widget.kendaraan.isNotEmpty) ...[
                DropdownButtonFormField<String>(
                  key: const Key('kendaraan'),
                  initialValue: _idKendaraan,
                  decoration: InputDecoration(
                    labelText: 'Kendaraan',
                    filled: true,
                    fillColor: kLatar,
                    border: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(kRadius),
                        borderSide: const BorderSide(color: kGaris)),
                    enabledBorder: OutlineInputBorder(
                        borderRadius: BorderRadius.circular(kRadius),
                        borderSide: const BorderSide(color: kGaris)),
                  ),
                  items: [
                    for (final k in widget.kendaraan)
                      DropdownMenuItem(
                          value: k.idKendaraan,
                          child: Text('${k.namaKendaraan} · ${k.platNomor}')),
                  ],
                  onChanged: (v) => setState(() => _idKendaraan = v),
                ),
                const SizedBox(height: kJarakM),
              ],
              InputField(
                fieldKey: const Key('tanggal'),
                controller: TextEditingController(
                    text: _tanggal == null ? '' : formatTanggal(_tanggal!)),
                label: 'Tanggal',
                hint: 'Pilih tanggal',
                readOnly: true,
                onTap: _pilihTanggal,
                suffixIcon:
                    const Icon(Icons.calendar_today, size: 20, color: kTeksSekunder),
              ),
              const SizedBox(height: kJarakM),
              Align(
                alignment: Alignment.centerLeft,
                child: SegmentedButton<bool>(
                  key: const Key('kategori'),
                  segments: const [
                    ButtonSegment(value: true, label: Text('Servis Rutin')),
                    ButtonSegment(value: false, label: Text('Servis Lainnya')),
                  ],
                  selected: {_rutin},
                  onSelectionChanged: (s) => setState(() => _rutin = s.first),
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                  'Hanya "Servis Rutin" yang mengulang pengingat 3 bulan.',
                  style: TextStyle(fontSize: 12, color: kTeksSekunder)),
              const SizedBox(height: kJarakM),
              InputField(
                fieldKey: const Key('kilometer'),
                controller: _kilometer,
                label: 'Kilometer',
                hint: '78.678',
                keyboardType: TextInputType.number,
                pesanGalat: _galatKilometer,
              ),
              const SizedBox(height: kJarakM),
              InputField(
                fieldKey: const Key('biaya'),
                controller: _biaya,
                label: 'Biaya',
                prefix: 'Rp ',
                keyboardType: TextInputType.number,
                pesanGalat: _galatBiaya,
              ),
              const SizedBox(height: kJarakL),
              Row(
                children: [
                  Expanded(
                    child: TombolUtama(
                        key: const Key('simpan'),
                        label: 'Simpan',
                        onPressed: _menyimpan ? null : _simpan),
                  ),
                  const SizedBox(width: kJarakM),
                  Expanded(
                    child: TombolSekunder(
                        key: const Key('batal'), label: 'Batal', onPressed: _batal),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
