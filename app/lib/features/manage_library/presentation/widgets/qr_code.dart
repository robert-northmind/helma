import 'package:flutter/widgets.dart';
import 'package:qr/qr.dart';

import '../../../../core/l10n/language.dart';

/// [data] as a QR code: black on a white square of [size], for a phone's
/// camera to read off the panel. Modules are whole pixels, so they stay
/// sharp; the white left around them is the quiet zone readers need.
class QrCodeView extends StatelessWidget {
  const QrCodeView({super.key, required this.data, this.size = 240});

  final String data;
  final double size;

  /// White modules on each side, as the QR standard asks.
  static const quietZone = 4;

  @override
  Widget build(BuildContext context) => Semantics(
    label: context.l10n.qrCode,
    child: CustomPaint(size: Size.square(size), painter: _QrPainter(data)),
  );
}

class _QrPainter extends CustomPainter {
  _QrPainter(this.data);

  final String data;

  @override
  void paint(Canvas canvas, Size size) {
    // The lowest error correction: a screen doesn't get dirty or torn, and
    // fewer, bigger modules are easier to read off a small one.
    final image = QrImage(
      QrCode(
        payload: QrPayload.fromString(data),
        errorCorrectLevel: QrErrorCorrectLevel.low,
      ),
    );
    final n = image.moduleCount;
    final module = (size.shortestSide / (n + 2 * QrCodeView.quietZone))
        .floorToDouble();
    final left = ((size.width - module * n) / 2).floorToDouble();
    final top = ((size.height - module * n) / 2).floorToDouble();
    final black = Paint()
      ..color = const Color(0xff000000)
      ..isAntiAlias = false;
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xffffffff),
    );
    for (var row = 0; row < n; row++) {
      for (var col = 0; col < n; col++) {
        if (image.isDark(row, col)) {
          canvas.drawRect(
            Rect.fromLTWH(
              left + col * module,
              top + row * module,
              module,
              module,
            ),
            black,
          );
        }
      }
    }
  }

  @override
  bool shouldRepaint(_QrPainter old) => old.data != data;
}
