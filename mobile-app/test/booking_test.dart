import 'package:aitu_booking/booking/booking_policy.dart';
import 'package:aitu_booking/booking/booking_repository.dart';
import 'package:aitu_booking/booking/booking_screen.dart';
import 'package:aitu_booking/booking/floor_map.dart';
import 'package:aitu_booking/booking/floor_plans.dart';
import 'package:aitu_booking/l10n/app_localizations.dart';
import 'package:aitu_booking/ui/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> tap(WidgetTester tester, Finder item) async {
  await tester.ensureVisible(item);
  await tester.tap(item);
  await tester.pumpAndSettle();
}

Future<void> showBooking(
  WidgetTester tester,
  BookingRepository repository, {
  Brightness brightness = Brightness.light,
}) async {
  await tester.pumpWidget(
    MaterialApp(
      locale: const Locale('en'),
      localizationsDelegates: const [AppLocalizations.delegate],
      theme: bookingTheme(brightness),
      home: BookingScreen(repository: repository, scroll: ScrollController()),
    ),
  );
  await tester.pumpAndSettle();
}

Offset roomPosition(WidgetTester tester, String number) {
  final map = tester.widget<FloorMap>(find.byType(FloorMap));
  final finder = find.byKey(const ValueKey('booking-map'));
  final size = tester.getSize(finder);
  final bounds = map.plan.bounds;
  final scale = ((size.width - 24) / bounds.width).clamp(
    0.01,
    (size.height - 16) / bounds.height,
  );
  final origin =
      Offset(
        (size.width - bounds.width * scale) / 2,
        (size.height - bounds.height * scale) / 2,
      ) -
      bounds.topLeft * scale;
  final room = map.plan.rooms.singleWhere((room) => room.number == number);
  final controller = tester
      .widget<InteractiveViewer>(finder)
      .transformationController!;
  final position = MatrixUtils.transformPoint(
    controller.value,
    origin + room.label * scale,
  );
  return tester.getTopLeft(finder) + position;
}

Future<void> tapRoom(WidgetTester tester, String number) async {
  await tester.ensureVisible(find.byKey(const ValueKey('booking-map')));
  await tester.pumpAndSettle();
  await tester.tapAt(roomPosition(tester, number));
  await tester.pumpAndSettle();
}

class ConflictRepository extends FakeBookingRepository {
  RoomBooking? competingBooking;

  @override
  Future<RoomBooking> book(String roomId, BookingSlot slot) async {
    competingBooking = RoomBooking('competing', roomId, slot);
    throw const BookingConflict();
  }

  @override
  Future<Map<String, RoomAvailability>> availability(
    Iterable<String> roomIds,
    BookingSlot slot,
  ) async => {
    ...await super.availability(roomIds, slot),
    if (competingBooking case final booking?
        when roomIds.contains(booking.roomId) && booking.slot.overlaps(slot))
      booking.roomId: const RoomAvailability(RoomStatus.occupied),
  };
}

