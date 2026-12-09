import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:flutter_map/flutter_map.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart' as gm;
import 'package:latlong2/latlong.dart';

import '../models.dart';

/// Bản đồ hiển thị tuyến đường, dùng OpenStreetMap hoặc Google tuỳ chế độ.
class RouteMap extends StatefulWidget {
  const RouteMap({
    super.key,
    required this.provider,
    this.route,
    this.me,
    this.heading = 0,
    this.destination,
    this.follow = false,
    this.onLongPress,
  });

  final MapProvider provider;
  final List<LatLng>? route;
  final LatLng? me;
  final double heading;
  final LatLng? destination;

  /// true: camera bám theo vị trí và xoay theo hướng đi (lúc dẫn đường).
  final bool follow;
  final void Function(LatLng)? onLongPress;

  @override
  State<RouteMap> createState() => _RouteMapState();
}

const _defaultCenter = LatLng(10.7769, 106.7009); // TP.HCM
const _routeColor = Color(0xFF2979FF);

/// Mức phóng lúc dẫn đường và quãng (mét) camera nhìn về phía trước xe.
const _followZoom = 18.0;
const _lookAhead = 45.0;

class _RouteMapState extends State<RouteMap> {
  final _osm = MapController();
  bool _osmReady = false;
  gm.GoogleMapController? _google;
  bool _centeredOnce = false;

  // Đường vẽ tuyến chỉ dựng lại khi tuyến đổi, không phải mỗi lần có vị trí
  // mới: tuyến dài có hàng nghìn điểm.
  List<LatLng>? _linesFor;
  MapProvider? _linesProvider;
  List<Polyline> _osmLines = const [];
  Set<gm.Polyline> _googleLines = const {};

  void _syncLines() {
    final route = widget.route;
    if (identical(route, _linesFor) && widget.provider == _linesProvider) {
      return;
    }
    _linesFor = route;
    _linesProvider = widget.provider;
    final has = route != null && route.length > 1;
    final osm = widget.provider == MapProvider.osm;
    _osmLines = has && osm
        ? [
            Polyline(
              points: route,
              strokeWidth: 7,
              color: _routeColor,
              borderStrokeWidth: 2,
              borderColor: Colors.white,
            ),
          ]
        : const [];
    _googleLines = has && !osm
        ? {
            gm.Polyline(
              polylineId: const gm.PolylineId('route'),
              points: [
                for (final p in route) gm.LatLng(p.latitude, p.longitude),
              ],
              color: _routeColor,
              width: 7,
            ),
          }
        : const {};
  }

