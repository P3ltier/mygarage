import '../models.dart';

/// Normalisasi kata kunci/field: buang spasi tepi, kecilkan huruf, rapatkan spasi ganda.
String _normal(String s) =>
    s.trim().toLowerCase().replaceAll(RegExp(r'\s+'), ' ');

/// Menyaring riwayat servis di memori (bukan query Firestore), lalu urut terbaru.
/// Kata kunci mencocokkan nama perbaikan ATAU nama kendaraan; bulan/tahun opsional.
List<CatatanServis> saringRiwayat(
  List<CatatanServis> daftar, {
  String kataKunci = '',
  int? bulan,
  int? tahun,
}) {
  final kunci = _normal(kataKunci);
  return [
    for (final c in daftar)
      if ((bulan == null || c.tanggal.month == bulan) &&
          (tahun == null || c.tanggal.year == tahun) &&
          (kunci.isEmpty ||
              _normal(c.jenis).contains(kunci) ||
              _normal(c.namaKendaraan ?? '').contains(kunci)))
        c,
  ]..sort((a, b) => b.tanggal.compareTo(a.tanggal));
}

/// Jumlah catatan per tahun dari daftar lengkap, untuk label chip filter.
Map<int, int> hitungPerTahun(List<CatatanServis> daftar) {
  final hasil = <int, int>{};
  for (final c in daftar) {
    hasil[c.tanggal.year] = (hasil[c.tanggal.year] ?? 0) + 1;
  }
  return hasil;
}
