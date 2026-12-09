# TripMeter

<img src="assets/brand/logo.png" width="120" alt="Logo TripMeter">

App Flutter dùng cá nhân: chọn điểm đến, xem đoạn đường di chuyển và vận tốc
trên màn hình riêng kiểu cụm đồng hồ điện tử siêu xe.

## Chạy và build

Chuẩn bị một lần sau khi tải mã về:

```sh
flutter pub get
flutter doctor         # kiểm tra Xcode, Android SDK, thiết bị
```

Chạy thử khi đang phát triển:

```sh
flutter devices        # xem id các máy đang kết nối
flutter run            # chọn iPhone hoặc máy Android đang kết nối
flutter run -d <id>    # chạy thẳng lên một máy
flutter run --release  # bản tối ưu, nên dùng khi thử đồng hồ vận tốc ngoài đường
flutter test           # chạy test
```

Trước khi build bản phát hành, tăng số phiên bản trong `.env` (xem mục dưới).

### Android

```sh
flutter build apk --release                    # một file APK cài tay
flutter build apk --release --split-per-abi    # APK nhỏ hơn, tách theo loại chip
flutter build appbundle --release              # file AAB để đưa lên Google Play
flutter install                                # cài bản vừa build lên máy đang cắm
```

Kết quả nằm ở:

- APK: `build/app/outputs/flutter-apk/app-release.apk`
- AAB: `build/app/outputs/bundle/release/app-release.aab`

Bản release hiện ký bằng khoá debug (xem `android/app/build.gradle.kts`), đủ
để cài tay lên máy của mình. Muốn đưa lên Google Play thì phải tạo khoá riêng
và khai `signingConfig` cho release.

### iOS

Cần máy Mac có Xcode và CocoaPods. Mở `ios/Runner.xcworkspace` một lần để chọn
Team ký ứng dụng (Runner > Signing & Capabilities).

```sh
flutter build ios --release             # build cho iPhone thật
flutter install                         # cài bản vừa build lên iPhone đang kết nối
flutter build ipa --release             # đóng gói để đưa lên TestFlight / App Store
flutter build ios --debug --no-codesign # chỉ kiểm tra build được, không cần ký
```

Kết quả nằm ở:

- App: `build/ios/iphoneos/Runner.app`
- IPA: `build/ios/ipa/*.ipa`, tải lên bằng Xcode Organizer hoặc app Transporter

Nếu build lỗi vì Pods lệch, chạy `cd ios && pod install`. Với tài khoản Apple
miễn phí, app cài lên máy chỉ chạy được 7 ngày rồi phải cài lại.

### Khi build lỗi lạ

```sh
flutter clean && flutter pub get
```

## Logo và màn hình chờ

Logo là cung đồng hồ tốc độ ôm mũi tên dẫn đường, trên nền tối cùng màu với
app. Toàn bộ icon và ảnh màn hình chờ của hai nền tảng được sinh từ một script:

```sh
pip install pillow             # nếu chưa có
python3 scripts/gen_brand.py   # chạy trên macOS, dùng font DIN Alternate của máy
```

| Thứ được sinh | Vị trí |
|---|---|
| Bản gốc 1024px (logo, biểu tượng nền trong, logo kèm chữ) | `assets/brand/` |
| Icon iOS | `ios/Runner/Assets.xcassets/AppIcon.appiconset/` |
| Ảnh màn hình chờ iOS | `ios/Runner/Assets.xcassets/LaunchImage.imageset/` |
| Icon Android (thường, thích ứng, đơn sắc) | `android/app/src/main/res/mipmap-*/` |
| Ảnh màn hình chờ Android | `android/app/src/main/res/drawable-*/` |

Màn hình chờ là màn hình gốc của hệ điều hành, hiện từ lúc bấm mở app đến khi
Flutter vẽ xong khung hình đầu. iOS và Android dưới 12 hiện logo kèm chữ
TRIPMETER; Android 12 trở lên chỉ cho phép màu nền và một icon ở giữa nên
không có chữ. Màu nền khai ở `android/app/src/main/res/values/colors.xml` và
`ios/Runner/Base.lproj/LaunchScreen.storyboard`.

Sau khi đổi icon, gỡ app trên máy rồi cài lại nếu vẫn thấy icon cũ.

