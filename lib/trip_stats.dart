import 'package:latlong2/latlong.dart';

import 'geo.dart';

/// Số liệu cộng dồn từ các điểm GPS: thời gian, quãng đường thực đi,
/// vận tốc trung bình và cao nhất. Dùng cho một chuyến đi lẫn cả phiên mở app.
class TripStats {
  TripStats({DateTime? startedAt}) : startedAt = startedAt ?? DateTime.now();

  /// Hai điểm GPS cách nhau lâu hơn mức này thì coi như mất tín hiệu,
  /// không nối thành quãng đường.
  static const maxGap = Duration(seconds: 10);

  final DateTime startedAt;
  DateTime? endedAt;

  /// Quãng đường thực đi, mét.
  double distance = 0;

  /// Thời gian xe thực sự lăn bánh.
  Duration moving = Duration.zero;
  double maxKmh = 0;

  DateTime? _lastAt;
  LatLng? _last;

  /// Thời gian đã trôi qua; dừng lại ở [endedAt] khi đã kết thúc.
  Duration elapsed([DateTime? now]) {
    final d = (endedAt ?? now ?? DateTime.now()).difference(startedAt);
    return d.isNegative ? Duration.zero : d;
  }

  /// Vận tốc trung bình lúc đang chạy (không tính thời gian đứng yên).
  /// Quãng đường tính từ toạ độ còn vận tốc do GPS báo riêng, nên nhiễu có
  /// thể làm trung bình nhỉnh hơn mức cao nhất; chặn lại cho khỏi vô lý.
  double get avgKmh {
    if (moving.inMilliseconds < 1000) return 0;
    final avg = distance / (moving.inMilliseconds / 1000) * 3.6;
    return avg > maxKmh ? maxKmh : avg;
  }

  /// Ghi nhận một điểm GPS. [kmh] bằng 0 nghĩa là đang đứng yên: bỏ qua độ
  /// trôi của GPS, không cộng quãng đường.
  void add(DateTime at, LatLng pos, double kmh) {
    if (endedAt != null) return;
    final last = _last, lastAt = _lastAt;
    _last = pos;
    _lastAt = at;
    if (kmh > maxKmh) maxKmh = kmh;
    if (last == null || lastAt == null || kmh <= 0) return;
    final dt = at.difference(lastAt);
    if (dt <= Duration.zero || dt > maxGap) return;
    distance += haversine(last, pos);
    moving += dt;
  }

  /// Ngắt mạch nối với điểm trước (ví dụ giữa hai chuyến đi).
  void pause() {
    _last = null;
    _lastAt = null;
  }

  void finish([DateTime? at]) => endedAt ??= at ?? DateTime.now();
}

/// Số liệu của cả phiên, tính từ lúc mở app. Gán lại trong `main()`.
TripStats appSession = TripStats();
