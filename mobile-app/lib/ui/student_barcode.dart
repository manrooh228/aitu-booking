import 'package:barcode/barcode.dart';
import 'package:material_ui/material_ui.dart';

/// Code 128 encoder supplies start/data/checksum/stop symbols. Rendering is kept
/// independent of the app theme, with quiet zones on both sides for scanners.
class StudentBarcode extends StatelessWidget {
  const StudentBarcode({super.key, required this.value});
  final String value;
  @override
  Widget build(BuildContext context) => Semantics(
    label: value,
    image: true,
    child: ColoredBox(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 16),
        child: Column(
          children: [
            SizedBox(
              height: 76,
              width: double.infinity,
              child: CustomPaint(painter: Code128Painter(value)),
            ),
            const SizedBox(height: 10),
            Text(
              value,
              style: const TextStyle(
                fontFamily: 'Manrope',
                fontSize: 24,
                fontWeight: FontWeight.w800,
                letterSpacing: 3,
                color: Colors.black,
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class Code128Painter extends CustomPainter {
  Code128Painter(this.value);
  final String value;
  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = Colors.black
      ..isAntiAlias = false;
    // 15% white on each side is at least ten narrow modules for Code 128.
    final quietZone = size.width * 0.15;
    for (final element in Barcode.code128().make(
      value,
      width: size.width - 2 * quietZone,
      height: size.height,
    )) {
      if (element is BarcodeBar && element.black) {
        canvas.drawRect(
          Rect.fromLTWH(
            quietZone + element.left,
            element.top,
            element.width,
            element.height,
          ),
          paint,
        );
      }
    }
  }

  @override
  bool shouldRepaint(Code128Painter oldDelegate) => oldDelegate.value != value;
}
