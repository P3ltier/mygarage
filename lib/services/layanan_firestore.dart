import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';

import '../models.dart';

/// Satu pintu ke database. Widget tidak menyentuh FirebaseFirestore.instance
/// langsung, supaya widget test memakai LayananMemori (tanpa Firebase).
abstract class LayananData {
  Future<void> simpanPenggunaSaatLogin({
    required String uid,
    required String email,
    String? namaLengkap,
  });

  /// Dokumen users/{uid}; null bila belum ada (akun dibuat sebelum Firestore).
  Stream<Pengguna?> streamPengguna({required String uid});

  Future<void> isiKendaraanAwalJikaKosong({required String uid});

  Stream<List<Kendaraan>> streamKendaraan({required String uid});

  /// Tulis ulang dokumen kendaraan milik pengguna (doc ID = [uid]).
  Future<void> simpanKendaraan(Kendaraan k, {required String uid});

  /// Isi contoh sekali per pengguna agar demo indikator merah tetap bisa
  /// diperagakan pada akun baru.
  Future<void> isiCatatanAwalJikaKosong({
    required String uid,
    required List<CatatanServis> awal,
  });

  /// Melempar [CatatanDuplikatException] tanpa menulis apa pun bila duplikat.
  /// Khusus Create; mode Ubah memakai [ubahCatatan].
  Future<void> simpanCatatan(CatatanServis c, {required String uid});

  /// `update()` hanya field yang berubah: `dibuat_pada` dan `id_pengguna`
  /// tetap, `diubah_pada` diisi server.
  Future<void> ubahCatatan(CatatanServis c, {required String uid});

  Future<void> hapusCatatan(CatatanServis c, {required String uid});

  Stream<List<CatatanServis>> streamCatatanSaya({required String uid});

  Stream<List<Pengajuan>> streamPengajuanSaya({required String uid});
  Stream<List<Pengajuan>> streamSemuaPengajuan();
  Future<void> tambahPengajuan(Pengajuan p, {required String uid});
  Future<void> putuskanPengajuan({
    required String idPengajuan,
    required String statusBaru,
    String catatanAdmin = '',
    required String uidAdmin,
  });
}

class CatatanDuplikatException implements Exception {
  const CatatanDuplikatException();
}

/// Operasi ubah/hapus ditolak aturan bisnis (bukan pemilik / data hilang).
class OperasiDitolakException implements Exception {
  const OperasiDitolakException(this.pesan);
  final String pesan;
  @override
  String toString() => pesan;
}

/// Lapis kedua modul: aturan bisnis di kode, cermin Security Rules kepemilikan.
void pastikanBolehDiubah({
  required CatatanServis catatan,
  required String uidAktif,
  required String aksi,
}) {
  if (!catatan.bisaDiubahOleh(uidAktif)) {
    throw OperasiDitolakException(
        'Catatan servis ini bukan milikmu, tidak bisa $aksi.');
  }
}

bool _hariSama(DateTime a, DateTime b) =>
    a.year == b.year && a.month == b.month && a.day == b.day;

// Adaptasi aturan modul "tolak jadwal bentrok": satu jenis servis per tanggal
// per pengguna. Catatan yang sama (mode Ubah) tidak bentrok dengan dirinya.
bool adaDuplikat(Iterable<CatatanServis> milikSaya, CatatanServis baru) =>
    milikSaya.any((c) =>
        c.id != baru.id &&
        _hariSama(c.tanggal, baru.tanggal) &&
        c.jenis.trim().toLowerCase() == baru.jenis.trim().toLowerCase());

List<CatatanServis> _urutkan(List<CatatanServis> daftar) =>
    daftar..sort((a, b) => b.tanggal.compareTo(a.tanggal));

/// Profil baru; nama kosong diganti awalan email agar sapaan tetap terisi.
Pengguna _profilBaru(String uid, String email, String? namaLengkap) {
  final nama = (namaLengkap ?? '').trim();
  return Pengguna(
    idPengguna: uid,
    namaLengkap: nama.isNotEmpty ? nama : email.split('@').first,
    email: email,
  );
}

