import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mygarage/main.dart';
import 'package:mygarage/services/layanan_firestore.dart';

/// Integrasi peran lewat MyApp: membuktikan kabel GerbangPeran dan tombol
/// Beranda, bukan hanya widget terpisah.
void main() {
  testWidgets('W01 peran admin mengarah ke Panel Pengelola', (tester) async {
    final layanan = LayananMemori();
    await layanan.simpanPenggunaSaatLogin(
        uid: uidUji, email: 'admin@mygarage.id', namaLengkap: 'Admin');
    layanan.jadikanAdmin(uidUji);

    await tester.pumpWidget(MyApp(sudahMasuk: true, layanan: layanan));
    await tester.pumpAndSettle();

    expect(find.text('Panel Pengelola'), findsOneWidget);
    expect(find.text('Tambah Servis'), findsNothing);
  });

  testWidgets('W02 pemohon membuka halaman pengajuan dari Beranda',
      (tester) async {
    await tester.pumpWidget(MyApp(sudahMasuk: true, layanan: LayananMemori()));
    await tester.pumpAndSettle();

    await tester.ensureVisible(find.byKey(const Key('pengajuan')));
    await tester.tap(find.byKey(const Key('pengajuan')));
    await tester.pumpAndSettle();

    expect(find.text('Kirim Pengajuan'), findsOneWidget);
  });
}
