import 'package:aitu_booking/auth/fake_auth_repository.dart';
import 'package:aitu_booking/main.dart';
import 'package:aitu_booking/ui/home_screen.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

class CountingRepository extends FakeAuthRepository {
  CountingRepository() : super(delay: const Duration(milliseconds: 100));
  int registrations = 0;
  int verifications = 0;
  int resends = 0;
  String? submittedEmail;
  bool passwordWasUnchanged = false;
  @override
  Future<void> register({
    required String name,
    required String email,
    required String password,
  }) {
    registrations++;
    submittedEmail = email;
    passwordWasUnchanged = password == ' password ';
    return super.register(name: name, email: email, password: password);
  }

  @override
  Future<void> resendCode({required String email}) {
    resends++;
    return super.resendCode(email: email);
  }
}

Future<void> tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.tap(finder);
  await tester.pumpAndSettle();
}

Future<void> startRegistration(
  WidgetTester tester,
  CountingRepository repository,
) async {
  await tester.pumpWidget(BookingApp(repository: repository));
  await tester.pumpAndSettle();
  await tap(tester, find.text('Создать аккаунт'));
  await tester.enterText(find.byKey(const ValueKey('name')), 'Алия Тест');
  await tester.enterText(
    find.byKey(const ValueKey('email')),
    '  ALIYA@ASTANAIT.EDU.KZ  ',
  );
  await tester.enterText(find.byKey(const ValueKey('password')), ' password ');
}

Future<void> toVerification(
  WidgetTester tester,
  CountingRepository repository,
) async {
  await startRegistration(tester, repository);
  await tap(tester, find.byKey(const ValueKey('submit')));
  expect(find.text('Проверь почту'), findsOneWidget);
}

Future<void> disposeApp(WidgetTester tester) async {
  await tester.pumpWidget(const SizedBox());
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('Registration rejects foreign, suffix and subdomain addresses', (
    tester,
  ) async {
    final repository = CountingRepository();
    await startRegistration(tester, repository);
    for (final email in [
      'user@gmail.com',
      'user@astanait.edu.kz.evil.com',
      'user@sub.astanait.edu.kz',
      'user@@astanait.edu.kz',
    ]) {
      await tester.enterText(find.byKey(const ValueKey('email')), email);
      await tap(tester, find.byKey(const ValueKey('submit')));
      expect(find.text('Используй почту @astanait.edu.kz'), findsOneWidget);
      expect(repository.registrations, 0);
    }
    await disposeApp(tester);
  });

  testWidgets(
    'Registration normalizes only email, verifies and clears navigation',
    (tester) async {
      final repository = CountingRepository();
      await toVerification(tester, repository);
      expect(repository.submittedEmail, 'aliya@astanait.edu.kz');
      expect(repository.passwordWasUnchanged, isTrue);
      expect(find.text('aliya@astanait.edu.kz'), findsOneWidget);
      await tester.enterText(find.byKey(const ValueKey('code')), '123456');
      await tap(tester, find.byKey(const ValueKey('verify')));
      expect(find.text('Демо-режим'), findsOneWidget);

      expect(
        Navigator.of(tester.element(find.byType(HomeScreen))).canPop(),
        isFalse,
      );
      await tap(tester, find.text('Профиль'));
      expect(find.text('Алия Тест'), findsOneWidget);
      await tap(tester, find.byKey(const ValueKey('profile-logout')));
      await tap(tester, find.byKey(const ValueKey('confirm-logout')));
      expect(find.text('Добро пожаловать в'), findsOneWidget);
      await disposeApp(tester);
    },
  );

  testWidgets('Wrong code remains editable, paste/delete and retry succeed', (
    tester,
  ) async {
    await toVerification(tester, CountingRepository());
    await tester.enterText(find.byKey(const ValueKey('code')), '654321');
    await tap(tester, find.byKey(const ValueKey('verify')));
    expect(find.text('Неверный код. Попробуй ещё раз.'), findsOneWidget);
    expect(find.text('Проверь почту'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('code')), '12345');
    await tap(tester, find.byKey(const ValueKey('verify')));
    expect(find.text('Введи шестизначный код'), findsOneWidget);
    await tester.enterText(find.byKey(const ValueKey('code')), '123456');
    await tap(tester, find.byKey(const ValueKey('verify')));
    expect(find.text('Демо-режим'), findsOneWidget);
    await disposeApp(tester);
  });

  testWidgets('Resend is gated by countdown and starts it again', (
    tester,
  ) async {
    final repository = CountingRepository();
    await toVerification(tester, repository);
    expect(
      tester.widget<TextButton>(find.byKey(const ValueKey('resend'))).onPressed,
      isNull,
    );
    await tester.pump(const Duration(seconds: 31));
    await tap(tester, find.byKey(const ValueKey('resend')));
    expect(repository.resends, 1);
    expect(
      tester.widget<TextButton>(find.byKey(const ValueKey('resend'))).onPressed,
      isNull,
    );
    await disposeApp(tester);
  });

  testWidgets(
    'Login shows wrong password error then accepts the test account',
    (tester) async {
      await tester.pumpWidget(BookingApp(repository: CountingRepository()));
      await tester.pumpAndSettle();
      await tap(tester, find.text('Войти'));
      await tester.enterText(
        find.byKey(const ValueKey('email')),
        'student@astanait.edu.kz',
      );
      await tester.enterText(
        find.byKey(const ValueKey('password')),
        'wrong-pass',
      );
      await tap(tester, find.byKey(const ValueKey('submit')));
      expect(find.text('Неверная почта или пароль'), findsOneWidget);
      await tester.enterText(
        find.byKey(const ValueKey('password')),
        'Aitu12345!',
      );
      await tap(tester, find.byKey(const ValueKey('submit')));
      expect(find.text('Демо-режим'), findsOneWidget);
      await disposeApp(tester);
    },
  );

  testWidgets('Repeated registration tap sends only one request', (
    tester,
  ) async {
    final repository = CountingRepository();
    await startRegistration(tester, repository);
    final submit = find.byKey(const ValueKey('submit'));
    await tester.ensureVisible(submit);
    await tester.tap(submit);
    await tester.tap(submit);
    await tester.pumpAndSettle();
    expect(repository.registrations, 1);
    await disposeApp(tester);
  });

  testWidgets('Small dark screen with keyboard and reduced motion can scroll', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(320, 568);
    tester.view.devicePixelRatio = 1;
    tester.platformDispatcher.platformBrightnessTestValue = Brightness.dark;
    tester.platformDispatcher.accessibilityFeaturesTestValue =
        const FakeAccessibilityFeatures(disableAnimations: true);
    addTearDown(() {
      tester.view.resetPhysicalSize();
      tester.view.resetDevicePixelRatio();
      tester.view.resetViewInsets();
      tester.platformDispatcher.clearPlatformBrightnessTestValue();
      tester.platformDispatcher.clearAccessibilityFeaturesTestValue();
    });
    await startRegistration(tester, CountingRepository());
    tester.view.viewInsets = const FakeViewPadding(bottom: 240);
    await tester.pumpAndSettle();
    await tap(tester, find.byKey(const ValueKey('submit')));
    expect(find.text('Проверь почту'), findsOneWidget);
    expect(
      Theme.of(tester.element(find.text('Проверь почту'))).brightness,
      Brightness.dark,
    );
    expect(tester.takeException(), isNull);
    await disposeApp(tester);
  });
}
