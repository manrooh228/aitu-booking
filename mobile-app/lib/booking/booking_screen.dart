import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../ui/components.dart';
import 'booking_policy.dart';
import 'booking_repository.dart';
import 'floor_map.dart';
import 'floor_plans.dart';

String _date(BuildContext c, DateTime date) =>
    MaterialLocalizations.of(c).formatMediumDate(date.toLocal());

String _time(BuildContext c, DateTime date) =>
    MaterialLocalizations.of(c).formatTimeOfDay(
      TimeOfDay.fromDateTime(date.toLocal()),
      alwaysUse24HourFormat: MediaQuery.alwaysUse24HourFormatOf(c),
    );

String _range(BuildContext c, BookingSlot slot) =>
    '${_time(c, slot.start)}–${_time(c, slot.end)}';

String _when(BuildContext c, BookingSlot slot) =>
    '${_date(c, slot.start)} · ${_range(c, slot)}';

Future<T?> _sheet<T>(BuildContext c, Widget child, {bool dismissible = true}) =>
    showModalBottomSheet<T>(
      context: c,
      useSafeArea: true,
      isScrollControlled: true,
      isDismissible: dismissible,
      enableDrag: dismissible,
      sheetAnimationStyle: MediaQuery.disableAnimationsOf(c)
          ? AnimationStyle.noAnimation
          : const AnimationStyle(duration: Duration(milliseconds: 240)),
      builder: (context) => SafeArea(
        top: false,
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            20,
            16,
            20,
            20 + MediaQuery.viewInsetsOf(context).bottom,
          ),
          child: child,
        ),
      ),
    );

class BookingScreen extends StatefulWidget {
  const BookingScreen({
    super.key,
    required this.repository,
    required this.scroll,
  });
  final BookingRepository repository;
  final ScrollController scroll;

  @override
  State<BookingScreen> createState() => _BookingScreenState();
}

class _BookingScreenState extends State<BookingScreen> {
  String section = '';
  int floor = 1;
  PlanRoom? selected;
  bool zoomed = false;

  FloorPlan? get plan =>
      section.isEmpty ? campusOverviews[floor] : campusPlans[(section, floor)];

  void selectPlan({String? newSection, int? newFloor}) {
    setState(() {
      section = newSection ?? section;
      floor = newFloor ?? floor;
      zoomed = false;
    });
  }

