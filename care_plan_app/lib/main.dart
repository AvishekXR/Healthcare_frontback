import 'package:flutter/material.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'screens/auth_gate.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Load .env (asset declared in pubspec). Failure to load leaves the app in
  // a degraded but functional state — config getters fall back to safe
  // defaults / empty strings, so the developer sees clear signals rather
  // than crashing at startup.
  try {
    await dotenv.load(fileName: '.env');
  } catch (_) {
    // .env missing or malformed — typical on a fresh clone. The user will
    // see "no demo creds" on the login screen, prompting them to copy
    // .env.example to .env.
  }
  runApp(const CarePlanApp());
}

class CarePlanApp extends StatelessWidget {
  const CarePlanApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Care Plan Automation',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0F766E),
          brightness: Brightness.light,
        ),
        scaffoldBackgroundColor: const Color(0xFFF8FAFC),
        useMaterial3: true,
      ),
      home: const AuthGate(),
    );
  }
}
