import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import 'geo.dart';
import 'models.dart';
import 'services/settings.dart';
import 'services/voice.dart';
import 'trip_stats.dart';

LocationSettings navLocationSettings() {
  switch (defaultTargetPlatform) {
    case TargetPlatform.iOS:
      return AppleSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        activityType: ActivityType.automotiveNavigation,
        distanceFilter: 0,
        pauseLocationUpdatesAutomatically: false,
      );
    case TargetPlatform.android:
      return AndroidSettings(
        accuracy: LocationAccuracy.bestForNavigation,
        distanceFilter: 0,
        intervalDuration: const Duration(seconds: 1),
      );
    default:
      return const LocationSettings(accuracy: LocationAccuracy.best);
  }
}

/// Theo dõi vị trí, bám tuyến đường, đọc chỉ dẫn và cảnh báo tốc độ.
class NavEngine extends ChangeNotifier {
  NavEngine({
    required RouteInfo route,
    required this.destination,
    required this.voiceGuidance,
    this.reroute,
  }) : _route = route; // ignore: prefer_initializing_formals

  final LatLng destination;

  /// Đọc chỉ dẫn từng khúc rẽ (chỉ bật ở chế độ OpenStreetMap).
  final bool voiceGuidance;

  /// Hàm tìm lại đường khi đi lệch; null nghĩa là không tự tìm lại.
  final Future<RouteInfo> Function(LatLng from, LatLng to)? reroute;

  RouteInfo _route;
  RouteInfo get route => _route;

  LatLng? position;

  /// Hướng đang đi, độ; bản đồ xoay theo hướng này để phía trước luôn ở trên.
  double heading = 0;
  double speedKmh = 0;
  double along = 0;
  double remaining = 0;
  double etaSeconds = 0;
  RouteStep? nextStep;
  double distToNext = 0;
  bool offRoute = false;
  bool rerouting = false;
  bool arrived = false;
  bool overspeed = false;
  String? error;

  /// Số liệu tính từ lúc bắt đầu đi tới điểm đến này; dừng khi đã đến nơi.
  final trip = TripStats();

  /// Cách tuyến không quá mức này (mét) thì coi là đang bám tuyến.
  static const _onRouteMeters = 30.0;

  StreamSubscription<Position>? _sub;
  int _segment = 0;
  bool _hasSnap = false;
  int _offCount = 0;
  DateTime _lastReroute = DateTime.fromMillisecondsSinceEpoch(0);
  DateTime _lastSpeedAlert = DateTime.fromMillisecondsSinceEpoch(0);
  final _saidFar = <RouteStep>{};
  final _saidNear = <RouteStep>{};
  bool _disposed = false;

  void start() {
    appSession.pause();
    remaining = _route.length;
    etaSeconds = _route.duration;
    if (voiceGuidance && Settings.I.voiceEnabled) {
      Voice.I.speak(
        'Bắt đầu dẫn đường. Quãng đường ${speakDist(_route.distance)}.',
      );
    }
    _sub = Geolocator.getPositionStream(locationSettings: navLocationSettings())
        .listen(
          onPosition,
          onError: (e) {
            error = 'Không lấy được vị trí: $e';
            notifyListeners();
          },
        );
  }

  @visibleForTesting
  void onPosition(Position p) {
    if (_disposed) return;
    error = null;
    final here = LatLng(p.latitude, p.longitude);
    position = here;
    final mps = p.speed.isFinite && p.speed > 0 ? p.speed : 0.0;
    // Dưới 1 km/h coi như đứng yên để số không nhảy lung tung.
    speedKmh = mps * 3.6 < 1 ? 0 : mps * 3.6;
    // Hướng của GPS chỉ đáng tin khi đang chạy. Khi xe bám tuyến, [_follow]
    // sẽ thay bằng hướng của đoạn đường đang đi.
    if (mps > 1 && p.heading.isFinite && p.heading >= 0) heading = p.heading;

    trip.add(p.timestamp, here, speedKmh);
    appSession.add(p.timestamp, here, speedKmh);

    _checkOverspeed();
    if (!arrived) _follow(here, p.accuracy, mps);
    notifyListeners();
  }

