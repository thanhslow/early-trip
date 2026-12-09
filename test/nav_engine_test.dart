import 'package:early_trip/models.dart';
import 'package:early_trip/nav_engine.dart';
import 'package:early_trip/services/settings.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// 1 độ vĩ ~ 111195 m, nên 0.001 độ ~ 111.2 m.
const _mPerDeg = 111195.0;

Position _pos(
  double lat,
  double lng, {
  double speed = 10,
  double accuracy = 5,
  double heading = 0,
}) => Position(
  latitude: lat,
  longitude: lng,
  timestamp: DateTime.now(),
  accuracy: accuracy,
  altitude: 0,
  altitudeAccuracy: 0,
  heading: heading,
  headingAccuracy: 0,
  speed: speed,
  speedAccuracy: 0,
);

/// Tuyến đi thẳng hướng bắc ~2224 m, rẽ trái ở ~1112 m... (thực tế rẽ sang tây).
RouteInfo _route() {
  const a = LatLng(10.0, 106.0);
  const b = LatLng(10.01, 106.0);
  const c = LatLng(10.01, 105.99);
  final legAB = 0.01 * _mPerDeg;
  return RouteInfo(
    points: const [a, b, c],
    distance: 2200,
    duration: 220,
    steps: [
      const RouteStep(Maneuver.depart, 'Bắt đầu đi trên A', 0),
      RouteStep(Maneuver.left, 'Rẽ trái vào B', legAB),
      const RouteStep(Maneuver.arrive, 'Đến nơi', 2200),
    ],
  );
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final spoken = <String>[];

  setUpAll(() {
    messenger.setMockMethodCallHandler(const MethodChannel('flutter_tts'), (
      call,
    ) async {
      if (call.method == 'speak') spoken.add(call.arguments as String);
      return 1;
    });
    for (final ch in [
      'xyz.luan/audioplayers',
      'xyz.luan/audioplayers.global',
    ]) {
      messenger.setMockMethodCallHandler(
        MethodChannel(ch),
        (call) async => null,
      );
    }
  });

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await Settings.I.load();
    Settings.I.update((s) {
      s.voiceEnabled = true;
      s.volume = 1;
      s.overspeedEnabled = true;
      s.overspeedLimit = 60;
      s.alertBeep = false;
    });
    spoken.clear();
  });

  NavEngine engine({
    bool voice = true,
    Future<RouteInfo> Function(LatLng, LatLng)? reroute,
  }) {
    final r = _route();
    final e = NavEngine(
      route: r,
      destination: r.points.last,
      voiceGuidance: voice,
      reroute: reroute,
    );
    addTearDown(e.dispose);
    return e;
  }

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 50));

  test('bám tuyến: quãng còn lại, ETA và khúc rẽ kế tiếp', () {
    final e = engine();
    e.onPosition(_pos(10.005, 106.0));
    expect(e.along, closeTo(556, 3));
    expect(e.remaining, closeTo(e.route.length - 556, 3));
    expect(e.etaSeconds, closeTo(220 * e.remaining / e.route.length, 0.5));
    expect(e.nextStep?.maneuver, Maneuver.left);
    expect(e.distToNext, closeTo(556, 3));
    expect(e.offRoute, isFalse);
    expect(e.arrived, isFalse);

    // Qua khúc rẽ thì bước kế tiếp là điểm đến.
    e.onPosition(_pos(10.01, 105.995));
    expect(e.nextStep?.maneuver, Maneuver.arrive);
  });

  test('vận tốc: m/s sang km/h, dưới 1 km/h coi như đứng yên', () {
    final e = engine();
    e.onPosition(_pos(10.005, 106.0, speed: 10));
    expect(e.speedKmh, closeTo(36, 0.01));
    e.onPosition(_pos(10.005, 106.0, speed: 0.2));
    expect(e.speedKmh, 0);
    e.onPosition(_pos(10.005, 106.0, speed: -1));
    expect(e.speedKmh, 0);
    e.onPosition(_pos(10.005, 106.0, speed: double.nan));
    expect(e.speedKmh, 0);
  });

  test('bám tuyến thì hướng theo đoạn đường đang đi, kể cả khi đứng yên', () {
    final e = NavEngine(
      route: _route(),
      destination: const LatLng(10.01, 105.99),
      voiceGuidance: false,
    );
    addTearDown(e.dispose);
    // Đứng yên ở đầu chuyến, trên chặng đi về hướng bắc.
    e.onPosition(_pos(10.001, 106.0, speed: 0));
    expect(e.heading, closeTo(0, 0.5));
    // GPS báo hướng lệch (nhiễu) nhưng xe vẫn trên đường: giữ hướng của đường.
    e.onPosition(_pos(10.002, 106.0, speed: 10, heading: 20));
    expect(e.heading, closeTo(0, 0.5));
    // Sang chặng đi về hướng tây.
    e.onPosition(_pos(10.01, 105.995, speed: 10, heading: 359.9));
    expect(e.heading, closeTo(270, 0.5));
  });

  test('lệch tuyến: hướng lấy từ GPS, chỉ cập nhật khi đang chạy', () {
    final e = engine();
    e.onPosition(_pos(10.005, 106.001, speed: 10, heading: 90));
    expect(e.heading, 90);
    e.onPosition(_pos(10.005, 106.001, speed: 0.5, heading: 200));
    expect(e.heading, 90);
    e.onPosition(_pos(10.005, 106.001, speed: 10, heading: -1));
    expect(e.heading, 90);
  });

  test(
    'đọc chỉ dẫn: báo trước từ xa rồi báo lại khi tới gần, mỗi lần một lượt',
    () async {
      final e = engine();
      // Còn ~250 m tới khúc rẽ, 36 km/h: ngưỡng xa 300 m.
      e.onPosition(_pos(10.01 - 250 / _mPerDeg, 106.0));
      e.onPosition(_pos(10.01 - 240 / _mPerDeg, 106.0));
      await settle();
      expect(spoken.where((s) => s.startsWith('Còn')).length, 1);
      expect(spoken.last, contains('Rẽ trái vào B'));

      // Còn ~30 m: báo gần.
      e.onPosition(_pos(10.01 - 30 / _mPerDeg, 106.0));
      e.onPosition(_pos(10.01 - 20 / _mPerDeg, 106.0));
      await settle();
      expect(spoken.where((s) => s == 'Rẽ trái vào B').length, 1);
    },
  );

  test('tắt đọc chỉ dẫn hoặc chế độ Google thì không đọc khúc rẽ', () async {
    Settings.I.update((s) => s.voiceEnabled = false);
    final e = engine();
    e.onPosition(_pos(10.01 - 30 / _mPerDeg, 106.0));
    await settle();
    expect(spoken, isEmpty);

    Settings.I.update((s) => s.voiceEnabled = true);
    final g = engine(voice: false);
    g.onPosition(_pos(10.01 - 30 / _mPerDeg, 106.0));
    await settle();
    expect(spoken, isEmpty);
  });

  test(
    'đi lệch tuyến 4 lần liên tiếp thì tìm lại đường và thay tuyến mới',
    () async {
      var calls = 0;
      final fresh = RouteInfo(
        points: const [LatLng(10.005, 106.002), LatLng(10.01, 105.99)],
        distance: 1500,
        duration: 150,
        steps: const [RouteStep(Maneuver.arrive, 'Đến nơi', 1500)],
      );
      final e = engine(
        reroute: (from, to) async {
          calls++;
          return fresh;
        },
      );
      // Lệch sang đông ~220 m.
      for (var i = 0; i < 3; i++) {
        e.onPosition(_pos(10.005, 106.002));
        expect(e.offRoute, isFalse);
      }
      e.onPosition(_pos(10.005, 106.002));
      expect(e.offRoute, isTrue);
      expect(e.rerouting, isTrue);
      await settle();
      expect(calls, 1);
      expect(e.rerouting, isFalse);
      expect(e.offRoute, isFalse);
      expect(identical(e.route, fresh), isTrue);
      expect(e.remaining, closeTo(fresh.length, 1));
      expect(spoken, contains('Đang tìm lại đường'));
    },
  );

  test('GPS kém chính xác không bị tính là lệch tuyến', () {
    final e = engine(reroute: (a, b) async => _route());
    for (var i = 0; i < 6; i++) {
      e.onPosition(_pos(10.005, 106.002, accuracy: 80));
    }
    expect(e.offRoute, isFalse);
  });

  test('chế độ Google: báo lệch tuyến nhưng không tự tìm lại', () {
    final e = engine(voice: false);
    for (var i = 0; i < 4; i++) {
      e.onPosition(_pos(10.005, 106.002));
    }
    expect(e.offRoute, isTrue);
    expect(e.rerouting, isFalse);
  });

  test(
    'tìm lại đường thất bại thì báo lỗi và không gọi lại trong 15 giây',
    () async {
      var calls = 0;
      final e = engine(
        reroute: (a, b) async {
          calls++;
          throw Exception('mạng');
        },
      );
      for (var i = 0; i < 4; i++) {
        e.onPosition(_pos(10.005, 106.002));
      }
      await settle();
      expect(e.error, 'Tìm lại đường thất bại');
      expect(e.rerouting, isFalse);
      e.onPosition(_pos(10.005, 106.002));
      await settle();
      expect(calls, 1);
    },
  );

  test('đến nơi', () async {
    final e = engine();
    e.onPosition(_pos(10.01, 105.9901));
    expect(e.arrived, isTrue);
    expect(e.nextStep, isNull);
    await settle();
    expect(spoken, contains('Bạn đã đến nơi.'));
    // Đã đến thì không đọc lại.
    spoken.clear();
    e.onPosition(_pos(10.01, 105.9901));
    await settle();
    expect(spoken, isEmpty);
  });

  test(
    'cảnh báo quá tốc độ: bật, có độ trễ khi tắt, tối đa 15 giây một lần',
    () async {
      final e = engine();
      e.onPosition(_pos(10.005, 106.0, speed: 61 / 3.6));
      expect(e.overspeed, isTrue);
      await settle();
      expect(spoken, contains('Bạn đang vượt quá 60 ki lô mét giờ'));

      spoken.clear();
      e.onPosition(_pos(10.005, 106.0, speed: 70 / 3.6));
      await settle();
      expect(spoken.where((s) => s.contains('vượt quá')), isEmpty);

      // 58 km/h: vẫn trong vùng trễ (limit - 3) nên còn cảnh báo.
      e.onPosition(_pos(10.005, 106.0, speed: 58 / 3.6));
      expect(e.overspeed, isTrue);
      e.onPosition(_pos(10.005, 106.0, speed: 56 / 3.6));
      expect(e.overspeed, isFalse);
    },
  );

  test('cảnh báo quá tốc độ bằng tiếng bíp', () async {
    Settings.I.update((s) => s.alertBeep = true);
    final e = engine();
    e.onPosition(_pos(10.005, 106.0, speed: 80 / 3.6));
    await settle();
    expect(e.overspeed, isTrue);
    // Tiếng bíp thật cần plugin nên chỉ kiểm tra là không đọc bằng giọng nói.
    expect(spoken.where((s) => s.contains('vượt quá')), isEmpty);
  });

  test('tắt cảnh báo quá tốc độ', () async {
    Settings.I.update((s) => s.overspeedEnabled = false);
    final e = engine();
    e.onPosition(_pos(10.005, 106.0, speed: 120 / 3.6));
    await settle();
    expect(e.overspeed, isFalse);
    expect(spoken.where((s) => s.contains('vượt quá')), isEmpty);
  });

  test('âm lượng 0 thì không phát gì', () async {
    Settings.I.update((s) => s.volume = 0);
    final e = engine();
    e.onPosition(_pos(10.005, 106.0, speed: 120 / 3.6));
    await settle();
    expect(spoken, isEmpty);
  });

  test('cài đặt được lưu và nạp lại', () async {
    Settings.I.update((s) {
      s.provider = MapProvider.google;
      s.overspeedLimit = 85;
      s.hudColor = 3;
      s.hudStyle = 1;
      s.googleKey = 'abc';
      s.voiceRate = 0.7;
    });
    await settle();
    final p = await SharedPreferences.getInstance();
    expect(p.getString('provider'), 'google');
    expect(p.getInt('overspeedLimit'), 85);
    Settings.I.update((s) => s.provider = MapProvider.osm);
    await settle();
    await Settings.I.load();
    expect(Settings.I.provider, MapProvider.osm);
    expect(Settings.I.overspeedLimit, 85);
    expect(Settings.I.hudColor, 3);
    expect(Settings.I.hudStyle, 1);
    expect(Settings.I.googleKey, 'abc');
    expect(Settings.I.voiceRate, 0.7);
  });
}
