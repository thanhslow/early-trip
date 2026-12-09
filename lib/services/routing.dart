import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:latlong2/latlong.dart';

import '../geo.dart';
import '../models.dart';

const _ua = {'User-Agent': 'early_trip/1.0 (personal Flutter app)'};
const _timeout = Duration(seconds: 15);

class RoutingException implements Exception {
  final String message;
  RoutingException(this.message);
  @override
  String toString() => message;
}

abstract class RoutingService {
  Future<List<Place>> search(String query, {LatLng? near});
  Future<RouteInfo> route(LatLng from, LatLng to);
}

// ---------------------------------------------------------------------------
// OpenStreetMap: tìm địa chỉ bằng Photon, tìm đường bằng OSRM (miễn phí).
// ---------------------------------------------------------------------------
class OsmService implements RoutingService {
  @override
  Future<List<Place>> search(String query, {LatLng? near}) async {
    final uri = Uri.https('photon.komoot.io', '/api/', {
      'q': query,
      'limit': '8',
      if (near != null) 'lat': '${near.latitude}',
      if (near != null) 'lon': '${near.longitude}',
    });
    final res = await http.get(uri, headers: _ua).timeout(_timeout);
    if (res.statusCode != 200) {
      throw RoutingException('Tìm địa chỉ thất bại (${res.statusCode})');
    }
    final feats = (jsonDecode(utf8.decode(res.bodyBytes))['features'] as List);
    return feats
        .map((f) {
          final p = f['properties'] as Map<String, dynamic>;
          final c = f['geometry']['coordinates'] as List;
          final street = [
            p['housenumber'],
            p['street'],
          ].where((e) => e != null).join(' ');
          final name =
              (p['name'] ?? (street.isNotEmpty ? street : p['city'] ?? ''))
                  .toString();
          final detail = <String>{
            if (street.isNotEmpty && street != name) street,
            for (final k in ['district', 'city', 'state', 'country'])
              if (p[k] != null && p[k] != name) p[k].toString(),
          }.join(', ');
          return Place(
            name,
            detail,
            LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()),
          );
        })
        .where((p) => p.name.isNotEmpty)
        .toList();
  }

  @override
  Future<RouteInfo> route(LatLng from, LatLng to) async {
    final coords =
        '${from.longitude},${from.latitude};${to.longitude},${to.latitude}';
    final uri = Uri.https(
      'router.project-osrm.org',
      '/route/v1/driving/$coords',
      {'overview': 'full', 'geometries': 'geojson', 'steps': 'true'},
    );
    final res = await http.get(uri, headers: _ua).timeout(_timeout);
    final dynamic body;
    try {
      body = jsonDecode(utf8.decode(res.bodyBytes));
    } on FormatException {
      throw RoutingException('Không tìm được đường (${res.statusCode})');
    }
    if (res.statusCode != 200 || body['code'] != 'Ok') {
      throw RoutingException(
        'Không tìm được đường (${body['code'] ?? res.statusCode})',
      );
    }
    final r = body['routes'][0];
    final pts = (r['geometry']['coordinates'] as List)
        .map((c) => LatLng((c[1] as num).toDouble(), (c[0] as num).toDouble()))
        .toList();

    final steps = <RouteStep>[];
    var along = 0.0;
    for (final leg in r['legs'] as List) {
      for (final s in leg['steps'] as List) {
        final step = _osrmStep(s, along);
        if (step != null) steps.add(step);
        along += (s['distance'] as num).toDouble();
      }
    }
    return RouteInfo(
      points: pts,
      distance: (r['distance'] as num).toDouble(),
      duration: (r['duration'] as num).toDouble(),
      steps: steps,
    );
  }

  RouteStep? _osrmStep(Map<String, dynamic> s, double along) {
    final m = s['maneuver'] as Map<String, dynamic>;
    final type = m['type'] as String? ?? '';
    final mod = m['modifier'] as String? ?? '';
    final name = (s['name'] as String? ?? '').trim();
    final onto = name.isEmpty ? '' : ' vào $name';

    switch (type) {
      case 'depart':
        return RouteStep(
          Maneuver.depart,
          'Bắt đầu đi${name.isEmpty ? '' : ' trên $name'}',
          along,
        );
      case 'arrive':
        return RouteStep(Maneuver.arrive, 'Đến nơi', along);
      case 'roundabout':
      case 'rotary':
        final exit = m['exit'];
        return RouteStep(
          Maneuver.roundabout,
          'Vào vòng xuyến${exit != null ? ', đi theo lối ra thứ $exit' : ''}$onto',
          along,
        );
      case 'notification':
      case 'exit roundabout':
      case 'exit rotary':
        return null;
    }
    // Đổi tên đường hoặc đi tiếp mà vẫn thẳng thì không cần báo.
    if ((type == 'new name' || type == 'continue') &&
        (mod == 'straight' || mod.isEmpty)) {
      return null;
    }
    final (man, text) = switch (mod) {
      'left' => (Maneuver.left, 'Rẽ trái'),
      'right' => (Maneuver.right, 'Rẽ phải'),
      'slight left' => (Maneuver.slightLeft, 'Chếch sang trái'),
      'slight right' => (Maneuver.slightRight, 'Chếch sang phải'),
      'sharp left' => (Maneuver.sharpLeft, 'Rẽ gắt sang trái'),
      'sharp right' => (Maneuver.sharpRight, 'Rẽ gắt sang phải'),
      'uturn' => (Maneuver.uturn, 'Quay đầu'),
      _ => (Maneuver.straight, 'Đi thẳng'),
    };
    return RouteStep(man, '$text$onto', along);
  }
}

