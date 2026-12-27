import 'dart:math' as math;
import 'dart:ui';

part 'first_floor.dart';
part 'second_floor.dart';
part 'third_floor.dart';

class FloorPlan {
  FloorPlan.vector(
    this.section,
    this.floor,
    this.outline,
    this.rooms,
    this.commonAreas, {
    this.roomSections = const {},
    this.sectionLabels = const {},
    this.features = const [],
  });

  final String section;
  final int floor;
  final Path outline;
  final List<PlanRoom> rooms;
  final List<Path> commonAreas;
  final List<PlanFeature> features;
  final Map<PlanRoom, String> roomSections;
  final Map<String, Offset> sectionLabels;
  String roomId(PlanRoom room) =>
      '${roomSections[room] ?? section}.${room.number}';
  bool isStaffRoom(PlanRoom room) =>
      floor == 3 && (roomSections[room] ?? section) == 'C1.2';
  Path? get staffArea => floor == 3 && (section.isEmpty || section == 'C1.2')
      ? campusPlans[('C1.2', 3)]!.outline
      : null;
  late final Rect bounds = outline.getBounds();
}

class PlanRoom {
  PlanRoom(this.number, List<num> points)
    : path = polygon(points),
      label = _center(points),
      wallAngle = _longWall(points);

  final String number;
  final Path path;
  final Offset label;
  final double wallAngle;
  static double _longWall(List<num> points) {
    double longest = 0, angle = 0;
    for (var i = 0; i < points.length; i += 2) {
      final next = (i + 2) % points.length;
      final dx = (points[next] - points[i]).toDouble();
      final dy = (points[next + 1] - points[i + 1]).toDouble();
      if (dx * dx + dy * dy > longest) {
        longest = dx * dx + dy * dy;
        angle = math.atan2(dy, dx);
      }
    }
    if (angle > math.pi / 2) angle -= math.pi;
    if (angle < -math.pi / 2) angle += math.pi;
    return angle;
  }

  late final (double, double) labelLayout = _layoutLabel();
  (double, double) _layoutLabel() {
    final horizontal = _fitLabel(0);
    final alongWall = _fitLabel(wallAngle);
    final bounds = path.getBounds();
    final narrow = bounds.height > bounds.width * 1.22;
    if ((narrow && alongWall >= horizontal) || alongWall > horizontal * 1.10) {
      return (wallAngle, alongWall);
    }
    // The short rooms on the outside of either wing read along the facade.
    if (bounds.width > bounds.height &&
        wallAngle.abs() < .58 &&
        horizontal < .94 &&
        alongWall >= horizontal * .96) {
      return (wallAngle, alongWall);
    }
    return (0, horizontal);
  }

  double get labelWidth => number.length * 5.4;
  static const labelHeight = 10.0;

  double _fitLabel(double angle) {
    final axis = Offset(math.cos(angle), math.sin(angle));
    final normal = Offset(-axis.dy, axis.dx);
    final width = labelWidth;
    const height = labelHeight;
    var low = 0.0;
    var high = 1.0;
    for (var i = 0; i < 8; i++) {
      final scale = (low + high) / 2;
      final x = axis * (width * scale / 2 + .5);
      final y = normal * (height * scale / 2 + .5);
      final outside = Path.combine(
        PathOperation.difference,
        Path()..addPolygon([
          label - x - y,
          label + x - y,
          label + x + y,
          label - x + y,
        ], true),
        path,
      );
      if (outside.getBounds().isEmpty) {
        low = scale;
      } else {
        high = scale;
      }
    }
    return low;
  }

  static Offset _center(List<num> points) {
    var twiceArea = 0.0;
    var weighted = Offset.zero;
    var mean = Offset.zero;
    for (var i = 0; i < points.length; i += 2) {
      final j = (i + 2) % points.length;
      final a = Offset(points[i].toDouble(), points[i + 1].toDouble());
      final b = Offset(points[j].toDouble(), points[j + 1].toDouble());
      final cross = a.dx * b.dy - b.dx * a.dy;
      weighted += (a + b) * cross;
      twiceArea += cross;
      mean += a;
    }
    final candidate = twiceArea.abs() > .001
        ? weighted / (3 * twiceArea)
        : mean / (points.length / 2);
    return candidate;
  }
}

Path polygon(List<num> points) => Path()
  ..addPolygon([
    for (var i = 0; i < points.length; i += 2)
      Offset(points[i].toDouble(), points[i + 1].toDouble()),
  ], true);

PlanRoom _r(String number, List<num> points) => PlanRoom(number, points);

enum _AreaKind { room, stairs, open, sport }

class PlanFeature {
  PlanFeature._(this.path, this.name, this.anchor, this._kind);
  final Path path;
  final String? name;
  final Offset anchor;
  final _AreaKind _kind;

