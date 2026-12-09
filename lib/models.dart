import 'package:latlong2/latlong.dart';

import 'geo.dart';

enum MapProvider { osm, google }

class Place {
  final String name;
  final String detail;
  final LatLng pos;
  const Place(this.name, this.detail, this.pos);
}

/// Hướng của một khúc rẽ, dùng để chọn biểu tượng.
enum Maneuver {
  depart,
  straight,
  left,
  right,
  slightLeft,
  slightRight,
  sharpLeft,
  sharpRight,
  uturn,
  roundabout,
  arrive,
}

class RouteStep {
  final Maneuver maneuver;
  final String instruction;

  /// Khoảng cách (mét) từ đầu tuyến tới điểm thực hiện thao tác này.
  final double distAlong;
  const RouteStep(this.maneuver, this.instruction, this.distAlong);
}

class RouteInfo {
  final List<LatLng> points;
  final double distance; // mét
  final double duration; // giây
  final List<RouteStep> steps;

  /// Khoảng cách cộng dồn tới từng điểm của tuyến.
  final List<double> cum;

  RouteInfo({
    required this.points,
    required this.distance,
    required this.duration,
    required this.steps,
  }) : cum = cumulative(points);

  double get length => cum.isEmpty ? 0 : cum.last;
}

String fmtDist(double m) {
  if (m < 995) return '${(m / 10).round() * 10} m';
  if (m < 10000) return '${(m / 1000).toStringAsFixed(1)} km';
  return '${(m / 1000).round()} km';
}

String fmtDur(double s) {
  final mins = (s / 60).ceil();
  if (mins < 60) return '$mins phút';
  return '${mins ~/ 60} giờ ${mins % 60} phút';
}

/// Thời gian kiểu đồng hồ bấm giờ: "07:05" hoặc "1:07:05".
String fmtClock(Duration d) {
  final s = d.isNegative ? 0 : d.inSeconds;
  String two(int n) => n.toString().padLeft(2, '0');
  final tail = '${two(s ~/ 60 % 60)}:${two(s % 60)}';
  return s < 3600 ? tail : '${s ~/ 3600}:$tail';
}

/// Khoảng cách để đọc bằng giọng nói.
String speakDist(double m) {
  if (m < 975) return '${(m / 50).round() * 50} mét';
  final km = (m / 1000).toStringAsFixed(1);
  final text = km.endsWith('.0')
      ? km.substring(0, km.length - 2)
      : km.replaceAll('.', ' phẩy ');
  return '$text ki lô mét';
}
