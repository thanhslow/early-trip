# flutter_tts (bản vendor)

Nguồn: https://pub.dev/packages/flutter_tts bản **4.2.5**, giữ nguyên trừ patch dưới đây.
Không kèm `example/`, `test/`, `gen/` của bản gốc.

## Vì sao vendor

Bản gốc còn `apply plugin: 'kotlin-android'` (Kotlin Gradle Plugin kiểu cũ). Flutter
cảnh báo ở mỗi lần build và sẽ từ chối build ở bản tương lai. Tính đến 2026-12-09
upstream (kể cả nhánh master) chưa chuyển sang Built-in Kotlin.

## Patch (chỉ `android/build.gradle`)

- Bỏ `ext.kotlin_version` và classpath `kotlin-gradle-plugin`.
- Bỏ `apply plugin: 'kotlin-android'`.
- Thay `kotlinOptions { jvmTarget }` bằng `kotlin { compilerOptions { jvmTarget } }`.
- Bỏ dependency `kotlin-stdlib` (AGP tự thêm).

## Khi nào gỡ

Khi upstream phát hành bản hỗ trợ Built-in Kotlin: xoá thư mục này và đổi
`pubspec.yaml` về `flutter_tts: ^<bản mới>`.
