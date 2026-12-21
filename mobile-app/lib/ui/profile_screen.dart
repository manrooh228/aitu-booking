import 'package:material_ui/material_ui.dart';

import '../auth/auth_repository.dart';
import '../l10n/app_localizations.dart';
import '../settings/app_settings.dart';
import 'components.dart';
import 'student_barcode.dart';
import 'welcome_screen.dart';

String userInitials(String name) {
  final words = name
      .trim()
      .split(RegExp(r'\s+'))
      .where((word) => word.isNotEmpty)
      .toList();
  return words.isEmpty
      ? '?'
      : words.take(2).map((word) => word.characters.first).join().toUpperCase();
}

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({
    super.key,
    required this.repository,
    required this.user,
    this.embedded = false,
    this.scrollController,
  });
  final AuthRepository repository;
  final AuthUser user;
  final bool embedded;
  final ScrollController? scrollController;
  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 280),
  );
  bool _started = false;
  bool _busy = false;
  bool _dialogOpen = false;
  String? _error;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _intro.value = 1;
    } else if (!_started) {
      _intro.forward();
    }
    _started = true;
  }

  @override
  void dispose() {
    _intro.dispose();
    super.dispose();
  }

  Future<void> _logout() async {
    if (_busy || _dialogOpen) return;
    _dialogOpen = true;
    final confirm = await showDialog<bool>(
      context: context,
      animationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : null,
      builder: (context) => AlertDialog(
        title: Text(context.tr('Выйти из аккаунта?')),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: Text(context.tr('Отмена')),
          ),
          TextButton(
            key: const ValueKey('confirm-logout'),
            onPressed: () => Navigator.pop(context, true),
            child: Text(context.tr('Выйти')),
          ),
        ],
      ),
    );
    _dialogOpen = false;
    if (!mounted || confirm != true) return;
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      await widget.repository.logout();
      if (!mounted) return;
      // The existing session lives in authenticated routes; remove all of them.
      Navigator.of(context).pushAndRemoveUntil(
        bookingRoute(context, WelcomeScreen(repository: widget.repository)),
        (_) => false,
      );
    } catch (_) {
      if (mounted) {
        setState(() => _error = 'Не удалось выйти. Попробуй ещё раз.');
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  String themeLabel(ThemeMode mode) => switch (mode) {
    ThemeMode.system => 'Системная',
    ThemeMode.light => 'Светлая',
    ThemeMode.dark => 'Тёмная',
  };

  Future<void> _chooseSetting({required bool theme}) async {
    final settings = SettingsScope.of(context);
    await showModalBottomSheet<void>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : const AnimationStyle(
              duration: Duration(milliseconds: 230),
              reverseDuration: Duration(milliseconds: 200),
            ),
      builder: (sheetContext) => SafeArea(
        child: SingleChildScrollView(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 24, 22, 24),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  sheetContext.tr(
                    theme ? 'Тема оформления' : 'Язык приложения',
                  ),
                  style: Theme.of(sheetContext).textTheme.titleLarge,
                ),
                const SizedBox(height: 16),
                if (theme)
                  ...ThemeMode.values.map(
                    (mode) => ListTile(
                      key: ValueKey('theme-${mode.name}'),
                      title: Text(sheetContext.tr(themeLabel(mode))),
                      trailing: settings.themeMode == mode
                          ? const Icon(Icons.check_rounded)
                          : null,
                      selected: settings.themeMode == mode,
                      onTap: () => _save(sheetContext, settings, theme: mode),
                    ),
                  )
                else
                  ...AppLocalizations.supportedLocales.map(
                    (locale) => ListTile(
                      key: ValueKey('language-${locale.languageCode}'),
                      title: Text(
                        locale.languageCode == 'ru' ? 'Русский' : 'English',
                      ),
                      selected: settings.locale == locale,
                      trailing: settings.locale == locale
                          ? const Icon(Icons.check_rounded)
                          : null,
                      onTap: () =>
                          _save(sheetContext, settings, language: locale),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Future<void> _save(
    BuildContext sheetContext,
    AppSettings settings, {
    ThemeMode? theme,
    Locale? language,
  }) async {
    Navigator.pop(sheetContext);
    try {
      await settings.update(theme: theme, language: language);
      if (mounted) setState(() => _error = null);
    } catch (_) {
      if (mounted) {
        setState(
          () => _error = 'Не удалось сохранить настройки. Попробуй ещё раз.',
        );
      }
    }
  }

  Widget _row({
    required IconData icon,
    required String title,
    String? value,
    required VoidCallback? onTap,
    bool danger = false,
    Key? key,
  }) {
    final colors = Theme.of(context).colorScheme;
    return ListTile(
      key: key,
      contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 5),
      leading: Container(
        width: 36,
        height: 36,
        decoration: BoxDecoration(
          color: danger ? colors.errorContainer : colors.secondaryContainer,
          borderRadius: BorderRadius.circular(10),
        ),
        child: Icon(
          icon,
          size: 19,
          color: danger ? colors.error : colors.onSecondaryContainer,
        ),
      ),
      title: Row(
        children: [
          Expanded(
            flex: 3,
            child: Text(
              context.tr(title),
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w600,
                color: danger ? colors.error : colors.onSurface,
              ),
            ),
          ),
          if (value != null) ...[
            const SizedBox(width: 8),
            Flexible(
              flex: 2,
              child: Text(
                value,
                textAlign: TextAlign.right,
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
          ],
        ],
      ),
      trailing: _busy && danger
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : const Icon(Icons.chevron_right_rounded, size: 20),
      onTap: onTap,
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final colors = theme.colorScheme;
    final settings = SettingsScope.of(context);
    final user = widget.user;
    final identity = _intro.drive(
      CurveTween(curve: const Interval(0, 0.65, curve: Curves.easeOut)),
    );
    final card = _intro.drive(
      CurveTween(curve: const Interval(0.25, 1, curve: Curves.easeOutCubic)),
    );
    final tileColor = theme.inputDecorationTheme.fillColor!;
    return PopScope(
      canPop: !_busy,
      child: ScreenBody(
        scrollController: widget.scrollController,
        fillViewport: false,
        children: [
          Row(
            children: [
              if (!widget.embedded)
                IconButton(
                  tooltip: context.tr('‹ Назад'),
                  onPressed: _busy ? null : () => Navigator.pop(context),
                  icon: const Icon(Icons.chevron_left_rounded),
                ),
              Expanded(
                child: Text(
                  context.tr('Профиль'),
                  style: theme.textTheme.headlineMedium?.copyWith(fontSize: 26),
                ),
              ),
              IconButton(
                key: const ValueKey('notifications'),
                tooltip: context.tr('Уведомления'),
                style: IconButton.styleFrom(
                  backgroundColor: tileColor,
                  shape: RoundedRectangleBorder(
                    borderRadius: BorderRadius.circular(12),
                  ),
                ),
                onPressed: _busy
                    ? null
                    : () => Navigator.push(
                        context,
                        bookingRoute(context, const NotificationsScreen()),
                      ),
                icon: const Icon(Icons.notifications_none_rounded, size: 22),
              ),
            ],
          ),
          const SizedBox(height: 24),
          FadeTransition(
            opacity: identity,
            child: Column(
              children: [
                ClipOval(
                  child: SizedBox(
                    width: 96,
                    height: 96,
                    child: user.photoUrl == null
                        ? _initials(user, colors)
                        : Image.network(
                            user.photoUrl!,
                            fit: BoxFit.cover,
                            errorBuilder: (_, _, _) => _initials(user, colors),
                          ),
                  ),
                ),
                const SizedBox(height: 20),
                Text(
                  user.name,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.titleLarge?.copyWith(
                    fontWeight: FontWeight.w800,
                    height: 1.4,
                  ),
                ),
                const SizedBox(height: 6),
                Text(
                  user.group?.trim().isNotEmpty == true
                      ? user.group!
                      : context.tr('Группа не указана'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
                const SizedBox(height: 4),
                Text(
                  user.email,
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodySmall,
                ),
              ],
            ),
          ),
          const SizedBox(height: 28),
          FadeTransition(
            opacity: card,
            child: AnimatedBuilder(
              animation: card,
              builder: (_, child) => Transform.translate(
                offset: Offset(0, 8 * (1 - card.value)),
                child: child,
              ),
              child: Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: colors.primary,
                  borderRadius: BorderRadius.circular(22),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      context.tr('Студенческий ID'),
                      style: TextStyle(
                        color: colors.onPrimary,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 14),
                    if (user.studentId?.trim().isNotEmpty == true)
                      ClipRRect(
                        borderRadius: BorderRadius.circular(14),
                        child: StudentBarcode(value: user.studentId!),
                      )
                    else
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 12),
                        child: Text(
                          context.tr('Студенческий ID пока не добавлен'),
                          style: TextStyle(color: colors.onPrimary),
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 28),
          Text(
            context.tr('Настройки'),
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          Material(
            color: tileColor,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: Column(
              children: [
                _row(
                  key: const ValueKey('language-setting'),
                  icon: Icons.language_rounded,
                  title: 'Язык приложения',
                  value: settings.locale.languageCode == 'ru'
                      ? 'Русский'
                      : 'English',
                  onTap: _busy ? null : () => _chooseSetting(theme: false),
                ),
                Divider(
                  height: 1,
                  indent: 64,
                  color: colors.outline.withValues(alpha: 0.5),
                ),
                _row(
                  key: const ValueKey('theme-setting'),
                  icon: Icons.palette_outlined,
                  title: 'Тема оформления',
                  value: context.tr(themeLabel(settings.themeMode)),
                  onTap: _busy ? null : () => _chooseSetting(theme: true),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Material(
            color: tileColor,
            borderRadius: BorderRadius.circular(14),
            clipBehavior: Clip.antiAlias,
            child: _row(
              key: const ValueKey('profile-logout'),
              icon: Icons.logout_rounded,
              title: 'Выйти из аккаунта',
              danger: true,
              onTap: _busy ? null : _logout,
            ),
          ),
          ErrorMessage(_error),
        ],
      ),
    );
  }

  Widget _initials(AuthUser user, ColorScheme colors) => ColoredBox(
    color: colors.primary,
    child: Center(
      child: Text(
        userInitials(user.name),
        style: TextStyle(
          fontSize: 32,
          fontWeight: FontWeight.w800,
          color: colors.onPrimary,
        ),
      ),
    ),
  );
}

class NotificationsScreen extends StatelessWidget {
  const NotificationsScreen({super.key});
  @override
  Widget build(BuildContext context) => ScreenBody(
    children: [
      Row(
        children: [
          BackButton(),
          Expanded(
            child: Text(
              context.tr('Уведомления'),
              style: Theme.of(context).textTheme.headlineMedium
                  ?.copyWith(fontSize: 26),
            ),
          ),
        ],
      ),
      const Spacer(),
      Icon(
        Icons.notifications_none_rounded,
        size: 40,
        color: Theme.of(context).colorScheme.onSurfaceVariant,
      ),
      const SizedBox(height: 16),
      Text(
        context.tr('Пока нет уведомлений'),
        textAlign: TextAlign.center,
        style: Theme.of(context).textTheme.bodySmall,
      ),
      const Spacer(),
    ],
  );
}
