import '../l10n/app_localizations.dart';

import 'package:material_ui/material_ui.dart';

import '../auth/auth_repository.dart';
import 'components.dart';
import 'profile_screen.dart';
import '../booking/booking_repository.dart';
import '../booking/booking_screen.dart';
import '../campus/repositories.dart';
import '../campus/screens.dart';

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
  final bookings = FakeBookingRepository();
  late final consultations = FakeConsultationRepository(widget.user.email);
  late final chats = FakeChatRepository(widget.user.email);
  late final pages = <Widget>[
    BookingScreen(repository: bookings, scroll: scrolls[0]),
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
    bookings.dispose();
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
