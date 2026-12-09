import 'dart:async';
import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:latlong2/latlong.dart';
import 'package:wakelock_plus/wakelock_plus.dart';

import '../models.dart';
import '../nav_engine.dart';
import '../services/platform_config.dart';
import '../services/routing.dart';
import '../services/settings.dart';
import '../trip_stats.dart';
import '../widgets/route_map.dart';
import '../widgets/supercar_gauge.dart';

const _panel = Color(0xFF05070A);
const _alert = Color(0xFFFF1744);

class NavScreen extends StatefulWidget {
  const NavScreen({
    super.key,
    required this.route,
    required this.destination,
    required this.provider,
    this.start,
  });

  final RouteInfo route;
  final Place destination;
  final MapProvider provider;
  final LatLng? start;

  @override
  State<NavScreen> createState() => _NavScreenState();
}

class _NavScreenState extends State<NavScreen> {
  late final NavEngine _engine;

  /// Nhịp một giây để các đồng hồ thời gian vẫn chạy khi GPS im lặng. Chỉ
  /// cụm đồng hồ nghe nhịp này (bản đồ thì không), và nhịp dừng khi app bị ẩn.
  final _clock = ValueNotifier<int>(0);
  Timer? _tick;
  late final Listenable _hudSignal = Listenable.merge([_engine, _clock]);
  late final AppLifecycleListener _lifecycle;

  bool get _osm => widget.provider == MapProvider.osm;

  @override
  void initState() {
    super.initState();
    WakelockPlus.enable();
    _engine =
        NavEngine(
            route: widget.route,
            destination: widget.destination.pos,
            // Chế độ Google chỉ hiển thị thông tin đoạn đường và vận tốc:
            // không đọc chỉ dẫn, không tự tìm lại đường (tránh tốn lượt gọi API).
            voiceGuidance: _osm,
            reroute: _osm ? OsmService().route : null,
          )
          ..position = widget.start
          ..start();
    Settings.I.addListener(_refresh);
    _lifecycle = AppLifecycleListener(onShow: _startTick, onHide: _stopTick);
    _startTick();
  }

  void _startTick() {
    _tick ??= Timer.periodic(const Duration(seconds: 1), (_) => _clock.value++);
  }

  void _stopTick() {
    _tick?.cancel();
    _tick = null;
  }

  void _refresh() {
    if (mounted) setState(() {});
  }

