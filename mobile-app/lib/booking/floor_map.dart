import 'dart:math' as math;

import 'package:flutter/semantics.dart' show SemanticsProperties;
import 'package:material_ui/material_ui.dart';

import '../l10n/app_localizations.dart';
import '../ui/components.dart';
import 'booking_repository.dart';
import 'floor_plans.dart';

part 'map_details.dart';

String statusLabel(RoomAvailability availability) => availability.mine
    ? 'Ваша бронь'
    : switch (availability.status) {
        RoomStatus.free => 'Свободно',
        RoomStatus.occupied => 'Занято',
        RoomStatus.unavailable => 'Недоступно',
      };

Color statusColor(ColorScheme colors, RoomAvailability availability) {
  final dark = colors.brightness == Brightness.dark;
  if (availability.mine) return Color(dark ? 0xff315b9e : 0xffaecaff);
  return switch (availability.status) {
    RoomStatus.free => Color(dark ? 0xff304c70 : 0xffd4e5fb),
    RoomStatus.occupied => Color(dark ? 0xff5a3b4b : 0xfff4dde7),
    RoomStatus.unavailable => Color(dark ? 0xff263c57 : 0xffe0e5ee),
  };
}

const unknownAvailability = RoomAvailability(RoomStatus.unavailable);

class FloorMap extends StatefulWidget {
  const FloorMap({
    super.key,
    required this.plan,
    required this.availability,
    required this.selection,
    required this.onSelect,
    required this.onZoomChanged,
  });

  final FloorPlan plan;
  final Map<String, RoomAvailability> availability;
  final PlanRoom? selection;
  final ValueChanged<PlanRoom> onSelect;
  final ValueChanged<bool> onZoomChanged;

  @override
  State<FloorMap> createState() => _FloorMapState();
}

