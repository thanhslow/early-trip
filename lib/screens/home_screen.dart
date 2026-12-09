import 'dart:async';

import 'package:material_ui/material_ui.dart';
import 'package:geolocator/geolocator.dart';
import 'package:latlong2/latlong.dart';

import '../models.dart';
import '../services/platform_config.dart';
import '../services/routing.dart';
import '../services/settings.dart';
import '../widgets/route_map.dart';
import 'nav_screen.dart';
import 'settings_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _search = TextEditingController();
  final _focus = FocusNode();
  Timer? _debounce;
  int _searchSeq = 0;

  LatLng? _me;
  String? _locationError;
  List<Place> _results = [];
  bool _searching = false;
  Place? _dest;
  RouteInfo? _route;
  bool _routing = false;
  String? _error;

  Settings get _s => Settings.I;
  RoutingService get _service => _s.provider == MapProvider.osm
      ? OsmService()
      : GoogleService(_s.googleKey);

  @override
  void initState() {
    super.initState();
    _s.addListener(_onSettings);
    _locate();
  }

  @override
  void dispose() {
    _s.removeListener(_onSettings);
    _debounce?.cancel();
    _search.dispose();
    _focus.dispose();
    super.dispose();
  }

  void _onSettings() {
    if (mounted) setState(() {});
  }

  Future<void> _locate() async {
    try {
      if (!await Geolocator.isLocationServiceEnabled()) {
        setState(() => _locationError = 'Hãy bật dịch vụ định vị (GPS)');
        return;
      }
      var perm = await Geolocator.checkPermission();
      if (perm == LocationPermission.denied) {
        perm = await Geolocator.requestPermission();
      }
      if (perm == LocationPermission.denied ||
          perm == LocationPermission.deniedForever) {
        setState(
          () => _locationError =
              'App cần quyền vị trí để dẫn đường và đo vận tốc',
        );
        return;
      }
      final last = await Geolocator.getLastKnownPosition();
      if (last != null && mounted) {
        setState(() => _me = LatLng(last.latitude, last.longitude));
      }
      final p = await Geolocator.getCurrentPosition(
        locationSettings: const LocationSettings(
          accuracy: LocationAccuracy.high,
          timeLimit: Duration(seconds: 20),
        ),
      );
      if (!mounted) return;
      setState(() {
        _me = LatLng(p.latitude, p.longitude);
        _locationError = null;
      });
    } catch (e) {
      if (mounted && _me == null) {
        setState(() => _locationError = 'Chưa lấy được vị trí hiện tại');
      }
    }
  }

  void _onQueryChanged(String q) {
    _debounce?.cancel();
    // Google tính lượt theo mỗi lần gọi nên chỉ tìm khi bấm Enter.
    if (_s.provider == MapProvider.google) return;
    if (q.trim().length < 3) {
      setState(() => _results = []);
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 500), () => _doSearch(q));
  }

  Future<void> _doSearch(String q) async {
    q = q.trim();
    if (q.isEmpty) return;
    final seq = ++_searchSeq;
    setState(() {
      _searching = true;
      _error = null;
    });
    try {
      final r = await _service.search(q, near: _me);
      if (!mounted || seq != _searchSeq) return;
      setState(() {
        _results = r;
        if (r.isEmpty) _error = 'Không tìm thấy địa chỉ';
      });
    } catch (e) {
      if (mounted && seq == _searchSeq) setState(() => _error = _msg(e));
    } finally {
      if (mounted && seq == _searchSeq) setState(() => _searching = false);
    }
  }

  String _msg(Object e) =>
      e is RoutingException ? e.message : 'Lỗi kết nối mạng, hãy thử lại';

  Future<void> _pick(Place p) async {
    _focus.unfocus();
    _searchSeq++;
    setState(() {
      _dest = p;
      _results = [];
      _route = null;
      _error = null;
      _search.text = p.name;
    });
    final me = _me;
    if (me == null) {
      setState(() => _error = 'Chưa có vị trí hiện tại để tìm đường');
      return;
    }
    setState(() => _routing = true);
    try {
      final r = await _service.route(me, p.pos);
      if (!mounted || _dest != p) return;
      setState(() => _route = r);
    } catch (e) {
      if (mounted && _dest == p) setState(() => _error = _msg(e));
    } finally {
      if (mounted) setState(() => _routing = false);
    }
  }

  void _clear() {
    _searchSeq++;
    setState(() {
      _search.clear();
      _results = [];
      _dest = null;
      _route = null;
      _error = null;
    });
  }

  void _setProvider(MapProvider p) {
    if (p == _s.provider) return;
    _s.update((s) => s.provider = p);
    _clear();
  }

  Future<void> _start() async {
    final r = _route, d = _dest;
    if (r == null || d == null) return;
    await Navigator.of(context).push(
      MaterialPageRoute(
        builder: (_) => NavScreen(
          route: r,
          destination: d,
          provider: _s.provider,
          start: _me,
        ),
      ),
    );
    // Vị trí đã đổi sau chuyến đi nên tính lại tuyến từ chỗ đang đứng.
    await _locate();
    final again = _dest;
    if (mounted && again != null) _pick(again);
  }

  bool get _showMap =>
      _s.provider == MapProvider.osm || PlatformConfig.hasMapsKey;

  @override
  Widget build(BuildContext context) {
    final google = _s.provider == MapProvider.google;
    return Scaffold(
      resizeToAvoidBottomInset: false,
      body: Stack(
        children: [
          Positioned.fill(
            child: _showMap
                ? RouteMap(
                    key: ValueKey(_s.provider),
                    provider: _s.provider,
                    me: _me,
                    route: _route?.points,
                    destination: _dest?.pos,
                    onLongPress: (p) => _pick(
                      Place(
                        'Điểm đã chọn',
                        '${p.latitude.toStringAsFixed(5)}, ${p.longitude.toStringAsFixed(5)}',
                        p,
                      ),
                    ),
                  )
                : const _NoMapsKey(),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.all(12),
              child: Column(
                children: [
                  _searchBar(google),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: SegmentedButton<MapProvider>(
                          style: SegmentedButton.styleFrom(
                            backgroundColor: const Color(0xE6161A1F),
                          ),
                          segments: const [
                            ButtonSegment(
                              value: MapProvider.osm,
                              icon: Icon(Icons.public),
                              label: Text('OpenStreetMap'),
                            ),
                            ButtonSegment(
                              value: MapProvider.google,
                              icon: Icon(Icons.map),
                              label: Text('Google'),
                            ),
                          ],
                          selected: {_s.provider},
                          onSelectionChanged: (v) => _setProvider(v.first),
                        ),
                      ),
                    ],
                  ),
                  if (_results.isNotEmpty) _resultList(),
                  if (_error != null || _locationError != null)
                    _banner(_error ?? _locationError!),
                  const Spacer(),
                  if (_dest != null) _routeCard(),
                ],
              ),
            ),
          ),
          if (_dest == null)
            Positioned(
              right: 16,
              bottom: 32,
              child: FloatingActionButton(
                onPressed: _locate,
                child: const Icon(Icons.my_location),
              ),
            ),
        ],
      ),
    );
  }

  Widget _searchBar(bool google) {
    return Material(
      color: const Color(0xF2161A1F),
      elevation: 4,
      borderRadius: BorderRadius.circular(28),
      child: Row(
        children: [
          const SizedBox(width: 16),
          const Icon(Icons.search),
          const SizedBox(width: 8),
          Expanded(
            child: TextField(
              controller: _search,
              focusNode: _focus,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: google
                    ? 'Nhập địa chỉ rồi bấm tìm'
                    : 'Tìm địa điểm, địa chỉ…',
                border: InputBorder.none,
              ),
              onChanged: _onQueryChanged,
              onSubmitted: _doSearch,
            ),
          ),
          if (_searching)
            const Padding(
              padding: EdgeInsets.all(12),
              child: SizedBox(
                width: 20,
                height: 20,
                child: CircularProgressIndicator(strokeWidth: 2),
              ),
            )
          else if (_search.text.isNotEmpty || _dest != null)
            IconButton(icon: const Icon(Icons.close), onPressed: _clear),
          IconButton(
            icon: const Icon(Icons.settings),
            tooltip: 'Cài đặt',
            onPressed: () => Navigator.of(
              context,
            ).push(MaterialPageRoute(builder: (_) => const SettingsScreen())),
          ),
          const SizedBox(width: 4),
        ],
      ),
    );
  }

  Widget _resultList() {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      constraints: const BoxConstraints(maxHeight: 320),
      child: Material(
        color: const Color(0xF2161A1F),
        borderRadius: BorderRadius.circular(16),
        clipBehavior: Clip.antiAlias,
        child: ListView.separated(
          shrinkWrap: true,
          padding: EdgeInsets.zero,
          itemCount: _results.length,
          separatorBuilder: (_, _) => const Divider(height: 1),
          itemBuilder: (_, i) {
            final p = _results[i];
            return ListTile(
              leading: const Icon(Icons.place_outlined),
              title: Text(p.name, maxLines: 1, overflow: TextOverflow.ellipsis),
              subtitle: p.detail.isEmpty
                  ? null
                  : Text(
                      p.detail,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
              onTap: () => _pick(p),
            );
          },
        ),
      ),
    );
  }

  Widget _banner(String text) {
    return Container(
      width: double.infinity,
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: const Color(0xF23A1D1D),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(text),
    );
  }

  Widget _routeCard() {
    final d = _dest!, r = _route;
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: const Color(0xF2161A1F),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            d.name,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium,
          ),
          if (d.detail.isNotEmpty)
            Text(
              d.detail,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          const SizedBox(height: 12),
          if (_routing)
            const Row(
              children: [
                SizedBox(
                  width: 18,
                  height: 18,
                  child: CircularProgressIndicator(strokeWidth: 2),
                ),
                SizedBox(width: 12),
                Text('Đang tìm đường…'),
              ],
            )
          else if (r != null) ...[
            Row(
              children: [
                const Icon(Icons.route, size: 20),
                const SizedBox(width: 6),
                Text(
                  fmtDist(r.distance),
                  style: const TextStyle(
                    fontSize: 20,
                    fontWeight: FontWeight.bold,
                  ),
                ),
                const SizedBox(width: 20),
                const Icon(Icons.schedule, size: 20),
                const SizedBox(width: 6),
                Text(fmtDur(r.duration), style: const TextStyle(fontSize: 20)),
              ],
            ),
            const SizedBox(height: 12),
            SizedBox(
              width: double.infinity,
              height: 52,
              child: FilledButton.icon(
                onPressed: _start,
                icon: const Icon(Icons.navigation),
                label: const Text(
                  'Bắt đầu di chuyển',
                  style: TextStyle(fontSize: 17),
                ),
              ),
            ),
          ] else
            OutlinedButton(
              onPressed: () => _pick(d),
              child: const Text('Thử tìm lại đường'),
            ),
        ],
      ),
    );
  }
}

class _NoMapsKey extends StatelessWidget {
  const _NoMapsKey();

  @override
  Widget build(BuildContext context) {
    return const ColoredBox(
      color: Color(0xFF0B0E11),
      child: Center(
        child: Padding(
          padding: EdgeInsets.all(32),
          child: Text(
            'Bản đồ Google chưa có SDK key lúc build nên không hiển thị được.\n'
            'Bạn vẫn tìm địa chỉ và xem thông tin đoạn đường, vận tốc bình thường.\n'
            'Xem README để thêm key.',
            textAlign: TextAlign.center,
            style: TextStyle(color: Colors.white54),
          ),
        ),
      ),
    );
  }
}
