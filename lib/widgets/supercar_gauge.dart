import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';

import '../models.dart';
import '../services/settings.dart';
import '../trip_stats.dart';
import 'seven_segment.dart';

const _red = Color(0xFFFF1744);
const _amber = Color(0xFFFFAB00);
const _ink = Color(0xFF05070A);
const _startDeg = 135.0; // độ, tính từ trục x theo chiều kim đồng hồ
const _sweepDeg = 270.0;
const _tabular = [FontFeature.tabularFigures()];

double _rad(double deg) => deg * math.pi / 180;

Offset _polar(Offset c, double radius, double deg) => Offset(
  c.dx + radius * math.cos(_rad(deg)),
  c.dy + radius * math.sin(_rad(deg)),
);

/// Lưới tổ ong phủ kín [area]; [a] là bán kính một ô. Ô nào [skip] trả về
/// true (vùng bị che hoặc gần như trong suốt) thì bỏ, đỡ việc cho GPU.
Path _hexLattice(Rect area, double a, {bool Function(Offset c)? skip}) {
  final path = Path();
  final dx = a * math.sqrt(3), dy = a * 1.5;
  var row = 0;
  for (var y = area.top; y < area.bottom + a; y += dy, row++) {
    for (
      var x = area.left + (row.isOdd ? dx / 2 : 0);
      x < area.right + a;
      x += dx
    ) {
      final c = Offset(x, y);
      if (skip != null && skip(c)) continue;
      path.addPolygon([
        for (var k = 0; k < 6; k++) _polar(c, a * 0.9, 60.0 * k + 30),
      ], true);
    }
  }
  return path;
}

/// Hiển thị vận tốc theo kiểu đã chọn trong Cài đặt.
class SpeedDisplay extends StatelessWidget {
  const SpeedDisplay({
    super.key,
    required this.speed,
    required this.color,
    this.limit,
    this.size = 200,
  });

  final double speed;
  final Color color;
  final int? limit;
  final double size;

  @override
  Widget build(BuildContext context) {
    if (Settings.I.hudStyle == 1) {
      return Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          SevenSegmentDisplay(
            value: speed.round(),
            color: color,
            height: size * 0.5,
          ),
          const SizedBox(height: 6),
          Text(
            'km/h',
            style: TextStyle(
              color: color.withValues(alpha: 0.8),
              fontSize: 15,
              letterSpacing: 3,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      );
    }
    return SupercarGauge(speed: speed, color: color, limit: limit, size: size);
  }
}

/// Mặt đồng hồ chính kiểu siêu xe. Từ ngoài vào trong: vành sáng, vòng tua
/// tượng trưng (suy ra từ vận tốc), cung vận tốc dạng lưỡi dao (đỏ từ
/// ngưỡng giới hạn), vạch số, rồi tới khúc rẽ kế tiếp và số vận tốc ở tâm.
///
/// Khi vận tốc đổi, mặt số báo chiều thay đổi: tăng tốc thì đầu cung bừng
/// sáng vọt lên trước kim, giảm tốc thì để lại vệt hổ phách phía sau.
class SupercarGauge extends StatefulWidget {
  const SupercarGauge({
    super.key,
    required this.speed,
    required this.color,
    this.limit,
    this.maxSpeed,
    this.size = 200,
    this.top,
    this.status,
    this.sweep = 0,
    this.pulse = 0,
  });

  final double speed;
  final Color color;
  final int? limit;

  /// Vận tốc ở cuối thang đo; bỏ trống thì tự chọn theo [limit].
  final double? maxSpeed;
  final double size;

  /// Hiện phía trên số vận tốc (vị trí số cấp số trên xe thật).
  final Widget? top;

  /// Dòng trạng thái ngắn dưới chữ KM/H.
  final String? status;

  /// 0..1: kim quét hết thang đo lúc khởi động.
  final double sweep;

  /// 0..1: cường độ nháy đỏ khi quá tốc độ.
  final double pulse;

  @override
  State<SupercarGauge> createState() => _SupercarGaugeState();
}

class _SupercarGaugeState extends State<SupercarGauge> {
  /// Đổi ít hơn mức này (km/h) giữa hai lần đo thì coi là chạy đều.
  static const _deadband = 1.5;

  /// Đổi từng này km/h giữa hai lần đo thì hiệu ứng đạt mức mạnh nhất.
  static const _fullTrend = 8.0;
  static const _trendHold = Duration(milliseconds: 2500);

  /// Chiều thay đổi vận tốc, -1 (giảm mạnh) .. 1 (tăng mạnh).
  double _trend = 0;
  DateTime _changedAt = DateTime.now();

