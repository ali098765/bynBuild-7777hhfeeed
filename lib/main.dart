import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'screens/home_screen.dart';
import 'services/settings_storage.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final storage = SettingsStorage();
  await storage.init();
  runApp(FayroozApp(storage: storage));
}

class FayroozApp extends StatefulWidget {
  final SettingsStorage storage;
  const FayroozApp({super.key, required this.storage});

  @override
  State<FayroozApp> createState() => _FayroozAppState();
}

class _FayroozAppState extends State<FayroozApp> {
  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Fayrooz',
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      themeMode: ThemeMode.dark,
      darkTheme: ThemeData(
        useMaterial3: true,
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF0EA5E9),
          brightness: Brightness.dark,
          surface: const Color(0xFF0B1120),
        ),
        scaffoldBackgroundColor: const Color(0xFF0B1120),
        cardTheme: CardTheme(
          color: const Color(0xFF131C31),
          elevation: 0,
          shape: RoundedRectangleBorder(
            borderRadius: BorderRadius.circular(18),
            side: BorderSide(color: Colors.white.withOpacity(0.08)),
          ),
        ),
      ),
      home: HomeScreen(storage: widget.storage),
    );
  }
}
