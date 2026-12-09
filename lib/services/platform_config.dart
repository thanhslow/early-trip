import 'package:flutter/services.dart';

/// Hỏi phần native xem Google Maps SDK key đã được cấu hình lúc build chưa.
/// Thiếu key mà vẫn tạo bản đồ Google thì app sẽ crash, nên phải kiểm tra.
class PlatformConfig {
  static const _ch = MethodChannel('early_trip/config');
  static bool hasMapsKey = false;

  static Future<void> load() async {
    try {
      hasMapsKey = await _ch.invokeMethod<bool>('hasMapsKey') ?? false;
    } catch (_) {
      hasMapsKey = false;
    }
  }
}
