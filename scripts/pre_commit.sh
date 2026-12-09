#!/bin/sh
# Kiểm tra trước khi commit, do husky gọi (.husky/pre-commit).
#   1. Định dạng: các file .dart sắp commit phải đúng chuẩn `dart format`.
#   2. Phân tích: `flutter analyze` trên cả dự án, bắt lỗi cú pháp, lỗi kiểu,
#      chỗ còn gọi tới hàm/lớp/file đã xoá, import và mã không còn dùng.
# Chạy tay cho cả dự án: npm run check   (hoặc sh scripts/pre_commit.sh --all)

cd "$(git rev-parse --show-toplevel)" || exit 1

if ! command -v flutter >/dev/null 2>&1; then
  echo "pre-commit: không tìm thấy lệnh flutter trong PATH." >&2
  exit 1
fi

if [ "$1" = "--all" ]; then
  echo "▶ Kiểm tra định dạng (lib, test)"
  dart format --output=none --set-exit-if-changed lib test || {
    echo "✖ Có file chưa định dạng. Chạy: dart format lib test" >&2
    exit 1
  }
else
  # Mọi thay đổi liên quan tới Dart, kể cả file bị xoá: xoá một file cũng có
  # thể làm hỏng chỗ khác đang dùng nó.
  touched=$(git diff --cached --name-only -- '*.dart' pubspec.yaml pubspec.lock analysis_options.yaml)
  if [ -z "$touched" ]; then
    exit 0
  fi

  # Chỉ kiểm tra định dạng những file còn tồn tại (thêm, sửa, đổi tên)
  staged=$(git diff --cached --name-only --diff-filter=ACMR -- '*.dart')
  if [ -n "$staged" ]; then
    echo "▶ Kiểm tra định dạng các file sắp commit"
    # Tên file trong dự án không có khoảng trắng nên tách theo dòng là đủ
    # shellcheck disable=SC2086
    if ! dart format --output=none --set-exit-if-changed $staged; then
      echo "✖ Các file trên chưa định dạng. Chạy: dart format <file> rồi git add lại." >&2
      exit 1
    fi
  fi
fi

echo "▶ Phân tích mã (flutter analyze)"
if ! flutter analyze --no-pub; then
  echo "✖ flutter analyze báo lỗi. Sửa xong rồi commit lại." >&2
  exit 1
fi

echo "✔ Mã sạch, cho phép commit."
