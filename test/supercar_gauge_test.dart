import 'package:early_trip/trip_stats.dart';
import 'package:early_trip/widgets/supercar_gauge.dart';
import 'package:material_ui/material_ui.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('gaugeMax đặt ngưỡng giới hạn quanh giữa thang đo', () {
    expect(gaugeMax(null), 240);
    expect(gaugeMax(30), 80);
    expect(gaugeMax(60), 120);
    expect(gaugeMax(90), 200);
    expect(gaugeMax(200), 240);
  });

  test('vòng tua cao theo vận tốc, vọt khi tăng tốc, tụt khi giảm tốc', () {
    expect(revFor(0.2, 0), lessThan(revFor(0.5, 0)));
    expect(revFor(0.5, 0), lessThan(revFor(0.9, 0)));
    expect(revFor(0.5, 1), greaterThan(revFor(0.5, 0)));
    expect(revFor(0.5, -1), lessThan(revFor(0.5, 0)));
    for (final f in [-1.0, 0.0, 0.5, 1.0, 3.0]) {
      for (final t in [-1.0, 0.0, 1.0]) {
        expect(revFor(f, t), inInclusiveRange(0.0, 1.0));
      }
    }
  });

  for (final tall in [false, true]) {
    testWidgets('cụm đồng hồ hiện đủ số liệu chuyến đi (tall: $tall)', (
      t,
    ) async {
      final now = DateTime(2026, 12, 9, 10, 45, 37);
      Widget app(double speed, {bool alert = false}) => MaterialApp(
        home: Material(
          child: SupercarCluster(
            speed: speed,
            color: Colors.cyan,
            alert: alert,
            limit: 60,
            remaining: 3400,
            total: 9800,
            etaSeconds: 540,
            now: now,
            trip: TripStats(
              startedAt: now.subtract(const Duration(seconds: 757)),
            ),
            session: TripStats(
              startedAt: now.subtract(const Duration(seconds: 5025)),
            )..distance = 12430,
            status: 'CRUISING',
            instruction: 'Rẽ phải',
            turnDistance: '140 m',
            icon: Icons.turn_right,
            tall: tall,
          ),
        ),
      );
      await t.pumpWidget(app(40));
      await t.pump(const Duration(seconds: 2));
      expect(find.text('40'), findsOneWidget);
      expect(find.text('1:23:45'), findsOneWidget); // từ lúc mở app
      expect(find.text('12:37'), findsOneWidget); // từ lúc bắt đầu chuyến
      expect(find.text('10:45'), findsOneWidget);
      expect(find.text('ETA 10:54 · 9 MIN'), findsOneWidget);
      expect(find.textContaining('12.4', findRichText: true), findsOneWidget);

      // Tăng tốc, giảm tốc rồi quá tốc độ: không lỗi vẽ, không tràn khung.
      await t.pumpWidget(app(58));
      await t.pump(const Duration(milliseconds: 300));
      await t.pumpWidget(app(30));
      await t.pump(const Duration(milliseconds: 300));
      await t.pumpWidget(app(72, alert: true));
      await t.pump(const Duration(milliseconds: 300));
      expect(find.text('72'), findsOneWidget);
      expect(t.takeException(), isNull);
    });
  }

  group('tiết kiệm pin', () {
    final now = DateTime(2026, 12, 9, 10, 45, 37);
    Widget app(double speed, {bool alert = false}) => MaterialApp(
      home: Material(
        child: SupercarCluster(
          speed: speed,
          color: Colors.cyan,
          alert: alert,
          limit: 60,
          remaining: 3400,
          total: 9800,
          etaSeconds: 540,
          now: now,
          trip: TripStats(startedAt: now),
          session: TripStats(startedAt: now),
          status: 'CRUISING',
          instruction: 'Rẽ phải',
        ),
      ),
    );

    testWidgets('GPS dao động dưới 1 km/h không gây hoạt ảnh', (t) async {
      await t.pumpWidget(app(43.2));
      await t.pumpAndSettle();
      for (final v in [43.4, 42.8, 43.1, 43.3]) {
        await t.pumpWidget(app(v));
        expect(t.binding.hasScheduledFrame, isFalse, reason: 'vận tốc $v');
      }
    });

    testWidgets('quá tốc độ kéo dài: nháy vài nhịp rồi đứng yên', (t) async {
      await t.pumpWidget(app(72, alert: true));
      await t.pump(const Duration(milliseconds: 500));
      expect(t.binding.hasScheduledFrame, isTrue);
      // pumpAndSettle sẽ quá giờ nếu hoạt ảnh lặp vô hạn.
      await t.pumpAndSettle();
      expect(t.binding.hasScheduledFrame, isFalse);

      // Hết quá tốc độ rồi quá lại thì nháy lại.
      await t.pumpWidget(app(50));
      await t.pumpAndSettle();
      await t.pumpWidget(app(72, alert: true));
      await t.pump(const Duration(milliseconds: 100));
      expect(t.binding.hasScheduledFrame, isTrue);
      await t.pumpAndSettle();
    });
  });
}
