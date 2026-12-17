import '../l10n/app_localizations.dart';

import 'package:material_ui/material_ui.dart';

import '../auth/auth_repository.dart';
import 'components.dart';
import 'profile_screen.dart';
import 'welcome_screen.dart';

void enterHome(BuildContext context, AuthRepository repository, AuthUser user) {
  Navigator.of(context).pushAndRemoveUntil(
    bookingRoute(context, HomeScreen(repository: repository, user: user)),
    (_) => false,
  );
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.repository, required this.user});
  final AuthRepository repository;
  final AuthUser user;
  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  bool busy = false;
  String? error;
  Future<void> logout() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.repository.logout();
      if (!mounted) return;
      Navigator.of(context).pushAndRemoveUntil(
        bookingRoute(context, WelcomeScreen(repository: widget.repository)),
        (_) => false,
      );
    } catch (_) {
      if (mounted) {
        setState(() => error = 'Не удалось выйти. Попробуй ещё раз.');
      }
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext context) => ScreenBody(
    children: [
      const Spacer(),
      Text(
        context.tr('Вы вошли'),
        style: Theme.of(context).textTheme.headlineMedium,
      ),
      const SizedBox(height: 16),
      Text(widget.user.name, style: const TextStyle(fontSize: 22)),
      const SizedBox(height: 8),
      Text(widget.user.email),
      const Spacer(),
      ErrorMessage(error),
      const SizedBox(height: 24),
      ActionButton(
        text: context.tr('Открыть профиль'),
        onPressed: busy
            ? null
            : () => Navigator.push(
                context,
                bookingRoute(
                  context,
                  ProfileScreen(
                    repository: widget.repository,
                    user: widget.user,
                  ),
                ),
              ),
      ),
      const SizedBox(height: 12),
      ActionButton(text: context.tr('Выйти'), busy: busy, onPressed: logout),
    ],
  );
}
