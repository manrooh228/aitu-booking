import 'floor_plans.dart';

final _roomFloors = <String, int>{
  for (final plan in campusPlans.values)
    for (final room in plan.rooms) plan.roomId(room): plan.floor,
};

/// Student booking restrictions for the EXPO campus.
bool canStudentsBook(String roomId) {
  final floor = _roomFloors[roomId];
  if (floor == null) return false;
  final section = roomId.substring(0, 4);
  final room = roomId.substring(5);
  final number = int.parse(room.substring(0, 3));
  return switch ((section, floor)) {
    ('C1.2', 1) => const {'121K', '122K', '123K', '124K'}.contains(room),
    (_, 1) => false,
    ('C1.1', 2) =>
      (number < 261 || number > 273) &&
          room != '221P' &&
          !const {229, 230, 246, 248, 250}.contains(number),
    ('C1.2', 2) => number != 254 && number != 255,
    ('C1.3', 2) => number < 249 || number > 263,
    ('C1.1', 3) => (number < 320 || number > 338) && number != 342,
    ('C1.2', 3) => false,
    ('C1.3', 3) => number < 337 || number > 360,
    _ => false,
  };
}
