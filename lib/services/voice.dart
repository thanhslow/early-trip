import 'package:audioplayers/audioplayers.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_tts/flutter_tts.dart';

import 'settings.dart';

/// Giọng đọc chỉ đường và tiếng cảnh báo.
class Voice {
  Voice._();
  static final Voice I = Voice._();

  final _tts = FlutterTts();
  final _player = AudioPlayer();
  bool _ready = false;

  Future<void> _init() async {
    if (_ready) return;
    _ready = true;
    try {
      await _tts.setLanguage('vi-VN');
      if (defaultTargetPlatform == TargetPlatform.iOS) {
        await _tts.setIosAudioCategory(
          IosTextToSpeechAudioCategory.playback,
          [IosTextToSpeechAudioCategoryOptions.duckOthers],
          IosTextToSpeechAudioMode.voicePrompt,
        );
      }
    } catch (e) {
      debugPrint('TTS init: $e');
    }
  }

  Future<void> speak(String text) async {
    final s = Settings.I;
    if (s.volume <= 0) return;
    try {
      await _init();
      // Android coi 1.0 là tốc độ thường, iOS coi 0.5 là tốc độ thường.
      final rate = defaultTargetPlatform == TargetPlatform.android
          ? s.voiceRate * 2
          : s.voiceRate;
      await _tts.setSpeechRate(rate);
      await _tts.setPitch(s.voicePitch);
      await _tts.setVolume(s.volume);
      await _tts.stop();
      await _tts.speak(text);
    } catch (e) {
      debugPrint('TTS speak: $e');
    }
  }

  Future<void> beep() async {
    final s = Settings.I;
    if (s.volume <= 0) return;
    try {
      await _player.stop();
      await _player.play(AssetSource('beep.wav'), volume: s.volume);
    } catch (e) {
      debugPrint('beep: $e');
    }
  }

  Future<void> stop() async {
    try {
      await _tts.stop();
    } catch (_) {}
  }
}
