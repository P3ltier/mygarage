import 'package:flutter/material.dart';

import '../../models.dart';
import '../../services/layanan_firestore.dart';
import 'dashboard_admin_page.dart';
import 'persetujuan_page.dart';

class HalamanAdmin extends StatefulWidget {
  const HalamanAdmin({
    super.key,
    required this.layanan,
    required this.uidAdmin,
    this.onKeluar,
    this.namaAdmin,
  });
  final LayananData layanan;
  final String uidAdmin;
  final VoidCallback? onKeluar;
  final String? namaAdmin;

  @override
  State<HalamanAdmin> createState() => _HalamanAdminState();
}

class _HalamanAdminState extends State<HalamanAdmin> {
  int _tab = 0;
  // Dua stream terpisah: snapshots() Firestore hanya boleh satu listener.
  late final Stream<List<Pengajuan>> _untukDashboard = widget.layanan
      .streamSemuaPengajuan();
  late final Stream<List<Pengajuan>> _untukPersetujuan = widget.layanan
      .streamSemuaPengajuan();

  @override
  Widget build(BuildContext context) {
    final lebar = MediaQuery.sizeOf(context).width >= 900;
    final isi = IndexedStack(
      index: _tab,
      children: [
        DashboardAdminPage(
          layanan: widget.layanan,
          pengajuan: _untukDashboard,
          onBukaPersetujuan: () => setState(() => _tab = 1),
        ),
        PersetujuanPage(
          layanan: widget.layanan,
          uidAdmin: widget.uidAdmin,
          pengajuan: _untukPersetujuan,
        ),
      ],
    );
    return Scaffold(
      appBar: AppBar(
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Panel Pengelola'),
            if (widget.namaAdmin != null)
              Text(
                widget.namaAdmin!,
                style: Theme.of(context).textTheme.bodySmall,
              ),
          ],
        ),
        actions: [
          IconButton(
            key: const Key('keluar-admin'),
            icon: const Icon(Icons.logout),
            tooltip: 'Keluar',
            onPressed: widget.onKeluar,
          ),
        ],
      ),
      body: lebar
          ? Row(
              children: [
                NavigationRail(
                  selectedIndex: _tab,
                  labelType: NavigationRailLabelType.all,
                  onDestinationSelected: (i) => setState(() => _tab = i),
                  destinations: const [
                    NavigationRailDestination(
                      icon: Icon(Icons.dashboard_outlined),
                      selectedIcon: Icon(Icons.dashboard),
                      label: Text('Dashboard Bisnis'),
                    ),
                    NavigationRailDestination(
                      icon: Icon(Icons.fact_check_outlined),
                      selectedIcon: Icon(Icons.fact_check),
                      label: Text('Persetujuan'),
                    ),
                  ],
                ),
                const VerticalDivider(width: 1),
                Expanded(child: isi),
              ],
            )
          : isi,
      bottomNavigationBar: lebar
          ? null
          : NavigationBar(
              selectedIndex: _tab,
              onDestinationSelected: (i) => setState(() => _tab = i),
              destinations: const [
                NavigationDestination(
                  icon: Icon(Icons.dashboard_outlined),
                  selectedIcon: Icon(Icons.dashboard),
                  label: 'Dashboard Bisnis',
                ),
                NavigationDestination(
                  icon: Icon(Icons.fact_check_outlined),
                  selectedIcon: Icon(Icons.fact_check),
                  label: 'Persetujuan',
                ),
              ],
            ),
    );
  }
}
