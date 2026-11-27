import 'package:flutter/material.dart';
import 'auth_page.dart';

void main() {
  runApp(const BimbinganKuApp());
}

class BimbinganKuApp extends StatelessWidget {
  const BimbinganKuApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'BimbinganKu',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(seedColor: const Color(0xFF1565C0)),
        useMaterial3: true,
      ),
      home: const AuthPage(),
    );
  }
}