  Future<void> openRoom(PlanRoom room, {FloorPlan? source}) async {
    if (selected != null) return;
    final roomId = (source ?? plan!).roomId(room);
    setState(() => selected = room);
    final booked = await _sheet<bool>(
      context,
      _RoomDetails(repository: widget.repository, roomId: roomId),
      dismissible: false,
    );
    if (!mounted) return;
    setState(() => selected = null);
    if (booked == true) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(context.tr('Аудитория забронирована'))),
      );
    }
  }

  @override
  Widget build(BuildContext c) {
    final theme = Theme.of(c);
    final colors = theme.colorScheme;
    final dark = theme.brightness == Brightness.dark;
    final backdrop = Color(dark ? 0xff101e30 : 0xffeff5ff);
    final panel = Color(dark ? 0xff13243a : 0xfff9fbff);
    final border = Color(dark ? 0xff2b4563 : 0xffccd9ed);
    final accent = Color(dark ? 0xff8bb9ff : 0xff235fbc);
    final current = plan;
    final heading = section.isEmpty ? c.tr('Весь корпус') : section;
    return ScreenBody(
      scrollController: widget.scroll,
      scrollPhysics: zoomed ? const NeverScrollableScrollPhysics() : null,
      fillViewport: false,
      bottomPadding: 12,
      children: [
        Text(c.tr('Бронирование'), style: theme.textTheme.headlineMedium),
        Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.apartment_rounded, size: 19, color: accent),
                const SizedBox(width: 7),
                Text('EXPO', style: theme.textTheme.titleSmall),
                if (widget.repository.isDemo) ...[
                  const SizedBox(width: 8),
                  Text(
                    c.tr('Демо-режим'),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ],
              ],
            ),
            TextButton.icon(
              onPressed: () => Navigator.push(
                c,
                bookingRoute(
                  c,
                  MyBookingsScreen(repository: widget.repository),
                ),
              ),
              icon: const Icon(Icons.event_note_outlined, size: 18),
              label: Text(c.tr('Мои брони')),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          decoration: BoxDecoration(
            color: backdrop,
            border: Border.all(color: border),
            borderRadius: BorderRadius.circular(22),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              DecoratedBox(
                decoration: BoxDecoration(
                  color: panel,
                  border: Border(bottom: BorderSide(color: border)),
                ),
                child: Padding(
                  padding: const EdgeInsets.all(8),
                  child: SegmentedButton<String>(
                    showSelectedIcon: false,
                    style: _selectorStyle(dark),
                    segments: [
                      ButtonSegment(
                        value: '',
                        label: Tooltip(
                          message: c.tr('Весь корпус'),
                          child: const Icon(Icons.grid_view_rounded, size: 19),
                        ),
                      ),
                      const ButtonSegment(value: 'C1.1', label: Text('C1.1')),
                      const ButtonSegment(value: 'C1.2', label: Text('C1.2')),
                      const ButtonSegment(value: 'C1.3', label: Text('C1.3')),
                    ],
                    selected: {section},
                    onSelectionChanged: (value) =>
                        selectPlan(newSection: value.single),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 12, 14, 0),
                child: Row(
                  children: [
                    Icon(Icons.location_on_outlined, size: 18, color: accent),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(heading, style: theme.textTheme.titleSmall),
                    ),
                    Text(
                      '  ·  ${c.tr('Этаж')} $floor',
                      style: theme.textTheme.labelMedium?.copyWith(
                        color: colors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              SizedBox(
                height: (MediaQuery.sizeOf(c).height * .48).clamp(300.0, 540.0),
                child: current == null
                    ? Center(
                        child: Text(
                          c.tr('Для этого этажа план ещё не добавлен'),
                        ),
                      )
                    : _MapSurface(
                        plan: current,
                        selected: selected,
                        onFloor: (value) => selectPlan(newFloor: value),
                        onRoom: (room) => openRoom(room, source: current),
                        onZoom: (value) {
                          if (value != zoomed) setState(() => zoomed = value);
                        },
                        onExpand: () {
                          var active = floor;
                          showDialog<void>(
                            context: c,
                            useSafeArea: false,
                            builder: (dialogContext) => Dialog.fullscreen(
                              child: SafeArea(
                                child: StatefulBuilder(
                                  builder: (context, update) {
                                    final fullPlan = section.isEmpty
                                        ? campusOverviews[active]!
                                        : campusPlans[(section, active)]!;
                                    return _MapSurface(
                                      plan: fullPlan,
                                      selected: null,
                                      onRoom: (room) =>
                                          openRoom(room, source: fullPlan),
                                      onZoom: (_) {},
                                      onFloor: (value) {
                                        update(() => active = value);
                                        selectPlan(newFloor: value);
                                      },
                                      expanded: true,
                                      onExpand: () =>
                                          Navigator.pop(dialogContext),
                                    );
                                  },
                                ),
                              ),
                            ),
                          );
                        },
                      ),
              ),
              DecoratedBox(
                decoration: BoxDecoration(
                  color: panel,
                  border: Border(top: BorderSide(color: border)),
                ),
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 8, 12, 11),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Wrap(
                        spacing: 16,
                        runSpacing: 6,
                        children: [
                          for (final (label, state) in const [
                            (
                              'Можно бронировать',
                              RoomAvailability(RoomStatus.free),
                            ),
                            (
                              'Закрыто для брони',
                              RoomAvailability(RoomStatus.unavailable),
                            ),
                          ])
                            Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 12,
                                  height: 12,
                                  decoration: BoxDecoration(
                                    color: statusColor(colors, state),
                                    border: Border.all(color: border),
                                    borderRadius: BorderRadius.circular(3),
                                  ),
                                ),
                                const SizedBox(width: 5),
                                Text(
                                  c.tr(label),
                                  style: theme.textTheme.labelSmall,
                                ),
                              ],
                            ),
                        ],
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _MapSurface extends StatelessWidget {
  const _MapSurface({
    required this.plan,
    required this.selected,
    required this.onFloor,
    required this.onRoom,
    required this.onZoom,
    required this.onExpand,
    this.expanded = false,
  });
  final FloorPlan plan;
  final PlanRoom? selected;
  final ValueChanged<int> onFloor;
  final ValueChanged<PlanRoom> onRoom;
  final ValueChanged<bool> onZoom;
  final VoidCallback onExpand;
  final bool expanded;

  @override
  Widget build(BuildContext c) {
    final dark = Theme.of(c).brightness == Brightness.dark;
    final panel = Color(dark ? 0xff101c2c : 0xfff4f8ff);
    final edge = Color(dark ? 0xff385371 : 0xffbdcfe3);
    final map = FloorMap(
      key: ValueKey((plan.section, plan.floor)),
      plan: plan,
      availability: roomStates(plan),
      selection: selected,
      onSelect: onRoom,
      onZoomChanged: onZoom,
    );
    return ColoredBox(
      color: Color(dark ? 0xff122237 : 0xffedf4fc),
      child: Column(
        children: [
          if (expanded)
            Align(
              alignment: Alignment.centerLeft,
              child: Padding(
                padding: const EdgeInsets.all(12),
                child: Text(
                  '${plan.section.isEmpty ? c.tr("Весь корпус") : plan.section}  |  ${c.tr("Этаж")} ${plan.floor}',
                ),
              ),
            ),
          Expanded(
            child: Row(
              children: [
                Expanded(
                  child: AnimatedSwitcher(
                    duration: motionDuration(c, 220),
                    child: map,
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.only(right: 6),
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      IconButton(
                        tooltip: c.tr(
                          expanded ? 'Свернуть карту' : 'Развернуть карту',
                        ),
                        onPressed: onExpand,
                        icon: Icon(
                          expanded ? Icons.fullscreen_exit : Icons.fullscreen,
                        ),
                      ),
                      DecoratedBox(
                        decoration: BoxDecoration(
                          color: panel,
                          border: Border.all(color: edge),
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Column(
                          children: [
                            for (final floor in [3, 2, 1])
                              Semantics(
                                selected: floor == plan.floor,
                                child: TextButton(
                                  style: TextButton.styleFrom(
                                    minimumSize: const Size(36, 36),
                                    padding: EdgeInsets.zero,
                                    backgroundColor: floor == plan.floor
                                        ? const Color(0xff346de1)
                                        : null,
                                    foregroundColor: floor == plan.floor
                                        ? Colors.white
                                        : null,
                                  ),
                                  onPressed: () => onFloor(floor),
                                  child: Text('$floor'),
                                ),
                              ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          SizedBox(
            height: 40,
            child: ListView.separated(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.symmetric(horizontal: 10),
              itemCount: mapLandmarks.length,
              separatorBuilder: (_, index) => const SizedBox(width: 14),
              itemBuilder: (context, index) {
                final item = mapLandmarks[index];
                return Row(
                  children: [
                    DecoratedBox(
                      decoration: BoxDecoration(
                        color: item.$5.withValues(alpha: .18),
                        border: Border.all(
                          color: item.$5.withValues(alpha: .65),
                        ),
                        borderRadius: BorderRadius.circular(5),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.all(4),
                        child: Text(
                          item.$1,
                          style: Theme.of(c).textTheme.labelSmall,
                        ),
                      ),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      c.tr(item.$2),
                      style: Theme.of(c).textTheme.labelMedium,
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

ButtonStyle _selectorStyle(bool dark) => ButtonStyle(
  backgroundColor: WidgetStateProperty.resolveWith(
    (states) => states.contains(WidgetState.selected)
        ? Color(dark ? 0xff254a7d : 0xffd5e7ff)
        : Color(dark ? 0xff14263c : 0xfff1f6fe),
  ),
  foregroundColor: WidgetStateProperty.resolveWith(
    (states) => states.contains(WidgetState.selected)
        ? Color(dark ? 0xffe7f0ff : 0xff163d79)
        : Color(dark ? 0xffb0c4df : 0xff476181),
  ),
  textStyle: const WidgetStatePropertyAll(
    TextStyle(fontWeight: FontWeight.w700),
  ),
);

final _statesByPlan = <FloorPlan, Map<String, RoomAvailability>>{};

Map<String, RoomAvailability> roomStates(FloorPlan plan) =>
    _statesByPlan.putIfAbsent(
      plan,
      () => Map.unmodifiable({
        for (final room in plan.rooms)
          plan.roomId(room): RoomAvailability(
            canStudentsBook(plan.roomId(room))
                ? RoomStatus.free
                : RoomStatus.unavailable,
          ),
      }),
    );

class _TimePicker extends StatefulWidget {
  const _TimePicker({
    required this.selected,
    required this.repository,
    required this.roomId,
  });
  final BookingSlot? selected;
  final BookingRepository repository;
  final String roomId;

  @override
  State<_TimePicker> createState() => _TimePickerState();
}

class _TimePickerState extends State<_TimePicker> {
  final slots = BookingSlot.upcoming(DateTime.now());
  static DateTime dayOf(DateTime time) => DateUtils.dateOnly(time.toLocal());
  late final days = slots.map((slot) => dayOf(slot.start)).toSet().toList();
  late DateTime day = switch (widget.selected) {
    final slot? when days.contains(dayOf(slot.start)) => dayOf(slot.start),
    _ => days.first,
  };
  late Future<List<(BookingSlot, RoomAvailability)>> options = load();

  Future<List<(BookingSlot, RoomAvailability)>> load() => Future.wait([
    for (final slot in slots.where((slot) => dayOf(slot.start) == day))
      () async {
        final states = await widget.repository.availability([
          widget.roomId,
        ], slot);
        return (slot, states[widget.roomId] ?? unknownAvailability);
      }(),
  ]);

  @override
  Widget build(BuildContext c) => SizedBox(
    height: MediaQuery.sizeOf(c).height * .6,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(c.tr('Дата и время'), style: Theme.of(c).textTheme.titleLarge),
        Text(c.tr('Начало через 1–72 часа')),
        const SizedBox(height: 8),
        Wrap(
          spacing: 8,
          children: [
            for (final date in days)
              ChoiceChip(
                label: Text(_date(c, date)),
                selected: day == date,
                onSelected: (_) => setState(() {
                  day = date;
                  options = load();
                }),
              ),
          ],
        ),
        Expanded(
          child: FutureBuilder(
            future: options,
            builder: (context, snapshot) {
              if (snapshot.connectionState != ConnectionState.done) {
                return const Center(child: CircularProgressIndicator());
              }
              if (snapshot.hasError) {
                return Center(
                  child: TextButton(
                    onPressed: () => setState(() {
                      options = load();
                    }),
                    child: Text(c.tr('Не удалось загрузить данные. Повторить')),
                  ),
                );
              }
              final entries = snapshot.requireData;
              return ListView.builder(
                itemCount: entries.length,
                itemBuilder: (context, index) {
                  final (slot, availability) = entries[index];
                  final free = availability.status == RoomStatus.free;
                  final status =
                      (availability.reason ?? statusLabel(availability));
                  return ListTile(
                    title: Text(_range(c, slot)),
                    subtitle: free ? null : Text(c.tr(status)),
                    selected: slot.start == widget.selected?.start,
                    enabled: free,
                    onTap: free ? () => Navigator.pop(c, slot) : null,
                  );
                },
              );
            },
          ),
        ),
      ],
    ),
  );
}

class _RoomDetails extends StatefulWidget {
  const _RoomDetails({required this.repository, required this.roomId});
  final BookingRepository repository;
  final String roomId;

  @override
  State<_RoomDetails> createState() => _RoomDetailsState();
}

class _RoomDetailsState extends State<_RoomDetails> {
  late bool allowed = canStudentsBook(widget.roomId);
  BookingSlot? slot;
  bool busy = false;
  String? error;

  Future<void> chooseTime() async {
    final result = await _sheet<BookingSlot>(
      context,
      _TimePicker(
        selected: slot,
        repository: widget.repository,
        roomId: widget.roomId,
      ),
    );
    if (!mounted || result == null) return;
    setState(() {
      slot = result;
      error = null;
    });
  }

  Future<void> book() async {
    final requested = slot;
    if (busy || !allowed || requested == null) return;
    setState(() {
      busy = true;
      error = null;
    });
    try {
      await widget.repository.book(widget.roomId, requested);
      if (mounted) Navigator.pop(context, true);
    } on BookingConflict {
      if (!mounted) return;
      setState(() {
        slot = null;
        error = 'Аудитория уже занята';
      });
    } on BookingWindowClosed {
      if (!mounted) return;
      setState(() {
        slot = null;
        error = 'Выберите другое время';
      });
    } on RoomNotBookable {
      if (!mounted) return;
      setState(() {
        allowed = false;
        slot = null;
      });
    } catch (_) {
      if (mounted) setState(() => error = 'Не удалось забронировать аудиторию');
    } finally {
      if (mounted) setState(() => busy = false);
    }
  }

  @override
  Widget build(BuildContext c) {
    final selected = slot;
    final theme = Theme.of(c);
    return PopScope(
      canPop: !busy,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.roomId,
                    style: theme.textTheme.headlineMedium,
                  ),
                ),
                IconButton(
                  tooltip: MaterialLocalizations.of(c).closeButtonTooltip,
                  onPressed: busy ? null : () => Navigator.pop(c),
                  icon: const Icon(Icons.close),
                ),
              ],
            ),
            if (!allowed) ...[
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.lock_outline_rounded,
                    color: theme.colorScheme.onSurfaceVariant,
                    size: 20,
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(c.tr('Аудитория не для бронирования'))),
                ],
              ),
            ] else ...[
              const SizedBox(height: 12),
              OutlinedButton.icon(
                onPressed: busy ? null : chooseTime,
                icon: const Icon(Icons.calendar_today_outlined, size: 18),
                label: Text(
                  selected == null
                      ? c.tr('Выбрать дату и время')
                      : _when(c, selected),
                ),
              ),
              ErrorMessage(error),
              if (selected != null) ...[
                const SizedBox(height: 12),
                ActionButton(
                  text: c.tr('Забронировать'),
                  busy: busy,
                  onPressed: book,
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class MyBookingsScreen extends StatefulWidget {
  const MyBookingsScreen({super.key, required this.repository});
  final BookingRepository repository;

  @override
  State<MyBookingsScreen> createState() => _MyBookingsScreenState();
}

class _MyBookingsScreenState extends State<MyBookingsScreen> {
  late Future<List<RoomBooking>> bookings = widget.repository.myBookings();
  String? pending;
  String? error;

  Future<void> cancel(RoomBooking booking) async {
    if (pending != null) return;
    setState(() {
      pending = booking.id;
      error = null;
    });
    try {
      await widget.repository.cancel(booking.id);
      if (mounted) {
        setState(() {
          bookings = widget.repository.myBookings();
        });
      }
    } on BookingWindowClosed {
      if (mounted) setState(() => error = 'Бронь уже началась');
    } catch (_) {
      if (mounted) setState(() => error = 'Не удалось отменить бронь');
    } finally {
      if (mounted) setState(() => pending = null);
    }
  }

  @override
  Widget build(BuildContext c) => Scaffold(
    appBar: AppBar(title: Text(c.tr('Мои брони'))),
    body: SafeArea(
      child: FutureBuilder(
        future: bookings,
        builder: (context, snapshot) {
          if (!snapshot.hasData &&
              snapshot.connectionState != ConnectionState.done) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snapshot.hasError) {
            return Center(
              child: TextButton(
                onPressed: () => setState(() {
                  bookings = widget.repository.myBookings();
                }),
                child: Text(c.tr('Не удалось загрузить данные. Повторить')),
              ),
            );
          }
          return ListView(
            padding: const EdgeInsets.all(20),
            children: [
              ErrorMessage(error),
              if (snapshot.requireData.isEmpty) Text(c.tr('У вас нет броней')),
              for (final booking in snapshot.requireData)
                Card(
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          booking.roomId,
                          style: Theme.of(c).textTheme.titleMedium,
                        ),
                        Text(_when(c, booking.slot)),
                        if (booking.slot.start.isAfter(DateTime.now()))
                          TextButton(
                            onPressed: pending == null
                                ? () => cancel(booking)
                                : null,
                            child: Text(
                              c.tr(
                                pending == booking.id
                                    ? 'Загрузка'
                                    : 'Отменить бронь',
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                ),
            ],
          );
        },
      ),
    ),
  );
}
