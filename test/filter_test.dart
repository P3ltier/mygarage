import 'package:flutter_test/flutter_test.dart';
import 'package:mygarage/models.dart';
import 'package:mygarage/utils/filter_riwayat.dart';

void main() {
  final oli = CatatanServis(
    id: 101,
    jenis: 'ganti oli mesin',
    tanggal: DateTime(2025, 5, 12),
    biaya: 200000,
  );
  final rem = CatatanServis(
    id: 102,
    jenis: 'periksa rem',
    tanggal: DateTime(2026, 5, 8),
    biaya: 150000,
    namaKendaraan: 'Honda Brio',
  );
  final sabuk = CatatanServis(
    id: 103,
    jenis: 'periksa sabuk',
    tanggal: DateTime(2026, 6, 3),
    biaya: 100000,
  );
  final aki = CatatanServis(
    id: 104,
    jenis: 'ganti aki',
    tanggal: DateTime(2026, 4, 10),
    biaya: 750000,
  );
  final daftar = [oli, sabuk, aki, rem];

  test('kata kunci sebagian nama perbaikan menyisakan satu catatan', () {
    expect(saringRiwayat(daftar, kataKunci: 'oli'), [oli]);
  });

  test('huruf besar dan kecil tidak memengaruhi pencarian', () {
    expect(saringRiwayat(daftar, kataKunci: 'GANTI OLI'), [oli]);
  });

  test('spasi berlebih pada kata kunci diabaikan', () {
    expect(saringRiwayat(daftar, kataKunci: '  ganti   oli  '), [oli]);
  });

  test('kata kunci juga mencocokkan nama kendaraan', () {
    expect(saringRiwayat(daftar, kataKunci: 'brio'), [rem]);
  });

  test('filter bulan Mei menyisakan catatan Mei dari semua tahun', () {
    expect(saringRiwayat(daftar, bulan: 5), [rem, oli]);
  });

  test('filter tahun 2025 menyisakan catatan tahun itu', () {
    expect(saringRiwayat(daftar, tahun: 2025), [oli]);
  });

  test('kata kunci dan bulan harus sama-sama cocok', () {
    expect(saringRiwayat(daftar, kataKunci: 'ganti', bulan: 5), [oli]);
  });

  test('hasil diurutkan dari tanggal terbaru tanpa mengubah daftar asal', () {
    expect(saringRiwayat(daftar), [sabuk, rem, aki, oli]);
    expect(daftar, [oli, sabuk, aki, rem]);
  });

  test(
    'jumlah per tahun tetap dihitung dari daftar lengkap setelah pencarian',
    () {
      expect(saringRiwayat(daftar, kataKunci: 'oli'), [oli]);
      expect(hitungPerTahun(daftar), {2025: 1, 2026: 3});
    },
  );

  test('kata kunci yang tidak cocok menghasilkan daftar kosong', () {
    expect(saringRiwayat(daftar, kataKunci: 'kopling'), isEmpty);
  });
}
