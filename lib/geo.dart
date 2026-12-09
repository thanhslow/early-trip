import 'dart:math' as math;

import 'package:latlong2/latlong.dart';

const _r = 6371000.0;
double _rad(double d) => d * math.pi / 180;

double haversine(LatLng a, LatLng b) {
  final dLat = _rad(b.latitude - a.latitude);
  final dLon = _rad(b.longitude - a.longitude);
  final h =
      math.pow(math.sin(dLat / 2), 2) +
      math.cos(_rad(a.latitude)) *
          math.cos(_rad(b.latitude)) *
          math.pow(math.sin(dLon / 2), 2);
  return 2 * _r * math.asin(math.min(1, math.sqrt(h)));
}

/// Hướng đi từ [a] tới [b], độ, 0 là bắc, tăng theo chiều kim đồng hồ.
double bearing(LatLng a, LatLng b) {
  final la = _rad(a.latitude), lb = _rad(b.latitude);
  final dLon = _rad(b.longitude - a.longitude);
  final y = math.sin(dLon) * math.cos(lb);
  final x =
      math.cos(la) * math.sin(lb) -
      math.sin(la) * math.cos(lb) * math.cos(dLon);
  return (math.atan2(y, x) * 180 / math.pi + 360) % 360;
}

List<double> cumulative(List<LatLng> pts) {
  final out = List<double>.filled(pts.length, 0);
  for (var i = 1; i < pts.length; i++) {
    out[i] = out[i - 1] + haversine(pts[i - 1], pts[i]);
  }
  return out;
}

class Snap {
  final int segment;
  final double offRoute; // mét, khoảng cách từ vị trí tới tuyến
  final double along; // mét, tính từ đầu tuyến
  const Snap(this.segment, this.offRoute, this.along);
}

/// Tìm điểm gần nhất trên tuyến trong khoảng đoạn [from, to].
Snap snapToRoute(
  LatLng p,
  List<LatLng> pts,
  List<double> cum, {
  int from = 0,
  int? to,
}) {
  if (pts.length < 2) return const Snap(0, 0, 0);
  final last = pts.length - 2;
  final a = from.clamp(0, last);
  final b = (to ?? last).clamp(a, last);
  final cosLat = math.cos(_rad(p.latitude));
  double x(LatLng q) => _rad(q.longitude - p.longitude) * cosLat * _r;
  double y(LatLng q) => _rad(q.latitude - p.latitude) * _r;

  var best = Snap(a, double.infinity, cum[a]);
  for (var i = a; i <= b; i++) {
    final x1 = x(pts[i]), y1 = y(pts[i]);
    final x2 = x(pts[i + 1]), y2 = y(pts[i + 1]);
    final dx = x2 - x1, dy = y2 - y1;
    final len2 = dx * dx + dy * dy;
    final t = len2 == 0 ? 0.0 : ((-x1 * dx - y1 * dy) / len2).clamp(0.0, 1.0);
    final px = x1 + t * dx, py = y1 + t * dy;
    final d = math.sqrt(px * px + py * py);
    if (d < best.offRoute) {
      best = Snap(i, d, cum[i] + t * (cum[i + 1] - cum[i]));
    }
  }
  return best;
}

/// Giải mã polyline dạng mã hoá của Google.
List<LatLng> decodePolyline(String s) {
  final out = <LatLng>[];
  var i = 0, lat = 0, lng = 0;
  int next() {
    var shift = 0, result = 0, b = 0;
    do {
      b = s.codeUnitAt(i++) - 63;
      result |= (b & 0x1f) << shift;
      shift += 5;
    } while (b >= 0x20);
    return (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
  }

  while (i < s.length) {
    lat += next();
    lng += next();
    out.add(LatLng(lat / 1e5, lng / 1e5));
  }
  return out;
}
