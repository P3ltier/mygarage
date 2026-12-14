import 'package:flutter/material.dart';

import '../../models.dart';
import '../../services/layanan_firestore.dart';
import '../../utils/metrik_bisnis.dart';

class DashboardAdminPage extends StatelessWidget {
  const DashboardAdminPage({
    super.key,
    required this.layanan,
    required this.pengajuan,
    this.onBukaPersetujuan,
  });
  final LayananData layanan;
  final Stream<List<Pengajuan>> pengajuan;
  final VoidCallback? onBukaPersetujuan;

  @override
  Widget build(BuildContext context) => StreamBuilder<List<Pengajuan>>(
    stream: pengajuan,
    builder: (context, s) {
      if (s.hasError) {
        return const Center(
          child: Text(
            'Dashboard gagal dimuat. Periksa koneksi lalu coba lagi.',
          ),
        );
      }
      if (!s.hasData) {
        return const Center(child: CircularProgressIndicator());
      }
      final m = hitungMetrikBisnis(s.data!);
      final lebar = MediaQuery.sizeOf(context).width >= 900;
      final kartu = [
        _Kpi('Total Pengajuan', '${m.totalPengajuan}'),
        _Kpi('Perlu Keputusan', '${m.menunggu}', onTap: onBukaPersetujuan),
        _Kpi(
          'Tingkat Persetujuan',
          '${m.tingkatPersetujuan.toStringAsFixed(0)}%',
        ),
        _Kpi('Disetujui', '${m.disetujui}'),
      ];
      Widget baris(List<Widget> k) =>
          Row(children: [for (final c in k) Expanded(child: c)]);
      return SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (lebar)
              baris(kartu)
            else ...[
              baris(kartu.sublist(0, 2)),
              baris(kartu.sublist(2)),
            ],
            const SizedBox(height: 24),
            Text(
              'Utilisasi per Jenis Servis',
              style: Theme.of(context).textTheme.titleMedium,
            ),
            const SizedBox(height: 8),
            if (m.utilisasiPerJenis.isEmpty)
              const Text('Belum ada pengajuan')
            else
              for (final u in m.utilisasiPerJenis)
                _BarUtilisasi(u, m.utilisasiPerJenis.first.total),
          ],
        ),
      );
    },
  );
}

class _Kpi extends StatelessWidget {
  const _Kpi(this.label, this.nilai, {this.onTap});
  final String label;
  final String nilai;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final kartu = Card(
      color: cs.surfaceContainerHighest,
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: Theme.of(context).textTheme.labelLarge),
              const SizedBox(height: 8),
              Text(
                nilai,
                style: Theme.of(context).textTheme.headlineMedium
                    ?.copyWith(color: cs.primary),
              ),
            ],
          ),
        ),
      ),
    );
    return onTap == null
        ? kartu
        : Tooltip(message: 'Lihat antrean persetujuan', child: kartu);
  }
}

class _BarUtilisasi extends StatelessWidget {
  const _BarUtilisasi(this.u, this.maks);
  final UtilisasiJenis u;
  final int maks;

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(u.jenis),
          const SizedBox(height: 4),
          LayoutBuilder(
            builder: (context, c) => Container(
              height: 12,
              width: (c.maxWidth * u.total / maks).clamp(8.0, c.maxWidth),
              decoration: BoxDecoration(
                color: cs.secondary,
                borderRadius: BorderRadius.circular(6),
              ),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            '${u.total} · ${u.disetujui} disetujui',
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ],
      ),
    );
  }
}
