import 'package:flutter_test/flutter_test.dart';
import 'package:mygarage/models.dart';
import 'package:mygarage/utils/metrik_bisnis.dart';

Pengajuan _p(int id, String jenis, [String status = 'Menunggu']) => Pengajuan(
  id: id,
  jenis: jenis,
  tanggal: DateTime(2026, 1, 1),
  namaKendaraan: 'X',
  status: status,
);

void main() {
  test('K01 kosong', () {
    final m = hitungMetrikBisnis([]);
    expect(
      [m.totalPengajuan, m.menunggu, m.disetujui, m.ditolak],
      [0, 0, 0, 0],
    );
    expect(m.tingkatPersetujuan, 0.0);
    expect(m.utilisasiPerJenis, isEmpty);
  });

  test('K02 campuran', () {
    final m = hitungMetrikBisnis([
      _p(1, 'Oli', 'Disetujui'),
      _p(2, 'Oli', 'Disetujui'),
      _p(3, 'Rem', 'Ditolak'),
      _p(4, 'Rem'),
      _p(5, 'Rem'),
    ]);
    expect(m.totalPengajuan, 5);
    expect(m.menunggu, 2);
    expect(m.disetujui, 2);
    expect(m.ditolak, 1);
    expect(m.tingkatPersetujuan, closeTo(66.6667, 0.001));
  });

  test('K03 hanya menunggu bukan NaN', () {
    final m = hitungMetrikBisnis([_p(1, 'Oli'), _p(2, 'Rem')]);
    expect(m.tingkatPersetujuan, 0.0);
  });

  test('K04 urut total desc, tie-break nama asc', () {
    final m = hitungMetrikBisnis([
      _p(1, 'Rem'),
      _p(2, 'Aki'),
      _p(3, 'Oli', 'Disetujui'),
      _p(4, 'Oli'),
    ]);
    expect(m.utilisasiPerJenis.map((u) => u.jenis), ['Oli', 'Aki', 'Rem']);
    expect(m.utilisasiPerJenis.first.disetujui, 1);
  });

  test('K05 jenis kosong -> Lainnya', () {
    final m = hitungMetrikBisnis([_p(1, '  '), _p(2, '')]);
    expect(m.utilisasiPerJenis.single.jenis, 'Lainnya');
    expect(m.utilisasiPerJenis.single.total, 2);
  });
}
