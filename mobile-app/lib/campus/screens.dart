import '../l10n/app_localizations.dart';

import 'package:material_ui/material_ui.dart';

import '../ui/components.dart';
import '../ui/profile_screen.dart';
import 'repositories.dart';

String stamp(DateTime d) =>
    '${d.day}.${d.month.toString().padLeft(2, '0')} · ${d.hour.toString().padLeft(2, '0')}:${d.minute.toString().padLeft(2, '0')}';
Widget avatar(Teacher t) => CircleAvatar(child: Text(userInitials(t.name)));
Widget heading(BuildContext c, String title) => Row(
  children: [
    Expanded(
      child: Text(
        c.tr(title),
        style: Theme.of(c).textTheme.headlineMedium?.copyWith(fontSize: 26),
      ),
    ),
    IconButton(
      tooltip: c.tr('Уведомления'),
      onPressed: () =>
          Navigator.push(c, bookingRoute(c, const NotificationsScreen())),
      icon: const Icon(Icons.notifications_none_rounded),
    ),
  ],
);
Widget tile(BuildContext c, Widget child) => Padding(
  padding: const EdgeInsets.only(bottom: 12),
  child: Material(
    color: Theme.of(c).inputDecorationTheme.fillColor,
    borderRadius: BorderRadius.circular(16),
    clipBehavior: Clip.antiAlias,
    child: child,
  ),
);

class LoadView<T> extends StatelessWidget {
  const LoadView({
    super.key,
    required this.future,
    required this.builder,
    required this.retry,
  });
  final Future<T> future;
  final Widget Function(T) builder;
  final VoidCallback retry;
  @override
  Widget build(BuildContext c) => FutureBuilder<T>(
    future: future,
    builder: (c, s) {
      if (s.hasError) {
        return Column(
          children: [
            Text(c.tr('Не удалось загрузить данные')),
            TextButton(onPressed: retry, child: Text(c.tr('Повторить'))),
          ],
        );
      }
      if (!s.hasData) {
        return const Center(
          child: Padding(
            padding: EdgeInsets.all(32),
            child: CircularProgressIndicator(),
          ),
        );
      }
      return CampusEntrance(child: builder(s.data as T));
    },
  );
}

class ConsultationsScreen extends StatefulWidget {
  const ConsultationsScreen({
    super.key,
    required this.repository,
    required this.user,
    required this.scroll,
  });
  final ConsultationRepository repository;
  final String user;
  final ScrollController scroll;
  @override
  State<ConsultationsScreen> createState() => _ConsultationsScreenState();
}

class _ConsultationsScreenState extends State<ConsultationsScreen> {
  late Future<List<Teacher>> future = widget.repository.teachers();
  final slotFutures = <String, Future<List<Slot>>>{};
  String query = '';
  bool mine = false;
  @override
  Widget build(BuildContext c) => Scaffold(
    body: SafeArea(
      child: ListView(
        controller: widget.scroll,
        padding: const EdgeInsets.all(22),
        children: [
          heading(c, 'Консультации'),
          const SizedBox(height: 18),
          TextField(
            key: const ValueKey('teacher-search'),
            decoration: InputDecoration(
              hintText: c.tr('Найти преподавателя'),
              prefixIcon: Icon(Icons.search),
            ),
            onChanged: (v) => setState(() => query = v),
          ),
          const SizedBox(height: 12),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            style: const ButtonStyle(
              textStyle: WidgetStatePropertyAll(TextStyle(fontSize: 12)),
            ),
            segments: [
              ButtonSegment(value: false, label: Text(c.tr('Все'))),
              ButtonSegment(
                value: true,
                label: Text(c.tr('Мои преподаватели')),
              ),
            ],
            selected: {mine},
            onSelectionChanged: (v) => setState(() => mine = v.first),
          ),
          const SizedBox(height: 24),
          Text(c.tr('Преподаватели')),
          const SizedBox(height: 12),
          LoadView(
            future: future,
            retry: () => setState(() {
              future = widget.repository.teachers();
            }),
            builder: (teachers) {
              final filtered = teachers
                  .where(
                    (t) =>
                        (!mine || t.mine) &&
                        t.name.toLowerCase().contains(
                          query.trim().toLowerCase(),
                        ),
                  )
                  .toList();
              return AnimatedSwitcher(
                duration: motionDuration(c, 200),
                child: Column(
                  key: ValueKey('$mine$query'),
                  children: [
                    if (filtered.isEmpty)
                      Padding(
                        padding: EdgeInsets.all(24),
                        child: Text(c.tr('Преподаватели не найдены')),
                      ),
                    ...filtered.map(
                      (t) => tile(
                        c,
                        ListTile(
                          leading: avatar(t),
                          title: Text(t.name),
                          subtitle: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(t.department),
                              FutureBuilder<List<Slot>>(
                                future: slotFutures.putIfAbsent(
                                  t.id,
                                  () => widget.repository.slots(t.id),
                                ),
                                builder: (c, s) {
                                  if (s.hasError) {
                                    return Text(c.tr('Слоты недоступны'));
                                  }
                                  final free = s.data
                                      ?.where(
                                        (s) =>
                                            !s.occupied &&
                                            s.start.isAfter(DateTime.now()),
                                      )
                                      .toList();
                                  return Text(
                                    free == null
                                        ? c.tr('Загрузка слотов…')
                                        : free.isEmpty
                                        ? c.tr('Нет свободных слотов')
                                        : '${stamp(free.first.start)} · ${c.tr('Свободно')}',
                                    style: TextStyle(
                                      color: Theme.of(c).colorScheme.primary,
                                      fontSize: 12,
                                    ),
                                  );
                                },
                              ),
                            ],
                          ),
                          trailing: const Icon(Icons.chevron_right),
                          onTap: () =>
                              Navigator.push(
                                c,
                                bookingRoute(
                                  c,
                                  TeacherScreen(
                                    repository: widget.repository,
                                    user: widget.user,
                                    teacher: t,
                                  ),
                                ),
                              ).then((_) {
                                if (mounted) {
                                  setState(() {
                                    slotFutures.remove(t.id);
                                  });
                                }
                              }),
                        ),
                      ),
                    ),
                  ],
                ),
              );
            },
          ),
          TextButton(
            onPressed: () => Navigator.push(
              c,
              bookingRoute(
                c,
                HistoryScreen(repository: widget.repository, user: widget.user),
              ),
            ),
            child: Text(c.tr('Мои консультации / История →')),
          ),
        ],
      ),
    ),
  );
}

