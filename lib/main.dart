import 'package:material_ui/material_ui.dart';

import 'screens/home_screen.dart';
import 'services/platform_config.dart';
import 'services/settings.dart';
import 'trip_stats.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  appSession = TripStats();
  // Ô bản đồ đã giải nén chiếm phần lớn bộ nhớ ảnh; hạ trần từ 100 MB mặc
  // định để app nhẹ RAM hơn. Ô bị đẩy ra sẽ được nạp lại khi cần.
  PaintingBinding.instance.imageCache.maximumSizeBytes = 48 << 20;
  await Settings.I.load();
  await PlatformConfig.load();
  runApp(const TripMeterApp());
}

class TripMeterApp extends StatelessWidget {
  const TripMeterApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'TripMeter',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(
        brightness: Brightness.dark,
        colorScheme: ColorScheme.fromSeed(
          seedColor: const Color(0xFF2979FF),
          brightness: Brightness.dark,
        ),
        scaffoldBackgroundColor: const Color(0xFF0B0E11),
        useMaterial3: true,
      ),
      home: const HomeScreen(),
    );
  }
}
