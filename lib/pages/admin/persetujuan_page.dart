import 'package:flutter/material.dart';

import '../../models.dart';
import '../../services/layanan_firestore.dart';

String _tgl(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

/// Badge status; dipakai juga oleh halaman pengajuan pemohon.
class LencanaStatusPengajuan extends StatelessWidget {
  const LencanaStatusPengajuan(this.status, {super.key});
  final String status;

  @override
  Widget build(BuildContext context) {
    final warna = switch (status) {
      'Disetujui' => Colors.green,
      'Ditolak' => Colors.red,
      _ => Colors.orange,
    };
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: warna.withValues(alpha: 0.15),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        status,
        style: TextStyle(
          color: warna.shade800,
          fontWeight: FontWeight.w600,
          fontSize: 12,
        ),
      ),
    );
  }
}

class PersetujuanPage extends StatefulWidget {
  const PersetujuanPage({
    super.key,
    required this.layanan,
    required this.uidAdmin,
    required this.pengajuan,
  });
  final LayananData layanan;
  final String uidAdmin;
  final Stream<List<Pengajuan>> pengajuan;

  @override
  State<PersetujuanPage> createState() => _PersetujuanPageState();
}

class _PersetujuanPageState extends State<PersetujuanPage> {
  bool _semua = false;

  Future<void> _putuskan(Pengajuan p, {required bool setuju}) async {
    final teks = await showDialog<String>(
      context: context,
      builder: (_) => _DialogKeputusan(setuju: setuju),
    );
    if (teks == null || !mounted) return;
    final pesan = ScaffoldMessenger.of(context);
    try {
      await widget.layanan.putuskanPengajuan(
        idPengajuan: p.refId,
        statusBaru: setuju ? 'Disetujui' : 'Ditolak',
        catatanAdmin: teks,
        uidAdmin: widget.uidAdmin,
      );
      pesan.showSnackBar(
        SnackBar(
          backgroundColor: Colors.green,
          content: Text(setuju ? 'Pengajuan disetujui' : 'Pengajuan ditolak'),
        ),
      );
    } on OperasiDitolakException catch (e) {
      pesan.showSnackBar(
        SnackBar(backgroundColor: Colors.red, content: Text(e.pesan)),
      );
    } catch (_) {
      pesan.showSnackBar(
        const SnackBar(
          backgroundColor: Colors.red,
          content: Text(
            'Pengajuan gagal diproses. Periksa koneksi lalu coba lagi.',
          ),
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) => Column(
    children: [
      Padding(
        padding: const EdgeInsets.all(12),
        child: SegmentedButton<bool>(
          segments: const [
            ButtonSegment(value: false, label: Text('Menunggu')),
            ButtonSegment(value: true, label: Text('Semua')),
          ],
          selected: {_semua},
          onSelectionChanged: (v) => setState(() => _semua = v.first),
        ),
      ),
      Expanded(
        child: StreamBuilder<List<Pengajuan>>(
          stream: widget.pengajuan,
          builder: (context, s) {
            if (s.hasError) {
              return const Center(
                child: Text(
                  'Antrean gagal dimuat. Periksa koneksi lalu coba lagi.',
                ),
              );
            }
            if (!s.hasData) {
              return const Center(child: CircularProgressIndicator());
            }
            final daftar = s.data!.where((p) => _semua || p.menunggu).toList();
            if (daftar.isEmpty) {
              return const Center(
                child: Text('Tidak ada pengajuan menunggu keputusan.'),
              );
            }
            return ListView(
              padding: const EdgeInsets.all(12),
              children: [for (final p in daftar) _kartu(p)],
            );
          },
        ),
      ),
    ],
  );

  Widget _kartu(Pengajuan p) => Card(
    child: Padding(
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  p.jenis,
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              LencanaStatusPengajuan(p.status),
            ],
          ),
          Text('${p.namaKendaraan} · ${_tgl(p.tanggal)}'),
          if (p.keluhan.isNotEmpty) Text('Keluhan: ${p.keluhan}'),
          if (p.catatanAdmin.isNotEmpty)
            Text('Catatan pengelola: ${p.catatanAdmin}'),
          if (p.menunggu)
            Padding(
              padding: const EdgeInsets.only(top: 8),
              child: Wrap(
                spacing: 8,
                children: [
                  FilledButton(
                    key: Key('setujui-${p.refId}'),
                    onPressed: () => _putuskan(p, setuju: true),
                    child: const Text('Setujui'),
                  ),
                  OutlinedButton(
                    key: Key('tolak-${p.refId}'),
                    onPressed: () => _putuskan(p, setuju: false),
                    child: const Text('Tolak'),
                  ),
                ],
              ),
            ),
        ],
      ),
    ),
  );
}

/// Dialog setuju (catatan opsional) / tolak (alasan min. 5 karakter).
/// Mengembalikan teks catatan, atau null bila dibatalkan.
class _DialogKeputusan extends StatefulWidget {
  const _DialogKeputusan({required this.setuju});
  final bool setuju;

  @override
  State<_DialogKeputusan> createState() => _DialogKeputusanState();
}

class _DialogKeputusanState extends State<_DialogKeputusan> {
  final _form = GlobalKey<FormState>();
  final _teks = TextEditingController();

  @override
  void dispose() {
    _teks.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final setuju = widget.setuju;
    return AlertDialog(
      title: Text(setuju ? 'Setujui pengajuan?' : 'Tolak pengajuan?'),
      content: Form(
        key: _form,
        child: TextFormField(
          key: Key(setuju ? 'catatan-setujui' : 'alasan-tolak'),
          controller: _teks,
          decoration: InputDecoration(
            labelText: setuju ? 'Catatan (opsional)' : 'Alasan penolakan',
          ),
          validator: setuju
              ? null
              : (v) =>
                    (v ?? '').trim().length < 5 ? 'Minimal 5 karakter' : null,
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.pop(context),
          child: const Text('Batal'),
        ),
        FilledButton(
          key: Key(setuju ? 'yakin-setujui' : 'yakin-tolak'),
          onPressed: () {
            if (_form.currentState!.validate()) {
              Navigator.pop(context, _teks.text.trim());
            }
          },
          child: Text(setuju ? 'Ya, setujui' : 'Ya, tolak'),
        ),
      ],
    );
  }
}
