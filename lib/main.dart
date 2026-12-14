import 'package:material_ui/material_ui.dart';

import 'screens/salat_home_screen.dart';
import 'services/compass_service.dart';
import 'services/salat_api_service.dart';
import 'services/salat_local_store.dart';
import 'services/salat_notification_service.dart';
import 'services/salat_widget_bridge.dart';

void main() {
  runApp(const SalatApp());
}

/// Root widget for the Settat, Morocco Salat prayer times application.
class SalatApp extends StatefulWidget {
  /// Creates a [SalatApp].
  const SalatApp({
    super.key,
    this.service,
    this.store,
    this.notificationService,
    this.compassService,
    this.widgetBridge,
    this.clock,
  });

  /// Optional injected API service for testing.
  final SalatApiService? service;

  /// Optional injected local store for testing.
  final SalatLocalStore? store;

  /// Optional injected notification service for testing.
  final SalatNotificationService? notificationService;

  /// Optional injected compass service for testing.
  final CompassService? compassService;

  /// Optional injected home widget bridge for testing.
  final SalatWidgetBridge? widgetBridge;

  /// Optional clock function for deterministic testing.
  final DateTime Function()? clock;

  @override
  State<SalatApp> createState() => _SalatAppState();
}

class _SalatAppState extends State<SalatApp> {
  static const Color _emeraldSeed = Color(0xFF0F5132);
  static const Color _lightScaffold = Color(0xFFF6F4EE);
  static const Color _darkScaffold = Color(0xFF0C1813);

  ThemeMode _themeMode = ThemeMode.light;

  void _toggleTheme() {
    setState(() {
      _themeMode =
          _themeMode == ThemeMode.light ? ThemeMode.dark : ThemeMode.light;
    });
  }

  @override
  Widget build(BuildContext context) {
    final lightScheme = ColorScheme.fromSeed(
      seedColor: _emeraldSeed,
      brightness: Brightness.light,
    );
    final darkScheme = ColorScheme.fromSeed(
      seedColor: _emeraldSeed,
      brightness: Brightness.dark,
    );

    return MaterialApp(
      debugShowCheckedModeBanner: false,
      title: 'Salat — Settat',
      themeMode: _themeMode,
      theme: ThemeData(
        useMaterial3: true,
        colorScheme: lightScheme,
        scaffoldBackgroundColor: _lightScaffold,
        appBarTheme: const AppBarTheme(
          backgroundColor: _lightScaffold,
          surfaceTintColor: Colors.transparent,
        ),
      ),
      darkTheme: ThemeData(
        useMaterial3: true,
        colorScheme: darkScheme,
        scaffoldBackgroundColor: _darkScaffold,
        appBarTheme: const AppBarTheme(
          backgroundColor: _darkScaffold,
          surfaceTintColor: Colors.transparent,
        ),
      ),
      home: SalatHomeScreen(
        service: widget.service,
        store: widget.store,
        notificationService: widget.notificationService,
        compassService: widget.compassService,
        widgetBridge: widget.widgetBridge,
        clock: widget.clock,
        onToggleTheme: _toggleTheme,
        isDarkMode: _themeMode == ThemeMode.dark,
      ),
    );
  }
}
