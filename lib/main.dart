import 'package:material_ui/material_ui.dart';

import 'home.dart';

void main() => runApp(const KosmurgeApp());

const night = Color(0xff0a1230), card = Color(0xff141f4d), panel = Color(0xff1b2759), ink = Color(0xfff3ecdd), muted = Color(0xffa9b3d6), amber = Color(0xfff2a541), bad = Color(0xffff8a7d);

class KosmurgeApp extends StatelessWidget {
  const KosmurgeApp({super.key, this.home = const Home()});

  final Widget home;

  @override
  Widget build(BuildContext context) {
    final colours = ColorScheme.fromSeed(
      seedColor: amber,
      brightness: Brightness.dark,
    ).copyWith(primary: amber, onPrimary: night, surface: night, onSurface: ink, onSurfaceVariant: muted, error: bad, surfaceContainerLow: panel, surfaceContainer: panel, surfaceContainerHigh: panel);
    return MaterialApp(
      title: 'Kosmurge',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        colorScheme: colours,
        scaffoldBackgroundColor: night,
        appBarTheme: const AppBarTheme(backgroundColor: night, foregroundColor: ink, elevation: 0, scrolledUnderElevation: 0),
        filledButtonTheme: FilledButtonThemeData(style: FilledButton.styleFrom(minimumSize: const Size(0, 52))),
        inputDecorationTheme: const InputDecorationTheme(border: OutlineInputBorder()),
      ),
      home: home,
    );
  }
}