## Kiểm tra trước khi commit (husky)

Mỗi lần `git commit`, husky chạy `scripts/pre_commit.sh` và chặn commit nếu:

- file `.dart` sắp commit chưa đúng định dạng `dart format`;
- `flutter analyze` báo lỗi: sai cú pháp, sai kiểu, còn gọi tới hàm, lớp hay
  file đã xoá, import hoặc mã riêng tư không còn dùng.

Cài một lần sau khi tải mã về (cần Node.js):

```sh
npm install            # cài husky và bật git hook
```

```sh
npm run check          # chạy tay bộ kiểm tra cho cả dự án
dart format lib test   # sửa định dạng
```

Commit không đụng tới file Dart thì hook bỏ qua. Trường hợp gấp có thể bỏ qua
hook bằng `git commit --no-verify`.

## Phiên bản app

Số phiên bản nằm trong file `.env` ở gốc dự án; mỗi lần build chỉ cần tăng ở đó:

- Android: `VERSION_CODE_ANDROID`, `VERSION_NAME_ANDROID`
- iOS: `VERSION_CODE_IOS`, `VERSION_NAME_IOS`

Giá trị `version` trong `pubspec.yaml` không còn được dùng cho bản build.

## Hai chế độ

| | OpenStreetMap | Google |
|---|---|---|
| Chi phí | Miễn phí, không cần key | Miễn phí trong hạn mức, cần API key |
| Tìm địa chỉ | Gợi ý khi gõ (Photon) | Bấm tìm mới gọi (Geocoding API) |
| Tuyến đường, quãng đường, thời gian | Có (OSRM) | Có (Routes API) |
| Đồng hồ vận tốc, cảnh báo quá tốc độ | Có | Có |
| Đọc chỉ dẫn khúc rẽ | Có | Không |
| Tự tìm lại đường khi đi lệch | Có | Không (tránh tốn lượt gọi) |

Giữ ngón tay trên bản đồ để chọn điểm đến bất kỳ.

## Cấu hình Google (không bắt buộc)

1. Tạo API key trên Google Cloud, bật **Routes API** và **Geocoding API**,
   rồi dán key vào màn hình Cài đặt của app. Key chỉ lưu trên máy.
2. Muốn hiện bản đồ Google thì bật thêm **Maps SDK for Android / iOS** và
   khai key lúc build:
   - Android: thêm dòng `MAPS_API_KEY=...` vào `android/local.properties`
   - iOS: điền `MAPS_API_KEY=...` trong `ios/Flutter/Secrets.xcconfig`

   Không có key này thì chế độ Google hiện danh sách các bước thay cho bản đồ.

Nên đặt hạn mức (quota) cho key trên Google Cloud để không bị tính tiền ngoài ý muốn.

## Giới hạn

- OSRM công cộng chỉ tìm đường cho ô tô, không có dữ liệu kẹt xe, và là máy
  chủ demo nên có thể chậm hoặc từ chối khi gọi nhiều.
- Ngưỡng cảnh báo tốc độ do người dùng tự đặt; app không có dữ liệu biển báo.
- App chỉ dẫn đường khi đang mở (màn hình được giữ sáng), chưa chạy nền.

## Cấu trúc mã

- `lib/nav_engine.dart`: bám tuyến, khúc rẽ kế tiếp, đọc chỉ dẫn, cảnh báo tốc độ
- `lib/services/routing.dart`: tìm địa chỉ và tìm đường (OSM, Google)
- `lib/trip_stats.dart`: thời gian, quãng đường thực đi, vận tốc trung bình và
  cao nhất của một chuyến và của cả phiên mở app
- `lib/widgets/supercar_gauge.dart`, `seven_segment.dart`: hai kiểu đồng hồ
- `lib/widgets/route_map.dart`: bản đồ cho cả hai chế độ
- `lib/screens/`: màn hình chính, dẫn đường, cài đặt
- `scripts/gen_brand.py`: sinh logo, icon và ảnh màn hình chờ
- `scripts/pre_commit.sh`, `.husky/pre-commit`: kiểm tra mã trước khi commit
- `scripts/ios_version.sh`: ghi số phiên bản từ `.env` vào bản build iOS
