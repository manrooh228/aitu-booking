import 'package:cupertino_ui/cupertino_ui.dart'
    show GlobalCupertinoLocalizations;
import 'package:flutter_localizations/flutter_localizations.dart'
    show GlobalWidgetsLocalizations;
import 'package:aitu_booking/l10n/app_localizations.dart';
import 'package:aitu_booking/auth/auth_repository.dart';
import 'package:aitu_booking/auth/fake_auth_repository.dart';
import 'package:aitu_booking/campus/repositories.dart';
import 'package:aitu_booking/campus/screens.dart';
import 'package:aitu_booking/main.dart';
import 'package:aitu_booking/ui/home_screen.dart';
import 'package:aitu_booking/ui/profile_screen.dart';
import 'package:aitu_booking/ui/theme.dart';
import 'package:aitu_booking/ui/welcome_screen.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> tap(WidgetTester t, Finder f) async {
  await t.ensureVisible(f);
  await t.tap(f);
  await t.pumpAndSettle();
}

Finder tab(String text) =>
    find.descendant(of: find.byType(NavigationBar), matching: find.text(text));
Future<void> boot(WidgetTester t) async {
  final auth = FakeAuthRepository();
  await t.pumpWidget(BookingApp(repository: auth));
  await t.pumpAndSettle();
  enterHome(
    t.element(find.byType(WelcomeScreen)),
    auth,
    const AuthUser(name: 'Тест Студент', email: 'test@astanait.edu.kz'),
  );
  await t.pumpAndSettle();
}

class FailingChats extends FakeChatRepository {
  FailingChats() : super('test');
  bool fail = true;
  @override
  Future<List<Conversation>> conversations(String user) async {
    await Future<void>.delayed(const Duration(milliseconds: 250));
    if (fail) throw StateError('Offline');
    return [];
  }
}

