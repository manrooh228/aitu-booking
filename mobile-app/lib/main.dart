import 'package:flutter/foundation.dart';
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:material_ui/material_ui.dart';

import 'auth/auth_repository.dart';
import 'auth/fake_auth_repository.dart';
import 'auth/api_auth_repository.dart';
import 'l10n/app_localizations.dart';
import 'settings/app_settings.dart';
import 'ui/theme.dart';
import 'ui/welcome_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final settings = AppSettings(store: PreferencesSettingsStore());
  // Load before the first frame to avoid flashing the wrong theme/language.
  try {
    await settings.load();
  } catch (_) {
    /* Defaults remain usable. */
  }
  const demo = bool.fromEnvironment('AUTH_DEMO') && !kReleaseMode;
  const apiUrl = String.fromEnvironment('AUTH_API_URL');
  final AuthRepository repository = demo
      ? FakeAuthRepository()
      : apiUrl.isNotEmpty
      ? ApiAuthRepository(apiUrl)
      : UnconfiguredAuthRepository();
  runApp(BookingApp(repository: repository, settings: settings));
}

class BookingApp extends StatefulWidget {
  const BookingApp({super.key, required this.repository, this.settings});
  final AuthRepository repository;
  final AppSettings? settings;
  @override
  State<BookingApp> createState() => _BookingAppState();
}

class _BookingAppState extends State<BookingApp> {
  late final AppSettings _settings = widget.settings ?? AppSettings();
  @override
  void dispose() {
    if (widget.settings == null) _settings.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => SettingsScope(
    settings: _settings,
    child: ListenableBuilder(
      listenable: _settings,
      builder: (context, _) => MaterialApp(
        title: 'AITU Booking',
        debugShowCheckedModeBanner: false,
        theme: bookingTheme(Brightness.light),
        darkTheme: bookingTheme(Brightness.dark),
        themeMode: _settings.themeMode,
        themeAnimationDuration:
            WidgetsBinding
                .instance
                .platformDispatcher
                .accessibilityFeatures
                .disableAnimations
            ? Duration.zero
            : const Duration(milliseconds: 220),
        locale: _settings.locale,
        supportedLocales: AppLocalizations.supportedLocales,
        localizationsDelegates: const [
          AppLocalizations.delegate,
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        home: WelcomeScreen(repository: widget.repository),
      ),
    ),
  );
}
