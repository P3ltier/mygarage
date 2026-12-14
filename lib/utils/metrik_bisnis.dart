import '../models.dart';

class UtilisasiJenis {
  const UtilisasiJenis({
    required this.jenis,
    required this.total,
    required this.disetujui,
  });
  final String jenis;
  final int total;
  final int disetujui;
}

class MetrikBisnis {
  const MetrikBisnis({
    required this.totalPengajuan,
    required this.menunggu,
    required this.disetujui,
    required this.ditolak,
    required this.tingkatPersetujuan,
    required this.utilisasiPerJenis,
  });
  final int totalPengajuan;
  final int menunggu;
  final int disetujui;
  final int ditolak;

  /// disetujui / (disetujui + ditolak) * 100; 0.0 bila belum ada keputusan.
  final double tingkatPersetujuan;

  /// Urut total desc, tie-break jenis asc.
  final List<UtilisasiJenis> utilisasiPerJenis;
}

MetrikBisnis hitungMetrikBisnis(List<Pengajuan> pengajuan) {
  var setuju = 0, tolak = 0, tunggu = 0;
  final total = <String, int>{};
  final setujuPerJenis = <String, int>{};
  for (final p in pengajuan) {
    final j = p.jenis.trim().isEmpty ? 'Lainnya' : p.jenis.trim();
    total[j] = (total[j] ?? 0) + 1;
    switch (p.status) {
      case 'Disetujui':
        setuju++;
        setujuPerJenis[j] = (setujuPerJenis[j] ?? 0) + 1;
      case 'Ditolak':
        tolak++;
      default:
        tunggu++;
    }
  }
  final keputusan = setuju + tolak;
  final util =
      [
        for (final e in total.entries)
          UtilisasiJenis(
            jenis: e.key,
            total: e.value,
            disetujui: setujuPerJenis[e.key] ?? 0,
          ),
      ]..sort((a, b) {
        final c = b.total.compareTo(a.total);
        return c != 0 ? c : a.jenis.compareTo(b.jenis);
      });
  return MetrikBisnis(
    totalPengajuan: pengajuan.length,
    menunggu: tunggu,
    disetujui: setuju,
    ditolak: tolak,
    tingkatPersetujuan: keputusan == 0 ? 0.0 : setuju / keputusan * 100,
    utilisasiPerJenis: util,
  );
}