class _FloorMapState extends State<FloorMap>
    with SingleTickerProviderStateMixin {
  bool perspective = false;
  final transform = TransformationController();
  late final AnimationController change = AnimationController(
    vsync: this,
    value: 1,
  );
  Map<String, RoomAvailability> previous = const {};
  PlanRoom? previousSelection;

  @override
  void initState() {
    super.initState();
    transform.addListener(_notifyZoom);
  }

  void _notifyZoom() =>
      widget.onZoomChanged(transform.value.getMaxScaleOnAxis() > 1.001);

  @override
  void didUpdateWidget(FloorMap oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.availability == widget.availability &&
        oldWidget.selection == widget.selection) {
      return;
    }
    previous = oldWidget.availability;
    previousSelection = oldWidget.selection;
    change.duration = motionDuration(context, 220);
    if (change.duration == Duration.zero) {
      change.value = 1;
    } else {
      change.forward(from: 0);
    }
  }

  @override
  void dispose() {
    change.dispose();
    transform.dispose();
    super.dispose();
  }

  void zoom(Size size, double multiplier) {
    final scale = transform.value.getMaxScaleOnAxis();
    final next = (scale * multiplier).clamp(1.0, 6.0);
    if (next == 1) {
      transform.value = Matrix4.identity();
      return;
    }
    final center = size.center(Offset.zero);
    final sceneCenter = transform.toScene(center);
    final offset = center - sceneCenter * next;
    transform.value = Matrix4.diagonal3Values(next, next, 1)
      ..setTranslationRaw(
        offset.dx.clamp(size.width * (1 - next), 0),
        offset.dy.clamp(size.height * (1 - next), 0),
        0,
      );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return LayoutBuilder(
      builder: (context, box) {
        const controlsHeight = 58.0;
        final size = Size(box.maxWidth, box.maxHeight - controlsHeight);
        final fit = _PlanTransform(widget.plan.bounds, size);
        return Stack(
          children: [
            Positioned.fill(
              bottom: controlsHeight,
              child: InteractiveViewer(
                key: const ValueKey('booking-map'),
                transformationController: transform,
                maxScale: 6,
                boundaryMargin: const EdgeInsets.all(64),
                child: Transform(
                  alignment: Alignment.center,
                  transform: perspective
                      ? (Matrix4.identity()
                          ..setEntry(3, 2, .0012)
                          ..rotateX(-.46))
                      : Matrix4.identity(),
                  child: GestureDetector(
                    behavior: HitTestBehavior.opaque,
                    onTapUp: (event) {
                      // Flutter has already inverted the viewer's pan and zoom
                      // when delivering localPosition to this child.
                      final point = fit.toPlan(event.localPosition);
                      for (final room in widget.plan.rooms) {
                        if (!widget.plan.isStaffRoom(room) &&
                            room.path.contains(point)) {
                          widget.onSelect(room);
                          return;
                        }
                      }
                    },
                    child: RepaintBoundary(
                      child: CustomPaint(
                        size: size,
                        painter: _FloorPainter(
                          plan: widget.plan,
                          fit: fit,
                          colors: theme.colorScheme,
                          availability: widget.availability,
                          previous: previous,
                          selection: widget.selection,
                          previousSelection: previousSelection,
                          progress: change,
                          describe: (room, value) =>
                              '${widget.plan.roomId(room)}, ${context.tr(value.status == RoomStatus.free ? 'Можно бронировать' : statusLabel(value))}',
                          onSelect: widget.onSelect,
                          describeFeature: context.tr,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 8,
              bottom: 10,
              child: SizedBox(
                width: math.min(110.0, size.width * .38),
                child: FittedBox(
                  fit: BoxFit.scaleDown,
                  child: SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: const [
                      ButtonSegment(value: false, label: Text('2D')),
                      ButtonSegment(value: true, label: Text('3D')),
                    ],
                    selected: {perspective},
                    onSelectionChanged: (v) =>
                        setState(() => perspective = v.single),
                  ),
                ),
              ),
            ),
            Positioned(
              right: 10,
              bottom: 10,
              child: Material(
                color: theme.colorScheme.surface,
                shape: RoundedRectangleBorder(
                  borderRadius: BorderRadius.circular(14),
                  side: BorderSide(color: theme.colorScheme.outline),
                ),
                child: SizedBox(
                  width: math.min(138.0, size.width * .5),
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        IconButton(
                          tooltip: context.tr('Уменьшить карту'),
                          icon: const Icon(Icons.remove),
                          onPressed: () => zoom(size, 1 / 1.5),
                        ),
                        IconButton(
                          tooltip: context.tr('Увеличить карту'),
                          icon: const Icon(Icons.add),
                          onPressed: () => zoom(size, 1.5),
                        ),
                        IconButton(
                          tooltip: context.tr('Сбросить масштаб'),
                          icon: const Icon(Icons.fit_screen_outlined),
                          onPressed: () => transform.value = Matrix4.identity(),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ],
        );
      },
    );
  }
}

class _PlanTransform {
  _PlanTransform(this.bounds, this.viewport);
  final Rect bounds;
  final Size viewport;
  late final double scale = ((viewport.width - 24) / bounds.width).clamp(
    0.01,
    ((viewport.height - 16) / bounds.height).clamp(0.01, double.infinity),
  );
  late final Offset origin =
      Offset(
        (viewport.width - bounds.width * scale) / 2,
        (viewport.height - bounds.height * scale) / 2,
      ) -
      bounds.topLeft * scale;

  Offset toPlan(Offset point) => (point - origin) / scale;
  Offset toView(Offset point) => point * scale + origin;
}

class _FloorPainter extends CustomPainter {
  _FloorPainter({
    required this.plan,
    required this.fit,
    required this.colors,
    required this.availability,
    required this.previous,
    required this.selection,
    required this.previousSelection,
    required this.progress,
    required this.describe,
    required this.describeFeature,
    required this.onSelect,
  }) : super(repaint: progress);

  final FloorPlan plan;
  final _PlanTransform fit;
  final ColorScheme colors;
  final Map<String, RoomAvailability> availability, previous;
  final PlanRoom? selection, previousSelection;
  final Animation<double> progress;
  final String Function(PlanRoom, RoomAvailability) describe;
  final ValueChanged<PlanRoom> onSelect;
  final String Function(String) describeFeature;

  RoomAvailability value(
    PlanRoom room,
    Map<String, RoomAvailability> snapshot,
  ) => snapshot[plan.roomId(room)] ?? unknownAvailability;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(fit.origin.dx, fit.origin.dy);
    canvas.scale(fit.scale);
    final dark = colors.brightness == Brightness.dark;
    final fill = Paint();
    final wall = Color(dark ? 0xff172a44 : 0xffe6eef9);
    final wallLine = Color(dark ? 0xff64829e : 0xffa4b9d0);
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = .6
      ..color = wallLine;
    canvas.drawPath(plan.outline, fill..color = wall);
    canvas.drawPath(plan.outline, stroke);
    canvas.save();
    canvas.clipPath(plan.outline);
    for (final area in plan.commonAreas) {
      canvas.drawPath(
        area,
        fill..color = Color(dark ? 0xff122437 : 0xfff4f8fe),
      );
      canvas.drawPath(area, stroke);
    }
    for (final feature in plan.features) {
      canvas.drawPath(
        feature.path,
        fill..color = landmarkFill(feature.name, dark) ?? feature.color(dark),
      );
      canvas.drawPath(feature.path, stroke);
      final name = feature.name;
      if (name == null || name == 'Коворкинг') continue;
      final label = TextPainter(
        text: TextSpan(
          text: describeFeature(name),
          style: TextStyle(
            color: Color(dark ? 0xffadc3dc : 0xff526d87),
            fontSize: 6.2,
            fontWeight: FontWeight.w600,
          ),
        ),
        textDirection: TextDirection.ltr,
        maxLines: 1,
        textAlign: TextAlign.center,
      )..layout();
      final labelScale = feature.fitCaption(label.size);
      canvas.save();
      canvas.clipPath(feature.path);
      canvas.translate(feature.anchor.dx, feature.anchor.dy);
      canvas.scale(labelScale);
      label.paint(canvas, Offset(-label.width / 2, -label.height / 2));
      canvas.restore();
      label.dispose();
    }
    canvas.restore();
    final t = progress.value;
    for (final room in plan.rooms) {
      if (plan.isStaffRoom(room)) continue;
      final current = value(room, availability);
      final restricted = current.status == RoomStatus.unavailable;
      final base = Color.lerp(
        statusColor(colors, value(room, previous)),
        statusColor(colors, value(room, availability)),
        t,
      )!;
      final selected =
          (room == previousSelection ? 1 - t : 0.0) +
          (room == selection ? t : 0.0);
      canvas.drawPath(
        room.path,
        fill..color = Color.lerp(base, colors.primary, selected * .28)!,
      );
      canvas.drawPath(
        room.path,
        stroke
          ..strokeWidth = .55 + selected
          ..color = Color.lerp(wallLine, const Color(0xff5495ff), selected)!,
      );
      final label = TextPainter(
        text: TextSpan(
          text: room.number,
          style: TextStyle(
            color: restricted
                ? Color(dark ? 0xffd0dfef : 0xff5b6c84)
                : Color(dark ? 0xffeff6ff : 0xff183756),
            fontSize: plan.floor == 2 ? 4.8 : 6.25,
            fontWeight: FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final scale = math.min(
        1.0,
        room.labelLayout.$2 *
            math.min(
              room.labelWidth / label.width,
              PlanRoom.labelHeight / label.height,
            ),
      );
      canvas.save();
      canvas.clipPath(room.path);
      canvas.translate(room.label.dx, room.label.dy);
      canvas.rotate(room.labelLayout.$1);
      canvas.scale(scale);
      label.paint(canvas, Offset(-label.width / 2, -label.height / 2));
      canvas.restore();
      label.dispose();
    }
    paintMapDetails(canvas, plan, dark, describeFeature);
    for (final entry in plan.sectionLabels.entries) {
      final label = TextPainter(
        text: TextSpan(
          text: entry.key,
          style: TextStyle(
            color: dark ? const Color(0xffc7dcf8) : const Color(0xff315579),
            fontSize: plan.floor == 2 ? 9 : 12,
            fontWeight: FontWeight.w500,
          ),
        ),
        textDirection: TextDirection.ltr,
      )..layout();
      final box = Rect.fromCenter(
        center: entry.value,
        width: label.width + 14,
        height: label.height + 5,
      );
      final badge = RRect.fromRectAndRadius(box, const Radius.circular(3));
      canvas.drawRRect(
        badge,
        fill..color = Color(dark ? 0xff162b42 : 0xfff3f7fe),
      );
      canvas.drawRRect(
        badge,
        stroke
          ..color = wallLine
          ..strokeWidth = .55,
      );
      label.paint(
        canvas,
        box.center - Offset(label.width / 2, label.height / 2),
      );
      label.dispose();
    }
    canvas.restore();
  }

  @override
  SemanticsBuilderCallback get semanticsBuilder =>
      (_) => [
        if (plan.staffArea case final area?)
          CustomPainterSemantics(
            rect: Rect.fromPoints(
              fit.toView(area.getBounds().topLeft),
              fit.toView(area.getBounds().bottomRight),
            ),
            properties: SemanticsProperties(
              label:
                  'C1.2 · STAFF · ${describeFeature("Только для сотрудников")}',
              textDirection: TextDirection.ltr,
            ),
          ),
        for (final room in plan.rooms.where((r) => !plan.isStaffRoom(r)))
          CustomPainterSemantics(
            rect: Rect.fromPoints(
              fit.toView(room.path.getBounds().topLeft),
              fit.toView(room.path.getBounds().bottomRight),
            ),
            properties: SemanticsProperties(
              label: describe(room, value(room, availability)),
              textDirection: TextDirection.ltr,
              button: true,
              onTap: () => onSelect(room),
            ),
          ),
      ];

  @override
  bool shouldRepaint(_FloorPainter oldDelegate) => true;

  @override
  bool shouldRebuildSemantics(_FloorPainter oldDelegate) => true;
}
