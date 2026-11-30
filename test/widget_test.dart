import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mygarage/main.dart';
import 'package:mygarage/services/layanan_firestore.dart';

/// Harness: pumps a HOME screen that pushes the form, and records what the
/// form returns. Lets the widget tests exercise HalamanTambahCatatan inside a
/// real Navigator (Simpan pops with a CatatanServis; Batal pops with null).
class _Harness extends StatefulWidget {
  const _Harness();
  @override
  State<_Harness> createState() => _HarnessState();
}

class _HarnessState extends State<_Harness> {
  String _result = '';

  void _openForm() async {
    final r = await Navigator.push(
      context,
      MaterialPageRoute(builder: (_) => const HalamanTambahCatatan()),
    );
    if (r is CatatanServis) {
      setState(() => _result = 'Tersimpan: ${r.jenis}');
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            const Text('HOME', key: Key('home')),
            FilledButton(
              key: const Key('open-form'),
              onPressed: _openForm,
              child: const Text('Open form'),
            ),
            if (_result.isNotEmpty) Text(_result, key: const Key('saved')),
          ],
        ),
      ),
    );
  }
}

void main() {
  group('Unit test aturan validasi (periksaCatatan)', () {
    test('jenis kosong ditolak', () {
      expect(periksaCatatan('', '50000'), 'Jenis perbaikan wajib diisi');
    });
    test('biaya kosong ditolak (sesuai frame Figma)', () {
      expect(periksaCatatan('Ganti Oli', ''), 'Biaya wajib diisi');
    });
    test('biaya nol/negatif ditolak', () {
      expect(periksaCatatan('Ganti Oli', '0'), 'Biaya harus angka lebih dari 0');
      expect(periksaCatatan('Ganti Oli', '-1000'),
          'Biaya harus angka lebih dari 0');
    });
    test('biaya bukan angka ditolak', () {
      expect(periksaCatatan('Ganti Oli', 'abc'),
          'Biaya harus angka lebih dari 0');
    });
    test('biaya besar tanpa plafon diterima (servis nyata tidak dibatasi)', () {
      expect(periksaCatatan('Ganti Aki', '900000'), isNull);
      expect(periksaCatatan('Overhaul Mesin', '5000000'), isNull);
    });
    test('kilometer kosong diterima (opsional)', () {
      expect(periksaCatatan('Ganti Oli', '50000', ''), isNull);
      expect(periksaCatatan('Ganti Oli', '50000', '   '), isNull);
    });
    test('kilometer huruf/negatif ditolak', () {
      expect(periksaCatatan('Ganti Oli', '50000', 'abc'),
          'Kilometer harus angka 0 atau lebih');
      expect(periksaCatatan('Ganti Oli', '50000', '-5'),
          'Kilometer harus angka 0 atau lebih');
    });
    test('kilometer bertitik ribuan dan nol diterima', () {
      expect(periksaCatatan('Ganti Oli', '50000', '12.000'), isNull);
      expect(periksaCatatan('Ganti Oli', '50000', '0'), isNull);
    });
  });

  group('Unit test validasi login + pesan kesalahan Firebase', () {
    test('validasiEmail', () {
      expect(validasiEmail(''), 'Email wajib diisi');
      expect(validasiEmail('aang@'), 'Format email belum benar');
      expect(validasiEmail('aang mygarage.id'), 'Format email belum benar');
      expect(validasiEmail(' aang@mygarage.id '), isNull);
    });
    test('validasiPassword', () {
      expect(validasiPassword(''), 'Password wajib diisi');
      expect(validasiPassword('12345'), 'Password minimal 6 karakter');
      expect(validasiPassword('123456'), isNull);
    });
    test('pesanKesalahanAuth tidak membocorkan email terdaftar', () {
      for (final k in ['invalid-credential', 'wrong-password', 'user-not-found']) {
        expect(pesanKesalahanAuth(k), 'Email atau password salah');
      }
      expect(pesanKesalahanAuth('email-already-in-use'),
          'Email sudah terdaftar. Silakan masuk.');
      expect(pesanKesalahanAuth('kode-asing'),
          'Terjadi kesalahan. Silakan coba lagi.');
    });
  });

  // Test tidak memanggil Firebase: MyApp(sudahMasuk: ...) melewati StreamBuilder.
  group('Login — Form + validator', () {
    testWidgets('L01 kolom kosong → kedua kolom menampilkan pesan',
        (tester) async {
      await tester.pumpWidget(const MyApp(sudahMasuk: false));
      await tester.tap(find.byKey(const Key('masuk')));
      await tester.pump();
      expect(find.text('Email wajib diisi'), findsOneWidget);
      expect(find.text('Password wajib diisi'), findsOneWidget);
      expect(find.text('Selamat Datang'), findsOneWidget); // masih di Login
    });

    testWidgets('L02 email salah format + password pendek', (tester) async {
      await tester.pumpWidget(const MyApp(sudahMasuk: false));
      await tester.enterText(find.byKey(const Key('email')), 'aang@');
      await tester.enterText(find.byKey(const Key('sandi')), '123');
      await tester.tap(find.byKey(const Key('masuk')));
      await tester.pump();
      expect(find.text('Format email belum benar'), findsOneWidget);
      expect(find.text('Password minimal 6 karakter'), findsOneWidget);
    });

    testWidgets('L03 mode Daftar: ulangi password harus sama', (tester) async {
      await tester.pumpWidget(const MyApp(sudahMasuk: false));
      await tester.tap(find.byKey(const Key('ganti-mode')));
      await tester.pump();
      expect(find.text('Buat Akun'), findsOneWidget);
      await tester.enterText(find.byKey(const Key('email')), 'aang@mygarage.id');
      await tester.enterText(find.byKey(const Key('sandi')), 'rahasia123');
      await tester.enterText(find.byKey(const Key('ulangi')), 'rahasia999');
      await tester.tap(find.byKey(const Key('masuk')));
      await tester.pump();
      expect(find.text('Password tidak sama'), findsOneWidget);
    });

    testWidgets('L05 lupa kata sandi dengan email kosong → minta email, '
        'tidak memanggil Firebase', (tester) async {
      await tester.pumpWidget(const MyApp(sudahMasuk: false));
      await tester.tap(find.byKey(const Key('lupa')));
      await tester.pump();
      expect(find.text('Email wajib diisi untuk reset kata sandi'),
          findsOneWidget);
    });

    testWidgets('L04 sudah masuk → Beranda, ada tombol Keluar, Tambah Servis '
        'membuka form', (tester) async {
      await tester.pumpWidget(const MyApp(sudahMasuk: true));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('keluar')), findsOneWidget);
      await tester.tap(find.byKey(const Key('tambah')));
      await tester.pumpAndSettle();
      expect(find.text('Nama Perbaikan'), findsOneWidget);
    });
  });

  group('Unit test statusPengingat (K4 — ambang 3 bulan)', () {
    test('data terakhir >= 3 bulan → MERAH waktunya servis', () {
      final (merah, ket) =
          statusPengingat(DateTime(2026, 7, 12), DateTime(2026, 11, 2));
      expect(merah, isTrue);
      expect(ket, 'Terakhir: 12 Jul 2026 — sudah 3 bulan');
    });
    test('data terakhir < 3 bulan → HIJAU sudah servis', () {
      final (merah, ket) =
          statusPengingat(DateTime(2026, 10, 12), DateTime(2026, 11, 2));
      expect(merah, isFalse);
      expect(ket, 'Servis terakhir: 12 Okt 2026');
    });
    test('tidak ada data → MERAH belum ada catatan', () {
      final (merah, ket) = statusPengingat(null, DateTime(2026, 11, 2));
      expect(merah, isTrue);
      expect(ket, 'Belum ada catatan servis');
    });
  });

  group('Widget test — form Tambah Catatan Servis (frame Figma H3)', () {
    Future<void> bukaDanIsi(WidgetTester tester,
        {String jenis = '', String biaya = ''}) async {
      await tester.pumpWidget(const MaterialApp(home: _Harness()));
      await tester.tap(find.byKey(const Key('open-form')));
      await tester.pumpAndSettle();
      await tester.enterText(find.byKey(const Key('jenis')), jenis);
      await tester.enterText(find.byKey(const Key('biaya')), biaya);
    }

    testWidgets('K01 semua kosong → pesan jenis muncul', (tester) async {
      await bukaDanIsi(tester);
      await tester.tap(find.byKey(const Key('simpan')));
      await tester.pumpAndSettle();
      expect(find.text('Jenis perbaikan wajib diisi'), findsOneWidget);
      expect(find.text('HOME'), findsNothing); // masih di form
    });

    testWidgets('K02 jenis kosong, biaya terisi → pesan jenis', (tester) async {
      await bukaDanIsi(tester, biaya: '50000');
      await tester.tap(find.byKey(const Key('simpan')));
      await tester.pumpAndSettle();
      expect(find.text('Jenis perbaikan wajib diisi'), findsOneWidget);
    });

    testWidgets('K03 jenis terisi, biaya kosong → pesan biaya (frame Figma)',
        (tester) async {
      await bukaDanIsi(tester, jenis: 'Ganti Oli');
      await tester.tap(find.byKey(const Key('simpan')));
      await tester.pumpAndSettle();
      expect(find.text('Biaya wajib diisi'), findsOneWidget);
    });

    testWidgets('K04 biaya 0 → pesan biaya', (tester) async {
      await bukaDanIsi(tester, jenis: 'Ganti Oli', biaya: '0');
      await tester.tap(find.byKey(const Key('simpan')));
      await tester.pumpAndSettle();
      expect(find.text('Biaya harus angka lebih dari 0'), findsOneWidget);
    });

    testWidgets('K05 biaya negatif → pesan biaya', (tester) async {
      await bukaDanIsi(tester, jenis: 'Ganti Oli', biaya: '-1000');
      await tester.tap(find.byKey(const Key('simpan')));
      await tester.pumpAndSettle();
      expect(find.text('Biaya harus angka lebih dari 0'), findsOneWidget);
    });

    testWidgets('K06 biaya huruf → pesan biaya', (tester) async {
      await bukaDanIsi(tester, jenis: 'Ganti Oli', biaya: 'abc');
      await tester.tap(find.byKey(const Key('simpan')));
      await tester.pumpAndSettle();
      expect(find.text('Biaya harus angka lebih dari 0'), findsOneWidget);
    });

    testWidgets('K07 biaya besar (900000) → tersimpan, tanpa plafon',
        (tester) async {
      await bukaDanIsi(tester, jenis: 'Ganti Aki', biaya: '900000');
      await tester.tap(find.byKey(const Key('simpan')));
      await tester.pumpAndSettle();
      expect(find.text('Tersimpan: Ganti Aki'), findsOneWidget);
      expect(find.text('HOME'), findsOneWidget);
    });

    testWidgets('K08 biaya 500000 → tersimpan dan kembali',
        (tester) async {
      await bukaDanIsi(tester, jenis: 'Ganti Oli', biaya: '500000');
      await tester.tap(find.byKey(const Key('simpan')));
      await tester.pumpAndSettle();
      expect(find.text('Tersimpan: Ganti Oli'), findsOneWidget);
      expect(find.text('HOME'), findsOneWidget);
    });

    testWidgets('K09 biaya 150000 → tersimpan', (tester) async {
      await bukaDanIsi(tester, jenis: 'Balancing Ban', biaya: '150000');
      await tester.tap(find.byKey(const Key('simpan')));
      await tester.pumpAndSettle();
      expect(find.text('Tersimpan: Balancing Ban'), findsOneWidget);
    });

    testWidgets('K10 jenis dengan spasi saja → pesan jenis', (tester) async {
      await bukaDanIsi(tester, jenis: '   ', biaya: '50000');
      await tester.tap(find.byKey(const Key('simpan')));
      await tester.pumpAndSettle();
      expect(find.text('Jenis perbaikan wajib diisi'), findsOneWidget);
    });

    testWidgets('K11 Batal → kembali tanpa menyimpan', (tester) async {
      await bukaDanIsi(tester, jenis: 'Ganti Oli', biaya: '50000');
      await tester.tap(find.byKey(const Key('batal')));
      await tester.pumpAndSettle();
      expect(find.text('HOME'), findsOneWidget);
      expect(find.byKey(const Key('saved')), findsNothing);
    });

    testWidgets('K12 mode Ubah: form terisi data lama, Simpan mengembalikan '
        'catatan yang diperbarui dengan id sama', (tester) async {
      final lama = CatatanServis(
          jenis: 'Ganti Oli Mesin',
          tanggal: DateTime(2026, 10, 12),
          biaya: 250000,
          id: 42);
      CatatanServis? hasil;
      await tester.pumpWidget(MaterialApp(
        home: Scaffold(
          body: Center(
            child: Builder(
              builder: (ctx) => FilledButton(
                key: const Key('open-edit'),
                onPressed: () async {
                  final r = await Navigator.push(
                    ctx,
                    MaterialPageRoute(
                        builder: (_) => HalamanTambahCatatan(edit: lama)),
                  );
                  if (r is CatatanServis) hasil = r;
                },
                child: const Text('Open edit'),
              ),
            ),
          ),
        ),
      ));
      await tester.tap(find.byKey(const Key('open-edit')));
      await tester.pumpAndSettle();
      // Data lama terisi di form
      expect(find.text('Ubah Catatan Servis'), findsOneWidget);
      final jenisField = tester.widget<TextFormField>(find.byKey(const Key('jenis')));
      final biayaField = tester.widget<TextFormField>(find.byKey(const Key('biaya')));
      expect(jenisField.controller!.text, 'Ganti Oli Mesin');
      expect(biayaField.controller!.text, '250000');
      // Ubah biaya lalu simpan
      await tester.enterText(find.byKey(const Key('biaya')), '300000');
      await tester.tap(find.byKey(const Key('simpan')));
      await tester.pumpAndSettle();
      expect(hasil, isNotNull);
      expect(hasil!.id, 42); // identitas catatan tetap
      expect(hasil!.biaya, 300000);
      expect(hasil!.jenis, 'Ganti Oli Mesin');
    });

    testWidgets('K13 kilometer huruf → pesan kilometer, tetap di form',
        (tester) async {
      await bukaDanIsi(tester, jenis: 'Ganti Oli', biaya: '50000');
      await tester.enterText(find.byKey(const Key('kilometer')), 'abc');
      await tester.ensureVisible(find.byKey(const Key('simpan')));
      await tester.tap(find.byKey(const Key('simpan')));
      await tester.pumpAndSettle();
      expect(find.text('Kilometer harus angka 0 atau lebih'), findsOneWidget);
      expect(find.text('HOME'), findsNothing);
    });

    testWidgets('K14 kilometer 12.000 → tersimpan', (tester) async {
      await bukaDanIsi(tester, jenis: 'Ganti Oli', biaya: '50000');
      await tester.enterText(find.byKey(const Key('kilometer')), '12.000');
      await tester.ensureVisible(find.byKey(const Key('simpan')));
      await tester.tap(find.byKey(const Key('simpan')));
      await tester.pumpAndSettle();
      expect(find.text('Tersimpan: Ganti Oli'), findsOneWidget);
      expect(find.text('HOME'), findsOneWidget);
    });
  });

  group('Widget test — Profil Akun (H5)', () {
    testWidgets('P01 ikon Profil di app bar membuka Profil Akun',
        (tester) async {
      final l = LayananMemori();
      await l.simpanPenggunaSaatLogin(
          uid: uidUji, email: 'aang@mygarage.id', namaLengkap: 'Anggaradyan');
      await tester.pumpWidget(MyApp(sudahMasuk: true, layanan: l));
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('profil')));
      await tester.pumpAndSettle();
      expect(find.text('Profil Akun'), findsOneWidget);
      expect(find.text('Anggaradyan'), findsOneWidget);
      expect(find.text('aang@mygarage.id'), findsOneWidget);
    });

    testWidgets('P02 Ganti Kata Sandi mengirim tautan reset ke email akun',
        (tester) async {
      String? dipanggil;
      await tester.pumpWidget(MaterialApp(
        home: HalamanProfil(
          pengguna: Stream.value(Pengguna(
              idPengguna: 'u',
              namaLengkap: 'Anggaradyan',
              email: 'aang@mygarage.id')),
          kendaraan: Stream.value(daftarKendaraanAwal),
          simpanKendaraan: (_) async {},
          email: 'aang@mygarage.id',
          kirimReset: (e) async => dipanggil = e,
        ),
      ));
      await tester.pump();
      await tester.tap(find.byKey(const Key('ganti-sandi')));
      await tester.pump();
      expect(find.textContaining('dikirim ke aang@mygarage.id'), findsOneWidget);
      expect(dipanggil, 'aang@mygarage.id');
      await tester.pump(const Duration(seconds: 5)); // SnackBar kedaluwarsa
    });
  });

  group('Widget test — ringkasan Beranda + cari/filter Riwayat', () {
    Future<void> bukaRiwayat(WidgetTester tester) async {
      await tester.pumpWidget(const MyApp(sudahMasuk: true));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Riwayat Servis'));
      await tester.pumpAndSettle();
    }

    testWidgets('R01 Beranda menampilkan total biaya, jumlah, servis terakhir',
        (tester) async {
      await tester.pumpWidget(const MyApp(sudahMasuk: true));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('ringkasan-beranda')), findsOneWidget);
      expect(find.text('Total Biaya'), findsOneWidget);
      expect(find.text('Rp 1.250.000'), findsOneWidget);
      expect(find.text('Jumlah Servis'), findsOneWidget);
      expect(find.text('3'), findsOneWidget);
      expect(find.text('Servis Terakhir'), findsOneWidget);
      expect(find.text('12 Jul 2026'), findsWidgets);
    });

    testWidgets('R02 cari "oli" hanya menyisakan Ganti Oli Mesin',
        (tester) async {
      await bukaRiwayat(tester);
      await tester.enterText(find.byKey(const Key('cari-riwayat')), 'oli');
      await tester.pump();
      expect(find.text('Ganti Oli Mesin'), findsOneWidget);
      expect(find.text('Ganti Aki'), findsNothing);
    });

    testWidgets('R03 filter bulan Mei hanya menyisakan Ganti Aki',
        (tester) async {
      await bukaRiwayat(tester);
      await tester.tap(find.byKey(const Key('filter-bulan')));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Mei').last);
      await tester.pumpAndSettle();
      expect(find.text('Ganti Aki'), findsOneWidget);
      expect(find.text('Ganti Oli Mesin'), findsNothing);
      expect(find.text('Balancing Ban'), findsNothing);
    });

    testWidgets('R04 tidak ada yang cocok → keadaan kosong-filter, Reset '
        'mengembalikan daftar', (tester) async {
      await bukaRiwayat(tester);
      await tester.enterText(find.byKey(const Key('cari-riwayat')), 'zzz');
      await tester.pump();
      expect(find.byKey(const Key('kosong-filter')), findsOneWidget);
      expect(find.text('Tidak ada catatan yang cocok'), findsOneWidget);
      expect(find.byKey(const Key('tambah')), findsNothing);
      await tester.tap(find.byKey(const Key('reset-filter')));
      await tester.pumpAndSettle();
      expect(find.text('Ganti Oli Mesin'), findsOneWidget);
      expect(find.text('Ganti Aki'), findsOneWidget);
    });
  });

  group('Unit test validasi kendaraan (periksaKendaraan)', () {
    test('PK01 data lengkap valid → null', () {
      expect(periksaKendaraan('Motor Harian', 'Honda', '2026', 'AB 1234 CD'),
          isNull);
    });

    test('PK02 nama kosong ditolak', () {
      expect(periksaKendaraan('   ', 'Honda', '2021', 'AB 1234 CD'),
          'Nama kendaraan wajib diisi');
    });

    test('PK03 merek kosong ditolak', () {
      expect(periksaKendaraan('Motor Harian', '', '2021', 'AB 1234 CD'),
          'Merek wajib diisi');
    });

    test('PK04 plat kosong ditolak', () {
      expect(periksaKendaraan('Motor Harian', 'Honda', '2021', '  '),
          'Nomor polisi wajib diisi');
    });

    test('PK05 tahun bukan angka atau di luar 1900–2100 ditolak', () {
      expect(periksaKendaraan('Motor Harian', 'Honda', 'abc', 'AB 1234 CD'),
          'Tahun harus angka 1900–2100');
      expect(periksaKendaraan('Motor Harian', 'Honda', '1800', 'AB 1234 CD'),
          'Tahun harus angka 1900–2100');
    });

    test('PK06 tahun 2026 diterima', () {
      expect(periksaKendaraan('Mobil Harian', 'Toyota', '2026', 'B 1234 XYZ'),
          isNull);
    });
  });

  group('Widget test — ubah kendaraan dari Profil', () {
    testWidgets('V01 ubah kendaraan dari Profil langsung tampil di Beranda',
        (tester) async {
      final l = LayananMemori();
      await l.simpanPenggunaSaatLogin(
          uid: uidUji, email: 'aang@mygarage.id', namaLengkap: 'Anggaradyan');
      await tester.pumpWidget(MyApp(sudahMasuk: true, layanan: l));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('profil')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('ubah-kendaraan')));
      await tester.tap(find.byKey(const Key('ubah-kendaraan')));
      await tester.pumpAndSettle();

      await tester.enterText(
          find.byKey(const Key('nama-kendaraan')), 'Motor Harian');
      await tester.enterText(
          find.byKey(const Key('merek-kendaraan')), 'Honda');
      await tester.enterText(find.byKey(const Key('tahun-kendaraan')), '2021');
      await tester.enterText(
          find.byKey(const Key('plat-kendaraan')), 'ab 1234 cd');
      await tester.ensureVisible(find.byKey(const Key('simpan-kendaraan')));
      await tester.tap(find.byKey(const Key('simpan-kendaraan')));
      await tester.pumpAndSettle();

      expect(find.text('Motor Harian · Honda 2021 · AB 1234 CD'),
          findsOneWidget);
      await tester.tap(find.byKey(const Key('kembali')));
      await tester.pumpAndSettle();
      expect(find.text('Motor Harian · Honda 2021 · AB 1234 CD'),
          findsOneWidget);
      await tester.pump(const Duration(seconds: 5));
    });

    testWidgets('V02 plat kosong ditolak dan tetap di form Ubah Kendaraan',
        (tester) async {
      final l = LayananMemori();
      await l.simpanPenggunaSaatLogin(
          uid: uidUji, email: 'aang@mygarage.id', namaLengkap: 'Anggaradyan');
      await tester.pumpWidget(MyApp(sudahMasuk: true, layanan: l));
      await tester.pumpAndSettle();

      await tester.tap(find.byKey(const Key('profil')));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.byKey(const Key('ubah-kendaraan')));
      await tester.tap(find.byKey(const Key('ubah-kendaraan')));
      await tester.pumpAndSettle();

      await tester.enterText(find.byKey(const Key('plat-kendaraan')), '');
      await tester.ensureVisible(find.byKey(const Key('simpan-kendaraan')));
      await tester.tap(find.byKey(const Key('simpan-kendaraan')));
      await tester.pump();

      expect(find.text('Nomor polisi wajib diisi'), findsOneWidget);
      expect(find.text('Ubah Kendaraan'), findsOneWidget);
    });
  });
}