void main() {
  test(
    'Booking window, overlap, and cancellation use absolute times',
    () async {
      final now = DateTime.parse('2026-12-21T12:00:00+05:00');
      final repository = FakeBookingRepository(clock: () => now);
      final first = BookingSlot(now.add(const Duration(hours: 1)));
      expect(first.start.isUtc, isTrue);
      expect(
        BookingSlot(now.add(const Duration(minutes: 59))).canBookAt(now),
        isFalse,
      );
      expect(first.canBookAt(now), isTrue);
      expect(
        BookingSlot(now.add(const Duration(hours: 72))).canBookAt(now),
        isTrue,
      );
      expect(
        BookingSlot(now.add(const Duration(hours: 72, minutes: 1)))
            .canBookAt(now),
        isFalse,
      );
      final a = repository.book('C1.2.237L', first);
      final b = repository.book(
        'C1.2.237L',
        BookingSlot(first.start.add(const Duration(minutes: 30))),
      );
      await expectLater(b, throwsA(isA<BookingConflict>()));
      final booking = await a;
      expect(await repository.myBookings(), [booking]);
      await repository.cancel(booking.id);
      expect(await repository.myBookings(), isEmpty);
      expect(
        (await repository.availability([
          booking.roomId,
        ], first))[booking.roomId]?.status,
        RoomStatus.free,
      );
    },
  );

  test('EXPO labels retain office numbers, suffixes and wing identities', () {
    Set<String> numbers(String wing, int floor) =>
        campusPlans[(wing, floor)]!.rooms.map((room) => room.number).toSet();
    expect(
      numbers('C1.2', 3),
      containsAll([
        for (var n = 323; n <= 332; n++) '$n',
        for (var n = 362; n <= 371; n++) '$n',
      ]),
    );
    expect(
      numbers('C1.1', 3),
      containsAll(['346P', '347P', '348K', '349P', '361K', '365P', '366P']),
    );
    expect(numbers('C1.3', 3), contains('331P'));
    expect(numbers('C1.2', 3), contains('338'));
    expect(canStudentsBook('C1.2.338'), isFalse);
    final central = campusPlans[('C1.2', 1)]!;
    final coworking = central.features.singleWhere(
      (feature) => feature.name == 'Коворкинг',
    );
    expect(
      coworking.path.getBounds().width,
      greaterThan(central.bounds.width * .8),
    );
    expect(
      central.rooms.any((room) => coworking.path.contains(room.label)),
      isFalse,
    );
    for (final wing in ['C1.1', 'C1.3']) {
      expect(numbers(wing, 1), contains('168'));
      expect(canStudentsBook('$wing.168'), isFalse);
    }
    final tall = campusPlans[('C1.2', 1)]!.rooms.singleWhere(
      (room) => room.number == '129',
    );
    expect(tall.labelLayout.$1, isNegative);
  });

  test('Reference plan coordinates select the intended room or passage', () {
    final targets = {
      (1, Offset(220, 134)): 'C1.1.141',
      (1, Offset(220, 154)): 'C1.1.142',
      (1, Offset(264, 237)): 'C1.2.121K',
      (1, Offset(417, 201)): 'C1.3.187',
      (1, Offset(316, 162)): null,
      (3, Offset(1449, 105)): 'C1.2.344',
      (3, Offset(1478, 105)): 'C1.2.346',
      (3, Offset(1472, 165)): null,
      (3, Offset(1583, 159)): 'C1.3.328',
      (3, Offset(1670, 179)): 'C1.3.370L',
      (3, Offset(1568, 172)): null,
    };
    for (final entry in targets.entries) {
      final (floor, point) = entry.key;
      final plan = campusOverviews[floor]!;
      final hits = plan.rooms.where((room) => room.path.contains(point));
      expect(
        hits.map(plan.roomId),
        entry.value == null ? isEmpty : [entry.value],
        reason: 'Floor $floor at $point',
      );
    }
  });

  test('Redrawn floors retain all rooms on the correct wings', () {
    for (final floor in [1, 3]) {
      final overview = campusOverviews[floor]!;
      final ids = <String>{};
      for (final room in overview.rooms) {
        final id = overview.roomId(room);
        expect(ids.add(id), isTrue, reason: id);
        expect(overview.outline.contains(room.label), isTrue, reason: id);
        expect(room.path.contains(room.label), isTrue, reason: id);
        expect(
          overview.rooms.firstWhere((other) => other.path.contains(room.label)),
          same(room),
          reason: id,
        );
      }
    }
    for (final room in campusPlans[('C1.1', 1)]!.rooms) {
      expect(canStudentsBook('C1.1.${room.number}'), isFalse);
    }
    for (final room in campusPlans[('C1.2', 3)]!.rooms) {
      expect(canStudentsBook('C1.2.${room.number}'), isFalse);
    }
  });

  test('EXPO admission rules cover every section and floor', () async {
    const cases = {
      'C1.1.143': false,
      'C1.2.121K': true,
      'C1.2.122K': true,
      'C1.2.123K': true,
      'C1.2.124K': true,
      'C1.2.129': false,
      'C1.3.126': false,
      'C1.1.221P': false,
      'C1.1.222P': true,
      'C1.1.229P': false,
      'C1.1.230P': false,
      'C1.1.246': false,
      'C1.1.248': false,
      'C1.1.250': false,
      'C1.1.260P': true,
      'C1.1.261': false,
      'C1.1.273': false,
      'C1.2.246': true,
      'C1.2.252K': true,
      'C1.2.254': false,
      'C1.2.255': false,
      'C1.3.248P': true,
      'C1.3.249K': false,
      'C1.3.263P': false,
      'C1.3.264L': true,
      'C1.1.318K': true,
      'C1.1.320': false,
      'C1.1.338': false,
      'C1.1.342P': false,
      'C1.1.343P': true,
      'C1.2.335': false,
      'C1.3.328': true,
      'C1.3.337': false,
      'C1.3.361': true,
      'C1.9.999': false,
    };
    final now = DateTime.utc(2026, 12, 21, 12);
    final slot = BookingSlot(now.add(const Duration(hours: 2)));
    final repo = FakeBookingRepository(clock: () => now);
    final availability = await repo.availability(cases.keys, slot);
    for (final entry in cases.entries) {
      expect(canStudentsBook(entry.key), entry.value, reason: entry.key);
      expect(
        availability[entry.key]?.status == RoomStatus.unavailable,
        !entry.value,
        reason: entry.key,
      );
      if (!entry.value) {
        await expectLater(
          repo.book(entry.key, slot),
          throwsA(isA<RoomNotBookable>()),
        );
      }
    }
    expect(await repo.myBookings(), isEmpty);
  });

  testWidgets('Overview opens the correct section and blocks closed rooms', (
    tester,
  ) async {
    await showBooking(tester, FakeBookingRepository());
    expect(
      tester.widget<FloorMap>(find.byType(FloorMap)).plan.rooms.length,
      115,
    );
    await tapRoom(tester, '254');
    expect(find.text('C1.2.254'), findsOneWidget);
    expect(find.text('This room is not open for booking'), findsOneWidget);
    expect(find.text('Choose date and time'), findsNothing);
    expect(find.text('Book'), findsNothing);
  });

  testWidgets(
    'Changes floor and section, selects correct adjacent rooms after zoom and pan',
    (tester) async {
      await tester.binding.setSurfaceSize(const Size(340, 690));
      addTearDown(() => tester.binding.setSurfaceSize(null));
      await showBooking(
        tester,
        FakeBookingRepository(),
        brightness: Brightness.dark,
      );
      await tap(tester, find.text('C1.3'));
      await tap(tester, find.text('3'));
      expect(
        tester.widget<FloorMap>(find.byType(FloorMap)).plan,
        campusPlans[('C1.3', 3)],
      );
      await tap(tester, find.text('C1.2'));
      await tap(tester, find.text('2'));
      await tap(tester, find.byTooltip('Zoom in'));
      final map = find.byKey(const ValueKey('booking-map'));
      final transform = tester
          .widget<InteractiveViewer>(map)
          .transformationController!;
      expect(transform.value.getMaxScaleOnAxis(), greaterThan(1));
      final before = transform.value.getTranslation().x;
      final drag = await tester.startGesture(tester.getCenter(map));
      await drag.moveBy(const Offset(-22, 0));
      await tester.pump(const Duration(milliseconds: 20));
      await drag.moveBy(const Offset(-16, 0));
      await tester.pump(const Duration(milliseconds: 20));
      await drag.moveBy(const Offset(-12, 0));
      await tester.pump(const Duration(milliseconds: 160));
      await drag.up();
      await tester.pumpAndSettle();
      expect(transform.value.getTranslation().x, isNot(before));
      for (final number in ['248L', '250L']) {
        await tapRoom(tester, number);
        expect(find.text('C1.2.$number'), findsOneWidget);
        await tap(tester, find.byTooltip('Close'));
      }
      await tap(tester, find.byTooltip('Reset zoom'));
      expect(transform.value.getMaxScaleOnAxis(), 1);

      final center = tester.getCenter(map);
      final left = await tester.startGesture(center - const Offset(30, 0));
      final right = await tester.startGesture(center + const Offset(30, 0));
      await left.moveBy(const Offset(-24, 0));
      await right.moveBy(const Offset(24, 0));
      await tester.pump();
      await left.moveBy(const Offset(-12, 0));
      await right.moveBy(const Offset(12, 0));
      await tester.pump();
      await left.up();
      await right.up();
      await tester.pumpAndSettle();
      expect(transform.value.getMaxScaleOnAxis(), greaterThan(1));
      final beforeVertical = transform.value.getTranslation().y;
      final vertical = await tester.startGesture(center);
      for (var i = 0; i < 4; i++) {
        await vertical.moveBy(const Offset(0, 16));
        await tester.pump(const Duration(milliseconds: 30));
      }
      await tester.pump(const Duration(milliseconds: 160));
      await vertical.up();
      await tester.pumpAndSettle();
      expect(transform.value.getTranslation().y, isNot(beforeVertical));
    },
  );

  testWidgets('Books a slot on another date, then cancels from My bookings', (
    tester,
  ) async {
    final repo = FakeBookingRepository();
    await showBooking(tester, repo);
    expect(find.text('Choose date and time'), findsNothing);
    await tap(tester, find.text('C1.2'));
    await tapRoom(tester, '237L');
    expect(find.text('Book'), findsNothing);
    await tap(tester, find.text('Choose date and time'));
    await tap(tester, find.byType(ChoiceChip).at(1));
    await tap(tester, find.byType(ListTile).first);
    await tap(tester, find.text('Book'));
    expect(
      (await repo.myBookings()).single.slot.start.toLocal().day,
      isNot(BookingSlot.upcoming(DateTime.now()).first.start.toLocal().day),
    );
    await tap(tester, find.text('My bookings'));
    expect(find.text('C1.2.237L'), findsOneWidget);
    await tap(tester, find.text('Cancel booking'));
    expect(find.text('You have no bookings'), findsOneWidget);
    expect(await repo.myBookings(), isEmpty);
  });

  testWidgets('Conflict is displayed and does not add a booking', (
    tester,
  ) async {
    final repo = ConflictRepository();
    await showBooking(tester, repo);
    await tap(tester, find.text('C1.2'));
    await tapRoom(tester, '237L');
    await tap(tester, find.text('Choose date and time'));
    await tap(tester, find.byType(ListTile).first);
    await tap(tester, find.text('Book'));
    expect(find.text('This room is already booked'), findsOneWidget);
    expect(find.text('Book'), findsNothing);
    expect(await repo.myBookings(), isEmpty);
    await tap(tester, find.text('Choose date and time'));
    expect(
      tester.widget<ListTile>(find.byType(ListTile).first).enabled,
      isFalse,
    );
  });
}
