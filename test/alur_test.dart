import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mygarage/main.dart';

Finder kunci(String id) => find.byKey(Key(id));

Future<void> bukaAplikasi(WidgetTester tester) async {
  await tester.pumpWidget(const MyApp(sudahMasuk: true));
  await tester.pumpAndSettle();
}

Future<void> bukaRiwayat(WidgetTester tester) async {
  await tester.tap(find.text('Riwayat Servis').first);
  await tester.pumpAndSettle();
}

Future<void> tapKunci(WidgetTester tester, String id) async {
  await tester.ensureVisible(kunci(id));
  await tester.tap(kunci(id));
  await tester.pumpAndSettle();
}

Future<void> cekNotifikasi(WidgetTester tester, String pesan) async {
  expect(find.text(pesan), findsOneWidget);
  await tester.pump(const Duration(seconds: 5));
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('A1 tambah servis berhasil langsung membuka Riwayat',
      (tester) async {
    await bukaAplikasi(tester);
    await tapKunci(tester, 'tambah');
    await tester.enterText(kunci('jenis'), 'Servis AC');
    await tester.enterText(kunci('biaya'), '150000');
    await tapKunci(tester, 'simpan');
    await cekNotifikasi(tester, 'Catatan servis disimpan');
    expect(kunci('cari-riwayat'), findsOneWidget);
    expect(find.text('Servis AC').hitTestable(), findsOneWidget);
  });

  testWidgets('A2 biaya kosong menahan form dan Batal tidak menambah catatan',
      (tester) async {
    await bukaAplikasi(tester);
    await tapKunci(tester, 'tambah');
    await tester.enterText(kunci('jenis'), 'Servis AC');
    await tapKunci(tester, 'simpan');
    expect(find.text('Biaya wajib diisi'), findsOneWidget);
    expect(find.byType(HalamanTambahCatatan), findsOneWidget);
    expect(find.text('Catatan servis disimpan'), findsNothing);
    await tapKunci(tester, 'batal');
    final ringkasan = kunci('ringkasan-beranda');
    expect(ringkasan, findsOneWidget);
    expect(find.descendant(of: ringkasan, matching: find.text('3')),
        findsOneWidget);
    await bukaRiwayat(tester);
    await tester.enterText(kunci('cari-riwayat'), 'Servis AC');
    await tester.pumpAndSettle();
    expect(kunci('kosong-filter'), findsOneWidget);
  });

  testWidgets('A3 ubah biaya langsung memperbarui Riwayat tanpa refresh',
      (tester) async {
    await bukaAplikasi(tester);
    await bukaRiwayat(tester);
    await tapKunci(tester, 'ubah-20260712');
    await tester.enterText(kunci('biaya'), '260000');
    await tapKunci(tester, 'simpan');
    await cekNotifikasi(tester, 'Catatan servis diperbarui');
    final biayaBaru = find.text('Rp 260.000');
    expect(biayaBaru, findsOneWidget);
    await tester.ensureVisible(biayaBaru);
    await tester.pumpAndSettle();
    expect(biayaBaru.hitTestable(), findsOneWidget);
  });

  testWidgets('A4 konfirmasi hapus menghilangkan catatan dari Riwayat',
      (tester) async {
    await bukaAplikasi(tester);
    await bukaRiwayat(tester);
    expect(find.text('Balancing Ban'), findsOneWidget);
    await tapKunci(tester, 'hapus-20260620');
    expect(find.text('Hapus catatan servis?'), findsOneWidget);
    await tapKunci(tester, 'yakin-hapus');
    await cekNotifikasi(tester, 'Catatan servis dihapus');
    expect(find.text('Balancing Ban'), findsNothing);
  });

  testWidgets('A5 tabel web dan kartu mobile menampilkan urutan servis sama',
      (tester) async {
    tester.view.physicalSize = const Size(1280, 800);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await bukaAplikasi(tester);
    expect(find.text('Profil'), findsOneWidget);
    expect(tester.getSize(kunci('lebar-konten')).width, lessThanOrEqualTo(900));
    expect(kunci('panduan-langkah'), findsOneWidget);
    await bukaRiwayat(tester);
    final tabel = find.byType(Table);
    expect(tabel, findsOneWidget);
    expect(tester.getSize(kunci('lebar-konten')).width, lessThanOrEqualTo(900));
    const urutan = ['Ganti Oli Mesin', 'Balancing Ban', 'Ganti Aki'];
    final nama = find.descendant(
        of: tabel, matching: find.textContaining(RegExp(urutan.join('|'))));
    expect(tester.widgetList<Text>(nama).map((t) => t.data), urutan);
    await tapKunci(tester, 'chip-tahun-2026');
    await tester.enterText(kunci('cari-riwayat'), '  ganti   OLI ');
    await tester.pumpAndSettle();
    expect(find.text('Semua (3)'), findsOneWidget);
    expect(find.text('2026 (3)'), findsOneWidget);
    expect(tester.widgetList<Text>(nama).map((t) => t.data), [urutan.first]);
    await tester.enterText(kunci('cari-riwayat'), '');
    await tapKunci(tester, 'chip-tahun-semua');

    tester.view.physicalSize = const Size(412, 917);
    await tester.pumpAndSettle();
    expect(tabel, findsNothing);
    expect(kunci('lebar-konten'), findsNothing);
    final kartu = find.byType(KartuRiwayat);
    expect(kartu.hitTestable(), findsNWidgets(3));
    expect(tester.widgetList<KartuRiwayat>(kartu).map((k) => k.catatan.jenis),
        urutan);
    expect(tester.takeException(), isNull);
  });
}
