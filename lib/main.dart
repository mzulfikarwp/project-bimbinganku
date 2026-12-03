import 'package:flutter/material.dart';
import 'auth_page.dart';
import 'settings_page.dart';

void main() {
  runApp(const BimbinganKuApp());
}

class BimbinganKuApp extends StatelessWidget {
  const BimbinganKuApp({super.key});

  static const _seed = Color(0xFF1565C0);

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<ThemeMode>(
      valueListenable: themeModeNotifier,
      builder: (context, mode, _) {
        return MaterialApp(
          title: 'BimbinganKu',
          debugShowCheckedModeBanner: false,
          themeMode: mode,
          theme: ThemeData(
            colorScheme: ColorScheme.fromSeed(seedColor: _seed),
            useMaterial3: true,
          ),
          darkTheme: ThemeData(
            colorScheme: ColorScheme.fromSeed(
              seedColor: _seed,
              brightness: Brightness.dark,
            ),
            useMaterial3: true,
          ),
          home: const AuthPage(),
        );
      },
    );
  }
}