class LayananFirestore implements LayananData {
  LayananFirestore({FirebaseFirestore? db})
      : _db = db ?? FirebaseFirestore.instance;

  final FirebaseFirestore _db;

  CollectionReference<Map<String, dynamic>> get _servis =>
      _db.collection('servis');
  CollectionReference<Map<String, dynamic>> get _pengajuan =>
      _db.collection('pengajuan');

  @override
  Future<void> simpanPenggunaSaatLogin({
    required String uid,
    required String email,
    String? namaLengkap,
  }) async {
    final ref = _db.collection('users').doc(uid);
    if ((await ref.get()).exists) return;
    await ref.set({
      ..._profilBaru(uid, email, namaLengkap).toMap(),
      'dibuat_pada': FieldValue.serverTimestamp(),
    });
  }

  @override
  Stream<Pengguna?> streamPengguna({required String uid}) => _db
      .collection('users')
      .doc(uid)
      .snapshots()
      .map((d) => d.exists ? Pengguna.fromMap(d.data()!) : null);

  @override
  Future<void> isiKendaraanAwalJikaKosong({required String uid}) async {
    final ref = _db.collection('kendaraan').doc(uid);
    if ((await ref.get()).exists) return;
    await ref.set(daftarKendaraanAwal.first.denganPemilik(uid).toMap());
  }

  @override
  Stream<List<Kendaraan>> streamKendaraan({required String uid}) => _db
      .collection('kendaraan')
      .doc(uid)
      .snapshots()
      .map((d) =>
          d.exists ? [Kendaraan.fromMap(d.data()!)] : const <Kendaraan>[]);

  @override
  Future<void> simpanKendaraan(Kendaraan k, {required String uid}) async {
    await _db
        .collection('kendaraan')
        .doc(uid)
        .set({...k.toMap(), 'id_pengguna': uid});
  }

  @override
  Future<void> isiCatatanAwalJikaKosong({
    required String uid,
    required List<CatatanServis> awal,
  }) async {
    // Penanda sekali-per-akun: tanpa ini, menghapus semua catatan lalu
    // refresh akan memunculkan lagi 3 catatan contoh (fitur Hapus tampak rusak).
    final userRef = _db.collection('users').doc(uid);
    if ((await userRef.get()).data()?['sudah_ditanam'] == true) return;
    final cek =
        await _servis.where('id_pengguna', isEqualTo: uid).limit(1).get();
    if (cek.docs.isEmpty) {
      final batch = _db.batch();
      for (final c in awal) {
        // Doc ID memuat uid: id seed sama untuk semua akun, jadi tanpa uid
        // akun kedua menimpa seed akun pertama (doc ID Firestore global).
        batch.set(_servis.doc('${uid}_${c.id}'), {
          ...c.denganPemilik(uid).toMap(),
          'dibuat_pada': FieldValue.serverTimestamp(),
        });
      }
      await batch.commit();
    }
    await userRef.set({'sudah_ditanam': true}, SetOptions(merge: true));
  }

  @override
  Future<void> simpanCatatan(CatatanServis c, {required String uid}) async {
    // Cukup satu where (tanpa composite index); tanggal & jenis disaring di Dart.
    final milik = (await _servis.where('id_pengguna', isEqualTo: uid).get())
        .docs
        .map((d) => CatatanServis.fromMap(d.data()))
        .toList();
    if (adaDuplikat(milik, c)) throw const CatatanDuplikatException();
    final sudahAda = milik.any((x) => x.id == c.id);
    await _servis.doc(c.refId).set({
      ...c.denganPemilik(uid).toMap(),
      // Mode Ubah: jangan timpa waktu dibuat yang lama.
      if (!sudahAda) 'dibuat_pada': FieldValue.serverTimestamp(),
    }, SetOptions(merge: true));
  }