class TeacherScreen extends StatefulWidget {
  const TeacherScreen({
    super.key,
    required this.repository,
    required this.user,
    required this.teacher,
  });
  final ConsultationRepository repository;
  final String user;
  final Teacher teacher;
  @override
  State<TeacherScreen> createState() => _TeacherScreenState();
}

class _TeacherScreenState extends State<TeacherScreen> {
  late Future<List<Slot>> future = widget.repository.slots(widget.teacher.id);
  String? error;
  bool busy = false;
  Future<void> confirm(Slot slot) async {
    if (busy || slot.occupied) return;
    setState(() {
      busy = true;
      error = null;
    });
    final booked = await showModalBottomSheet<bool>(
      context: context,
      useSafeArea: true,
      isScrollControlled: true,
      sheetAnimationStyle: MediaQuery.disableAnimationsOf(context)
          ? AnimationStyle.noAnimation
          : null,
      builder: (_) => BookingConfirmation(
        repository: widget.repository,
        user: widget.user,
        teacher: widget.teacher,
        slot: slot,
      ),
    );
    if (!mounted) return;
    setState(() {
      busy = false;
      future = widget.repository.slots(widget.teacher.id);
      if (booked == true) error = 'Вы записаны на консультацию';
    });
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(title: Text(c.tr('Консультация'))),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(22),
        children: [
          avatar(widget.teacher),
          Text(
            widget.teacher.name,
            style: Theme.of(c).textTheme.headlineMedium,
          ),
          Text(widget.teacher.department),
          if (error != null)
            Semantics(liveRegion: true, child: Text(c.tr(error!))),
          const SizedBox(height: 24),
          LoadView(
            future: future,
            retry: () => setState(() {
              future = widget.repository.slots(widget.teacher.id);
            }),
            builder: (slots) => Column(
              children: [
                if (slots.isEmpty) Text(c.tr('Нет доступных дат')),
                ...slots.map(
                  (s) => tile(
                    c,
                    ListTile(
                      title: Text(stamp(s.start)),
                      subtitle: Text(
                        '${s.minutes} ${c.tr('мин')} · ${c.tr(s.occupied ? 'Занято' : 'Свободно')}',
                      ),
                      enabled: !s.occupied && !busy,
                      onTap: () => confirm(s),
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class HistoryScreen extends StatefulWidget {
  const HistoryScreen({
    super.key,
    required this.repository,
    required this.user,
  });
  final ConsultationRepository repository;
  final String user;
  @override
  State<HistoryScreen> createState() => _HistoryScreenState();
}

class _HistoryScreenState extends State<HistoryScreen> {
  late Future<List<Appointment>> future = widget.repository.history(
    widget.user,
  );
  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(title: Text(c.tr('Мои консультации / История'))),
    body: SafeArea(
      child: ListView(
        padding: const EdgeInsets.all(22),
        children: [
          LoadView(
            future: future,
            retry: () => setState(() {
              future = widget.repository.history(widget.user);
            }),
            builder: (items) => Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                for (final status in [
                  'Предстоящие',
                  'Прошедшие',
                  'Отменённые',
                ]) ...[
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 16),
                    child: Text(
                      c.tr(status),
                      style: Theme.of(c).textTheme.titleMedium,
                    ),
                  ),
                  if (!items.any((a) => a.status == status))
                    Text(c.tr('Нет записей')),
                  ...items
                      .where((a) => a.status == status)
                      .map(
                        (a) => tile(
                          c,
                          ListTile(
                            title: Text(a.teacher.name),
                            subtitle: Text(
                              '${stamp(a.slot.start)} · ${a.slot.minutes} ${c.tr('мин')}',
                            ),
                          ),
                        ),
                      ),
                ],
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class ChatsScreen extends StatefulWidget {
  const ChatsScreen({
    super.key,
    required this.repository,
    required this.user,
    required this.scroll,
  });
  final ChatRepository repository;
  final String user;
  final ScrollController scroll;
  @override
  State<ChatsScreen> createState() => _ChatsScreenState();
}

class _ChatsScreenState extends State<ChatsScreen> {
  late Future<List<Conversation>> future = widget.repository.conversations(
    widget.user,
  );
  bool unread = false;
  @override
  Widget build(BuildContext c) => Scaffold(
    body: SafeArea(
      child: ListView(
        controller: widget.scroll,
        padding: const EdgeInsets.all(22),
        children: [
          heading(c, 'Чаты'),
          const SizedBox(height: 18),
          SegmentedButton<bool>(
            showSelectedIcon: false,
            style: const ButtonStyle(
              textStyle: WidgetStatePropertyAll(TextStyle(fontSize: 12)),
            ),
            segments: [
              ButtonSegment(value: false, label: Text(c.tr('Все чаты'))),
              ButtonSegment(value: true, label: Text(c.tr('Непрочитанные'))),
            ],
            selected: {unread},
            onSelectionChanged: (v) => setState(() => unread = v.first),
          ),
          const SizedBox(height: 24),
          Text(c.tr('Сегодня')),
          const SizedBox(height: 12),
          LoadView(
            future: future,
            retry: () => setState(() {
              future = widget.repository.conversations(widget.user);
            }),
            builder: (chats) => ListenableBuilder(
              listenable: widget.repository,
              builder: (c, _) {
                final visible = chats
                    .where((t) => !unread || t.unread > 0)
                    .toList();
                return AnimatedSwitcher(
                  duration: motionDuration(c, 200),
                  child: Column(
                    key: ValueKey(unread),
                    children: [
                      if (visible.isEmpty)
                        Padding(
                          padding: EdgeInsets.all(24),
                          child: Text(c.tr('Пока нет чатов')),
                        ),
                      ...visible.map(
                        (chat) => tile(
                          c,
                          ListTile(
                            leading: avatar(chat.teacher),
                            title: Text(
                              chat.teacher.name,
                              style: TextStyle(
                                fontWeight: chat.unread > 0
                                    ? FontWeight.w800
                                    : FontWeight.w500,
                              ),
                            ),
                            subtitle: Text(
                              chat.messages.isEmpty
                                  ? c.tr('Нет сообщений')
                                  : chat.messages.last.text,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: Column(
                              mainAxisAlignment: MainAxisAlignment.center,
                              children: [
                                Text(
                                  chat.messages.isEmpty
                                      ? ''
                                      : stamp(chat.messages.last.time)
                                            .split(' · ')
                                            .last,
                                  style: const TextStyle(fontSize: 11),
                                ),
                                if (chat.unread > 0)
                                  Badge(label: Text('${chat.unread}')),
                              ],
                            ),
                            onTap: () => Navigator.push(
                              c,
                              bookingRoute(
                                c,
                                ConversationScreen(
                                  repository: widget.repository,
                                  chat: chat,
                                ),
                              ),
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

class ConversationScreen extends StatefulWidget {
  const ConversationScreen({
    super.key,
    required this.repository,
    required this.chat,
  });
  final ChatRepository repository;
  final Conversation chat;
  @override
  State<ConversationScreen> createState() => _ConversationScreenState();
}

class _ConversationScreenState extends State<ConversationScreen> {
  final animatedMessages = <Message>{};
  final input = TextEditingController();
  final scroll = ScrollController();
  bool busy = false;
  String? error;
  @override
  void initState() {
    super.initState();
    animatedMessages.addAll(widget.chat.messages);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      widget.repository.read(widget.chat).catchError((_) {
        if (mounted) {
          setState(() => error = 'Не удалось отметить сообщения прочитанными');
        }
      });
    });
  }

  @override
  void dispose() {
    input.dispose();
    scroll.dispose();
    super.dispose();
  }

  Future<void> send() async {
    if (busy || input.text.trim().isEmpty) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.repository.send(widget.chat, input.text);
      if (!mounted) return;
      input.clear();
      setState(() {});
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && scroll.hasClients) {
          final duration = motionDuration(context, 200);
          if (duration == Duration.zero) {
            scroll.jumpTo(0);
          } else {
            scroll.animateTo(0, duration: duration, curve: Curves.easeOut);
          }
        }
      });
    } catch (_) {
      if (mounted) setState(() => error = 'Не удалось отправить сообщение');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(title: Text(widget.chat.teacher.name, maxLines: 2)),
    body: SafeArea(
      child: Column(
        children: [
          Expanded(
            child: ListView.builder(
              reverse: true,
              controller: scroll,
              padding: const EdgeInsets.all(16),
              itemCount: widget.chat.messages.length,
              itemBuilder: (c, i) {
                final m =
                    widget.chat.messages[widget.chat.messages.length - 1 - i];
                final bubble = Align(
                  alignment: m.mine
                      ? Alignment.centerRight
                      : Alignment.centerLeft,
                  child: Container(
                    margin: const EdgeInsets.only(bottom: 10),
                    padding: const EdgeInsets.all(14),
                    constraints: BoxConstraints(
                      maxWidth: MediaQuery.sizeOf(c).width * 0.8,
                    ),
                    decoration: BoxDecoration(
                      color: m.mine
                          ? Theme.of(c).colorScheme.secondaryContainer
                          : Theme.of(c).inputDecorationTheme.fillColor,
                      borderRadius: BorderRadius.circular(16),
                    ),
                    child: Text(m.text),
                  ),
                );
                return CampusEntrance(
                  key: ObjectKey(m),
                  animate: animatedMessages.add(m),
                  child: bubble,
                );
              },
            ),
          ),
          ErrorMessage(error),
          Padding(
            padding: const EdgeInsets.all(12),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: input,
                    enabled: !busy,
                    minLines: 1,
                    maxLines: 4,
                    decoration: InputDecoration(hintText: c.tr('Сообщение')),
                    onSubmitted: (_) => send(),
                  ),
                ),
                IconButton(
                  tooltip: c.tr('Отправить'),
                  onPressed: busy ? null : send,
                  icon: busy
                      ? const SizedBox(
                          width: 20,
                          height: 20,
                          child: CircularProgressIndicator(strokeWidth: 2),
                        )
                      : const Icon(Icons.send_outlined),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

/// Runs once for a loaded list or a newly sent message, never on normal scrolling.
class CampusEntrance extends StatefulWidget {
  const CampusEntrance({super.key, required this.child, this.animate = true});
  final Widget child;
  final bool animate;
  @override
  State<CampusEntrance> createState() => _CampusEntranceState();
}

class _CampusEntranceState extends State<CampusEntrance>
    with SingleTickerProviderStateMixin {
  late final controller = AnimationController(vsync: this);
  bool started = false;
  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (started) return;
    started = true;
    controller.duration = motionDuration(context, 200);
    if (!widget.animate || controller.duration == Duration.zero) {
      controller.value = 1;
    } else {
      controller.forward();
    }
  }

  @override
  void dispose() {
    controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: controller,
    child: AnimatedBuilder(
      animation: controller,
      child: widget.child,
      builder: (_, child) => Transform.translate(
        offset: Offset(0, 8 * (1 - controller.value)),
        child: child,
      ),
    ),
  );
}

class BookingConfirmation extends StatefulWidget {
  const BookingConfirmation({
    super.key,
    required this.repository,
    required this.user,
    required this.teacher,
    required this.slot,
  });
  final ConsultationRepository repository;
  final String user;
  final Teacher teacher;
  final Slot slot;
  @override
  State<BookingConfirmation> createState() => _BookingConfirmationState();
}

class _BookingConfirmationState extends State<BookingConfirmation> {
  bool busy = false;
  String? error;
  Future<void> book() async {
    if (busy) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.repository.book(widget.user, widget.teacher, widget.slot);
      if (mounted) Navigator.pop(context, true);
    } catch (_) {
      if (mounted) {
        setState(() {
          busy = false;
          error = 'Не удалось записаться. Слот мог быть занят.';
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) => PopScope(
    canPop: !busy,
    child: SafeArea(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              context.tr('Записаться на консультацию?'),
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: 12),
            Text(
              '${widget.teacher.name}\n${stamp(widget.slot.start)} · ${widget.slot.minutes} ${context.tr('мин')}',
              textAlign: TextAlign.center,
            ),
            ErrorMessage(error),
            const SizedBox(height: 20),
            ActionButton(
              text: context.tr('Подтвердить запись'),
              busy: busy,
              onPressed: busy ? null : book,
            ),
          ],
        ),
      ),
    ),
  );
}
