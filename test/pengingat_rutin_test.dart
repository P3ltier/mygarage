import 'package:flutter_test/flutter_test.dart';
import 'package:mygarage/main.dart';

/// Servis rutin vs perbaikan lain: hanya yang rutin yang mereset pengingat.
void main() {
  CatatanServis c(int id, DateTime tanggal, {bool rutin = true}) => CatatanServis(
      id: id, jenis: 'X', tanggal: tanggal, biaya: 1000, rutin: rutin);

  group('tanggalRutinTerakhir', () {
    test('mengabaikan perbaikan yang bukan rutin', () {
      final daftar = [
        c(1, DateTime(2026, 1, 10)),
        c(2, DateTime(2026, 6, 1), rutin: false),
      ];
      expect(tanggalRutinTerakhir(daftar), DateTime(2026, 1, 10));
    });

    test('mengambil tanggal rutin terbaru', () {
      final daftar = [
        c(1, DateTime(2025, 12, 1)),
        c(2, DateTime(2026, 5, 1)),
        c(3, DateTime(2026, 7, 1), rutin: false),
      ];
      expect(tanggalRutinTerakhir(daftar), DateTime(2026, 5, 1));
    });

    test('null bila semua bukan rutin (hanya ganti aki)', () {
      expect(tanggalRutinTerakhir([c(1, DateTime(2026, 7, 1), rutin: false)]),
          isNull);
    });
  });

  group('statusPengingat dengan pesan kosong khusus', () {
    test('merah + "Belum ada servis rutin" saat rutin belum ada', () {
      final (waktunya, ket) = statusPengingat(null, DateTime(2026, 12, 14),
          kosong: 'Belum ada servis rutin');
      expect(waktunya, isTrue);
      expect(ket, 'Belum ada servis rutin');
    });

    test('hijau bila servis rutin masih di bawah 3 bulan', () {
      final (waktunya, _) =
          statusPengingat(DateTime(2026, 11, 2), DateTime(2026, 12, 14));
      expect(waktunya, isFalse);
    });
  });

  group('field rutin pada model', () {
    test('toMap menyertakan rutin dan fromMap membacanya', () {
      final asli = c(9, DateTime(2026, 3, 3), rutin: false);
      expect(asli.toMap()['rutin'], isFalse);
      final balik = CatatanServis.fromMap(asli.toMap());
      expect(balik.rutin, isFalse);
    });

    test('dokumen lama tanpa field rutin dibaca sebagai rutin (true)', () {
      final lama = c(10, DateTime(2026, 3, 3)).toMap()..remove('rutin');
      expect(CatatanServis.fromMap(lama).rutin, isTrue);
    });
  });
}
