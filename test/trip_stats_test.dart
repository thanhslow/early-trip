import 'package:early_trip/models.dart';
import 'package:early_trip/trip_stats.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';

/// 0.0001 độ vĩ ~ 11.12 m.
LatLng _at(int steps) => LatLng(10 + steps * 0.0001, 106);

void main() {
  final t0 = DateTime(2026, 1, 1, 8);
  DateTime sec(int s) => t0.add(Duration(seconds: s));

  test('cộng quãng đường và thời gian lăn bánh khi đang chạy', () {
    final s = TripStats(startedAt: t0);
    for (var i = 0; i <= 10; i++) {
      s.add(sec(i), _at(i), 40);
    }
    expect(s.distance, closeTo(111.2, 0.5));
    expect(s.moving, const Duration(seconds: 10));
    expect(s.avgKmh, closeTo(40, 0.3));
    expect(s.maxKmh, 40);
  });

  test('trung bình không vượt mức cao nhất khi toạ độ nhảy xa', () {
    final s = TripStats(startedAt: t0);
    s.add(sec(0), _at(0), 30);
    s.add(sec(1), _at(5), 30); // 55 m trong 1 giây ~ 200 km/h theo toạ độ
    expect(s.avgKmh, 30);
  });

  test('đứng yên thì không cộng độ trôi của GPS', () {
    final s = TripStats(startedAt: t0);
    s.add(sec(0), _at(0), 0);
    s.add(sec(1), _at(3), 0);
    s.add(sec(2), _at(1), 0);
    expect(s.distance, 0);
    expect(s.moving, Duration.zero);
    expect(s.avgKmh, 0);
  });

  test('mất tín hiệu lâu thì không nối hai điểm', () {
    final s = TripStats(startedAt: t0);
    s.add(sec(0), _at(0), 40);
    s.add(sec(60), _at(500), 40);
    expect(s.distance, 0);
    s.add(sec(61), _at(501), 40);
    expect(s.distance, closeTo(11.1, 0.1));
  });

  test('pause ngắt mạch nối giữa hai chuyến', () {
    final s = TripStats(startedAt: t0);
    s.add(sec(0), _at(0), 40);
    s.pause();
    s.add(sec(1), _at(100), 40);
    expect(s.distance, 0);
  });

  test('finish đóng băng thời gian và số liệu', () {
    final s = TripStats(startedAt: t0);
    s.add(sec(0), _at(0), 40);
    s.finish(sec(90));
    s.add(sec(91), _at(1), 99);
    expect(s.elapsed(sec(500)), const Duration(seconds: 90));
    expect(s.distance, 0);
    expect(s.maxKmh, 40);
  });

  test('elapsed không âm khi đồng hồ máy bị chỉnh lùi', () {
    expect(TripStats(startedAt: t0).elapsed(sec(-5)), Duration.zero);
  });

  test('fmtClock', () {
    expect(fmtClock(Duration.zero), '00:00');
    expect(fmtClock(const Duration(minutes: 7, seconds: 5)), '07:05');
    expect(
      fmtClock(const Duration(hours: 1, minutes: 7, seconds: 5)),
      '1:07:05',
    );
    expect(fmtClock(const Duration(seconds: -3)), '00:00');
  });
}