  @override
  void dispose() {
    _stopTick();
    _lifecycle.dispose();
    _clock.dispose();
    Settings.I.removeListener(_refresh);
    _engine.dispose();
    WakelockPlus.disable();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _panel,
      // Bản đồ và cụm đồng hồ dựng lại độc lập: bản đồ chỉ theo GPS, cụm
      // đồng hồ theo cả GPS lẫn nhịp giây.
      body: OrientationBuilder(
        builder: (context, o) {
          final map = ListenableBuilder(
            listenable: _engine,
            builder: (context, _) => _mapArea(),
          );
          Widget hud(bool horizontal) => ListenableBuilder(
            listenable: _hudSignal,
            builder: (context, _) => _hud(horizontal: horizontal),
          );
          return SafeArea(
            child: o == Orientation.portrait
                ? Column(
                    children: [
                      Expanded(child: map),
                      hud(true),
                    ],
                  )
                : Row(
                    children: [
                      SizedBox(
                        width: Settings.I.hudStyle == 0
                            ? MediaQuery.sizeOf(context).width * 0.7
                            : 300,
                        child: hud(false),
                      ),
                      Expanded(child: map),
                    ],
                  ),
          );
        },
      ),
    );
  }

  Widget _mapArea() {
    final e = _engine;
    final showMap = _osm || PlatformConfig.hasMapsKey;
    return Stack(
      children: [
        Positioned.fill(
          child: showMap
              ? RouteMap(
                  provider: widget.provider,
                  route: e.route.points,
                  me: e.position,
                  heading: e.heading,
                  destination: widget.destination.pos,
                  follow: true,
                )
              : _stepList(),
        ),
        Positioned(left: 10, right: 10, top: 10, child: _banner()),
      ],
    );
  }

  (IconData, String, String) _guidance() {
    final e = _engine;
    return e.arrived
        ? (Icons.flag, 'Đã đến', widget.destination.name)
        : e.rerouting
        ? (Icons.sync, '…', 'Đang tìm lại đường')
        : e.offRoute
        ? (Icons.warning_amber, '!', 'Bạn đang đi lệch tuyến đường')
        : e.nextStep != null
        ? (
            maneuverIcon(e.nextStep!.maneuver),
            fmtDist(e.distToNext),
            e.nextStep!.instruction,
          )
        : (Icons.straight, fmtDist(e.remaining), 'Đi theo tuyến đường');
  }

  /// Trạng thái ngắn gọn trên mặt đồng hồ (chữ trên mặt đồng hồ dùng tiếng Anh).
  String _status() {
    final e = _engine;
    if (e.arrived) return 'ARRIVED';
    if (e.rerouting) return 'REROUTING';
    if (e.offRoute) return 'OFF ROUTE';
    if (e.overspeed) return 'OVER LIMIT';
    return e.speedKmh > 0 ? 'CRUISING' : 'STOPPED';
  }

  Widget _banner() {
    final e = _engine;
    final (IconData icon, String big, String text) = _guidance();
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        color: e.offRoute && !e.arrived
            ? const Color(0xF27A4B00)
            : const Color(0xF20D47A1),
        borderRadius: BorderRadius.circular(16),
        boxShadow: const [BoxShadow(blurRadius: 8, color: Colors.black45)],
      ),
      child: Row(
        children: [
          Icon(icon, size: 46, color: Colors.white),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  big,
                  style: const TextStyle(
                    fontSize: 26,
                    fontWeight: FontWeight.bold,
                    color: Colors.white,
                  ),
                ),
                Text(
                  text,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(fontSize: 16, color: Colors.white),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  /// Danh sách các bước, dùng khi không có bản đồ Google.
  Widget _stepList() {
    final e = _engine;
    final steps = e.route.steps;
    return ColoredBox(
      color: const Color(0xFF0B0E11),
      child: ListView.builder(
        padding: const EdgeInsets.only(top: 110, bottom: 12),
        itemCount: steps.length,
        itemBuilder: (_, i) {
          final s = steps[i];
          final passed = s.distAlong < e.along - 5;
          final current = identical(s, e.nextStep);
          return ListTile(
            dense: true,
            leading: Icon(
              maneuverIcon(s.maneuver),
              color: current
                  ? Settings.I.color
                  : passed
                  ? Colors.white24
                  : Colors.white70,
            ),
            title: Text(
              s.instruction,
              style: TextStyle(
                color: passed ? Colors.white24 : Colors.white,
                fontWeight: current ? FontWeight.bold : FontWeight.normal,
              ),
            ),
            trailing: Text(
              fmtDist(s.distAlong),
              style: TextStyle(color: passed ? Colors.white24 : Colors.white54),
            ),
          );
        },
      ),
    );
  }

  Widget _hud({required bool horizontal}) {
    final e = _engine;
    final s = Settings.I;
    final color = e.overspeed ? _alert : s.color;
    final arrive = DateTime.now().add(Duration(seconds: e.etaSeconds.round()));
    final hh = arrive.hour.toString().padLeft(2, '0');
    final mm = arrive.minute.toString().padLeft(2, '0');

    final speed = Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        FittedBox(
          child: SpeedDisplay(
            speed: e.speedKmh,
            color: color,
            limit: s.overspeedEnabled ? s.overspeedLimit : null,
            size: horizontal ? 200 : 240,
          ),
        ),
        if (s.overspeedEnabled)
          Text(
            'Giới hạn ${s.overspeedLimit}',
            style: TextStyle(
              color: e.overspeed ? _alert : Colors.white38,
              fontSize: 12,
            ),
          ),
      ],
    );

    final info = Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        _stat('CÒN LẠI', fmtDist(e.remaining)),
        const SizedBox(height: 8),
        _stat('THỜI GIAN', e.arrived ? '0 phút' : fmtDur(e.etaSeconds)),
        const SizedBox(height: 8),
        _stat('ĐẾN LÚC', '$hh:$mm'),
      ],
    );

    final stop = FilledButton.icon(
      style: FilledButton.styleFrom(
        backgroundColor: e.arrived
            ? Colors.green.shade700
            : Colors.red.shade800,
        foregroundColor: Colors.white,
        minimumSize: const Size(0, 46),
      ),
      onPressed: () => Navigator.of(context).pop(),
      icon: Icon(e.arrived ? Icons.check : Icons.close),
      label: Text(e.arrived ? 'Xong' : 'Dừng'),
    );

    final cluster = s.hudStyle == 0;
    final screen = MediaQuery.sizeOf(context);
    final now = DateTime.now();
    final g = _guidance();
    final Widget display = cluster
        ? SupercarCluster(
            speed: e.speedKmh,
            color: color,
            limit: s.overspeedEnabled ? s.overspeedLimit : null,
            alert: e.overspeed,
            remaining: e.arrived ? 0 : e.remaining,
            total: e.route.length,
            etaSeconds: e.arrived ? 0 : e.etaSeconds,
            now: now,
            trip: e.trip,
            session: appSession,
            status: _status(),
            icon: g.$1,
            turnDistance:
                e.nextStep != null && !e.arrived && !e.offRoute && !e.rerouting
                ? g.$2
                : null,
            instruction: g.$3,
            tall: horizontal,
          )
        : horizontal
        ? Row(
            children: [
              Expanded(flex: 5, child: speed),
              const SizedBox(width: 16),
              Expanded(flex: 4, child: info),
            ],
          )
        : FittedBox(
            fit: BoxFit.scaleDown,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [speed, const SizedBox(height: 16), info],
            ),
          );

    // Cụm đồng hồ siêu xe tràn kín khung; nút dừng có lề riêng.
    final footer = Padding(
      padding: cluster
          ? const EdgeInsets.fromLTRB(8, 8, 8, 8)
          : const EdgeInsets.only(top: 8),
      child: SizedBox(width: double.infinity, child: stop),
    );
    return Container(
      color: _panel,
      padding: cluster
          ? EdgeInsets.zero
          : const EdgeInsets.fromLTRB(16, 14, 16, 12),
      child: horizontal
          ? Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                if (cluster)
                  // Tràn hết bề ngang; trên màn hình rộng (tablet) thì giới
                  // hạn chiều cao để bản đồ vẫn còn chỗ.
                  SizedBox(
                    width: double.infinity,
                    height: math.min(
                      screen.width * 596 / 660,
                      screen.height * 0.55,
                    ),
                    child: display,
                  )
                else
                  display,
                if (e.error != null) _errorLine(e.error!),
                footer,
              ],
            )
          : Column(
              children: [
                Expanded(child: cluster ? display : Center(child: display)),
                if (e.error != null) _errorLine(e.error!),
                footer,
              ],
            ),
    );
  }

  Widget _errorLine(String text) => Padding(
    padding: const EdgeInsets.only(top: 8),
    child: Text(
      text,
      style: const TextStyle(color: Colors.orangeAccent, fontSize: 13),
    ),
  );

  Widget _stat(String label, String value) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          label,
          style: const TextStyle(
            color: Colors.white38,
            fontSize: 11,
            letterSpacing: 1.5,
          ),
        ),
        Text(
          value,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            color: Colors.white,
            fontSize: 21,
            fontWeight: FontWeight.w600,
            fontFeatures: [FontFeature.tabularFigures()],
          ),
        ),
      ],
    );
  }
}

IconData maneuverIcon(Maneuver m) => switch (m) {
  Maneuver.depart => Icons.navigation,
  Maneuver.straight => Icons.straight,
  Maneuver.left => Icons.turn_left,
  Maneuver.right => Icons.turn_right,
  Maneuver.slightLeft => Icons.turn_slight_left,
  Maneuver.slightRight => Icons.turn_slight_right,
  Maneuver.sharpLeft => Icons.turn_sharp_left,
  Maneuver.sharpRight => Icons.turn_sharp_right,
  Maneuver.uturn => Icons.u_turn_left,
  Maneuver.roundabout => Icons.roundabout_right,
  Maneuver.arrive => Icons.flag,
};