  @override
  Future<void> ubahCatatan(CatatanServis c, {required String uid}) async {
    final docRef = _servis.doc(c.refId);
    final snap = await docRef.get();
    if (!snap.exists) {
      throw const OperasiDitolakException('Catatan servis tidak ditemukan.');
    }
    pastikanBolehDiubah(
      catatan: CatatanServis.fromMap(snap.data()!, idDokumen: snap.id),
      uidAktif: uid,
      aksi: 'diubah',
    );
    final milik = (await _servis.where('id_pengguna', isEqualTo: uid).get())
        .docs
        .map((d) => CatatanServis.fromMap(d.data(), idDokumen: d.id))
        .toList();
    // Catatan ini sendiri tidak dihitung bentrok (padanan abaikanIdReservasi).
    if (adaDuplikat(milik, c)) throw const CatatanDuplikatException();
    await docRef.update({
      'jenis': c.jenis,
      'tanggal': Timestamp.fromDate(c.tanggal),
      'kilometer': c.kilometer,
      'biaya': c.biaya,
      // Jangan kirim null: kendaraan tidak boleh terhapus bila cache form
      // belum terisi saat mode Ubah dibuka.
      if (c.idKendaraan != null) 'id_kendaraan': c.idKendaraan,
      if (c.namaKendaraan != null) 'nama_kendaraan': c.namaKendaraan,
      'diubah_pada': FieldValue.serverTimestamp(),
    });
  }

  @override
  Future<void> hapusCatatan(CatatanServis c, {required String uid}) async {
    final docRef = _servis.doc(c.refId);
    final snap = await docRef.get();
    if (!snap.exists) {
      throw const OperasiDitolakException('Catatan servis sudah tidak ada.');
    }
    pastikanBolehDiubah(
      catatan: CatatanServis.fromMap(snap.data()!, idDokumen: snap.id),
      uidAktif: uid,
      aksi: 'dihapus',
    );
    await docRef.delete();
  }

  @override
  Stream<List<CatatanServis>> streamCatatanSaya({required String uid}) =>
      _servis
          .where('id_pengguna', isEqualTo: uid)
          .snapshots()
          .map((s) => _urutkan(s.docs
              .map((d) => CatatanServis.fromMap(d.data(), idDokumen: d.id))
              .toList()));

  List<Pengajuan> _petaPengajuan(QuerySnapshot<Map<String, dynamic>> s) =>
      (s.docs.map((d) => Pengajuan.fromMap(d.data(), idDokumen: d.id)).toList())
        ..sort((a, b) => b.id.compareTo(a.id));

  @override
  Stream<List<Pengajuan>> streamPengajuanSaya({required String uid}) =>
      _pengajuan
          .where('id_pengguna', isEqualTo: uid)
          .snapshots()
          .map(_petaPengajuan);

  // Tanpa where: tidak butuh composite index.
  @override
  Stream<List<Pengajuan>> streamSemuaPengajuan() =>
      _pengajuan.snapshots().map(_petaPengajuan);

  @override
  Future<void> tambahPengajuan(Pengajuan p, {required String uid}) =>
      _pengajuan.doc(p.refId).set({
        ...p.denganPemilik(uid).toMap(),
        'status': 'Menunggu',
        'catatan_admin': '',
        'dibuat_pada': FieldValue.serverTimestamp(),
      });

  @override
  Future<void> putuskanPengajuan({
    required String idPengajuan,
    required String statusBaru,
    String catatanAdmin = '',
    required String uidAdmin,
  }) async {
    _validasiKeputusan(statusBaru, catatanAdmin);
    final u = await _db.collection('users').doc(uidAdmin).get();
    final admin = u.exists ? Pengguna.fromMap(u.data()!) : null;
    if (admin == null || !admin.adalahAdmin) throw _bukanAdmin();
    final ref = _pengajuan.doc(idPengajuan);
    final snap = await ref.get();
    if (!snap.exists) throw _pengajuanHilang();
    final statusLama = snap.data()?['status'];
    if (statusLama != 'Menunggu') throw _sudahDiputuskan(statusLama);
    await ref.update({
      'status': statusBaru,
      'catatan_admin': catatanAdmin.trim(),
      'diputuskan_oleh':
          admin.namaLengkap.isNotEmpty ? admin.namaLengkap : admin.email,
      'diputuskan_pada': FieldValue.serverTimestamp(),
    });
  }
}