  @override
  void didUpdateWidget(SupercarGauge old) {
    super.didUpdateWidget(old);
    final delta = widget.speed - old.speed;
    final now = DateTime.now();
    if (delta.abs() >= _deadband) {
      _trend = (delta / _fullTrend).clamp(-1.0, 1.0);
      _changedAt = now;
    } else if (now.difference(_changedAt) > _trendHold) {
      // Vận tốc đã ổn định: tắt dần hiệu ứng.
      _trend = 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final size = w.size, color = w.color, limit = w.limit;
    final maxSpeed = w.maxSpeed ?? gaugeMax(limit);
    // Kim chỉ theo số nguyên đang hiện: GPS dao động vài phần mười km/h mỗi
    // giây sẽ không kéo theo một đợt hoạt ảnh (và tốn GPU) vô ích.
    final shown = w.speed.clamp(0, maxSpeed).roundToDouble();
    // Chữ do painter vẽ dùng cùng phông với chữ của app.
    final font = DefaultTextStyle.of(context).style.fontFamily;
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        alignment: Alignment.center,
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(
                painter: _DialFacePainter(
                  color,
                  limit,
                  maxSpeed,
                  w.top != null,
                  font,
                ),
              ),
            ),
          ),
          // Lớp riêng: khi kim chạy không phải vẽ lại chữ và bóng đổ quanh nó.
          Positioned.fill(
            child: RepaintBoundary(
              child: TweenAnimationBuilder<double>(
                tween: Tween(end: _trend),
                duration: const Duration(milliseconds: 450),
                curve: Curves.easeOut,
                builder: (context, trend, _) => TweenAnimationBuilder<double>(
                  tween: Tween(end: shown),
                  duration: const Duration(milliseconds: 600),
                  curve: Curves.easeOutCubic,
                  builder: (context, v, _) {
                    final needle = math.max(v, w.sweep * maxSpeed);
                    return CustomPaint(
                      painter: _DialLivePainter(
                        speed: needle,
                        rpm: revFor(needle / maxSpeed, trend),
                        trend: trend,
                        pulse: w.pulse,
                        color: color,
                        limit: limit,
                        maxSpeed: maxSpeed,
                        status: w.status,
                        font: font,
                      ),
                    );
                  },
                ),
              ),
            ),
          ),
          if (w.top != null)
            Align(alignment: const Alignment(0, -0.31), child: w.top),
          Align(
            alignment: const Alignment(0, 0.17),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Transform(
                  transform: Matrix4.skewX(-0.22),
                  alignment: Alignment.center,
                  child: Text(
                    '${w.speed.round()}',
                    style: TextStyle(
                      color: Colors.white,
                      fontSize: size * 0.25,
                      height: 1,
                      fontWeight: FontWeight.w900,
                      letterSpacing: -size * 0.012,
                      fontFeatures: _tabular,
                      shadows: [
                        // Bóng đổ xuống mặt kính cho chữ số nổi khối
                        Shadow(
                          color: Colors.black,
                          offset: Offset(size * 0.008, size * 0.016),
                          blurRadius: size * 0.012,
                        ),
                        Shadow(color: color, blurRadius: size * 0.09),
                        Shadow(color: color, blurRadius: size * 0.03),
                      ],
                    ),
                  ),
                ),
                Text(
                  'KM/H',
                  style: TextStyle(
                    color: color,
                    fontSize: size * 0.045,
                    height: 1.2,
                    letterSpacing: size * 0.016,
                    fontWeight: FontWeight.w800,
                  ),
                ),
              ],
            ),
          ),
          if (limit != null)
            Align(
              alignment: const Alignment(0, 0.86),
              child: RepaintBoundary(
                child: Container(
                  width: size * 0.15,
                  height: size * 0.15,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: _ink,
                    border: Border.all(color: _red, width: size * 0.015),
                    boxShadow: [
                      BoxShadow(
                        color: _red.withValues(alpha: 0.4 + 0.5 * w.pulse),
                        blurRadius: size * (0.03 + 0.05 * w.pulse),
                      ),
                    ],
                  ),
                  child: Padding(
                    padding: EdgeInsets.all(size * 0.022),
                    child: FittedBox(
                      child: Text(
                        '$limit',
                        maxLines: 1,
                        softWrap: false,
                        style: const TextStyle(
                          color: Colors.white,
                          height: 1,
                          fontWeight: FontWeight.w900,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }
}

/// Thang đo hợp với ngưỡng giới hạn: ngưỡng nằm quanh giữa mặt số để vùng
/// vận tốc hay dùng không bị dồn vào một góc. Không có ngưỡng thì 240.
double gaugeMax(int? limit) => limit == null
    ? 240
    : ((limit * 2 / 40).ceil() * 40).clamp(80, 240).toDouble();

/// Vòng tua tượng trưng, 0..1 — chỉ để trình diễn, không đo động cơ thật.
/// Nền bám theo vận tốc ([fraction] của thang đo); đang tăng tốc thì vọt cao
/// hơn, đang giảm tốc thì tụt xuống ([trend] từ -1 tới 1), như khi lên ga và
/// nhả ga.
double revFor(double fraction, double trend) {
  final f = fraction.clamp(0.0, 1.0);
  return (_revIdle + 0.7 * math.pow(f, 0.8) + 0.2 * trend).clamp(_revIdle, 1.0);
}

const _revIdle = 0.08;

/// Vòng tua từ mức này trở lên nằm trong vạch đỏ.
const _redline = 0.9;

// Kích thước các vòng của mặt chính, tính theo bán kính.
const _bezelR = 0.972;
const _lipR = 0.942;
const _hubR = 0.5;
const _revR = 0.915;
const _revW = 0.045;
const _faceR = 0.872;
const _bladeIn = 0.7;
const _blades = 54;
const _dashes = 72;

/// Một lưỡi của cung vận tốc: càng về cuối càng cao, cạnh trong vát chéo.
Path _blade(Offset c, double r, int i) {
  const step = _sweepDeg / _blades;
  final t = i / (_blades - 1);
  final a0 = _startDeg + i * step + step * 0.16;
  final a1 = _startDeg + (i + 1) * step - step * 0.16;
  final outer = r * (0.785 + 0.06 * t);
  final inner = r * _bladeIn;
  return Path()..addPolygon([
    _polar(c, inner, a0 + step * 0.22),
    _polar(c, outer, a0),
    _polar(c, outer, a1),
    _polar(c, inner, a1 + step * 0.22),
  ], true);
}

/// Các vạch của vòng tua từ [from] tới trước [to] (tính theo số vạch).
Path _dashArc(Offset c, double r, double from, double to) {
  const step = _sweepDeg / _dashes;
  final rect = Rect.fromCircle(center: c, radius: r * _revR);
  final path = Path();
  for (var i = from.floor(); i < to; i++) {
    // Vạch cuối có thể chỉ sáng một phần.
    final part = math.min(1.0, to - i);
    path.addArc(
      rect,
      _rad(_startDeg + i * step + step * 0.14),
      _rad(step * 0.72 * part),
    );
  }
  return path;
}

/// Phần tĩnh của mặt chính: chỉ vẽ lại khi đổi màu hoặc ngưỡng giới hạn.
class _DialFacePainter extends CustomPainter {
  _DialFacePainter(
    this.color,
    this.limit,
    this.maxSpeed,
    this.hasSlot,
    this.font,
  );
  final String? font;
  final Color color;
  final int? limit;
  final double maxSpeed;
  final bool hasSlot;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    double angle(double v) => _startDeg + v / maxSpeed * _sweepDeg;
    final lim = (limit?.toDouble() ?? maxSpeed).clamp(0, maxSpeed).toDouble();
    final hasLimit = lim < maxSpeed;

    // Nền che phần hậu cảnh phía sau cả mặt số
    canvas.drawCircle(c, r * _bezelR, Paint()..color = _ink);

    // Mặt kính tối, tổ ong mờ dần về tâm
    final faceRect = Rect.fromCircle(center: c, radius: r * _faceR);
    canvas.drawCircle(
      c,
      r * _faceR,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Color.lerp(const Color(0xFF12161C), color, 0.1)!,
            const Color(0xFF07090C),
            const Color(0xFF010203),
          ],
          stops: const [0, 0.62, 1],
        ).createShader(faceRect),
    );
    canvas.save();
    canvas.clipPath(Path()..addOval(faceRect));
    canvas.drawPath(
      _hexLattice(
        faceRect,
        r * 0.05,
        // Vùng tâm trong suốt và phần ngoài mặt kính không cần vẽ.
        skip: (p) {
          final d = (p - c).distance;
          return d < r * 0.4 || d > r * 0.9;
        },
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.006
        ..shader = RadialGradient(
          colors: [
            Colors.transparent,
            Colors.transparent,
            Colors.white.withValues(alpha: 0.1),
          ],
          stops: const [0, 0.45, 0.8],
        ).createShader(faceRect),
    );
    canvas.restore();

    // Bóng của vành đổ xuống mép mặt kính: mặt số trông lõm sâu vào trong
    canvas.drawCircle(
      c,
      r * _faceR,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.transparent,
            Colors.transparent,
            Colors.black.withValues(alpha: 0.8),
          ],
          stops: const [0, 0.84, 1],
        ).createShader(faceRect),
    );

    // Đĩa kính nổi ở tâm: bóng đổ lệch xuống dưới, mặt bắt sáng từ trên trái
    final hubR = r * _hubR;
    final hubRect = Rect.fromCircle(center: c, radius: hubR);
    final hubShadow = Rect.fromCircle(
      center: c + Offset(0, r * 0.04),
      radius: hubR * 1.24,
    );
    canvas.drawOval(
      hubShadow,
      Paint()
        ..shader = RadialGradient(
          colors: [Colors.black, Colors.black, Colors.transparent],
          stops: const [0, 0.76, 1],
        ).createShader(hubShadow),
    );
    canvas.drawCircle(
      c,
      hubR,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.35, -0.55),
          radius: 1.1,
          colors: [
            Color.lerp(const Color(0xFF20262E), color, 0.14)!,
            const Color(0xFF0B0E12),
            const Color(0xFF040506),
          ],
          stops: const [0, 0.6, 1],
        ).createShader(hubRect),
    );
    canvas.save();
    canvas.clipPath(Path()..addOval(hubRect));
    final shine = Rect.fromCenter(
      center: c - Offset(0, hubR * 0.95),
      width: hubR * 2.4,
      height: hubR * 1.5,
    );
    canvas.drawOval(
      shine,
      Paint()
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.13),
            Colors.white.withValues(alpha: 0),
          ],
        ).createShader(shine),
    );
    canvas.restore();
    canvas.drawCircle(
      c,
      hubR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.01
        ..shader = LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: [
            Colors.white.withValues(alpha: 0.55),
            Colors.white.withValues(alpha: 0.06),
            Colors.black.withValues(alpha: 0.7),
          ],
        ).createShader(hubRect),
    );

    // Vành kim loại phay xước bao ngoài
    final bezel = Rect.fromCircle(center: c, radius: r * _bezelR);
    canvas.drawCircle(
      c,
      r * _bezelR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.05
        ..shader = const SweepGradient(
          colors: [
            Color(0xFF30363E),
            Color(0xFFB4BDC8),
            Color(0xFF1A1D22),
            Color(0xFF6B7480),
            Color(0xFF15181C),
            Color(0xFF8E98A4),
            Color(0xFF30363E),
          ],
          stops: [0, 0.14, 0.3, 0.5, 0.68, 0.86, 1],
        ).createShader(bezel),
    );
    canvas.drawCircle(
      c,
      r * 0.997,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.006
        ..color = Colors.black.withValues(alpha: 0.8),
    );

    // Gờ sáng màu chủ đạo ở mép trong của vành
    final lip = Rect.fromCircle(center: c, radius: r * _lipR);
    canvas.drawCircle(
      c,
      r * _lipR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.04
        ..color = color.withValues(alpha: 0.5)
        ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.04),
    );
    canvas.drawCircle(
      c,
      r * _lipR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.012
        ..shader = SweepGradient(
          colors: [
            color,
            Colors.white,
            color,
            color.withValues(alpha: 0.35),
            color,
          ],
          stops: const [0, 0.6, 0.8, 0.92, 1],
        ).createShader(lip),
    );
    canvas.drawCircle(
      c,
      r * _faceR,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.006
        ..color = Colors.white.withValues(alpha: 0.28),
    );

    // Rãnh của vòng tua, đoạn cuối là vạch đỏ
    final redFrom = (_redline * _dashes).floorToDouble();
    final track = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * _revW;
    canvas.drawPath(
      _dashArc(c, r, 0, redFrom),
      track..color = Colors.white.withValues(alpha: 0.1),
    );
    canvas.drawPath(
      _dashArc(c, r, redFrom, _dashes.toDouble()),
      track..color = _red.withValues(alpha: 0.38),
    );

    // Các lưỡi vận tốc chưa sáng
    final off = Path(), offDanger = Path();
    final limitBlade = lim / maxSpeed * _blades;
    for (var i = 0; i < _blades; i++) {
      (hasLimit && i >= limitBlade - 0.001 ? offDanger : off).addPath(
        _blade(c, r, i),
        Offset.zero,
      );
    }
    canvas.drawPath(off, Paint()..color = color.withValues(alpha: 0.13));
    canvas.drawPath(offDanger, Paint()..color = _red.withValues(alpha: 0.3));

    // Vạch chia và số; thang ngắn thì chia vạch dày hơn
    final numeral = maxSpeed <= 120 ? 20 : 40;
    for (var v = 0; v <= maxSpeed; v += numeral ~/ 4) {
      final major = v % (numeral ~/ 2) == 0;
      final danger = hasLimit && v >= lim;
      canvas.drawLine(
        _polar(c, r * 0.68, angle(v.toDouble())),
        _polar(c, r * (major ? 0.64 : 0.662), angle(v.toDouble())),
        Paint()
          ..strokeWidth = r * (major ? 0.016 : 0.008)
          ..color = (danger ? _red : Colors.white).withValues(
            alpha: major ? 0.9 : 0.45,
          ),
      );
      if (v % numeral == 0) {
        final tp = TextPainter(
          text: TextSpan(
            text: '$v',
            style: TextStyle(
              color: danger ? _red : Colors.white.withValues(alpha: 0.85),
              fontFamily: font,
              fontSize: r * 0.082,
              fontStyle: FontStyle.italic,
              fontWeight: FontWeight.w800,
            ),
          ),
          textDirection: TextDirection.ltr,
        )..layout();
        final p = _polar(c, r * 0.57, angle(v.toDouble()));
        tp.paint(canvas, p - Offset(tp.width / 2, tp.height / 2));
      }
    }

    // Hai ngoặc nhọn ôm lấy ô khúc rẽ
    if (hasSlot) {
      final bracket = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.012
        ..strokeJoin = StrokeJoin.miter
        ..color = Colors.white.withValues(alpha: 0.4);
      for (final s in [-1.0, 1.0]) {
        final x = c.dx + s * r * 0.34, y = c.dy - r * 0.275;
        canvas.drawPath(
          Path()
            ..moveTo(x - s * r * 0.04, y - r * 0.06)
            ..lineTo(x, y)
            ..lineTo(x - s * r * 0.04, y + r * 0.06),
          bracket,
        );
      }
    }
  }

  @override
  bool shouldRepaint(_DialFacePainter old) =>
      old.color != color ||
      old.limit != limit ||
      old.maxSpeed != maxSpeed ||
      old.hasSlot != hasSlot ||
      old.font != font;
}

