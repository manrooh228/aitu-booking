import '../l10n/app_localizations.dart';

import 'package:material_ui/material_ui.dart';

import '../auth/auth_repository.dart';
import 'components.dart';
import 'profile_screen.dart';
import 'welcome_screen.dart';
import '../campus/repositories.dart';
import '../campus/screens.dart';

void enterHome(BuildContext context, AuthRepository repository, AuthUser user) {
  Navigator.of(context).pushAndRemoveUntil(
    bookingRoute(context, HomeScreen(repository: repository, user: user)),
    (_) => false,
  );
}

class BookingPlaceholder extends StatefulWidget {
  const BookingPlaceholder({
    super.key,
    required this.repository,
    required this.user,
    required this.scrollController,
    required this.openProfile,
  });
  final AuthRepository repository;
  final AuthUser user;
  final ScrollController scrollController;
  final VoidCallback openProfile;
  @override
  State<BookingPlaceholder> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<BookingPlaceholder> {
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
    scrollController: widget.scrollController,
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
        onPressed: busy ? null : widget.openProfile,
      ),
      const SizedBox(height: 12),
      ActionButton(text: context.tr('Выйти'), busy: busy, onPressed: logout),
    ],
  );
}

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key, required this.repository, required this.user});
  final AuthRepository repository;
  final AuthUser user;
  @override
  State<HomeScreen> createState() => _ShellState();
}

class _ShellState extends State<HomeScreen>
    with SingleTickerProviderStateMixin {
  late final entrance = AnimationController(vsync: this, value: 1);
  final visited = <int>{0};
  void select(int index) {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      selected = index;
      visited.add(index);
    });
    entrance.duration = motionDuration(context, 200);
    if (entrance.duration == Duration.zero) {
      entrance.value = 1;
    } else {
      entrance.forward(from: 0);
    }
  }

  int selected = 0;
  final scrolls = List.generate(4, (_) => ScrollController());
  late final consultations = FakeConsultationRepository(widget.user.email);
  late final chats = FakeChatRepository(widget.user.email);
  late final pages = <Widget>[
    BookingPlaceholder(
      repository: widget.repository,
      user: widget.user,
      scrollController: scrolls[0],
      openProfile: () => select(3),
    ),
    ConsultationsScreen(
      repository: consultations,
      user: widget.user.email,
      scroll: scrolls[1],
    ),
    ChatsScreen(repository: chats, user: widget.user.email, scroll: scrolls[2]),
    ProfileScreen(
      repository: widget.repository,
      user: widget.user,
      embedded: true,
      scrollController: scrolls[3],
    ),
  ];
  @override
  void dispose() {
    entrance.dispose();
    for (final s in scrolls) {
      s.dispose();
    }
    consultations.dispose();
    chats.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    body: FadeTransition(
      opacity: entrance,
      child: IndexedStack(
        index: selected,
        children: List.generate(
          4,
          (i) => TickerMode(
            enabled: i == selected,
            child: visited.contains(i) ? pages[i] : const SizedBox.expand(),
          ),
        ),
      ),
    ),
    bottomNavigationBar: NavigationBar(
      selectedIndex: selected,
      animationDuration: motionDuration(c, 200),
      labelBehavior: NavigationDestinationLabelBehavior.alwaysShow,
      onDestinationSelected: (i) {
        if (i == selected) {
          if (scrolls[i].hasClients) {
            final duration = motionDuration(c, 200);
            if (duration == Duration.zero) {
              scrolls[i].jumpTo(0);
            } else {
              scrolls[i].animateTo(
                0,
                duration: duration,
                curve: Curves.easeOut,
              );
            }
          }
        } else {
          select(i);
        }
      },
      destinations: [
        NavigationDestination(
          icon: Icon(Icons.map_outlined),
          label: c.tr('Бронирование'),
        ),
        NavigationDestination(
          icon: Icon(Icons.school_outlined),
          label: c.tr('Консультации'),
        ),
        NavigationDestination(
          icon: Icon(Icons.chat_bubble_outline),
          label: c.tr('Чаты'),
        ),
        NavigationDestination(
          icon: Icon(Icons.person_outline),
          label: c.tr('Профиль'),
        ),
      ],
    ),
  );
}
