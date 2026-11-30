import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_dotenv/flutter_dotenv.dart';

import 'core/theme/app_theme.dart';
import 'core/theme/theme_controller.dart';
import 'features/auth/screens/auth_gate.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  try {
    await dotenv.load(fileName: '.env');
  } catch (_) {
    // AppConfig will gracefully fall back to safe default URLs
  }
  await ThemeController.instance.restore();
  runApp(const MetanoiaApp());
}

class MetanoiaApp extends StatelessWidget {
  const MetanoiaApp({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: ThemeController.instance,
      builder: (context, _) => MaterialApp(
        darkTheme: AppTheme.dark,
        themeMode: ThemeController.instance.mode,
        title: 'Metanoia',
        debugShowCheckedModeBanner: false,
        theme: AppTheme.light,
        builder: (context, child) => AnnotatedRegion<SystemUiOverlayStyle>(
          value: Theme.of(context).brightness == Brightness.dark
              ? SystemUiOverlayStyle.light
              : AppTheme.systemOverlay,
          child: child!,
        ),
        home: const AuthGate(),
      ),
    );
  }
}