/// Phần động của mặt chính: vòng tua, cung vận tốc đang sáng, kim
/// và hiệu ứng tăng/giảm tốc.
class _DialLivePainter extends CustomPainter {
  _DialLivePainter({
    required this.speed,
    required this.rpm,
    required this.trend,
    required this.pulse,
    required this.color,
    required this.limit,
    required this.maxSpeed,
    required this.status,
    required this.font,
  });
  final String? font;
  final double speed;
  final double rpm;
  final double trend;
  final double pulse;
  final Color color;
  final int? limit;
  final double maxSpeed;
  final String? status;

  /// Số lưỡi phía trước kim được nhuộm sáng khi vận tốc đang đổi.
  static const _wake = 6;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final frac = speed / maxSpeed;
    final lim = (limit?.toDouble() ?? maxSpeed).clamp(0, maxSpeed).toDouble();
    final hasLimit = lim < maxSpeed;
    final accel = math.max(0.0, trend), brake = math.max(0.0, -trend);
    // Màu "sống" của mặt số: ngả trắng khi tăng tốc, ngả hổ phách khi giảm.
    final live = brake > 0
        ? Color.lerp(color, _amber, brake)!
        : Color.lerp(color, Colors.white, 0.3 * accel)!;

    // Quầng sáng ở tâm, mạnh dần theo vận tốc và bừng lên khi tăng tốc
    canvas.drawCircle(
      c,
      r * 0.62,
      Paint()
        ..shader = RadialGradient(
          colors: [
            live.withValues(
              alpha: (0.1 + 0.2 * frac + 0.16 * accel + 0.12 * pulse).clamp(
                0,
                1,
              ),
            ),
            live.withValues(alpha: 0),
          ],
        ).createShader(Rect.fromCircle(center: c, radius: r * 0.62)),
    );

