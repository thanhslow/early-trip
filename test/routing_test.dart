import 'dart:convert';

import 'package:early_trip/models.dart';
import 'package:early_trip/services/routing.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:latlong2/latlong.dart';

http.Response _json(Object body, [int status = 200]) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  status,
  headers: {'content-type': 'application/json; charset=utf-8'},
);

Future<T> _with<T>(
  Future<http.Response> Function(http.Request) handler,
  Future<T> Function() body,
) => http.runWithClient(body, () => MockClient(handler));

const _a = LatLng(10.7769, 106.7009);
const _b = LatLng(10.7725, 106.6981);

void main() {
  group('OsmService.search (Photon)', () {
    test('gửi đúng tham số và đọc được kết quả', () async {
      late Uri seen;
      final r = await _with((req) async {
        seen = req.url;
        return _json({
          'features': [
            {
              'properties': {
                'name': 'Chợ Bến Thành',
                'street': 'Lê Lợi',
                'district': 'Bến Thành',
                'city': 'Thành phố Hồ Chí Minh',
                'country': 'Việt Nam',
              },
              'geometry': {
                'coordinates': [106.698, 10.7725],
              },
            },
            {
              // Không có tên: dùng số nhà + đường.
              'properties': {
                'housenumber': '12',
                'street': 'Lê Lợi',
                'city': 'Huế',
              },
              'geometry': {
                'coordinates': [107.5, 16.4],
              },
            },
            {
              // Không có gì để hiển thị: bị bỏ.
              'properties': <String, dynamic>{},
              'geometry': {
                'coordinates': [1, 2],
              },
            },
          ],
        });
      }, () => OsmService().search('Chợ Bến Thành', near: _a));

      expect(seen.host, 'photon.komoot.io');
      expect(seen.queryParameters['q'], 'Chợ Bến Thành');
      expect(seen.queryParameters['lat'], '10.7769');
      expect(seen.queryParameters['lon'], '106.7009');
      expect(r.length, 2);
      expect(r[0].name, 'Chợ Bến Thành');
      expect(r[0].detail, 'Lê Lợi, Bến Thành, Thành phố Hồ Chí Minh, Việt Nam');
      expect(r[0].pos.latitude, 10.7725);
      expect(r[0].pos.longitude, 106.698);
      expect(r[1].name, '12 Lê Lợi');
      expect(r[1].detail, 'Huế');
    });

    test('máy chủ lỗi thì ném RoutingException', () async {
      expect(
        _with(
          (_) async => http.Response('down', 503),
          () => OsmService().search('abc'),
        ),
        throwsA(isA<RoutingException>()),
      );
    });
  });

  group('OsmService.route (OSRM)', () {
    Map<String, dynamic> step(
      String type,
      String? mod,
      String name,
      num dist, {
      int? exit,
    }) => {
      'name': name,
      'distance': dist,
      'maneuver': {'type': type, 'modifier': ?mod, 'exit': ?exit},
    };

    test('đọc tuyến, quãng đường, thời gian và các bước', () async {
      late Uri seen;
      final r = await _with((req) async {
        seen = req.url;
        return _json({
          'code': 'Ok',
          'routes': [
            {
              'distance': 900.0,
              'duration': 120.5,
              'geometry': {
                'coordinates': [
                  [106.7009, 10.7769],
                  [106.699, 10.775],
                  [106.6981, 10.7725],
                ],
              },
              'legs': [
                {
                  'steps': [
                    step('depart', 'right', 'Lê Thánh Tôn', 300),
                    step('new name', 'straight', 'Đổi tên', 100),
                    step('turn', 'left', 'Phan Bội Châu', 200),
                    step('roundabout', 'right', 'Lê Lợi', 150, exit: 2),
                    step('exit roundabout', 'right', 'Lê Lợi', 50),
                    step('turn', 'sharp right', '', 100),
                    step('arrive', 'right', 'Lê Lợi', 0),
                  ],
                },
              ],
            },
          ],
        });
      }, () => OsmService().route(_a, _b));

      // OSRM nhận toạ độ theo thứ tự kinh độ, vĩ độ.
      expect(seen.path, '/route/v1/driving/106.7009,10.7769;106.6981,10.7725');
      expect(seen.queryParameters['steps'], 'true');
      expect(r.points.length, 3);
      expect(r.points.first, _a);
      expect(r.distance, 900);
      expect(r.duration, 120.5);
      expect(r.steps.map((s) => s.maneuver), [
        Maneuver.depart,
        Maneuver.left,
        Maneuver.roundabout,
        Maneuver.sharpRight,
        Maneuver.arrive,
      ]);
      expect(r.steps.map((s) => s.distAlong), [0, 400, 600, 800, 900]);
      expect(r.steps[0].instruction, 'Bắt đầu đi trên Lê Thánh Tôn');
      expect(r.steps[1].instruction, 'Rẽ trái vào Phan Bội Châu');
      expect(
        r.steps[2].instruction,
        'Vào vòng xuyến, đi theo lối ra thứ 2 vào Lê Lợi',
      );
      expect(r.steps[3].instruction, 'Rẽ gắt sang phải');
    });

    test('không có đường thì báo mã lỗi của OSRM', () async {
      await expectLater(
        _with(
          (_) async => _json({'code': 'NoRoute'}, 400),
          () => OsmService().route(_a, _b),
        ),
        throwsA(
          isA<RoutingException>().having(
            (e) => e.message,
            'message',
            'Không tìm được đường (NoRoute)',
          ),
        ),
      );
    });

    test(
      'máy chủ trả về trang lỗi không phải JSON vẫn ra RoutingException',
      () async {
        await expectLater(
          _with(
            (_) async => http.Response('<html>Bad Gateway</html>', 502),
            () => OsmService().route(_a, _b),
          ),
          throwsA(isA<RoutingException>()),
        );
      },
    );
  });

  group('GoogleService', () {
    test('chưa có key thì báo ngay, không gọi mạng', () async {
      var called = false;
      Future<http.Response> h(http.Request _) async {
        called = true;
        return _json({});
      }

      await expectLater(
        _with(h, () => GoogleService('').search('abc')),
        throwsA(isA<RoutingException>()),
      );
      await expectLater(
        _with(h, () => GoogleService('').route(_a, _b)),
        throwsA(isA<RoutingException>()),
      );
      expect(called, isFalse);
    });

    test('search: tách tên và phần còn lại của địa chỉ', () async {
      final r = await _with(
        (_) async => _json({
          'status': 'OK',
          'results': [
            {
              'formatted_address': 'Chợ Bến Thành, Quận 1, Hồ Chí Minh',
              'geometry': {
                'location': {'lat': 10.7725, 'lng': 106.698},
              },
            },
          ],
        }),
        () => GoogleService('k').search('Chợ Bến Thành'),
      );
      expect(r.single.name, 'Chợ Bến Thành');
      expect(r.single.detail, 'Quận 1, Hồ Chí Minh');
    });

    test('search: ZERO_RESULTS là danh sách rỗng, lỗi khác thì ném', () async {
      expect(
        await _with(
          (_) async => _json({'status': 'ZERO_RESULTS'}),
          () => GoogleService('k').search('zzz'),
        ),
        isEmpty,
      );
      await expectLater(
        _with(
          (_) async => _json({
            'status': 'REQUEST_DENIED',
            'error_message': 'The provided API key is invalid.',
          }),
          () => GoogleService('k').search('zzz'),
        ),
        throwsA(
          isA<RoutingException>().having(
            (e) => e.message,
            'message',
            contains('The provided API key is invalid.'),
          ),
        ),
      );
    });

    test(
      'route: đọc polyline, thời gian, các bước và thêm bước đến nơi',
      () async {
        late http.Request seen;
        final r = await _with((req) async {
          seen = req;
          return _json({
            'routes': [
              {
                'distanceMeters': 1200,
                'duration': '185s',
                'polyline': {'encodedPolyline': '_p~iF~ps|U_ulLnnqC_mqNvxq`@'},
                'legs': [
                  {
                    'steps': [
                      {
                        'distanceMeters': 500,
                        'navigationInstruction': {
                          'maneuver': 'DEPART',
                          'instructions': 'Đi về hướng bắc\nĐi qua A',
                        },
                      },
                      {
                        'distanceMeters': 700,
                        'navigationInstruction': {
                          'maneuver': 'TURN_SLIGHT_LEFT',
                          'instructions': 'Chếch trái vào B',
                        },
                      },
                    ],
                  },
                ],
              },
            ],
          });
        }, () => GoogleService('my-key').route(_a, _b));

        expect(seen.method, 'POST');
        expect(seen.headers['X-Goog-Api-Key'], 'my-key');
        final sent = jsonDecode(seen.body);
        expect(sent['origin']['location']['latLng']['latitude'], 10.7769);
        expect(sent['routingPreference'], 'TRAFFIC_UNAWARE');
        expect(r.points.length, 3);
        expect(r.distance, 1200);
        expect(r.duration, 185);
        expect(r.steps.map((s) => s.maneuver), [
          Maneuver.depart,
          Maneuver.slightLeft,
          Maneuver.arrive,
        ]);
        expect(r.steps.map((s) => s.distAlong), [0, 500, 1200]);
        expect(r.steps[0].instruction, 'Đi về hướng bắc');
      },
    );

    test('route: lỗi HTTP và không có tuyến', () async {
      await expectLater(
        _with(
          (_) async => _json({
            'error': {'message': 'API key not valid'},
          }, 403),
          () => GoogleService('k').route(_a, _b),
        ),
        throwsA(
          isA<RoutingException>().having(
            (e) => e.message,
            'message',
            contains('API key not valid'),
          ),
        ),
      );
      await expectLater(
        _with((_) async => _json({}), () => GoogleService('k').route(_a, _b)),
        throwsA(isA<RoutingException>()),
      );
    });
  });

  test('định dạng khoảng cách ở các mốc biên', () {
    expect(fmtDist(0), '0 m');
    expect(fmtDist(994), '990 m');
    expect(fmtDist(1000), '1.0 km');
    expect(fmtDist(9999), '10.0 km');
    expect(fmtDist(10000), '10 km');
    expect(fmtDur(0), '0 phút');
    expect(fmtDur(60), '1 phút');
    expect(fmtDur(3600), '1 giờ 0 phút');
    expect(speakDist(1500), '1 phẩy 5 ki lô mét');
    // 995–999 m không nên hiện thành "1000 m".
    expect(fmtDist(997), isNot('1000 m'));
    expect(speakDist(990), isNot('1000 mét'));
  });
}