  void _follow(LatLng here, double accuracy, double mps) {
    final pts = _route.points, cum = _route.cum;
    if (pts.length < 2) return;

    // Tìm quanh vị trí cũ trước; nếu lệch xa thì quét cả tuyến.
    var snap = _hasSnap
        ? snapToRoute(here, pts, cum, from: _segment - 5, to: _segment + 60)
        : snapToRoute(here, pts, cum);
    if (_hasSnap && snap.offRoute > 60) snap = snapToRoute(here, pts, cum);
    _hasSnap = true;
    _segment = snap.segment;
    // Đang bám tuyến thì lấy hướng của đoạn đường đang đi: ổn định hơn hướng
    // GPS (không rung lắc, đúng cả khi đứng yên hay khi máy không báo hướng),
    // nên bản đồ luôn xoay cho con đường phía trước chĩa thẳng lên trên.
    if (snap.offRoute <= _onRouteMeters) {
      final a = pts[snap.segment], b = pts[snap.segment + 1];
      if (a != b) heading = bearing(a, b);
    }
    along = snap.along;
    remaining = (_route.length - along).clamp(0, double.infinity);
    etaSeconds = _route.length > 0
        ? _route.duration * remaining / _route.length
        : 0;

    // Đi lệch tuyến
    if (snap.offRoute > 50 && accuracy < 50) {
      _offCount++;
    } else {
      _offCount = 0;
    }
    offRoute = _offCount >= 4;
    if (offRoute) _tryReroute(here);

    // Khúc rẽ kế tiếp
    nextStep = null;
    for (final s in _route.steps) {
      if (s.maneuver == Maneuver.depart) continue;
      if (s.distAlong > along + 5) {
        nextStep = s;
        break;
      }
    }
    distToNext = nextStep == null ? remaining : nextStep!.distAlong - along;

    // Đến nơi
    if (remaining < 30 || haversine(here, destination) < 25) {
      arrived = true;
      trip.finish();
      nextStep = null;
      if (voiceGuidance && Settings.I.voiceEnabled) {
        Voice.I.speak('Bạn đã đến nơi.');
      }
      return;
    }

    _announce(mps);
  }

  void _announce(double mps) {
    final s = nextStep;
    if (s == null || s.maneuver == Maneuver.arrive) return;
    if (!voiceGuidance || !Settings.I.voiceEnabled || offRoute) return;
    final far = mps * 3.6 > 60 ? 500.0 : 300.0;
    final near = (mps * 4).clamp(40.0, 120.0);
    if (distToNext <= near) {
      if (_saidNear.add(s)) {
        _saidFar.add(s);
        Voice.I.speak(s.instruction);
      }
    } else if (distToNext <= far && distToNext > near + 60) {
      if (_saidFar.add(s)) {
        Voice.I.speak('Còn ${speakDist(distToNext)}, ${s.instruction}');
      }
    }
  }

  void _checkOverspeed() {
    final s = Settings.I;
    if (!s.overspeedEnabled) {
      overspeed = false;
      return;
    }
    if (speedKmh > s.overspeedLimit) {
      overspeed = true;
      final now = DateTime.now();
      if (now.difference(_lastSpeedAlert).inSeconds >= 15) {
        _lastSpeedAlert = now;
        if (s.alertBeep) {
          Voice.I.beep();
        } else {
          Voice.I.speak('Bạn đang vượt quá ${s.overspeedLimit} ki lô mét giờ');
        }
      }
    } else if (speedKmh < s.overspeedLimit - 3) {
      overspeed = false;
    }
  }

  Future<void> _tryReroute(LatLng here) async {
    final fn = reroute;
    if (fn == null || rerouting) return;
    final now = DateTime.now();
    if (now.difference(_lastReroute).inSeconds < 15) return;
    _lastReroute = now;
    rerouting = true;
    if (voiceGuidance && Settings.I.voiceEnabled) {
      Voice.I.speak('Đang tìm lại đường');
    }
    try {
      final r = await fn(here, destination);
      if (_disposed) return;
      _route = r;
      _hasSnap = false;
      _segment = 0;
      _offCount = 0;
      offRoute = false;
      _saidFar.clear();
      _saidNear.clear();
      along = 0;
      remaining = r.length;
      etaSeconds = r.duration;
    } catch (e) {
      error = 'Tìm lại đường thất bại';
    } finally {
      rerouting = false;
      if (!_disposed) notifyListeners();
    }
  }

  @override
  void dispose() {
    _disposed = true;
    _sub?.cancel();
    Voice.I.stop();
    super.dispose();
  }
}
