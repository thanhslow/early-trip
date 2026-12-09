import 'package:flutter_test/flutter_test.dart';
import 'package:latlong2/latlong.dart';
import 'package:early_trip/geo.dart';
import 'package:early_trip/models.dart';

void main() {
  test('decodePolyline giải mã đúng ví dụ chuẩn của Google', () {
    final pts = decodePolyline('_p~iF~ps|U_ulLnnqC_mqNvxq`@');
    expect(pts.length, 3);
    expect(pts[0].latitude, closeTo(38.5, 1e-5));
    expect(pts[0].longitude, closeTo(-120.2, 1e-5));
    expect(pts[2].latitude, closeTo(43.252, 1e-5));
    expect(pts[2].longitude, closeTo(-126.453, 1e-5));
  });

  test('snapToRoute tính khoảng cách dọc tuyến và độ lệch', () {
    // Tuyến đi thẳng về hướng bắc ~1113 m rồi rẽ đông
    final pts = [
      const LatLng(10.0, 106.0),
      const LatLng(10.01, 106.0),
      const LatLng(10.01, 106.01),
    ];
    final cum = cumulative(pts);
    expect(cum[1], closeTo(1112, 3));

    // Điểm ở giữa đoạn đầu, lệch sang đông khoảng 22 m
    final s = snapToRoute(const LatLng(10.005, 106.0002), pts, cum);
    expect(s.segment, 0);
    expect(s.along, closeTo(556, 3));
    expect(s.offRoute, closeTo(21.9, 1.5));

    // Điểm trên đoạn thứ hai
    final s2 = snapToRoute(const LatLng(10.01, 106.005), pts, cum);
    expect(s2.segment, 1);
    expect(s2.along, closeTo(cum[1] + 548, 4));
    expect(s2.offRoute, lessThan(1));
  });

  test('định dạng khoảng cách và thời gian', () {
    expect(fmtDist(347), '350 m');
    expect(fmtDist(2350), '2.4 km');
    expect(fmtDist(15400), '15 km');
    expect(fmtDur(125), '3 phút');
    expect(fmtDur(3900), '1 giờ 5 phút');
    expect(speakDist(320), '300 mét');
  });
}
