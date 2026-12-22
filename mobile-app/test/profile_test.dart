import 'package:aitu_booking/auth/fake_auth_repository.dart';
import 'package:aitu_booking/main.dart';
import 'package:aitu_booking/settings/app_settings.dart';
import 'package:aitu_booking/ui/profile_screen.dart';
import 'package:aitu_booking/ui/student_barcode.dart';
import 'package:aitu_booking/ui/welcome_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class MemorySettingsStore implements SettingsStore {
  String? value;
  @override
  Future<String?> read() async => value;
  @override
  Future<void> write(String value) async {
    this.value = value;
  }
}

class LogoutRepository extends FakeAuthRepository {
  LogoutRepository() : super(delay: const Duration(milliseconds: 50));
  int logouts = 0;
  bool failLogout = false;
  @override
  Future<void> logout() async {
    logouts++;
    if (failLogout) throw StateError('Offline');
    await super.logout();
  }
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Finder key(String value) => find.byKey(ValueKey(value));

Future<void> login(
  WidgetTester tester,
  LogoutRepository repository,
  AppSettings settings,
) async {
  await tester.pumpWidget(
    BookingApp(repository: repository, settings: settings),
  );
  await tester.pumpAndSettle();
  await tap(
    tester,
    find.text(settings.locale.languageCode == 'en' ? 'Sign in' : 'Войти'),
  );
  await tester.enterText(key('email'), 'student@astanait.edu.kz');
  await tester.enterText(key('password'), 'Aitu12345!');
  await tap(tester, key('submit'));
  await tap(
    tester,
    find.text(
      settings.locale.languageCode == 'en' ? 'Open profile' : 'Открыть профиль',
    ),
  );
}

Future<void> selectTheme(WidgetTester tester, String mode) async {
  await tap(tester, key('theme-setting'));
  await tap(tester, key('theme-$mode'));
}

void main() {
  testWidgets(
    'Demo profile uses session identity, real Code 128 and empty notifications',
    (tester) async {
      await login(tester, LogoutRepository(), AppSettings());
      expect(find.text('Адильбек Арман'), findsOneWidget);
      expect(find.text('АА'), findsOneWidget);
      expect(find.text('student@astanait.edu.kz'), findsOneWidget);
      expect(find.text('SE-2411'), findsOneWidget);
      expect(
        tester.widget<StudentBarcode>(find.byType(StudentBarcode)).value,
        '244367',
      );
      await selectTheme(tester, 'dark');
      final box = tester.widget<ColoredBox>(
        find
            .descendant(
              of: find.byType(StudentBarcode),
              matching: find.byType(ColoredBox),
            )
            .first,
      );
      expect(box.color, Colors.white);
      expect(
        Theme.of(tester.element(find.byType(ProfileScreen))).brightness,
        Brightness.dark,
      );
      await tap(tester, key('notifications'));
      expect(find.text('Пока нет уведомлений'), findsOneWidget);
      await tap(tester, find.byType(BackButton));
      await tester.pumpAndSettle();
      expect(find.text('244367'), findsOneWidget);
    },
  );

  testWidgets(
    'New registration has no borrowed group or barcode; long name fits a small phone',
    (tester) async {
      tester.view.physicalSize = const Size(320, 568);
      tester.view.devicePixelRatio = 1;
      tester.platformDispatcher.accessibilityFeaturesTestValue =
          const FakeAccessibilityFeatures(disableAnimations: true);
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
        tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
      });
      await tester.pumpWidget(BookingApp(repository: LogoutRepository()));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Создать аккаунт'));
      const name = 'Александра Александровна Очень Длинная Фамилия';
      await tester.enterText(key('name'), name);
      await tester.enterText(key('email'), 'new@astanait.edu.kz');
      await tester.enterText(key('password'), 'Password123');
      await tap(tester, key('submit'));
      await tester.enterText(key('code'), '123456');
      await tap(tester, key('verify'));
      await tap(tester, find.text('Открыть профиль'));
      expect(find.text(name), findsOneWidget);
      expect(find.text('Группа не указана'), findsOneWidget);
      expect(find.text('Студенческий ID пока не добавлен'), findsOneWidget);
      expect(find.byType(StudentBarcode), findsNothing);
      await tester.ensureVisible(key('profile-logout'));
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Theme and language affect every route and survive app recreation and logout',
    (tester) async {
      final store = MemorySettingsStore();
      final settings = AppSettings(store: store);
      final repository = LogoutRepository();
      await login(tester, repository, settings);
      await selectTheme(tester, 'light');
      expect(
        Theme.of(tester.element(find.byType(ProfileScreen))).brightness,
        Brightness.light,
      );
      await selectTheme(tester, 'system');
      tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
      addTearDown(tester.platformDispatcher.clearPlatformBrightnessTestValue);
      await tester.pumpAndSettle();
      expect(
        Theme.of(tester.element(find.byType(ProfileScreen))).brightness,
        Brightness.dark,
      );
      await selectTheme(tester, 'dark');
      await tap(tester, key('language-setting'));
      await tap(tester, key('language-en'));
      expect(
        find.descendant(
          of: find.byType(ProfileScreen),
          matching: find.text('Profile'),
        ),
        findsOneWidget,
      );
      expect(find.text('Student ID'), findsOneWidget);
      await tap(tester, key('profile-logout'));
      await tap(tester, find.text('Cancel'));
      expect(repository.logouts, 0);
      expect(find.byType(ProfileScreen), findsOneWidget);
      await tap(tester, key('profile-logout'));
      await tap(tester, key('confirm-logout'));
      expect(repository.logouts, 1);
      expect(find.text('Welcome to'), findsOneWidget);
      expect(
        Navigator.of(tester.element(find.byType(WelcomeScreen))).canPop(),
        isFalse,
      );
      expect(settings.themeMode, ThemeMode.dark);
      expect(settings.locale.languageCode, 'en');

      await tester.pumpWidget(const SizedBox());
      final restored = AppSettings(store: store);
      await restored.load();
      await tester.pumpWidget(
        BookingApp(repository: LogoutRepository(), settings: restored),
      );
      await tester.pumpAndSettle();
      expect(restored.themeMode, ThemeMode.dark);
      expect(find.text('Welcome to'), findsOneWidget);
      await tap(tester, find.text('Sign in'));
      expect(find.text('Welcome back!'), findsOneWidget);
      await tester.enterText(key('email'), 'user@gmail.com');
      await tap(tester, key('submit'));
      expect(find.text('Use an @astanait.edu.kz email'), findsOneWidget);
      expect(find.text('At least 8 characters'), findsOneWidget);
      await tap(tester, find.text('No account? Create one'));
      expect(find.text('Create an account'), findsOneWidget);
      expect(find.text('Full name'), findsOneWidget);
      await tester.enterText(key('name'), 'New User');
      await tester.enterText(key('email'), 'new@astanait.edu.kz');
      await tester.enterText(key('password'), 'Password123');
      await tap(tester, key('submit'));
      expect(find.text('Check your email'), findsOneWidget);
      await tester.enterText(key('code'), '111111');
      await tap(tester, key('verify'));
      expect(find.text('Incorrect code. Please try again.'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
    },
  );

  testWidgets('Logout failure preserves the profile and allows retry', (
    tester,
  ) async {
    final repository = LogoutRepository()..failLogout = true;
    await login(tester, repository, AppSettings());
    await tap(tester, key('profile-logout'));
    await tap(tester, key('confirm-logout'));
    expect(find.text('Не удалось выйти. Попробуй ещё раз.'), findsOneWidget);
    expect(find.byType(ProfileScreen), findsOneWidget);
    repository.failLogout = false;
    await tap(tester, key('profile-logout'));
    await tap(tester, key('confirm-logout'));
    expect(find.text('Добро пожаловать в'), findsOneWidget);
  });

  test('Initials tolerate whitespace and Unicode', () {
    expect(userInitials('  Адильбек   Арман  '), 'АА');
    expect(userInitials('Алия'), 'А');
    expect(userInitials(''), '?');
  });
}
