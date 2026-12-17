import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import 'auth/auth_repository.dart';
import 'auth/fake_auth_repository.dart';
import 'ui/theme.dart';
import 'ui/welcome_screen.dart';

void main() {
  const demo = bool.fromEnvironment('AUTH_DEMO') && !kReleaseMode;
  runApp(
    BookingApp(
      repository: demo ? FakeAuthRepository() : UnconfiguredAuthRepository(),
    ),
  );
}

class BookingApp extends StatelessWidget {
  const BookingApp({super.key, required this.repository});
  final AuthRepository repository;
  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'AITU Booking',
    debugShowCheckedModeBanner: false,
    theme: bookingTheme(Brightness.light),
    darkTheme: bookingTheme(Brightness.dark),
    themeMode: ThemeMode.system,
    home: WelcomeScreen(repository: repository),
  );
}