  // Find the span of the room at the caption, rather than using the outer
  // bounding rectangle (which includes space outside a sloping wall).
  double fitCaption(Size text) {
    var low = 0.0;
    var high = 1.0;
    for (var i = 0; i < 8; i++) {
      final scale = (low + high) / 2;
      final box = Rect.fromCenter(
        center: anchor,
        width: text.width * scale + 1.5,
        height: text.height * scale + 1.5,
      );
      if (path.contains(box.topLeft) &&
          path.contains(box.topRight) &&
          path.contains(box.bottomLeft) &&
          path.contains(box.bottomRight)) {
        low = scale;
      } else {
        high = scale;
      }
    }
    return low;
  }

  Color color(bool dark) => switch (_kind) {
    _AreaKind.room => Color(dark ? 0xff203951 : 0xffdce7f6),
    _AreaKind.stairs => Color(dark ? 0xff2b515b : 0xffbfdcdb),
    _AreaKind.open => Color(dark ? 0xff122437 : 0xfff2f7fe),
    _AreaKind.sport => Color(dark ? 0xff234754 : 0xffc1dedb),
  };
}

PlanFeature _space(
  List<num> points, {
  String? name,
  Offset? label,
  _AreaKind kind = _AreaKind.room,
}) {
  final path = polygon(points);
  return PlanFeature._(path, name, label ?? path.getBounds().center, kind);
}

FloorPlan _wing(
  String section,
  int floor,
  List<num> outline,
  List<PlanRoom> rooms,
  List<PlanFeature> features,
) => FloorPlan.vector(
  section,
  floor,
  polygon(outline),
  List.unmodifiable(rooms),
  const [],
  features: List.unmodifiable(features),
);

List<num> _coords(Iterable<Offset> points) => [
  for (final p in points) ...[p.dx, p.dy],
];

Iterable<PlanRoom> _officeColumn(
  List<num> quad,
  List<String> numbers, {
  List<double>? stops,
}) sync* {
  final corners = [
    for (var i = 0; i < 8; i += 2)
      Offset(quad[i].toDouble(), quad[i + 1].toDouble()),
  ];
  for (var row = 0; row < numbers.length; row++) {
    final top = stops?[row] ?? row / numbers.length;
    final bottom = stops?[row + 1] ?? (row + 1) / numbers.length;
    yield _r(
      numbers[row],
      _coords([
        Offset.lerp(corners[0], corners[3], top)!,
        Offset.lerp(corners[1], corners[2], top)!,
        Offset.lerp(corners[1], corners[2], bottom)!,
        Offset.lerp(corners[0], corners[3], bottom)!,
      ]),
    );
  }
}

final campusPlans = <(String, int), FloorPlan>{
  for (final plan in [
    ..._firstFloorPlans,
    ..._secondFloorPlans(),
    ..._thirdFloorPlans,
  ])
    (plan.section, plan.floor): plan,
};

final campusOverviews = <int, FloorPlan>{
  for (final floor in campusPlans.values.map((plan) => plan.floor).toSet())
    floor: _overview(floor),
};

FloorPlan _overview(int floor) {
  final plans = campusPlans.values.where((plan) => plan.floor == floor);
  final outline = floor == 2
      ? _secondFloorOutline
      : plans.fold(
          Path(),
          (path, plan) => path..addPath(plan.outline, Offset.zero),
        );
  return FloorPlan.vector(
    '',
    floor,
    outline,
    [for (final plan in plans) ...plan.rooms],
    floor == 2
        ? _secondFloorShared
        : [for (final plan in plans) ...plan.commonAreas],
    features: [for (final plan in plans) ...plan.features],
    roomSections: {
      for (final plan in plans)
        for (final room in plan.rooms) room: plan.section,
    },
    sectionLabels: {
      for (final plan in plans)
        plan.section: plan.bounds.topCenter - const Offset(0, 9),
    },
  );
}

Iterable<FloorPlan> _secondFloorPlans() sync* {
  const sections = {
    'C1.1': [0, 0, 117, 0, 117, 72, 130, 170, 0, 170],
    'C1.2': [117, 0, 234, 0, 234, 72, 220, 170, 130, 170, 117, 72],
    'C1.3': [234, 0, 356, 0, 356, 170, 220, 170, 234, 72],
  };
  for (final entry in sections.entries) {
    final rooms = _secondFloorRooms[entry.key]!;
    var outline = Path.combine(
      PathOperation.intersect,
      _secondFloorOutline,
      polygon(entry.value),
    );
    // Keep boundary rooms fully inside their own section.
    for (final room in rooms) {
      outline = Path.combine(PathOperation.union, outline, room.path);
    }
    yield FloorPlan.vector(
      entry.key,
      2,
      outline,
      List.unmodifiable(rooms),
      _secondFloorShared,
    );
  }
}