  @override
  void didUpdateWidget(RouteMap old) {
    super.didUpdateWidget(old);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      if (widget.follow) {
        if (widget.me != null &&
            (widget.me != old.me || widget.heading != old.heading)) {
          _followMe();
        }
      } else if (!identical(widget.route, old.route) && widget.route != null) {
        _fitRoute();
      } else if (!_centeredOnce && widget.me != null && widget.route == null) {
        _centeredOnce = true;
        _moveTo(widget.me!, 15);
      }
    });
  }

  /// Camera bám theo xe: xoay cho hướng đang đi luôn ở phía trên, phóng
  /// sát mặt đường, và nhìn về phía trước xe một quãng để thấy nhiều đường
  /// sắp tới hơn là đường đã qua.
  void _followMe() {
    final me = widget.me!;
    final ahead = const Distance().offset(me, _lookAhead, widget.heading);
    if (widget.provider == MapProvider.osm) {
      if (_osmReady) _osm.moveAndRotate(ahead, _followZoom, -widget.heading);
    } else {
      _google?.animateCamera(
        gm.CameraUpdate.newCameraPosition(
          gm.CameraPosition(
            target: gm.LatLng(ahead.latitude, ahead.longitude),
            zoom: _followZoom,
            bearing: widget.heading,
            tilt: 50,
          ),
        ),
      );
    }
  }

  void _moveTo(LatLng p, double zoom) {
    if (widget.provider == MapProvider.osm) {
      if (_osmReady) _osm.move(p, zoom);
    } else {
      _google?.animateCamera(
        gm.CameraUpdate.newLatLngZoom(gm.LatLng(p.latitude, p.longitude), zoom),
      );
    }
  }

  void _fitRoute() {
    final pts = widget.route;
    if (pts == null || pts.length < 2) return;
    if (widget.provider == MapProvider.osm) {
      if (!_osmReady) return;
      _osm.rotate(0);
      _osm.fitCamera(
        CameraFit.coordinates(
          coordinates: pts,
          padding: const EdgeInsets.fromLTRB(40, 140, 40, 220),
        ),
      );
    } else {
      var s = 90.0, n = -90.0, w = 180.0, e = -180.0;
      for (final p in pts) {
        s = math.min(s, p.latitude);
        n = math.max(n, p.latitude);
        w = math.min(w, p.longitude);
        e = math.max(e, p.longitude);
      }
      _google?.animateCamera(
        gm.CameraUpdate.newLatLngBounds(
          gm.LatLngBounds(
            southwest: gm.LatLng(s, w),
            northeast: gm.LatLng(n, e),
          ),
          70,
        ),
      );
    }
  }

  void _onReady() {
    if (widget.follow && widget.me != null) {
      _followMe();
    } else if (widget.route != null) {
      _fitRoute();
    } else if (widget.me != null) {
      _centeredOnce = true;
      _moveTo(widget.me!, 15);
    }
  }

  @override
  void dispose() {
    _osm.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    _syncLines();
    return widget.provider == MapProvider.osm ? _buildOsm() : _buildGoogle();
  }

  Widget _buildOsm() {
    final me = widget.me, dest = widget.destination;
    return FlutterMap(
      mapController: _osm,
      options: MapOptions(
        initialCenter: me ?? _defaultCenter,
        initialZoom: 15,
        onMapReady: () {
          _osmReady = true;
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) _onReady();
          });
        },
        onLongPress: widget.onLongPress == null
            ? null
            : (_, p) => widget.onLongPress!(p),
      ),
      children: [
        TileLayer(
          urlTemplate: 'https://tile.openstreetmap.org/{z}/{x}/{y}.png',
          userAgentPackageName: 'com.earlytrip.tripmeter',
          maxZoom: 19,
        ),
        if (_osmLines.isNotEmpty) PolylineLayer(polylines: _osmLines),
        MarkerLayer(
          markers: [
            if (dest != null)
              Marker(
                point: dest,
                width: 44,
                height: 44,
                alignment: Alignment.topCenter,
                rotate: true,
                child: const Icon(
                  Icons.location_on,
                  color: Colors.red,
                  size: 44,
                ),
              ),
            if (me != null)
              Marker(
                point: me,
                width: 44,
                height: 44,
                child: Transform.rotate(
                  angle: widget.heading * math.pi / 180,
                  child: Container(
                    decoration: BoxDecoration(
                      color: _routeColor,
                      shape: BoxShape.circle,
                      border: Border.all(color: Colors.white, width: 3),
                      boxShadow: const [
                        BoxShadow(blurRadius: 6, color: Colors.black38),
                      ],
                    ),
                    child: const Icon(
                      Icons.navigation,
                      color: Colors.white,
                      size: 24,
                    ),
                  ),
                ),
              ),
          ],
        ),
        Align(
          alignment: Alignment.bottomRight,
          child: Container(
            color: Colors.white70,
            padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
            child: const Text(
              '© OpenStreetMap contributors',
              style: TextStyle(color: Colors.black87, fontSize: 10),
            ),
          ),
        ),
      ],
    );
  }

  Widget _buildGoogle() {
    final me = widget.me ?? _defaultCenter;
    final dest = widget.destination;
    return gm.GoogleMap(
      initialCameraPosition: gm.CameraPosition(
        target: gm.LatLng(me.latitude, me.longitude),
        zoom: 15,
      ),
      myLocationEnabled: true,
      myLocationButtonEnabled: false,
      compassEnabled: false,
      zoomControlsEnabled: false,
      mapToolbarEnabled: false,
      onMapCreated: (c) {
        _google = c;
        Future.delayed(const Duration(milliseconds: 300), () {
          if (mounted) _onReady();
        });
      },
      onLongPress: widget.onLongPress == null
          ? null
          : (p) => widget.onLongPress!(LatLng(p.latitude, p.longitude)),
      polylines: _googleLines,
      markers: {
        if (dest != null)
          gm.Marker(
            markerId: const gm.MarkerId('dest'),
            position: gm.LatLng(dest.latitude, dest.longitude),
          ),
      },
    );
  }
}
