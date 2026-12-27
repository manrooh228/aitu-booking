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
    'Только для сотрудников': 'Staff only',
    'Маршруты недоступны': 'Routes unavailable',
    'Развернуть карту': 'Expand map',
    'Свернуть карту': 'Close expanded map',
    'Библиотека': 'Library',
    'Актовый зал': 'Assembly hall',
    'Медпункт': 'First aid',
    'Коворкинг': 'Coworking',
    'Столовая': 'Cafeteria',
    'Спортзал': 'Gym',
    'Весь корпус': 'Whole building',
    'Можно бронировать': 'Bookable',
    'Закрыто для брони': 'Closed for booking',
    'Аудитория не для бронирования': 'This room is not open for booking',
    'Выбрать дату и время': 'Choose date and time',
    'Ваша бронь': 'Your booking',
    'Недоступно': 'Unavailable',
    'Уменьшить карту': 'Zoom out',
    'Увеличить карту': 'Zoom in',
    'Сбросить масштаб': 'Reset zoom',
    'Демо-режим': 'Demo mode',
    'Мои брони': 'My bookings',
    'Этаж': 'Floor',
    'Для этого этажа план ещё не добавлен': 'No plan for this floor yet',
    'Не удалось загрузить данные. Повторить': 'Could not load data. Retry',
    'Дата и время': 'Date and time',
    'Начало через 1–72 часа': 'Starts in 1–72 hours',
    'Нет свободных аудиторий': 'No available rooms',
    'Аудитория забронирована': 'Room booked',
    'Аудитория уже занята': 'This room is already booked',
    'Выберите другое время': 'Choose another time',
    'Не удалось забронировать аудиторию': 'Could not book the room',
    'Забронировать': 'Book',
    'Занятие': 'Class',
    'Бронь уже началась': 'This booking has already started',
    'Не удалось отменить бронь': 'Could not cancel the booking',
    'У вас нет броней': 'You have no bookings',
    'Отменить бронь': 'Cancel booking',
    'Слоты недоступны': 'Slots unavailable',
    'Бронирование': 'Booking',
    'Консультации': 'Consultations',
    'Чаты': 'Chats',
    'Найти преподавателя': 'Find a teacher',
    'Все': 'All',
    'Мои преподаватели': 'My teachers',
    'Преподаватели': 'Teachers',
    'Преподаватели не найдены': 'No teachers found',
    'Загрузка слотов…': 'Loading slots…',
    'Нет свободных слотов': 'No available slots',
    'Свободно': 'Available',
    'Занято': 'Booked',
    'Мои консультации / История →': 'My consultations / History →',
    'Мои консультации / История': 'My consultations / History',
    'Консультация': 'Consultation',
    'Нет доступных дат': 'No available dates',
    'Предстоящие': 'Upcoming',
    'Прошедшие': 'Past',
    'Отменённые': 'Cancelled',
    'Нет записей': 'No appointments',
    'Все чаты': 'All chats',
    'Непрочитанные': 'Unread',
    'Сегодня': 'Today',
    'Пока нет чатов': 'No chats yet',
    'Нет сообщений': 'No messages',
    'Сообщение': 'Message',
    'Отправить': 'Send',
    'Не удалось загрузить данные': 'Could not load data',
    'Повторить': 'Retry',
    'Записаться на консультацию?': 'Book this consultation?',
    'Подтвердить запись': 'Confirm booking',
    'Вы записаны на консультацию': 'Your consultation is booked',
    'Не удалось записаться. Слот мог быть занят.':
        'Could not book. The slot may already be taken.',
    'Не удалось отправить сообщение': 'Could not send the message',
    'Не удалось отметить сообщения прочитанными':
        'Could not mark messages as read',
    'мин': 'min',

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
