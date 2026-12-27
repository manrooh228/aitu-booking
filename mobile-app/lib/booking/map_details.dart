part of 'floor_map.dart';

const mapLandmarks = [
  ('01', 'Библиотека', 'C1.1', Offset(109, 155), Color(0xff70c8ff)),
  ('02', 'Столовая', 'C1.3', Offset(509, 201), Color(0xffe8bd78)),
  ('03', 'Спортзал', 'C1.3', Offset(441, 191), Color(0xff66d6c7)),
  ('04', 'Atameken', 'C1.2', Offset(269, 111), Color(0xffae99f0)),
  ('05', 'Актовый зал', 'C1.1', Offset(174, 201), Color(0xff9fbbf8)),
];

Color? landmarkFill(String? name, bool dark) {
  for (final item in mapLandmarks) {
    if (item.$2 == name) {
      return Color.lerp(
        dark ? const Color(0xff213852) : const Color(0xffeff6ff),
        item.$5,
        dark ? .36 : .52,
      );
    }
  }
  return null;
}

void paintMapDetails(
  Canvas canvas,
  FloorPlan plan,
  bool dark,
  String Function(String) tr,
) {
  final ink = Color(dark ? 0xffd8e9ff : 0xff213f65);
  final panel = Color(dark ? 0xff182d48 : 0xffe6effb);
  final pen = Paint();
  bool visible(String section) =>
      plan.section.isEmpty || plan.section == section;

  void caption(
    String text,
    Offset center,
    double size, {
    Color? color,
    bool chip = false,
  }) {
    final painter = TextPainter(
      text: TextSpan(
        text: text,
        style: TextStyle(
          fontSize: size,
          height: 1.05,
          fontWeight: FontWeight.w500,
          color: color ?? ink,
        ),
      ),
      textAlign: TextAlign.center,
      textDirection: TextDirection.ltr,
    )..layout();
    if (chip) {
      final rect = Rect.fromCenter(
        center: center,
        width: painter.width + 4,
        height: painter.height + 2,
      );
      canvas.drawRRect(
        RRect.fromRectAndRadius(rect, const Radius.circular(1.5)),
        pen..color = panel,
      );
    }
    painter.paint(
      canvas,
      center - Offset(painter.width / 2, painter.height / 2),
    );
    painter.dispose();
  }

  void pictogram(IconData icon, Offset point, double size) {
    final rect = Rect.fromCenter(
      center: point,
      width: size + 1,
      height: size + 1,
    );
    canvas.drawRRect(
      RRect.fromRectAndRadius(rect, const Radius.circular(.8)),
      pen..color = const Color(0xff83acd5),
    );
    final painter = TextPainter(
      text: TextSpan(
        text: String.fromCharCode(icon.codePoint),
        style: TextStyle(
          fontFamily: icon.fontFamily,
          package: icon.fontPackage,
          fontSize: size,
          color: const Color(0xffffffff),
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    painter.paint(
      canvas,
      point - Offset(painter.width / 2, painter.height / 2),
    );
    painter.dispose();
  }

  if (plan.floor == 1) {
    if (visible('C1.3')) {
      // Draw the court in its own axes so its lines follow the sports wing.
      canvas.save();
      canvas.translate(458, 226);
      canvas.rotate(.28);
      final field = Rect.fromCenter(center: Offset.zero, width: 27, height: 55);
      final stripe = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = .55
        ..color = ink.withValues(alpha: .42);
      canvas.drawRect(field, stripe);
      canvas.drawLine(field.centerLeft, field.centerRight, stripe);
      canvas.drawCircle(Offset.zero, 5, stripe);
      canvas.drawArc(
        Rect.fromCircle(center: field.topCenter, radius: 8),
        0,
        math.pi,
        false,
        stripe,
      );
      canvas.drawArc(
        Rect.fromCircle(center: field.bottomCenter, radius: 8),
        math.pi,
        math.pi,
        false,
        stripe,
      );
      canvas.restore();
    }
    for (final entry in mapLandmarks) {
      if (!visible(entry.$3)) continue;
      canvas.drawCircle(
        entry.$4,
        6,
        pen..color = entry.$5.withValues(alpha: .4),
      );
      canvas.drawCircle(entry.$4, 4.6, pen..color = panel);
      canvas.drawCircle(entry.$4, 3.9, pen..color = entry.$5);
      caption(entry.$1, entry.$4, 3.7, color: const Color(0xff102033));
    }
    if (visible('C1.2')) {
      caption('Atameken', const Offset(269, 120), 5);
      caption('COWORKING', const Offset(317, 110), 9);
      caption('ATRIUM', const Offset(317, 199), 7.4);
      caption('Sheker Coffee', const Offset(253, 165), 3.8, chip: true);
      caption('Lake Coffee', const Offset(322, 216), 3.8, chip: true);
    }
  }
  if (plan.floor == 2 && visible('C1.1')) {
    caption(tr('Актовый зал'), const Offset(80, 109), 4.3);
  }
  if (plan.floor == 3 && visible('C1.1')) {
    caption('OPEN\nSPACE', const Offset(1320, 219), 6.2);
  }

  // Landmarks are anchored in the same reference frame as the room polygons.
  for (final item in const [
    ('C1.1', Offset(142, 171), Icons.man),
    ('C1.1', Offset(163, 161), Icons.elevator),
    ('C1.1', Offset(178, 162), Icons.woman),
    ('C1.1', Offset(231, 233), Icons.stairs),
    ('C1.2', Offset(295, 145), Icons.woman),
    ('C1.2', Offset(308, 142), Icons.elevator),
    ('C1.2', Offset(333, 145), Icons.man),
    ('C1.3', Offset(454, 162), Icons.woman),
    ('C1.3', Offset(471, 160), Icons.elevator),
    ('C1.3', Offset(491, 171), Icons.man),
  ]) {
    if (!visible(item.$1) || (item.$1 == 'C1.2' && plan.floor == 3)) continue;
    final point = switch (plan.floor) {
      1 => item.$2,
      2 => (item.$2 - const Offset(57, 92)) * .677 + const Offset(0, 15),
      _ => item.$2 + const Offset(1149, 0),
    };
    // Keep amenities off selectable room labels.
    if (plan.outline.contains(point) &&
        !plan.rooms.any((r) => r.path.contains(point))) {
      pictogram(item.$3, point, plan.floor == 2 ? 4 : 6);
    }
  }

  final path = plan.staffArea;
  if (path == null) return;
  final b = path.getBounds();
  canvas.save();
  canvas.clipPath(path);
  canvas.drawPath(path, pen..color = panel);
  final line = Paint()
    ..color = ink.withValues(alpha: .12)
    ..strokeWidth = .28;
  for (var x = b.left - b.height; x < b.right; x += 6) {
    canvas.drawLine(
      Offset(x, b.bottom),
      Offset(x + b.height * .75, b.top),
      line,
    );
  }
  final c = b.center;
  caption('C1.2 · 3', c - const Offset(0, 40), 5, chip: true);
  pictogram(Icons.lock_outline, c - const Offset(0, 16), 12);
  caption('STAFF', c + const Offset(0, 9), 9.5);
  caption(tr('Только для сотрудников'), c + const Offset(0, 23), 5.6);
  caption(tr('Маршруты недоступны'), c + const Offset(0, 33), 4.4);
  canvas.restore();
}
