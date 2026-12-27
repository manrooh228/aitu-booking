import 'package:flutter/foundation.dart';

import 'booking_policy.dart';

class BookingSlot {
  BookingSlot(DateTime start)
    : start = start.toUtc(),
      end = start.toUtc().add(const Duration(hours: 1));

  final DateTime start;
  final DateTime end;

  bool overlaps(BookingSlot other) =>
      start.isBefore(other.end) && other.start.isBefore(end);

  bool canBookAt(DateTime now) {
    final lead = start.difference(now);
    return lead >= const Duration(hours: 1) &&
        lead <= const Duration(hours: 72);
  }

  static List<BookingSlot> upcoming(DateTime now) {
    final local = now.toLocal();
    final hour = DateTime(
      local.year,
      local.month,
      local.day,
      local.hour,
    ).toUtc();
    return [
      for (var i = 1; i <= 72; i++)
        if (BookingSlot(hour.add(Duration(hours: i))).canBookAt(now))
          BookingSlot(hour.add(Duration(hours: i))),
    ];
  }
}

enum RoomStatus { free, occupied, unavailable }

class RoomAvailability {
  const RoomAvailability(this.status, {this.reason, this.mine = false});
  final RoomStatus status;
  final String? reason;
  final bool mine;
}

class RoomBooking {
  const RoomBooking(this.id, this.roomId, this.slot);
  final String id;
  final String roomId;
  final BookingSlot slot;
}

class BookingConflict implements Exception {
  const BookingConflict();
}

class RoomNotBookable implements Exception {
  const RoomNotBookable();
}

class BookingWindowClosed implements Exception {
  const BookingWindowClosed();
}

abstract class BookingRepository extends ChangeNotifier {
  bool get isDemo;
  Future<Map<String, RoomAvailability>> availability(
    Iterable<String> roomIds,
    BookingSlot slot,
  );
  Future<RoomBooking> book(String roomId, BookingSlot slot);
  Future<List<RoomBooking>> myBookings();
  Future<void> cancel(String id);
}

class FakeBookingRepository extends BookingRepository {
  FakeBookingRepository({DateTime Function()? clock})
    : _now = clock ?? DateTime.now,
      _demoSlot = BookingSlot.upcoming((clock ?? DateTime.now)()).first;

  final DateTime Function() _now;
  final BookingSlot _demoSlot;
  final _bookings = <RoomBooking>[];
  var _nextId = 0;

  @override
  bool get isDemo => true;

  RoomAvailability _availability(String roomId, BookingSlot slot) {
    if (!canStudentsBook(roomId)) {
      return const RoomAvailability(
        RoomStatus.unavailable,
        reason: 'Аудитория не для бронирования',
      );
    }
    if (!slot.canBookAt(_now())) {
      return const RoomAvailability(RoomStatus.unavailable);
    }
    if (_bookings.any((b) => b.roomId == roomId && b.slot.overlaps(slot))) {
      return const RoomAvailability(RoomStatus.occupied, mine: true);
    }
    if (const {'C1.2.233L', 'C1.1.252L', 'C1.3.235L'}.contains(roomId) &&
        slot.overlaps(_demoSlot)) {
      return const RoomAvailability(RoomStatus.occupied, reason: 'Занятие');
    }
    return const RoomAvailability(RoomStatus.free);
  }

  @override
  Future<Map<String, RoomAvailability>> availability(
    Iterable<String> roomIds,
    BookingSlot slot,
  ) async => {for (final id in roomIds) id: _availability(id, slot)};

  @override
  Future<RoomBooking> book(String roomId, BookingSlot slot) async {
    // Validate and insert within one synchronous section; concurrent callers
    // see the first successful insertion before attempting their own.
    if (!canStudentsBook(roomId)) throw const RoomNotBookable();
    if (!slot.canBookAt(_now())) throw const BookingWindowClosed();
    if (_availability(roomId, slot).status != RoomStatus.free) {
      throw const BookingConflict();
    }
    final booking = RoomBooking('${++_nextId}', roomId, slot);
    _bookings.add(booking);
    notifyListeners();
    return booking;
  }

  @override
  Future<List<RoomBooking>> myBookings() async => List.unmodifiable(
    [..._bookings]..sort((a, b) => a.slot.start.compareTo(b.slot.start)),
  );

  @override
  Future<void> cancel(String id) async {
    final index = _bookings.indexWhere((b) => b.id == id);
    if (index < 0) return;
    if (!_bookings[index].slot.start.isAfter(_now())) {
      throw const BookingWindowClosed();
    }
    _bookings.removeAt(index);
    notifyListeners();
  }
}