void main() {
  testWidgets(
    'Tabs preserve search, filter and scroll; repeated tap scrolls up',
    (t) async {
      t.view.physicalSize = const Size(320, 568);
      t.view.devicePixelRatio = 1;
      addTearDown(() {
        t.view.resetPhysicalSize();
        t.view.resetDevicePixelRatio();
      });
      await boot(t);
      await tap(t, tab('Консультации'));
      await t.enterText(find.byKey(const ValueKey('teacher-search')), 'карим');
      await t.pumpAndSettle();
      expect(find.text('Алия Каримова'), findsOneWidget);
      expect(find.text('Данияр Садыков'), findsNothing);
      await tap(t, find.text('Мои преподаватели'));
      await tap(t, tab('Чаты'));
      await tap(t, tab('Консультации'));
      expect(
        t
            .widget<EditableText>(
              find.descendant(
                of: find.byKey(const ValueKey('teacher-search')),
                matching: find.byType(EditableText),
              ),
            )
            .controller
            .text,
        'карим',
      );
      expect(find.text('Алия Каримова'), findsOneWidget);
      expect(
        t
            .widget<SegmentedButton<bool>>(find.byType(SegmentedButton<bool>))
            .selected,
        {true},
      );
      await t.enterText(find.byKey(const ValueKey('teacher-search')), '');
      await tap(t, find.text('Все'));
      final screen = t.widget<ConsultationsScreen>(
        find.byType(ConsultationsScreen),
      );
      screen.scroll.jumpTo(screen.scroll.position.maxScrollExtent);
      await t.pumpAndSettle();
      final offset = screen.scroll.offset;
      expect(offset, greaterThan(0));
      await tap(t, tab('Чаты'));
      await tap(t, tab('Консультации'));
      expect(screen.scroll.offset, offset);
      await tap(t, tab('Консультации'));
      expect(screen.scroll.offset, 0);
      await tap(t, tab('Профиль'));
      expect(find.byType(ProfileScreen), findsOneWidget);
      expect(find.byType(NavigationBar), findsOneWidget);
      await tap(t, tab('Бронирование'));
      expect(find.text('Демо-режим'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Booking disables occupied slots and appears in consultation history only',
    (t) async {
      await boot(t);
      await tap(t, tab('Консультации'));
      final repo = t
          .widget<ConsultationsScreen>(find.byType(ConsultationsScreen))
          .repository;
      await tap(t, find.text('Ислам Фийзрах'));
      final occupied = find.widgetWithText(ListTile, '30 мин · Занято').first;
      expect(t.widget<ListTile>(occupied).enabled, isFalse);
      await tap(t, find.widgetWithText(ListTile, '10 мин · Свободно').first);
      await tap(t, find.text('Подтвердить запись'));
      expect(find.text('Вы записаны на консультацию'), findsOneWidget);
      final pending = repo.history('test@astanait.edu.kz');
      await t.pump(const Duration(milliseconds: 300));
      final history = await pending;
      expect(history.where((a) => a.status == 'Предстоящие').length, 1);
      expect(
        t
            .widget<ListTile>(
              find.widgetWithText(ListTile, '10 мин · Занято').first,
            )
            .enabled,
        isFalse,
      );
      await tap(t, find.byType(BackButton));
      await tap(t, find.text('Мои консультации / История →'));
      expect(find.text('Предстоящие'), findsOneWidget);
      expect(find.text('Прошедшие'), findsOneWidget);
      expect(find.text('Отменённые'), findsOneWidget);
      expect(find.text('Ислам Фийзрах'), findsNWidgets(2));
      expect(t.takeException(), isNull);
    },
  );

  testWidgets(
    'Opening a chat clears unread count and send updates the preview',
    (t) async {
      await boot(t);
      await tap(t, tab('Чаты'));
      expect(find.byType(Badge), findsNWidgets(2));
      await tap(t, find.text('Непрочитанные'));
      await tap(t, find.text('Ислам Фийзрах'));
      await t.enterText(find.byType(TextField), 'Добрый день!');
      await tap(t, find.byTooltip('Отправить'));
      expect(find.text('Добрый день!'), findsOneWidget);
      await tap(t, find.byType(BackButton));
      expect(find.text('Ислам Фийзрах'), findsNothing);
      expect(find.byType(Badge), findsOneWidget);
      await tap(t, find.text('Все чаты'));
      expect(find.text('Добрый день!'), findsOneWidget);
      expect(find.text('Ислам Фийзрах'), findsOneWidget);
      expect(t.takeException(), isNull);
    },
  );

  for (final brightness in Brightness.values) {
    testWidgets(
      'Small $brightness chat handles keyboard, long name and reduced motion',
      (t) async {
        t.view.physicalSize = const Size(320, 568);
        t.view.devicePixelRatio = 1;
        t.view.viewInsets = const FakeViewPadding(bottom: 240);
        t.platformDispatcher.accessibilityFeaturesTestValue =
            const FakeAccessibilityFeatures(disableAnimations: true);
        addTearDown(() {
          t.view.resetPhysicalSize();
          t.view.resetDevicePixelRatio();
          t.view.resetViewInsets();
          t.platformDispatcher.clearAccessibilityFeaturesTestValue();
        });
        final chat = Conversation(
          const Teacher(
            'long',
            'Александра Александровна Очень Длинная Фамилия',
            'Кафедра',
            true,
          ),
          [],
          0,
        );
        await t.pumpWidget(
          MaterialApp(
            supportedLocales: AppLocalizations.supportedLocales,
            localizationsDelegates: const [
              AppLocalizations.delegate,
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            locale: const Locale('ru'),
            theme: bookingTheme(brightness),
            home: ConversationScreen(
              repository: FakeChatRepository('test'),
              chat: chat,
            ),
          ),
        );
        await t.pumpAndSettle();
        await t.enterText(
          find.byType(TextField),
          'Сообщение на маленьком экране',
        );
        await tap(t, find.byTooltip('Отправить'));
        expect(find.text('Сообщение на маленьком экране'), findsOneWidget);
        expect(t.takeException(), isNull);
      },
    );
    testWidgets('Chat $brightness error retries into an empty state', (
      t,
    ) async {
      final repo = FailingChats();
      final scroll = ScrollController();
      await t.pumpWidget(
        MaterialApp(
          supportedLocales: AppLocalizations.supportedLocales,
          localizationsDelegates: const [
            AppLocalizations.delegate,
            GlobalMaterialLocalizations.delegate,
            GlobalWidgetsLocalizations.delegate,
            GlobalCupertinoLocalizations.delegate,
          ],
          locale: const Locale('ru'),
          theme: bookingTheme(brightness),
          home: ChatsScreen(repository: repo, user: 'test', scroll: scroll),
        ),
      );
      expect(find.byType(CircularProgressIndicator), findsOneWidget);
      await t.pumpAndSettle();
      expect(find.text('Не удалось загрузить данные'), findsOneWidget);
      repo.fail = false;
      await tap(t, find.text('Повторить'));
      expect(find.text('Пока нет чатов'), findsOneWidget);
      expect(t.takeException(), isNull);
      await t.pumpWidget(const SizedBox());
      scroll.dispose();
      repo.dispose();
    });
  }
}
