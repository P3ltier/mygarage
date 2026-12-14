import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mygarage/models.dart';
import 'package:mygarage/pages/admin/halaman_admin.dart';
import 'package:mygarage/pages/gerbang_peran.dart';
import 'package:mygarage/pages/pengajuan_page.dart';
import 'package:mygarage/services/layanan_firestore.dart';

Pengguna _user(String peran) =>
    Pengguna(idPengguna: 'a', namaLengkap: 'A', email: 'a@a', peran: peran);

Future<LayananMemori> _siapkan({bool tigaKeputusan = false}) async {
  final l = LayananMemori()..jadikanAdmin('admin-1');
  Pengajuan p(int id, String jenis) => Pengajuan(
    id: id,
    idDokumen: 'p$id',
    jenis: jenis,
    tanggal: DateTime(2026, 1, id),
    namaKendaraan: 'Beat',
  );
  await l.tambahPengajuan(p(1, 'Ganti Oli'), uid: 'u1');
  await l.tambahPengajuan(p(2, 'Servis Rem'), uid: 'u1');
  await l.tambahPengajuan(p(3, 'Ganti Oli'), uid: 'u1');
  if (tigaKeputusan) {
    await l.putuskanPengajuan(
      idPengajuan: 'p2',
      statusBaru: 'Disetujui',
      uidAdmin: 'admin-1',
    );
    await l.putuskanPengajuan(
      idPengajuan: 'p3',
      statusBaru: 'Ditolak',
      catatanAdmin: 'tidak sesuai',
      uidAdmin: 'admin-1',
    );
  }
  return l;
}

Future<void> _tampilkanAdmin(WidgetTester t, LayananMemori l) async {
  await t.pumpWidget(
    MaterialApp(
      home: HalamanAdmin(layanan: l, uidAdmin: 'admin-1', namaAdmin: 'Budi'),
    ),
  );
  await t.pump();
  await t.tap(find.text('Persetujuan'));
  await t.pump();
}

void main() {
  Widget gerbang(String peran) => MaterialApp(
    home: GerbangPeran(
      pengguna: Stream.value(_user(peran)),
      pemohon: const Text('PEMOHON'),
      admin: const Text('ADMIN'),
    ),
  );

  testWidgets('M01 admin -> layar admin', (t) async {
    await t.pumpWidget(gerbang('admin'));
    await t.pump();
    expect(find.text('ADMIN'), findsOneWidget);
    expect(find.text('PEMOHON'), findsNothing);
  });

  testWidgets('M02 pemilik -> layar pemohon', (t) async {
    await t.pumpWidget(gerbang('pemilik'));
    await t.pump();
    expect(find.text('PEMOHON'), findsOneWidget);
    expect(find.text('ADMIN'), findsNothing);
  });

  testWidgets('M03 setujui pengajuan', (t) async {
    await _tampilkanAdmin(t, await _siapkan());
    expect(find.byKey(const Key('setujui-p1')), findsOneWidget);
    await t.tap(find.byKey(const Key('setujui-p1')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.tap(find.byKey(const Key('yakin-setujui')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Pengajuan disetujui'), findsOneWidget);
    expect(find.byKey(const Key('setujui-p1')), findsNothing);
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('M04 tolak dengan alasan pendek ditahan', (t) async {
    await _tampilkanAdmin(t, await _siapkan());
    await t.tap(find.byKey(const Key('tolak-p1')));
    await t.pump();
    await t.pump(const Duration(milliseconds: 400));
    await t.enterText(find.byKey(const Key('alasan-tolak')), 'ok');
    await t.tap(find.byKey(const Key('yakin-tolak')));
    await t.pump();
    expect(find.text('Minimal 5 karakter'), findsOneWidget);
    expect(find.byKey(const Key('tolak-p1')), findsOneWidget);
  });

  testWidgets('M05 dashboard menampilkan KPI', (t) async {
    final l = await _siapkan(tigaKeputusan: true);
    await t.pumpWidget(
      MaterialApp(
        home: HalamanAdmin(layanan: l, uidAdmin: 'admin-1'),
      ),
    );
    await t.pump();
    expect(find.text('Total Pengajuan'), findsOneWidget);
    expect(find.text('3'), findsOneWidget);
    expect(find.text('50%'), findsOneWidget);
    expect(find.text('Utilisasi per Jenis Servis'), findsOneWidget);
  });

  testWidgets('M06 pemohon kirim pengajuan', (t) async {
    final l = LayananMemori();
    await t.pumpWidget(
      MaterialApp(
        home: HalamanPengajuan(layanan: l, uid: 'u1', kendaraan: const []),
      ),
    );
    await t.pump();
    await t.enterText(find.byKey(const Key('jenis-pengajuan')), 'Ganti Oli');
    await t.ensureVisible(find.byKey(const Key('kirim-pengajuan')));
    await t.tap(find.byKey(const Key('kirim-pengajuan')));
    await t.pump();
    await t.pump();
    expect(find.text('Pengajuan terkirim'), findsOneWidget);
    expect(find.text('Menunggu'), findsOneWidget);
    expect(find.text('Ganti Oli'), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
  });
}
