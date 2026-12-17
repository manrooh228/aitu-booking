import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

abstract class SettingsStore {
  Future<String?> read();
  Future<void> write(String value);
}

/// Only appearance and language are persisted, never authentication data.
class PreferencesSettingsStore implements SettingsStore {
  final SharedPreferencesAsync _preferences = SharedPreferencesAsync();
  @override
  Future<String?> read() => _preferences.getString('booking.appearance');
  @override
  Future<void> write(String value) =>
      _preferences.setString('booking.appearance', value);
}

class AppSettings extends ChangeNotifier {
  AppSettings({this.store});
  final SettingsStore? store;
  ThemeMode themeMode = ThemeMode.system;
  Locale locale = const Locale('ru');
  Future<void> _writes = Future<void>.value();

  Future<void> load() async {
    final value = await store?.read();
    final parts = value?.split(':');
    if (parts?.length != 2) return;
    themeMode = ThemeMode.values.firstWhere(
      (mode) => mode.name == parts![0],
      orElse: () => ThemeMode.system,
    );
    locale = Locale(parts![1] == 'en' ? 'en' : 'ru');
    notifyListeners();
  }

  Future<void> update({ThemeMode? theme, Locale? language}) {
    themeMode = theme ?? themeMode;
    locale = language ?? locale;
    notifyListeners();
    final value = '${themeMode.name}:${locale.languageCode}';
    // Serialize writes so rapid choices cannot restore an older preference.
    final write = _writes.then((_) => store?.write(value));
    _writes = write.catchError((Object _) {});
    return write;
  }
}

class SettingsScope extends InheritedNotifier<AppSettings> {
  const SettingsScope({
    super.key,
    required AppSettings settings,
    required super.child,
  }) : super(notifier: settings);
  static AppSettings of(BuildContext context) =>
      context.dependOnInheritedWidgetOfExactType<SettingsScope>()!.notifier!;
}