/// Validasi 1–2 keputusan: murni lokal, tanpa jaringan.
void _validasiKeputusan(String statusBaru, String catatanAdmin) {
  if (statusBaru != 'Disetujui' && statusBaru != 'Ditolak') {
    throw OperasiDitolakException(
        'Status keputusan hanya boleh Disetujui atau Ditolak.');
  }
  if (statusBaru == 'Ditolak' && catatanAdmin.trim().length < 5) {
    throw OperasiDitolakException(
        'Alasan penolakan wajib diisi minimal 5 karakter.');
  }
}

OperasiDitolakException _bukanAdmin() => OperasiDitolakException(
    'Aksi ini hanya dapat dilakukan oleh akun pengelola (admin).');
OperasiDitolakException _pengajuanHilang() => OperasiDitolakException(
    'Pengajuan sudah tidak ada. Mungkin dibatalkan pemohon.');
OperasiDitolakException _sudahDiputuskan(Object? statusLama) =>
    OperasiDitolakException(
        'Pengajuan sudah berstatus "$statusLama" dan tidak dapat diputuskan ulang.');

/// Pengganti Firestore saat widget test: semua data di memori.
class LayananMemori implements LayananData {
  LayananMemori({List<Kendaraan>? kendaraan})
      : _templateKendaraan = List.of(kendaraan ?? daftarKendaraanAwal);

  final List<Kendaraan> _templateKendaraan;
  final _kendaraan = <String, Kendaraan>{}; // per uid
  final _pengguna = <String, Pengguna>{};
  final _catatan = <String, List<CatatanServis>>{}; // per uid
  final _pengajuan = <Pengajuan>[]; // satu list; idPengguna membedakan
  final _sudahDitanam = <String>{};
  final _berubah = StreamController<void>.broadcast();

  // Seperti snapshots(): tiap listener baru (StreamBuilder dibangun ulang)
  // langsung menerima data terkini, lalu setiap perubahan.
  Stream<T> _pantau<T>(T Function() ambil) => Stream.multi((s) {
        s.add(ambil());
        final sub = _berubah.stream.listen((_) => s.add(ambil()));
        s.onCancel = sub.cancel;
      });

  @override
  Future<void> simpanPenggunaSaatLogin({
    required String uid,
    required String email,
    String? namaLengkap,
  }) async {
    _pengguna.putIfAbsent(uid, () => _profilBaru(uid, email, namaLengkap));
    _berubah.add(null);
  }

  @override
  Stream<Pengguna?> streamPengguna({required String uid}) =>
      _pantau(() => _pengguna[uid]);

  @override
  Future<void> isiKendaraanAwalJikaKosong({required String uid}) async {
    if (_templateKendaraan.isEmpty || _kendaraan.containsKey(uid)) return;
    _kendaraan[uid] = _templateKendaraan.first.denganPemilik(uid);
    _berubah.add(null);
  }

  @override
  Stream<List<Kendaraan>> streamKendaraan({required String uid}) => _pantau(() {
        final k = _kendaraan[uid];
        return k == null ? const <Kendaraan>[] : [k];
      });

  @override
  Future<void> simpanKendaraan(Kendaraan k, {required String uid}) async {
    _kendaraan[uid] = k.denganPemilik(uid);
    _berubah.add(null);
  }

  @override
  Future<void> isiCatatanAwalJikaKosong({
    required String uid,
    required List<CatatanServis> awal,
  }) async {
    if (!_sudahDitanam.add(uid)) return; // sekali per akun, termasuk setelah dihapus
    _catatan.putIfAbsent(
        uid, () => awal.map((c) => c.denganPemilik(uid)).toList());
    _berubah.add(null);
  }

  /// Cari lintas uid: meniru Firestore, dokumen milik akun lain tetap ketemu
  /// lalu ditolak [pastikanBolehDiubah].
  CatatanServis? _cari(int id) {
    for (final daftar in _catatan.values) {
      for (final c in daftar) {
        if (c.id == id) return c;
      }
    }
    return null;
  }