// ---------------------------------------------------------------------------
// Google: Geocoding API + Routes API (loại cơ bản, không dùng dữ liệu giao
// thông để nằm trong hạn mức miễn phí).
// ---------------------------------------------------------------------------
class GoogleService implements RoutingService {
  final String apiKey;
  GoogleService(this.apiKey);

  void _checkKey() {
    if (apiKey.isEmpty) {
      throw RoutingException('Chưa nhập Google API key trong phần Cài đặt');
    }
  }

  @override
  Future<List<Place>> search(String query, {LatLng? near}) async {
    _checkKey();
    final uri = Uri.https('maps.googleapis.com', '/maps/api/geocode/json', {
      'address': query,
      'language': 'vi',
      'region': 'vn',
      'key': apiKey,
    });
    final res = await http.get(uri).timeout(_timeout);
    final body = jsonDecode(utf8.decode(res.bodyBytes));
    final status = body['status'];
    if (status == 'ZERO_RESULTS') return [];
    if (status != 'OK') {
      throw RoutingException(
        'Google Geocoding: ${body['error_message'] ?? status}',
      );
    }
    return (body['results'] as List).map((r) {
      final addr = r['formatted_address'] as String;
      final loc = r['geometry']['location'];
      final cut = addr.indexOf(',');
      return Place(
        cut > 0 ? addr.substring(0, cut) : addr,
        cut > 0 ? addr.substring(cut + 1).trim() : '',
        LatLng((loc['lat'] as num).toDouble(), (loc['lng'] as num).toDouble()),
      );
    }).toList();
  }

  @override
  Future<RouteInfo> route(LatLng from, LatLng to) async {
    _checkKey();
    Map<String, dynamic> wp(LatLng p) => {
      'location': {
        'latLng': {'latitude': p.latitude, 'longitude': p.longitude},
      },
    };
    final res = await http
        .post(
          Uri.https('routes.googleapis.com', '/directions/v2:computeRoutes'),
          headers: {
            'Content-Type': 'application/json',
            'X-Goog-Api-Key': apiKey,
            'X-Goog-FieldMask':
                'routes.distanceMeters,routes.duration,'
                'routes.polyline.encodedPolyline,'
                'routes.legs.steps.distanceMeters,'
                'routes.legs.steps.navigationInstruction',
          },
          body: jsonEncode({
            'origin': wp(from),
            'destination': wp(to),
            'travelMode': 'DRIVE',
            'routingPreference': 'TRAFFIC_UNAWARE',
            'languageCode': 'vi',
            'units': 'METRIC',
          }),
        )
        .timeout(_timeout);
    final body = jsonDecode(utf8.decode(res.bodyBytes));
    if (res.statusCode != 200) {
      throw RoutingException(
        'Google Routes: ${body['error']?['message'] ?? res.statusCode}',
      );
    }
    final routes = body['routes'] as List?;
    if (routes == null || routes.isEmpty) {
      throw RoutingException('Google không tìm được đường');
    }
    final r = routes[0];
    final pts = decodePolyline(r['polyline']['encodedPolyline'] as String);
    final total = (r['distanceMeters'] as num? ?? 0).toDouble();
    final dur =
        double.tryParse(
          (r['duration'] as String? ?? '0s').replaceAll('s', ''),
        ) ??
        0;

    final steps = <RouteStep>[];
    var along = 0.0;
    for (final leg in r['legs'] as List? ?? []) {
      for (final s in leg['steps'] as List? ?? []) {
        final ni = s['navigationInstruction'] as Map<String, dynamic>?;
        if (ni != null) {
          final text = (ni['instructions'] as String? ?? '')
              .split('\n')
              .first
              .trim();
          if (text.isNotEmpty) {
            steps.add(
              RouteStep(
                _googleManeuver(ni['maneuver'] as String? ?? ''),
                text,
                along,
              ),
            );
          }
        }
        along += (s['distanceMeters'] as num? ?? 0).toDouble();
      }
    }
    steps.add(RouteStep(Maneuver.arrive, 'Đến nơi', total));
    return RouteInfo(points: pts, distance: total, duration: dur, steps: steps);
  }

  Maneuver _googleManeuver(String m) {
    if (m == 'DEPART') return Maneuver.depart;
    if (m.contains('ROUNDABOUT')) return Maneuver.roundabout;
    if (m.contains('UTURN')) return Maneuver.uturn;
    if (m.contains('SLIGHT_LEFT')) return Maneuver.slightLeft;
    if (m.contains('SLIGHT_RIGHT')) return Maneuver.slightRight;
    if (m.contains('SHARP_LEFT')) return Maneuver.sharpLeft;
    if (m.contains('SHARP_RIGHT')) return Maneuver.sharpRight;
    if (m.contains('LEFT')) return Maneuver.left;
    if (m.contains('RIGHT')) return Maneuver.right;
    return Maneuver.straight;
  }
}
