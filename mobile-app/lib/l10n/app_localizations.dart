import 'package:flutter/foundation.dart';
import 'package:flutter/widgets.dart';

/// Russian source strings and complete English translations for the implemented
/// flows. Kept in one catalog so repository errors can also be translated.
class AppLocalizations {
  const AppLocalizations(this.locale);
  final Locale locale;
  static const supportedLocales = [Locale('ru'), Locale('en')];
  static const delegate = _AppLocalizationsDelegate();
  static const english = <String, String>{
    'Профиль': 'Profile',
    'Открыть профиль': 'Open profile',
    'Уведомления': 'Notifications',
    'Пока нет уведомлений': 'No notifications yet',
    'Группа не указана': 'Group not specified',
    'Студенческий ID': 'Student ID',
    'Студенческий ID пока не добавлен': 'Student ID has not been added yet',
    'Настройки': 'Settings',
    'Язык приложения': 'App language',
    'Тема оформления': 'Appearance',
    'Системная': 'System',
    'Светлая': 'Light',
    'Тёмная': 'Dark',
    'Выйти из аккаунта': 'Sign out',
    'Выйти из аккаунта?': 'Sign out of your account?',
    'Отмена': 'Cancel',
    'Выйти': 'Sign out',
    'Не удалось сохранить настройки. Попробуй ещё раз.':
        'Could not save settings. Please try again.',
    'Не удалось выйти. Попробуй ещё раз.':
        'Could not sign out. Please try again.',
    'Вы вошли': 'You are signed in',
    'Добро пожаловать в': 'Welcome to',
    'Найди свободную аудиторию или запишись\nна консультацию к преподавателю.': 'Find an available classroom or book\na consultation with your teacher.',
    'Войти': 'Sign in',
    'Создать аккаунт': 'Create an account',
    'С возвращением!': 'Welcome back!',
    'Войди с университетской почтой.': 'Sign in with your university email.',
    'Регистрация по почте университета.':
        'Register with your university email.',
    'Имя и фамилия': 'Full name',
    'Как к тебе обращаться': 'What should we call you?',
    'Введи имя и фамилию': 'Enter your full name',
    'Университетская почта': 'University email',
    'Пароль': 'Password',
    'Придумай пароль': 'Create a password',
    'Введи пароль': 'Enter your password',
    'Показать пароль': 'Show password',
    'Скрыть пароль': 'Hide password',
    'Продолжить': 'Continue',
    'Уже есть аккаунт? Войти': 'Already have an account? Sign in',
    'Нет аккаунта? Создать': 'No account? Create one',
    'Используй почту @astanait.edu.kz': 'Use an @astanait.edu.kz email',
    'Минимум 8 символов': 'At least 8 characters',
    'Авторизация пока не подключена.': 'Authentication is not connected yet.',
    'Неверная почта или пароль': 'Incorrect email or password',
    'Сначала создай аккаунт': 'Create an account first',
    'Неверный код. Попробуй ещё раз.': 'Incorrect code. Please try again.',
    'Не удалось выполнить запрос. Попробуй ещё раз.':
        'Request failed. Please try again.',
    'Не удалось проверить код. Попробуй ещё раз.':
        'Could not verify the code. Please try again.',
    'Не удалось отправить код. Попробуй ещё раз.':
        'Could not send the code. Please try again.',
    'Введи шестизначный код': 'Enter the six-digit code',
    'Код из письма': 'Code from email',
    'Проверь почту': 'Check your email',
    'Код для подтверждения регистрации': 'Your registration confirmation code',
    'Отправить код повторно': 'Resend code',
    'Подтвердить и войти': 'Confirm and sign in',
    'Загрузка': 'Loading',
    '‹ Назад': '‹ Back',
  };
  String text(String source) =>
      locale.languageCode == 'en' ? english[source] ?? source : source;
  String resendIn(int seconds) => locale.languageCode == 'en'
      ? 'Resend code in $seconds s'
      : 'Отправить код повторно через $seconds с';
}

class _AppLocalizationsDelegate
    extends LocalizationsDelegate<AppLocalizations> {
  const _AppLocalizationsDelegate();
  @override
  bool isSupported(Locale locale) => ['ru', 'en'].contains(locale.languageCode);
  @override
  Future<AppLocalizations> load(Locale locale) =>
      SynchronousFuture(AppLocalizations(locale));
  @override
  bool shouldReload(_AppLocalizationsDelegate old) => false;
}

extension BookingTranslations on BuildContext {
  AppLocalizations get strings =>
      Localizations.of<AppLocalizations>(this, AppLocalizations)!;
  String tr(String source) => strings.text(source);
}
