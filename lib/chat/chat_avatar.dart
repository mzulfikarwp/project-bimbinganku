import 'package:flutter/material.dart';

import '../services/api_service.dart';

/// Avatar lawan chat: foto profil kalau ada, kalau tidak (atau gagal dimuat)
/// tampil inisial.
class ChatAvatar extends StatelessWidget {
  final String inisial;
  final String? fotoPath; // path relatif dari API, mis. /avatar/7-abc.jpg
  final double radius;

  const ChatAvatar({
    super.key,
    required this.inisial,
    this.fotoPath,
    this.radius = 20,
  });

  @override
  Widget build(BuildContext context) {
    final cs = Theme.of(context).colorScheme;
    final url = ApiService.fotoUrl(fotoPath);

    return CircleAvatar(
      radius: radius,
      backgroundColor: cs.primaryContainer,
      foregroundColor: cs.onPrimaryContainer,
      child: url == null
          ? Text(inisial)
          : ClipOval(
              child: Image.network(
                url,
                width: radius * 2,
                height: radius * 2,
                fit: BoxFit.cover,
                errorBuilder: (_, __, ___) => Text(inisial),
              ),
            ),
    );
  }
}