    // Nháy đỏ quanh vành khi quá tốc độ
    if (pulse > 0) {
      canvas.drawCircle(
        c,
        r * _bezelR,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = r * 0.07
          ..color = _red.withValues(alpha: 0.75 * pulse)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.08),
      );
    }

    // Vòng tua: sáng tới mức tua hiện tại, phần chạm vạch đỏ thì đỏ
    final revLit = rpm * _dashes;
    final redFrom = (_redline * _dashes).floorToDouble();
    final rev = _dashArc(c, r, 0, math.min(revLit, redFrom));
    final stroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = r * _revW;
    canvas.drawPath(
      rev,
      stroke
        // Tua càng cao quầng sáng càng mạnh
        ..color = live.withValues(
          alpha: (0.35 + 0.35 * rpm + 0.3 * trend.abs()).clamp(0, 1),
        )
        ..maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          r * (0.02 + 0.03 * rpm + 0.02 * accel),
        ),
    );
    canvas.drawPath(
      rev,
      stroke
        ..color = Color.lerp(live, Colors.white, 0.25)!
        ..maskFilter = null,
    );
    if (revLit > redFrom) {
      final over = _dashArc(c, r, redFrom, revLit);
      canvas.drawPath(
        over,
        stroke
          ..color = _red
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.04),
      );
      canvas.drawPath(over, stroke..maskFilter = null);
    }

    // Cung vận tốc: gom các lưỡi đang sáng để chỉ làm nhoè một lần
    final lit = frac * _blades;
    if (speed > 0.5) {
      final limitBlade = lim / maxSpeed * _blades;
      final on = Path(), onDanger = Path(), tip = Path();
      for (var i = 0; i < lit; i++) {
        final blade = _blade(c, r, i);
        (hasLimit && i >= limitBlade - 0.001 ? onDanger : on).addPath(
          blade,
          Offset.zero,
        );
        if (i >= lit - 2) tip.addPath(blade, Offset.zero);
      }
      final blur = MaskFilter.blur(BlurStyle.normal, r * 0.045);
      canvas.drawPath(
        on,
        Paint()
          ..color = color.withValues(alpha: 0.7)
          ..maskFilter = blur,
      );
      canvas.drawPath(
        onDanger,
        Paint()
          ..color = _red.withValues(alpha: 0.8)
          ..maskFilter = blur,
      );
      canvas.drawPath(on, Paint()..color = color);
      canvas.drawPath(onDanger, Paint()..color = _red);
      // Hai lưỡi đầu cung nóng trắng
      canvas.drawPath(tip, Paint()..color = Colors.white.withValues(alpha: .8));
    }

    // Vệt trước kim: tăng tốc thì là ánh sáng vọt lên, giảm tốc thì là dư
    // ảnh hổ phách của vận tốc vừa rời đi. Mờ dần theo khoảng cách tới kim.
    final strength = trend.abs();
    if (strength > 0.02) {
      final wakeColor = brake > 0 ? _amber : Colors.white;
      // Quầng sáng gom lại làm nhoè một lần cho cả vệt.
      final halo = Path();
      for (var k = 0; k < _wake; k++) {
        final i = lit.ceil() + k;
        if (i >= _blades) break;
        final blade = _blade(c, r, i);
        if (k < _wake ~/ 2) halo.addPath(blade, Offset.zero);
        canvas.drawPath(
          blade,
          Paint()
            ..color = wakeColor.withValues(
              alpha: 0.75 * strength * (1 - k / _wake),
            ),
        );
      }
      canvas.drawPath(
        halo,
        Paint()
          ..color = wakeColor.withValues(alpha: 0.4 * strength)
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.03),
      );

      // Mũi tên hai bên chữ KM/H: chĩa lên khi tăng, chĩa xuống khi giảm
      final dir = trend > 0 ? -1.0 : 1.0;
      final chevron = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.02
        ..strokeCap = StrokeCap.round
        ..strokeJoin = StrokeJoin.round
        ..color = (brake > 0 ? _amber : color).withValues(alpha: strength);
      for (final s in [-1.0, 1.0]) {
        for (var k = 0; k < 2; k++) {
          final x = c.dx + s * r * 0.24;
          final y = c.dy + r * (0.395 + dir * (k * 0.045 - 0.02));
          canvas.drawPath(
            Path()
              ..moveTo(x - r * 0.035, y - dir * r * 0.03)
              ..lineTo(x, y)
              ..lineTo(x + r * 0.035, y - dir * r * 0.03),
            chevron,
          );
        }
      }
    }

    // Kim hình mũi nhọn chĩa vào tâm
    final head = _startDeg + frac * _sweepDeg;
    final needle = Path()
      ..addPolygon([
        _polar(c, r * _faceR, head - 2.4),
        _polar(c, r * _faceR, head + 2.4),
        _polar(c, r * 0.62, head),
      ], true);
    canvas.drawPath(
      needle.shift(Offset(0, r * 0.025)),
      Paint()..color = Colors.black.withValues(alpha: 0.55),
    );
    canvas.drawPath(
      needle,
      Paint()
        ..color = Color.lerp(_red, _amber, brake)!
        ..maskFilter = MaskFilter.blur(
          BlurStyle.normal,
          r * (0.04 + 0.03 * strength),
        ),
    );
    canvas.drawPath(needle, Paint()..color = Colors.white);

    _paintStatus(canvas, c, r);
  }

  /// Dòng trạng thái dưới chữ KM/H.
  void _paintStatus(Canvas canvas, Offset c, double r) {
    if (status == null) return;
    final st = TextPainter(
      text: TextSpan(
        text: status,
        style: TextStyle(
          color: Colors.white70,
          fontFamily: font,
          fontSize: r * 0.058,
          height: 1,
          letterSpacing: r * 0.014,
          fontWeight: FontWeight.w800,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    st.paint(canvas, c + Offset(-st.width / 2, r * 0.5 - st.height / 2));
  }

  @override
  bool shouldRepaint(_DialLivePainter old) =>
      old.speed != speed ||
      old.rpm != rpm ||
      old.trend != trend ||
      old.pulse != pulse ||
      old.color != color ||
      old.limit != limit ||
      old.maxSpeed != maxSpeed ||
      old.status != status ||
      old.font != font;
}

/// Cả cụm đồng hồ trên nền kính tổ ong.
///
/// Các ô thông tin giữ vị trí như cụm đồng hồ xe thật nhưng mang số liệu của
/// chuyến đi: đồng hồ trái bấm giờ từ lúc bắt đầu tới điểm đến (vòng ngoài
/// là kim giây), đồng hồ phải là quãng đường còn lại (vơi dần như mức xăng),
/// vòng tua của mặt chính là vòng tua tượng trưng suy ra từ vận tốc,
/// góc trên trái là thời gian từ lúc mở app, công tơ mét là quãng đường thực
/// đi của cả phiên.
///
/// Đặt trong khung có kích thước xác định thì cụm đồng hồ tràn kín khung và
/// tự chọn bố cục ngang hay dọc theo tỉ lệ khung. Khung không giới hạn chiều
/// cao thì [tall] chọn tỉ lệ: cao (mặt vận tốc gần hết bề ngang) hay thấp.
class SupercarCluster extends StatefulWidget {
  const SupercarCluster({
    super.key,
    required this.speed,
    required this.color,
    required this.remaining,
    required this.total,
    required this.etaSeconds,
    required this.now,
    required this.trip,
    required this.session,
    required this.status,
    required this.instruction,
    this.alert = false,
    this.turnDistance,
    this.icon,
    this.limit,
    this.tall = false,
  });

  final double speed;
  final Color color;
  final int? limit;
  final double remaining; // mét
  final double total; // mét
  final double etaSeconds;
  final DateTime now;

  /// Số liệu từ lúc bắt đầu đi tới điểm đến hiện tại.
  final TripStats trip;

  /// Số liệu từ lúc mở app.
  final TripStats session;
  final String status;
  final String instruction;

  /// Đang quá tốc độ: vành đồng hồ nháy đỏ.
  final bool alert;

  /// Khoảng cách tới khúc rẽ kế tiếp, ví dụ "140 m"; null thì không hiện.
  final String? turnDistance;
  final IconData? icon;
  final bool tall;

  @override
  State<SupercarCluster> createState() => _SupercarClusterState();
}

class _SupercarClusterState extends State<SupercarCluster>
    with TickerProviderStateMixin {
  /// Kim quét hết thang đo rồi trở về, một lần lúc mở màn hình.
  late final _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1700),
  )..forward();
  late final _pulse = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 450),
  );

  @override
  void initState() {
    super.initState();
    _syncPulse();
  }

  @override
  void didUpdateWidget(SupercarCluster old) {
    super.didUpdateWidget(old);
    if (old.alert != widget.alert) _syncPulse();
  }

  void _syncPulse() {
    if (widget.alert) {
      // Nháy vài nhịp để gây chú ý rồi giữ sáng đỏ: quá tốc độ kéo dài sẽ
      // không bắt màn hình vẽ lại liên tục.
      _pulse.repeat(reverse: true, count: _pulseBeats).whenCompleteOrCancel(() {
        if (mounted && widget.alert && !_pulse.isAnimating) _pulse.value = 1;
      });
    } else {
      _pulse.animateTo(0, duration: const Duration(milliseconds: 200));
    }
  }

  @override
  void dispose() {
    _intro.dispose();
    _pulse.dispose();
    super.dispose();
  }

  static const _pulseBeats = 7;

  double get _sweep {
    final t = _intro.value;
    if (t >= 1) return 0;
    return t < 0.5
        ? Curves.easeOutCubic.transform(t * 2)
        : 1 - Curves.easeInOutCubic.transform(t * 2 - 1);
  }

  static const _label = TextStyle(
    color: Colors.white54,
    fontSize: 12,
    height: 1.2,
    letterSpacing: 1.6,
    fontWeight: FontWeight.w700,
  );
  static const _big = TextStyle(
    color: Colors.white,
    fontSize: 26,
    height: 1.05,
    fontStyle: FontStyle.italic,
    fontWeight: FontWeight.w900,
    fontFeatures: _tabular,
  );

  @override
  Widget build(BuildContext context) => LayoutBuilder(
    builder: (context, box) {
      // Khung có kích thước xác định thì cụm đồng hồ tràn kín khung: bề ngang
      // thiết kế cố định, chiều cao co giãn theo tỉ lệ khung. Không thì dùng
      // một trong hai tỉ lệ mặc định theo [SupercarCluster.tall].
      final fill =
          box.hasBoundedWidth && box.hasBoundedHeight && box.maxWidth > 0;
      final height = fill
          ? (_width * box.maxHeight / box.maxWidth).clamp(340.0, 1100.0)
          : (widget.tall ? 596.0 : 372.0);
      return _layout(context, height);
    },
  );

  static const _width = 660.0;

  Widget _layout(BuildContext context, double height) {
    final w = widget;
    // Khung cao thì xếp dọc: mặt chính ở trên, hai đồng hồ phụ ở hai góc dưới.
    final tall = height >= 480;
    final color = w.color;
    // Tôn trọng cài đặt "giảm chuyển động" của máy.
    final still = MediaQuery.disableAnimationsOf(context);

    const width = _width;
    const miniSide = 12.0;
    final double dial, dialTop, mini, miniTop;
    if (tall) {
      // Dải dưới (đồng hồ phụ, chỉ dẫn, công tơ mét) neo vào đáy khung.
      dial = (height - 156).clamp(300.0, 440.0);
      dialTop = 12 + math.max(0, (height - 156 - dial) / 2);
      mini = 170;
      miniTop = height - 206;
    } else {
      dial = (height - 56).clamp(280.0, 340.0);
      dialTop = 14 + math.max(0, (height - 56 - dial) / 2);
      mini = 146;
      miniTop = dialTop + dial / 2 - 88;
    }
    final dialCenter = Offset(width / 2, dialTop + dial / 2);
    // Chỉ dẫn nằm cạnh phần cong phía dưới của mặt chính: mặt càng to thì
    // chừa cho chữ càng ít.
    final guideWidth =
        (width / 2 - math.sqrt(math.max(0, dial * dial / 4 - 100 * 100)) - 30)
            .clamp(120.0, 180.0);

    final km = w.remaining >= 995;
    final distValue = km
        ? (w.remaining / 1000).toStringAsFixed(w.remaining < 99500 ? 1 : 0)
        : '${(w.remaining / 10).round() * 10}';
    final arrive = w.now.add(Duration(seconds: w.etaSeconds.round()));
    final elapsed = w.trip.elapsed(w.now);

    final turn = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (w.icon != null) Icon(w.icon, size: dial * 0.085, color: _red),
        if (w.turnDistance != null) ...[
          SizedBox(width: dial * 0.012),
          Text(
            w.turnDistance!,
            style: TextStyle(
              color: _red,
              fontSize: dial * 0.06,
              height: 1,
              fontStyle: FontStyle.italic,
              fontWeight: FontWeight.w900,
              shadows: [Shadow(color: _red, blurRadius: dial * 0.03)],
            ),
          ),
        ],
      ],
    );
    final guide = Row(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        if (w.icon != null) ...[
          Icon(w.icon, size: 22, color: color),
          const SizedBox(width: 6),
        ],
        Flexible(
          child: Text(
            w.instruction,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 16,
              height: 1.25,
              fontWeight: FontWeight.w700,
            ),
          ),
        ),
      ],
    );

    Widget corner(String title, String value, CrossAxisAlignment align) =>
        Column(
          crossAxisAlignment: align,
          children: [
            Text(title, style: _label),
            Text(value, style: _big),
          ],
        );
    Widget caption(String text) => SizedBox(
      width: mini + miniSide * 2,
      child: Text(
        text,
        maxLines: 1,
        softWrap: false,
        textAlign: TextAlign.center,
        style: _label.copyWith(fontSize: 11, letterSpacing: 1),
      ),
    );
    final tabs = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        _Tab('AVG', w.trip.avgKmh.round(), color),
        const SizedBox(width: 10),
        _Tab('MAX', w.trip.maxKmh.round(), color),
      ],
    );
    final tripDist = 'TRIP  ${fmtDist(w.trip.distance)}';

    // Lớp riêng để cụm đồng hồ vẽ lại không kéo theo phần còn lại của màn hình.
    return RepaintBoundary(
      child: FittedBox(
        fit: BoxFit.contain,
        child: SizedBox(
          width: width,
          height: height,
          child: Stack(
            children: [
              Positioned.fill(
                child: RepaintBoundary(
                  child: CustomPaint(
                    painter: _ClusterBgPainter(color, dialCenter, dial / 2, [
                      for (final x in [miniSide, width - miniSide - mini])
                        Rect.fromLTWH(x, miniTop, mini, mini),
                    ]),
                  ),
                ),
              ),
              Positioned(
                left: 30,
                top: 18,
                child: corner(
                  'SESSION',
                  fmtClock(w.session.elapsed(w.now)),
                  CrossAxisAlignment.start,
                ),
              ),
              Positioned(
                right: 30,
                top: 18,
                child: corner('TIME', _hhmm(w.now), CrossAxisAlignment.end),
              ),
              Positioned(
                left: miniSide,
                top: miniTop,
                child: _MiniGauge(
                  size: mini,
                  // Vòng ngoài chạy như kim giây của đồng hồ bấm giờ
                  fraction: (elapsed.inSeconds % 60 + 1) / 60,
                  segments: 30,
                  value: fmtClock(elapsed),
                  unit: elapsed.inHours > 0 ? 'HR' : 'MIN',
                  label: 'ELAPSED',
                  color: color,
                ),
              ),
              Positioned(
                left: 0,
                top: miniTop + mini + 5,
                child: caption('MOVING ${fmtClock(w.trip.moving)}'),
              ),
              Positioned(
                right: miniSide,
                top: miniTop,
                child: _MiniGauge(
                  size: mini,
                  fraction: w.total > 0 ? w.remaining / w.total : 0,
                  segments: 24,
                  value: distValue,
                  unit: km ? 'km' : 'm',
                  label: 'REMAINING',
                  color: color,
                ),
              ),
              Positioned(
                right: 0,
                top: miniTop + mini + 5,
                child: caption('ETA ${_hhmm(arrive)} · ${_eta(w.etaSeconds)}'),
              ),
              Positioned(
                left: (width - dial) / 2,
                top: dialTop,
                child: AnimatedBuilder(
                  animation: Listenable.merge([_intro, _pulse]),
                  builder: (context, _) => SupercarGauge(
                    speed: w.speed,
                    color: color,
                    limit: w.limit,
                    size: dial,
                    top: turn,
                    status: w.status,
                    sweep: still ? 0 : _sweep,
                    pulse: still ? (w.alert ? 1 : 0) : _pulse.value,
                  ),
                ),
              ),
              if (tall) ...[
                Positioned(
                  left: 0,
                  right: 0,
                  top: height - 132,
                  child: Center(child: tabs),
                ),
                Positioned(
                  left: 200,
                  right: 200,
                  top: height - 96,
                  child: Center(child: guide),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: height - 44,
                  child: Column(
                    children: [
                      _Odometer(w.session.distance, color),
                      Text(tripDist, style: _label.copyWith(fontSize: 11)),
                    ],
                  ),
                ),
              ] else ...[
                Positioned(
                  left: 24,
                  top: dialCenter.dy + 96,
                  width: guideWidth,
                  child: guide,
                ),
                Positioned(
                  right: 24,
                  top: dialCenter.dy + 92,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: [
                      const Text('ODO', style: _label),
                      const SizedBox(height: 2),
                      _Odometer(w.session.distance, color),
                      const SizedBox(height: 4),
                      Text(tripDist, style: _label.copyWith(fontSize: 11)),
                    ],
                  ),
                ),
                Positioned(
                  left: 0,
                  right: 0,
                  top: dialTop + dial + 8,
                  child: Center(child: tabs),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// Thời gian còn lại, gọn kiểu đồng hồ xe: "9 MIN", "1 H 05 MIN".
String _eta(double seconds) {
  final mins = (seconds / 60).ceil();
  if (mins < 60) return '$mins MIN';
  return '${mins ~/ 60} H ${(mins % 60).toString().padLeft(2, '0')} MIN';
}

String _hhmm(DateTime t) =>
    '${t.hour.toString().padLeft(2, '0')}:${t.minute.toString().padLeft(2, '0')}';

/// Thẻ nhỏ vát cạnh dưới chân mặt chính: nhãn và một số đo vận tốc.
class _Tab extends StatelessWidget {
  const _Tab(this.label, this.value, this.color);
  final String label;
  final int value;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Transform(
      transform: Matrix4.skewX(-0.3),
      alignment: Alignment.center,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
        decoration: BoxDecoration(
          color: _ink.withValues(alpha: 0.85),
          border: Border.all(color: color.withValues(alpha: 0.55)),
        ),
        child: Transform(
          transform: Matrix4.skewX(0.3),
          alignment: Alignment.center,
          child: Text.rich(
            TextSpan(
              children: [
                TextSpan(
                  text: '$label ',
                  style: TextStyle(color: color, fontSize: 11),
                ),
                TextSpan(text: '$value'),
              ],
            ),
            style: const TextStyle(
              color: Colors.white,
              fontSize: 15,
              height: 1.1,
              letterSpacing: 1,
              fontStyle: FontStyle.italic,
              fontWeight: FontWeight.w900,
              fontFeatures: _tabular,
            ),
          ),
        ),
      ),
    );
  }
}

/// Công tơ mét sáu ô số, các số 0 đứng đầu để mờ như trên xe thật.
class _Odometer extends StatelessWidget {
  const _Odometer(this.meters, this.color);
  final double meters;
  final Color color;

  @override
  Widget build(BuildContext context) {
    final km = (meters / 1000).clamp(0, 9999.9).toStringAsFixed(1);
    final pad = '0' * (6 - km.length);
    return Text.rich(
      TextSpan(
        children: [
          TextSpan(
            text: pad,
            style: const TextStyle(color: Colors.white24),
          ),
          TextSpan(text: km),
          TextSpan(
            text: ' km',
            style: TextStyle(color: color, fontSize: 13, letterSpacing: 1),
          ),
        ],
      ),
      style: const TextStyle(
        color: Colors.white,
        fontSize: 22,
        height: 1.1,
        letterSpacing: 2.5,
        fontStyle: FontStyle.italic,
        fontWeight: FontWeight.w900,
        fontFeatures: _tabular,
      ),
    );
  }
}

class _MiniGauge extends StatelessWidget {
  const _MiniGauge({
    required this.size,
    required this.fraction,
    required this.segments,
    required this.value,
    required this.unit,
    required this.label,
    required this.color,
  });

  final double size;
  final double fraction;
  final int segments;
  final String value;
  final String unit;
  final String label;
  final Color color;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: size,
      height: size,
      child: CustomPaint(
        painter: _MiniPainter(fraction.clamp(0, 1).toDouble(), segments, color),
        child: Stack(
          alignment: Alignment.center,
          children: [
            Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                SizedBox(
                  width: size * 0.56,
                  height: size * 0.25,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      value,
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: size * 0.25,
                        height: 1,
                        fontStyle: FontStyle.italic,
                        fontWeight: FontWeight.w900,
                        fontFeatures: _tabular,
                        shadows: [
                          Shadow(color: color, blurRadius: size * 0.06),
                        ],
                      ),
                    ),
                  ),
                ),
                Text(
                  unit,
                  style: TextStyle(
                    color: Colors.white70,
                    fontSize: size * 0.085,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ],
            ),
            Align(
              alignment: const Alignment(0, 0.74),
              child: Text(
                label,
                style: TextStyle(
                  color: color,
                  fontSize: size * 0.068,
                  letterSpacing: 1,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _MiniPainter extends CustomPainter {
  _MiniPainter(this.fraction, this.segments, this.color);
  final double fraction;
  final int segments;
  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final c = size.center(Offset.zero);
    final r = size.width / 2;
    final face = Rect.fromCircle(center: c, radius: r * 0.92);
    // Vành kim loại, gờ sáng, rồi mặt kính lõm bên trong
    canvas.drawCircle(c, r, Paint()..color = _ink);
    canvas.drawCircle(
      c,
      r * 0.96,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.07
        ..shader = const SweepGradient(
          colors: [
            Color(0xFF30363E),
            Color(0xFFB4BDC8),
            Color(0xFF1A1D22),
            Color(0xFF6B7480),
            Color(0xFF15181C),
            Color(0xFF8E98A4),
            Color(0xFF30363E),
          ],
          stops: [0, 0.14, 0.3, 0.5, 0.68, 0.86, 1],
        ).createShader(face),
    );
    canvas.drawCircle(
      c,
      r * 0.92,
      Paint()
        ..shader = RadialGradient(
          center: const Alignment(-0.3, -0.5),
          radius: 1.1,
          colors: [
            Color.lerp(const Color(0xFF1A1F26), color, 0.1)!,
            const Color(0xFF07090C),
            const Color(0xFF020304),
          ],
          stops: const [0, 0.6, 1],
        ).createShader(face),
    );
    canvas.drawCircle(
      c,
      r * 0.92,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.transparent,
            Colors.transparent,
            Colors.black.withValues(alpha: 0.75),
          ],
          stops: const [0, 0.86, 1],
        ).createShader(face),
    );
    canvas.drawCircle(
      c,
      r * 0.92,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.02
        ..color = color.withValues(alpha: 0.85),
    );
    canvas.drawCircle(
      c,
      r * 0.68,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = r * 0.008
        ..color = Colors.white.withValues(alpha: 0.2),
    );

    final step = _sweepDeg / segments;
    final lit = fraction > 0.005 ? (fraction * segments).ceil() : 0;
    final on = Path(), off = Path();
    Path? head;
    for (var i = 0; i < segments; i++) {
      final a0 = _startDeg + i * step + step * 0.18;
      final a1 = _startDeg + (i + 1) * step - step * 0.18;
      final seg = Path()
        ..addPolygon([
          _polar(c, r * 0.71, a0),
          _polar(c, r * 0.85, a0),
          _polar(c, r * 0.85, a1),
          _polar(c, r * 0.71, a1),
        ], true);
      (i < lit ? on : off).addPath(seg, Offset.zero);
      if (i == lit - 1) head = seg;
    }
    canvas.drawPath(off, Paint()..color = Colors.white.withValues(alpha: 0.13));
    canvas.drawPath(on, Paint()..color = Colors.white.withValues(alpha: 0.92));
    // Vạch dẫn đầu mang màu chủ đạo và phát sáng
    if (head != null) {
      canvas.drawPath(
        head,
        Paint()
          ..color = color
          ..maskFilter = MaskFilter.blur(BlurStyle.normal, r * 0.08),
      );
      canvas.drawPath(head, Paint()..color = color);
    }
  }

  @override
  bool shouldRepaint(_MiniPainter old) =>
      old.fraction != fraction ||
      old.segments != segments ||
      old.color != color;
}

/// Nền cụm đồng hồ, tràn kín khung. Tạo chiều sâu bằng các lớp chồng nhau:
/// sàn kính tối với các tia và vòng hội tụ về mặt chính như nhìn vào đường
/// hầm, tổ ong ở hai bên, bóng đổ dưới từng mặt đồng hồ, tối dần ra mép, và
/// viền hai lớp có cạnh bắt sáng.
class _ClusterBgPainter extends CustomPainter {
  _ClusterBgPainter(this.color, this.dial, this.dialR, this.wells);
  final Color color;
  final Offset dial;
  final double dialR;

  /// Khung bao của các đồng hồ phụ, để vẽ bóng đổ bên dưới chúng.
  final List<Rect> wells;

  /// Bóng đổ mềm của một mặt tròn, lệch xuống dưới. Dùng gradient thay cho
  /// làm nhoè để GPU đỡ việc.
  void _dropShadow(Canvas canvas, Offset c, double r) {
    final rect = Rect.fromCircle(
      center: c + Offset(0, r * 0.09),
      radius: r * 1.3,
    );
    canvas.drawOval(
      rect,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Colors.black,
            Colors.black.withValues(alpha: 0.85),
            Colors.transparent,
          ],
          stops: const [0, 0.72, 1],
        ).createShader(rect),
    );
  }

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width, h = size.height;
    final all = Offset.zero & size;
    const cut = 26.0;
    Path octagon(double inset) {
      final c = cut - inset * 0.4;
      return Path()..addPolygon([
        Offset(c + inset, inset),
        Offset(w - c - inset, inset),
        Offset(w - inset, c + inset),
        Offset(w - inset, h - c - inset),
        Offset(w - c - inset, h - inset),
        Offset(c + inset, h - inset),
        Offset(inset, h - c - inset),
        Offset(inset, c + inset),
      ], true);
    }

    final frame = octagon(1.5);
    canvas.save();
    canvas.clipPath(frame);

    // Sàn kính: sáng quanh mặt chính, tối dần ra xa
    final far = math.max(w, h);
    final glow = Rect.fromCircle(center: dial, radius: far * 0.75);
    canvas.drawRect(
      all,
      Paint()
        ..shader = RadialGradient(
          colors: [
            Color.lerp(const Color(0xFF161B22), color, 0.2)!,
            const Color(0xFF0B0E13),
            const Color(0xFF020304),
          ],
          stops: const [0, 0.5, 1],
        ).createShader(glow),
    );

    // Đường hầm: tia và vòng hội tụ về tâm mặt chính
    final tunnel = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..shader = RadialGradient(
        colors: [
          color.withValues(alpha: 0.22),
          Colors.white.withValues(alpha: 0.05),
          Colors.transparent,
        ],
        stops: const [0, 0.5, 1],
      ).createShader(glow);
    final rays = Path();
    for (var a = 7.5; a < 360; a += 15) {
      rays
        ..moveTo(_polar(dial, dialR, a).dx, _polar(dial, dialR, a).dy)
        ..lineTo(_polar(dial, far, a).dx, _polar(dial, far, a).dy);
    }
    for (final k in [1.22, 1.55, 2.0, 2.6]) {
      rays.addOval(Rect.fromCircle(center: dial, radius: dialR * k));
    }
    canvas.drawPath(rays, tunnel);

    // Tổ ong đậm ở hai mép, nhạt dần vào giữa
    canvas.drawPath(
      _hexLattice(
        all,
        8,
        // Bỏ các ô nằm dưới mặt chính và dải giữa vốn gần như trong suốt.
        skip: (p) =>
            (p - dial).distance < dialR * 0.95 ||
            (p.dx - w / 2).abs() < w * 0.1,
      ),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..shader = LinearGradient(
          colors: [
            Colors.white.withValues(alpha: 0.12),
            Colors.white.withValues(alpha: 0.02),
            Colors.white.withValues(alpha: 0.12),
          ],
        ).createShader(all),
    );

    // Thanh chéo toả ra bốn phía từ mặt chính
    for (final a in [232.0, 308.0, 128.0, 52.0]) {
      final strut = Path()
        ..addPolygon([
          _polar(dial, dialR * 0.98, a - 1.6),
          _polar(dial, dialR * 0.98, a + 1.6),
          _polar(dial, dialR * 1.34, a + 0.5),
          _polar(dial, dialR * 1.34, a - 0.5),
        ], true);
      canvas.drawPath(
        strut.shift(const Offset(0, 5)),
        Paint()..color = Colors.black.withValues(alpha: 0.6),
      );
      canvas.drawPath(
        strut,
        Paint()
          ..color = color.withValues(alpha: 0.6)
          ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
      );
      canvas.drawPath(
        strut,
        Paint()..color = Colors.white.withValues(alpha: 0.85),
      );
    }

    // Hai tấm giáp ôm hai bên mặt chính
    for (final side in [180.0, 0.0]) {
      for (var k = 0; k < 2; k++) {
        final spread = 30.0 - k * 9;
        final r0 = dialR * (1.035 + k * 0.06);
        final r1 = r0 + dialR * 0.03;
        final blade = Path()
          ..arcTo(
            Rect.fromCircle(center: dial, radius: r0),
            _rad(side - spread),
            _rad(spread * 2),
            true,
          )
          ..arcTo(
            Rect.fromCircle(center: dial, radius: r1),
            _rad(side + spread - 6),
            _rad(-(spread * 2 - 12)),
            false,
          )
          ..close();
        final col = k == 0 ? color : _red;
        canvas.drawPath(
          blade,
          Paint()
            ..color = col.withValues(alpha: 0.5)
            ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 5),
        );
        canvas.drawPath(
          blade,
          Paint()..color = col.withValues(alpha: k == 0 ? 0.9 : 0.7),
        );
      }
    }

    // Bóng đổ dưới các mặt đồng hồ: chúng nổi lên khỏi nền
    _dropShadow(canvas, dial, dialR);
    for (final well in wells) {
      _dropShadow(canvas, well.center, well.width / 2);
    }

    // Tối dần ra mép khung
    canvas.drawRect(
      all,
      Paint()
        ..shader = RadialGradient(
          radius: 0.85,
          colors: [
            Colors.transparent,
            Colors.transparent,
            Colors.black.withValues(alpha: 0.6),
          ],
          stops: const [0, 0.6, 1],
        ).createShader(all),
    );
    canvas.restore();

    // Viền hai lớp: mép ngoài phát sáng, gờ trong bắt sáng từ trên xuống
    canvas.drawPath(
      frame,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 6
        ..color = color.withValues(alpha: 0.35)
        ..maskFilter = const MaskFilter.blur(BlurStyle.normal, 6),
    );
    canvas.drawPath(
      frame,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2.5
        ..color = color.withValues(alpha: 0.85),
    );
    canvas.drawPath(
      octagon(8),
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..shader = LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            Colors.white.withValues(alpha: 0.35),
            Colors.white.withValues(alpha: 0.04),
            Colors.black.withValues(alpha: 0.6),
          ],
        ).createShader(all),
    );
  }

  @override
  bool shouldRepaint(_ClusterBgPainter old) =>
      old.color != color ||
      old.dial != dial ||
      old.dialR != dialR ||
      !_sameRects(old.wells, wells);

  static bool _sameRects(List<Rect> a, List<Rect> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }
}
