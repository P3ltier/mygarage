import 'package:flutter_test/flutter_test.dart';
import 'package:mygarage/models.dart';
import 'package:mygarage/services/layanan_firestore.dart';

Pengajuan _p(int id, {int hari = 1}) => Pengajuan(
    id: id,
    jenis: 'Servis Berkala',
    tanggal: DateTime(2026, 1, hari),
    namaKendaraan: 'Avanza');

Future<void> _tolak(Future<void> f, String pesan) async {
  await expectLater(
      f,
      throwsA(isA<OperasiDitolakException>()
          .having((e) => e.toString(), 'pesan', contains(pesan))));
}

void main() {
  late LayananMemori l;
  setUp(() {
    l = LayananMemori()..jadikanAdmin('adm');
  });

  test('P01 tambah: status Menunggu, milik pemohon saja', () async {
    await l.tambahPengajuan(_p(1), uid: 'u1');
    final saya = await l.streamPengajuanSaya(uid: 'u1').first;
    expect(saya.single.status, 'Menunggu');
    expect(saya.single.idPengguna, 'u1');
    expect(await l.streamPengajuanSaya(uid: 'u2').first, isEmpty);
  });

  test('P09 daftar pengajuan urut terbaru di atas', () async {
    await l.tambahPengajuan(_p(100), uid: 'u1');
    await l.tambahPengajuan(_p(300), uid: 'u1');
    await l.tambahPengajuan(_p(200), uid: 'u1');
    final saya = await l.streamPengajuanSaya(uid: 'u1').first;
    expect(saya.map((p) => p.id).toList(), [300, 200, 100]);
  });

  test('P02 streamSemuaPengajuan lintas akun', () async {
    await l.tambahPengajuan(_p(2), uid: 'u1');
    await l.tambahPengajuan(_p(3), uid: 'u2');
    expect(await l.streamSemuaPengajuan().first, hasLength(2));
  });

  test('P03 setujui', () async {
    await l.tambahPengajuan(_p(4), uid: 'u1');
    await l.putuskanPengajuan(
        idPengajuan: '4',
        statusBaru: 'Disetujui',
        catatanAdmin: 'Silakan datang',
        uidAdmin: 'adm');
    final r = (await l.streamPengajuanSaya(uid: 'u1').first).single;
    expect(r.status, 'Disetujui');
    expect(r.catatanAdmin, 'Silakan datang');
  });

  test('P04 tolak dengan alasan', () async {
    await l.tambahPengajuan(_p(5), uid: 'u1');
    await l.putuskanPengajuan(
        idPengajuan: '5',
        statusBaru: 'Ditolak',
        catatanAdmin: 'Ruang penuh',
        uidAdmin: 'adm');
    final r = (await l.streamPengajuanSaya(uid: 'u1').first).single;
    expect(r.status, 'Ditolak');
    expect(r.catatanAdmin, 'Ruang penuh');
  });

  test('P05 alasan 2 karakter ditolak, status tetap', () async {
    await l.tambahPengajuan(_p(6), uid: 'u1');
    // uidAdmin bukan admin: validasi alasan harus lebih dulu.
    await _tolak(
        l.putuskanPengajuan(
            idPengajuan: '6',
            statusBaru: 'Ditolak',
            catatanAdmin: 'ok',
            uidAdmin: 'bukan-admin'),
        '5 karakter');
    expect((await l.streamSemuaPengajuan().first).single.status, 'Menunggu');
  });

  test('P06 tidak bisa diputuskan ulang', () async {
    await l.tambahPengajuan(_p(7), uid: 'u1');
    await l.putuskanPengajuan(
        idPengajuan: '7', statusBaru: 'Disetujui', uidAdmin: 'adm');
    await _tolak(
        l.putuskanPengajuan(
            idPengajuan: '7',
            statusBaru: 'Ditolak',
            catatanAdmin: 'Berubah pikiran',
            uidAdmin: 'adm'),
        'tidak dapat diputuskan ulang');
    expect((await l.streamSemuaPengajuan().first).single.status, 'Disetujui');
  });

  test('P07 non-admin tidak boleh memutuskan', () async {
    await l.tambahPengajuan(_p(8), uid: 'u1');
    await _tolak(
        l.putuskanPengajuan(
            idPengajuan: '8', statusBaru: 'Disetujui', uidAdmin: 'u1'),
        'pengelola');
    expect((await l.streamSemuaPengajuan().first).single.status, 'Menunggu');
  });

  test('P08 adalahAdmin hanya untuk peran admin', () {
    Pengguna u(String peran) =>
        Pengguna(idPengguna: 'x', namaLengkap: 'x', email: 'x', peran: peran);
    expect(u('admin').adalahAdmin, isTrue);
    expect(u(' Admin ').adalahAdmin, isTrue);
    expect(u('pemilik').adalahAdmin, isFalse);
    expect(u('').adalahAdmin, isFalse);
  });
}
