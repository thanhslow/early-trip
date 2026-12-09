import 'package:material_ui/material_ui.dart';

/// Màn hình số kiểu đồng hồ điện tử (LED 7 đoạn).
class SevenSegmentDisplay extends StatelessWidget {
  const SevenSegmentDisplay({
    super.key,
    required this.value,
    this.digits = 3,
    this.color = const Color(0xFF39FF14),
    this.height = 96,
  });

  final int value;
  final int digits;
  final Color color;
  final double height;

  @override
  Widget build(BuildContext context) {
    final digitW = height * 0.56;
    final gap = height * 0.14;
    return CustomPaint(
      size: Size(digits * digitW + (digits - 1) * gap + height * 0.1, height),
      painter: _SegPainter(value, digits, color, digitW, gap),
    );
  }
}

// Thứ tự đoạn: a b c d e f g
const _map = <int, String>{
  0: 'abcdef',
  1: 'bc',
  2: 'abged',
  3: 'abgcd',
  4: 'fgbc',
  5: 'afgcd',
  6: 'afgedc',
  7: 'abc',
  8: 'abcdefg',
  9: 'abcdfg',
};

class _SegPainter extends CustomPainter {
  _SegPainter(this.value, this.digits, this.color, this.w, this.gap);
  final int value;
  final int digits;
  final Color color;
  final double w;
  final double gap;

  @override
  void paint(Canvas canvas, Size size) {
    final h = size.height;
    final text = value.clamp(0, 999).toString().padLeft(digits);
    final off = Paint()..color = color.withValues(alpha: 0.09);
    final glow = Paint()
      ..color = color.withValues(alpha: 0.55)
      ..maskFilter = MaskFilter.blur(BlurStyle.normal, h * 0.07);
    final on = Paint()..color = color;

    canvas.save();
    // Nghiêng nhẹ như đồng hồ thật
    canvas.translate(h * 0.1, 0);
    canvas.skew(-0.1, 0);
    for (var i = 0; i < digits; i++) {
      final ch = text[i];
      final lit = ch == ' ' ? '' : _map[int.parse(ch)]!;
      final segs = _segments(w, h);
      canvas.save();
      canvas.translate(i * (w + gap), 0);
      for (final e in segs.entries) {
        if (lit.contains(e.key)) {
          canvas.drawPath(e.value, glow);
          canvas.drawPath(e.value, on);
        } else {
          canvas.drawPath(e.value, off);
        }
      }
      canvas.restore();
    }
    canvas.restore();
  }

  Map<String, Path> _segments(double w, double h) {
    final t = w * 0.2; // độ dày đoạn
    final g = t * 0.12; // khe hở giữa các đoạn
    Path hSeg(double cy) {
      final l = t / 2 + g, r = w - t / 2 - g;
      return Path()
        ..moveTo(l, cy)
        ..lineTo(l + t / 2, cy - t / 2)
        ..lineTo(r - t / 2, cy - t / 2)
        ..lineTo(r, cy)
        ..lineTo(r - t / 2, cy + t / 2)
        ..lineTo(l + t / 2, cy + t / 2)
        ..close();
    }

    Path vSeg(double cx, double top, double bottom) {
      return Path()
        ..moveTo(cx, top)
        ..lineTo(cx + t / 2, top + t / 2)
        ..lineTo(cx + t / 2, bottom - t / 2)
        ..lineTo(cx, bottom)
        ..lineTo(cx - t / 2, bottom - t / 2)
        ..lineTo(cx - t / 2, top + t / 2)
        ..close();
    }

    final mid = h / 2;
    return {
      'a': hSeg(t / 2),
      'g': hSeg(mid),
      'd': hSeg(h - t / 2),
      'f': vSeg(t / 2, t / 2 + g, mid - g),
      'b': vSeg(w - t / 2, t / 2 + g, mid - g),
      'e': vSeg(t / 2, mid + g, h - t / 2 - g),
      'c': vSeg(w - t / 2, mid + g, h - t / 2 - g),
    };
  }

  @override
  bool shouldRepaint(_SegPainter old) =>
      old.value != value || old.color != color || old.w != w;
}
