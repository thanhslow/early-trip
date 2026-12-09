import 'package:material_ui/material_ui.dart';

import '../services/platform_config.dart';
import '../services/settings.dart';
import '../services/voice.dart';
import '../widgets/supercar_gauge.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  late final _key = TextEditingController(text: Settings.I.googleKey);
  bool _hideKey = true;

  @override
  void dispose() {
    _key.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final s = Settings.I;
    return Scaffold(
      appBar: AppBar(title: const Text('Cài đặt')),
      body: ListenableBuilder(
        listenable: s,
        builder: (context, _) => ListView(
          padding: const EdgeInsets.only(bottom: 40),
          children: [
            _header('Đồng hồ vận tốc'),
            Container(
              color: const Color(0xFF05070A),
              padding: const EdgeInsets.symmetric(vertical: 20),
              alignment: Alignment.center,
              child: SpeedDisplay(
                speed: 88,
                color: s.color,
                limit: s.overspeedEnabled ? s.overspeedLimit : null,
                size: 190,
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 0),
              child: SegmentedButton<int>(
                segments: const [
                  ButtonSegment(
                    value: 0,
                    icon: Icon(Icons.speed),
                    label: Text('Siêu xe'),
                  ),
                  ButtonSegment(
                    value: 1,
                    icon: Icon(Icons.pin),
                    label: Text('LED 7 đoạn'),
                  ),
                ],
                selected: {s.hudStyle},
                onSelectionChanged: (v) =>
                    s.update((s) => s.hudStyle = v.first),
              ),
            ),
            Padding(
              padding: const EdgeInsets.all(16),
              child: Row(
                mainAxisAlignment: MainAxisAlignment.spaceEvenly,
                children: [
                  for (var i = 0; i < hudColors.length; i++)
                    GestureDetector(
                      onTap: () => s.update((s) => s.hudColor = i),
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: hudColors[i],
                          shape: BoxShape.circle,
                          border: Border.all(
                            color: s.hudColor == i
                                ? Colors.white
                                : Colors.transparent,
                            width: 3,
                          ),
                        ),
                      ),
                    ),
                ],
              ),
            ),
            _header('Âm thanh'),
            _slider(
              'Âm lượng',
              s.volume,
              0,
              1,
              (v) => s.update((s) => s.volume = v),
            ),
            SwitchListTile(
              title: const Text('Đọc chỉ dẫn khúc rẽ'),
              subtitle: const Text('Chỉ có ở chế độ OpenStreetMap'),
              value: s.voiceEnabled,
              onChanged: (v) => s.update((s) => s.voiceEnabled = v),
            ),
            _slider(
              'Tốc độ đọc',
              s.voiceRate,
              0.2,
              0.8,
              (v) => s.update((s) => s.voiceRate = v),
            ),
            _slider(
              'Độ cao giọng',
              s.voicePitch,
              0.5,
              1.5,
              (v) => s.update((s) => s.voicePitch = v),
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: OutlinedButton.icon(
                onPressed: () =>
                    Voice.I.speak('Còn 300 mét, rẽ trái vào đường Lê Lợi'),
                icon: const Icon(Icons.volume_up),
                label: const Text('Nghe thử giọng đọc'),
              ),
            ),
            _header('Cảnh báo quá tốc độ'),
            SwitchListTile(
              title: const Text('Bật cảnh báo'),
              subtitle: const Text(
                'Ngưỡng do bạn tự đặt, app không có dữ liệu biển báo',
              ),
              value: s.overspeedEnabled,
              onChanged: (v) => s.update((s) => s.overspeedEnabled = v),
            ),
            _slider(
              'Ngưỡng: ${s.overspeedLimit} km/h',
              s.overspeedLimit.toDouble(),
              30,
              120,
              (v) => s.update((s) => s.overspeedLimit = (v / 5).round() * 5),
              divisions: 18,
            ),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: Row(
                children: [
                  Expanded(
                    child: SegmentedButton<bool>(
                      segments: const [
                        ButtonSegment(
                          value: true,
                          icon: Icon(Icons.notifications_active),
                          label: Text('Tiếng bíp'),
                        ),
                        ButtonSegment(
                          value: false,
                          icon: Icon(Icons.record_voice_over),
                          label: Text('Giọng nói'),
                        ),
                      ],
                      selected: {s.alertBeep},
                      onSelectionChanged: (v) =>
                          s.update((s) => s.alertBeep = v.first),
                    ),
                  ),
                  const SizedBox(width: 8),
                  IconButton.outlined(
                    tooltip: 'Nghe thử',
                    onPressed: () => s.alertBeep
                        ? Voice.I.beep()
                        : Voice.I.speak(
                            'Bạn đang vượt quá ${s.overspeedLimit} ki lô mét giờ',
                          ),
                    icon: const Icon(Icons.play_arrow),
                  ),
                ],
              ),
            ),
            _header('Google'),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 16),
              child: TextField(
                controller: _key,
                obscureText: _hideKey,
                autocorrect: false,
                enableSuggestions: false,
                decoration: InputDecoration(
                  labelText: 'Google API key (Routes + Geocoding)',
                  border: const OutlineInputBorder(),
                  suffixIcon: IconButton(
                    icon: Icon(
                      _hideKey ? Icons.visibility : Icons.visibility_off,
                    ),
                    onPressed: () => setState(() => _hideKey = !_hideKey),
                  ),
                ),
                onChanged: (v) => s.update((s) => s.googleKey = v.trim()),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 0),
              child: Text(
                'Key này dùng để tìm địa chỉ và tính tuyến đường, chỉ lưu trên máy.\n'
                'Bản đồ Google: ${PlatformConfig.hasMapsKey ? 'đã có SDK key' : 'chưa có SDK key lúc build (xem README)'}.',
                style: const TextStyle(color: Colors.white54, fontSize: 13),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _header(String text) => Padding(
    padding: const EdgeInsets.fromLTRB(16, 24, 16, 8),
    child: Text(
      text.toUpperCase(),
      style: TextStyle(
        color: Theme.of(context).colorScheme.primary,
        fontSize: 13,
        letterSpacing: 1.2,
        fontWeight: FontWeight.bold,
      ),
    ),
  );

  Widget _slider(
    String label,
    double value,
    double min,
    double max,
    ValueChanged<double> onChanged, {
    int? divisions,
  }) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16),
      child: Row(
        children: [
          SizedBox(width: 130, child: Text(label)),
          Expanded(
            child: Slider(
              value: value.clamp(min, max),
              min: min,
              max: max,
              divisions: divisions,
              onChanged: onChanged,
            ),
          ),
        ],
      ),
    );
  }
}
