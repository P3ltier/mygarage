import 'package:flutter/material.dart';

import '../models.dart';

/// Memilih layar berdasarkan peran akun: admin -> [admin], selain itu [pemohon].
class GerbangPeran extends StatelessWidget {
  const GerbangPeran({
    super.key,
    required this.pengguna,
    required this.pemohon,
    required this.admin,
  });
  final Stream<Pengguna?> pengguna;
  final Widget pemohon;
  final Widget admin;

  @override
  Widget build(BuildContext context) => StreamBuilder<Pengguna?>(
    stream: pengguna,
    builder: (context, s) {
      if (s.connectionState == ConnectionState.waiting && !s.hasData) {
        return const Scaffold(body: Center(child: CircularProgressIndicator()));
      }
      return s.data?.adalahAdmin == true ? admin : pemohon;
    },
  );
}
