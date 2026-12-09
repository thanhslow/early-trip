import 'package:material_ui/material_ui.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../models.dart';

const hudColors = <Color>[
  Color(0xFFFFD600), // vàng
  Color(0xFFFF3D00), // đỏ cam
  Color(0xFF39FF14), // xanh lá
  Color(0xFF00E5FF), // xanh lơ
  Color(0xFFFFFFFF), // trắng
  Color(0xFFFF4081), // hồng
];

class Settings extends ChangeNotifier {
  Settings._();
  static final Settings I = Settings._();

  late SharedPreferences _p;

  MapProvider provider = MapProvider.osm;
  bool voiceEnabled = true;
  double voiceRate = 0.5; // 0..1, 0.5 là tốc độ bình thường
  double voicePitch = 1.0;
  double volume = 1.0;
  bool overspeedEnabled = true;
  int overspeedLimit = 60; // km/h
  bool alertBeep = true; // true: tiếng bíp, false: giọng nói
  int hudColor = 0;
  int hudStyle = 0; // 0: siêu xe, 1: LED 7 đoạn
  String googleKey = '';

  Color get color => hudColors[hudColor.clamp(0, hudColors.length - 1)];

  Future<void> load() async {
    _p = await SharedPreferences.getInstance();
    provider = _p.getString('provider') == 'google'
        ? MapProvider.google
        : MapProvider.osm;
    voiceEnabled = _p.getBool('voiceEnabled') ?? voiceEnabled;
    voiceRate = _p.getDouble('voiceRate') ?? voiceRate;
    voicePitch = _p.getDouble('voicePitch') ?? voicePitch;
    volume = _p.getDouble('volume') ?? volume;
    overspeedEnabled = _p.getBool('overspeedEnabled') ?? overspeedEnabled;
    overspeedLimit = _p.getInt('overspeedLimit') ?? overspeedLimit;
    alertBeep = _p.getBool('alertBeep') ?? alertBeep;
    hudColor = _p.getInt('hudColor') ?? hudColor;
    hudStyle = _p.getInt('hudStyle') ?? hudStyle;
    googleKey = _p.getString('googleKey') ?? '';
  }

  /// Thay đổi giá trị rồi lưu lại.
  void update(void Function(Settings s) change) {
    change(this);
    _p.setString('provider', provider.name);
    _p.setBool('voiceEnabled', voiceEnabled);
    _p.setDouble('voiceRate', voiceRate);
    _p.setDouble('voicePitch', voicePitch);
    _p.setDouble('volume', volume);
    _p.setBool('overspeedEnabled', overspeedEnabled);
    _p.setInt('overspeedLimit', overspeedLimit);
    _p.setBool('alertBeep', alertBeep);
    _p.setInt('hudColor', hudColor);
    _p.setInt('hudStyle', hudStyle);
    _p.setString('googleKey', googleKey);
    notifyListeners();
  }
}