  @override
  Future<void> ubahCatatan(CatatanServis c, {required String uid}) async {
    final lama = _cari(c.id);
    if (lama == null) {
      throw const OperasiDitolakException('Catatan servis tidak ditemukan.');
    }
    pastikanBolehDiubah(catatan: lama, uidAktif: uid, aksi: 'diubah');
    final milik = _catatan[uid]!;
    if (adaDuplikat(milik, c)) throw const CatatanDuplikatException();
    milik[milik.indexWhere((x) => x.id == c.id)] = c.denganPemilik(uid);
    _berubah.add(null);
  }

  @override
  Future<void> hapusCatatan(CatatanServis c, {required String uid}) async {
    final lama = _cari(c.id);
    if (lama == null) {
      throw const OperasiDitolakException('Catatan servis sudah tidak ada.');
    }
    pastikanBolehDiubah(catatan: lama, uidAktif: uid, aksi: 'dihapus');
    _catatan[uid]!.removeWhere((x) => x.id == c.id);
    _berubah.add(null);
  }

  @override
  Future<void> simpanCatatan(CatatanServis c, {required String uid}) async {
    final milik = _catatan.putIfAbsent(uid, () => []);
    if (adaDuplikat(milik, c)) throw const CatatanDuplikatException();
    final i = milik.indexWhere((x) => x.id == c.id);
    if (i >= 0) {
      milik[i] = c.denganPemilik(uid); // mode Ubah: posisi tetap
    } else {
      milik.add(c.denganPemilik(uid));
    }
    _berubah.add(null);
  }

  @override
  Stream<List<CatatanServis>> streamCatatanSaya({required String uid}) =>
      _pantau(() => _urutkan(List.of(_catatan[uid] ?? const <CatatanServis>[])));

  /// Terbaru di atas: `id` = microsecondsSinceEpoch saat dibuat, jadi urut
  /// pembuatan — bukan urut tanggal servis yang diminta.
  List<Pengajuan> _urutkanPengajuan(List<Pengajuan> d) =>
      d..sort((a, b) => b.id.compareTo(a.id));

  @override
  Stream<List<Pengajuan>> streamPengajuanSaya({required String uid}) => _pantau(
      () => _urutkanPengajuan(
          _pengajuan.where((p) => p.idPengguna == uid).toList()));

  @override
  Stream<List<Pengajuan>> streamSemuaPengajuan() =>
      _pantau(() => _urutkanPengajuan(List.of(_pengajuan)));

  @override
  Future<void> tambahPengajuan(Pengajuan p, {required String uid}) async {
    _pengajuan.add(p.denganPemilik(uid).denganKeputusan(statusBaru: 'Menunggu'));
    _berubah.add(null);
  }

  @override
  Future<void> putuskanPengajuan({
    required String idPengajuan,
    required String statusBaru,
    String catatanAdmin = '',
    required String uidAdmin,
  }) async {
    _validasiKeputusan(statusBaru, catatanAdmin);
    if (_pengguna[uidAdmin]?.adalahAdmin != true) throw _bukanAdmin();
    final i = _pengajuan.indexWhere((p) => p.refId == idPengajuan);
    if (i < 0) throw _pengajuanHilang();
    final lama = _pengajuan[i];
    if (!lama.menunggu) throw _sudahDiputuskan(lama.status);
    _pengajuan[i] = lama.denganKeputusan(
        statusBaru: statusBaru, catatan: catatanAdmin.trim());
    _berubah.add(null);
  }

  /// Helper khusus test: di produksi admin hanya di-set dari Console.
  void jadikanAdmin(String uid) {
    final p = _pengguna[uid];
    _pengguna[uid] = p == null
        ? Pengguna(
            idPengguna: uid,
            namaLengkap: 'Admin Uji',
            email: 'admin@uji.test',
            peran: 'admin')
        : Pengguna(
            idPengguna: p.idPengguna,
            namaLengkap: p.namaLengkap,
            email: p.email,
            nomorTelepon: p.nomorTelepon,
            peran: 'admin',
            dibuatPada: p.dibuatPada);
    _berubah.add(null);
  }
}
