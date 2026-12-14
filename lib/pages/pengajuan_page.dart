import 'package:flutter/material.dart';

import '../models.dart';
import '../services/layanan_firestore.dart';
import 'admin/persetujuan_page.dart' show LencanaStatusPengajuan;

String _tgl(DateTime d) =>
    '${d.day.toString().padLeft(2, '0')}/${d.month.toString().padLeft(2, '0')}/${d.year}';

class HalamanPengajuan extends StatefulWidget {
  const HalamanPengajuan({
    super.key,
    required this.layanan,
    required this.uid,
    required this.kendaraan,
    this.onCatat,
  });

  /// Aksi "Catat ke Riwayat" untuk pengajuan Disetujui (disediakan main.dart
  /// agar halaman ini tidak mengimpor form yang ada di main).
  final void Function(Pengajuan p)? onCatat;
  final LayananData layanan;
  final String uid;
  final List<Kendaraan> kendaraan;

  @override
  State<HalamanPengajuan> createState() => _HalamanPengajuanState();
}

class _HalamanPengajuanState extends State<HalamanPengajuan> {
  final _form = GlobalKey<FormState>();
  final _jenis = TextEditingController();
  final _keluhan = TextEditingController();
  final _kendaraanBebas = TextEditingController();
  late final Stream<List<Pengajuan>> _saya = widget.layanan.streamPengajuanSaya(
    uid: widget.uid,
  );
  late String? _kendaraanDipilih = widget.kendaraan.isEmpty
      ? null
      : widget.kendaraan.first.namaKendaraan;
  DateTime _tanggal = DateTime.now();
  bool _mengirim = false;

  @override
  void dispose() {
    _jenis.dispose();
    _keluhan.dispose();
    _kendaraanBebas.dispose();
    super.dispose();
  }

  Future<void> _pilihTanggal() async {
    final t = await showDatePicker(
      context: context,
      initialDate: _tanggal,
      firstDate: DateTime(2000),
      lastDate: DateTime(2100),
    );
    if (t != null) setState(() => _tanggal = t);
  }

  Future<void> _kirim() async {
    if (!_form.currentState!.validate()) return;
    final pesan = ScaffoldMessenger.of(context);
    setState(() => _mengirim = true);
    try {
      await widget.layanan.tambahPengajuan(
        Pengajuan(
          jenis: _jenis.text.trim(),
          tanggal: _tanggal,
          namaKendaraan: _kendaraanDipilih ?? _kendaraanBebas.text.trim(),
          keluhan: _keluhan.text.trim(),
        ),
        uid: widget.uid,
      );
      _jenis.clear();
      _keluhan.clear();
      pesan.showSnackBar(
        const SnackBar(
          backgroundColor: Colors.green,
          content: Text('Pengajuan terkirim'),
        ),
      );
    } catch (_) {
      pesan.showSnackBar(
        const SnackBar(
          backgroundColor: Colors.red,
          content: Text(
            'Pengajuan gagal dikirim. Periksa koneksi lalu coba lagi.',
          ),
        ),
      );
    } finally {
      if (mounted) setState(() => _mengirim = false);
    }
  }

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(title: const Text('Ajukan Servis')),
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Form(
            key: _form,
            child: Column(
              children: [
                if (widget.kendaraan.isEmpty)
                  TextField(
                    key: const Key('kendaraan-pengajuan'),
                    controller: _kendaraanBebas,
                    decoration: const InputDecoration(labelText: 'Kendaraan'),
                  )
                else
                  DropdownButtonFormField<String>(
                    key: const Key('kendaraan-pengajuan'),
                    initialValue: _kendaraanDipilih,
                    decoration: const InputDecoration(labelText: 'Kendaraan'),
                    items: [
                      for (final k in widget.kendaraan)
                        DropdownMenuItem(
                          value: k.namaKendaraan,
                          child: Text(k.namaKendaraan),
                        ),
                    ],
                    validator: (v) =>
                        v == null ? 'Kendaraan wajib dipilih' : null,
                    onChanged: (v) => setState(() => _kendaraanDipilih = v),
                  ),
                TextFormField(
                  key: const Key('jenis-pengajuan'),
                  controller: _jenis,
                  decoration: const InputDecoration(labelText: 'Jenis Servis'),
                  validator: (v) => (v ?? '').trim().isEmpty
                      ? 'Jenis servis wajib diisi'
                      : null,
                ),
                TextField(
                  key: const Key('keluhan-pengajuan'),
                  controller: _keluhan,
                  decoration: const InputDecoration(
                    labelText: 'Keluhan (opsional)',
                  ),
                ),
                const SizedBox(height: 8),
                Align(
                  alignment: Alignment.centerLeft,
                  child: OutlinedButton.icon(
                    key: const Key('tanggal-pengajuan'),
                    onPressed: _pilihTanggal,
                    icon: const Icon(Icons.calendar_today),
                    label: Text(_tgl(_tanggal)),
                  ),
                ),
                const SizedBox(height: 12),
                Align(
                  alignment: Alignment.centerLeft,
                  child: FilledButton(
                    key: const Key('kirim-pengajuan'),
                    onPressed: _mengirim ? null : _kirim,
                    child: const Text('Kirim Pengajuan'),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 24),
          Text(
            'Pengajuan Saya',
            style: Theme.of(context).textTheme.titleMedium,
          ),
          StreamBuilder<List<Pengajuan>>(
            stream: _saya,
            builder: (context, s) {
              if (s.hasError) {
                return const Text(
                  'Pengajuan gagal dimuat. Periksa koneksi lalu coba lagi.',
                );
              }
              if (!s.hasData) {
                return const Center(child: CircularProgressIndicator());
              }
              if (s.data!.isEmpty) return const Text('Belum ada pengajuan');
              return Column(
                children: [
                  for (final p in s.data!)
                    Card(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          ListTile(
                            title: Text(p.jenis),
                            subtitle: Text(
                              '${_tgl(p.tanggal)} · ${p.namaKendaraan}'
                              '${p.catatanAdmin.isEmpty ? '' : '\nCatatan pengelola: ${p.catatanAdmin}'}',
                            ),
                            trailing: LencanaStatusPengajuan(p.status),
                          ),
                          if (p.status == 'Disetujui' && widget.onCatat != null)
                            Padding(
                              padding: const EdgeInsets.fromLTRB(16, 0, 16, 12),
                              child: Align(
                                alignment: Alignment.centerLeft,
                                child: OutlinedButton.icon(
                                  key: Key('catat-${p.refId}'),
                                  onPressed: () => widget.onCatat!(p),
                                  icon: const Icon(Icons.receipt_long_outlined),
                                  label: const Text('Catat ke Riwayat'),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                ],
              );
            },
          ),
        ],
      ),
    ),
  );
}
