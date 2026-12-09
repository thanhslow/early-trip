#!/usr/bin/env python3
"""Sinh logo, icon app và ảnh màn hình chờ (splash) cho TripMeter.

Chạy lại sau khi đổi thiết kế:  python3 scripts/gen_brand.py
Cần Pillow (pip install pillow) và font DIN Alternate có sẵn trên macOS.
"""
import math
import os

from PIL import Image, ImageChops, ImageDraw, ImageFilter, ImageFont

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
RES = os.path.join(ROOT, "android/app/src/main/res")
XCASSETS = os.path.join(ROOT, "ios/Runner/Assets.xcassets")
BRAND = os.path.join(ROOT, "assets/brand")

BG = (11, 14, 17)  # 0xFF0B0E11, trùng scaffoldBackgroundColor
BLUE = (41, 121, 255)  # 0xFF2979FF, màu tuyến đường
CYAN = (0, 229, 255)
RED = (255, 23, 68)  # 0xFFFF1744, vùng cảnh báo tốc độ
TRACK = (36, 44, 54)
WHITE = (255, 255, 255)

SS = 4  # hệ số vẽ lớn rồi thu nhỏ để khử răng cưa
START, SWEEP = 135.0, 270.0  # cung đồng hồ, hở ở đáy
LIT = 0.66  # phần cung đang sáng
RED_FROM = 0.84  # vùng đỏ cuối cung
FONT = "/System/Library/Fonts/Supplemental/DIN Alternate Bold.ttf"


def _lerp(a, b, t):
    return tuple(round(a[i] + (b[i] - a[i]) * t) for i in range(3))


def _arc(draw, cx, cy, r, w, f0, f1, color_at, mono=False):
    """Cung từ tỉ lệ f0 đến f1, bo tròn hai đầu, tô theo color_at(f)."""
    steps = max(2, int((f1 - f0) * 240))
    box = [cx - r, cy - r, cx + r, cy + r]
    for i in range(steps):
        a = f0 + (f1 - f0) * i / steps
        b = f0 + (f1 - f0) * (i + 1) / steps
        col = WHITE if mono else color_at((a + b) / 2)
        draw.arc(box, START + SWEEP * a - 0.3, START + SWEEP * b + 0.3,
                 fill=col + (255,), width=int(w))
    for f in (f0, f1):
        ang = math.radians(START + SWEEP * f)
        px, py = cx + (r - w / 2) * math.cos(ang), cy + (r - w / 2) * math.sin(ang)
        col = WHITE if mono else color_at(f)
        draw.ellipse([px - w / 2, py - w / 2, px + w / 2, py + w / 2],
                     fill=col + (255,))


def mark(size, radius, mono=False, glow=True):
    """Biểu tượng: cung đồng hồ tốc độ ôm mũi tên dẫn đường. Nền trong suốt.

    radius: bán kính ngoài của cung, tính theo tỉ lệ cạnh ảnh.
    """
    s = size * SS
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    r = radius * s
    w = r * 0.19
    # Cung hở ở đáy nên dời tâm xuống để khối hình nằm giữa ảnh
    cx, cy = s / 2, s / 2 + r * 0.13

    if mono:
        _arc(d, cx, cy, r, w, 0.0, LIT, None, mono=True)
        _arc(d, cx, cy, r, w, RED_FROM, 1.0, None, mono=True)
    else:
        _arc(d, cx, cy, r, w, 0.0, 1.0, lambda f: TRACK)
        _arc(d, cx, cy, r, w, RED_FROM, 1.0, lambda f: RED)
        _arc(d, cx, cy, r, w, 0.0, LIT, lambda f: _lerp(BLUE, CYAN, f / LIT))

    # Mũi tên dẫn đường chỉ về đầu cung đang sáng
    ang = math.radians(START + SWEEP * LIT)
    ux, uy = math.cos(ang), math.sin(ang)
    vx, vy = -uy, ux
    L = r * 0.60

    def pt(along, side):
        return (cx + ux * along * L + vx * side * L,
                cy + uy * along * L + vy * side * L)

    arrow = [pt(0.92, 0), pt(-0.62, 0.56), pt(-0.26, 0), pt(-0.62, -0.56)]
    d.polygon(arrow, fill=WHITE + (255,))

    if glow and not mono:
        halo = img.filter(ImageFilter.GaussianBlur(r * 0.07))
        halo.putalpha(halo.getchannel("A").point(lambda a: int(a * 0.55)))
        img = Image.alpha_composite(halo, img)
    return img.resize((size, size), Image.LANCZOS)


def background(size):
    """Nền tối, sáng nhẹ ở giữa như mặt đồng hồ."""
    s = size
    grad = Image.radial_gradient("L").resize((s * 2, s * 2), Image.BICUBIC)
    grad = grad.crop((s // 2, int(s * 0.42), s // 2 + s, int(s * 0.42) + s))
    inner = Image.new("RGB", (s, s), (27, 35, 45))
    outer = Image.new("RGB", (s, s), (6, 8, 10))
    return Image.composite(outer, inner, grad).convert("RGBA")


def icon(size, radius=0.335):
    """Icon vuông đầy đủ nền, không trong suốt (App Store yêu cầu)."""
    base = background(1024)
    base.alpha_composite(mark(1024, radius))
    return base.convert("RGB").resize((size, size), Image.LANCZOS)


def rounded(img, ratio=0.2):
    s = img.size[0] * SS
    m = Image.new("L", (s, s), 0)
    ImageDraw.Draw(m).rounded_rectangle([0, 0, s - 1, s - 1], s * ratio, fill=255)
    out = img.convert("RGBA")
    out.putalpha(m.resize(img.size, Image.LANCZOS))
    return out


def wordmark(height):
    """Chữ TRIPMETER giãn chữ, TRIP trắng và METER xanh lơ."""
    h = height * SS
    font = ImageFont.truetype(FONT, int(h * 0.98))
    track = h * 0.26
    parts = [(c, WHITE) for c in "TRIP"] + [(c, CYAN) for c in "METER"]
    widths = [font.getlength(c) for c, _ in parts]
    total = int(sum(widths) + track * (len(parts) - 1))
    asc, desc = font.getmetrics()
    img = Image.new("RGBA", (total + 4, asc + desc), (0, 0, 0, 0))
    d = ImageDraw.Draw(img)
    x = 2.0
    for (c, col), w in zip(parts, widths):
        d.text((x, 0), c, font=font, fill=col + (255,))
        x += w + track
    img = img.crop(img.getbbox())
    scale = height / img.size[1]
    return img.resize((round(img.size[0] * scale), height), Image.LANCZOS)


def lockup(mark_px):
    """Biểu tượng đặt trên chữ, dùng cho màn hình chờ. Nền trong suốt."""
    m = mark(mark_px, 0.43)
    wm = wordmark(round(mark_px * 0.105))
    gap = round(mark_px * 0.02)
    w = max(m.size[0], wm.size[0])
    out = Image.new("RGBA", (w, mark_px + gap + wm.size[1]), (0, 0, 0, 0))
    out.alpha_composite(m, ((w - mark_px) // 2, 0))
    out.alpha_composite(wm, ((w - wm.size[0]) // 2, mark_px + gap))
    return out


def save(img, *path):
    p = os.path.join(*path)
    os.makedirs(os.path.dirname(p), exist_ok=True)
    img.save(p, optimize=True)
    return p


def main():
    # Bản gốc để dùng lại (README, cửa hàng ứng dụng, in-app)
    save(icon(1024), BRAND, "logo.png")
    save(mark(1024, 0.43), BRAND, "logo_mark.png")
    save(lockup(720), BRAND, "splash_logo.png")

    # iOS: bộ icon
    ios_icons = {
        "Icon-App-20x20@1x": 20, "Icon-App-20x20@2x": 40, "Icon-App-20x20@3x": 60,
        "Icon-App-29x29@1x": 29, "Icon-App-29x29@2x": 58, "Icon-App-29x29@3x": 87,
        "Icon-App-40x40@1x": 40, "Icon-App-40x40@2x": 80, "Icon-App-40x40@3x": 120,
        "Icon-App-60x60@2x": 120, "Icon-App-60x60@3x": 180,
        "Icon-App-76x76@1x": 76, "Icon-App-76x76@2x": 152,
        "Icon-App-83.5x83.5@2x": 167, "Icon-App-1024x1024@1x": 1024,
    }
    for name, px in ios_icons.items():
        save(icon(px), XCASSETS, "AppIcon.appiconset", name + ".png")

    # iOS: ảnh màn hình chờ, 200pt bề ngang phần biểu tượng
    for suffix, k in (("", 1), ("@2x", 2), ("@3x", 3)):
        save(lockup(200 * k), XCASSETS, "LaunchImage.imageset",
             f"LaunchImage{suffix}.png")

    # Android
    dens = {"mdpi": 1, "hdpi": 1.5, "xhdpi": 2, "xxhdpi": 3, "xxxhdpi": 4}
    for name, k in dens.items():
        # Icon cũ (trước Android 8)
        save(rounded(icon(round(48 * k))), RES, f"mipmap-{name}", "ic_launcher.png")
        # Icon thích ứng: lớp trước 108dp, nội dung nằm trong vùng an toàn 66dp
        fg = round(108 * k)
        save(mark(fg, 0.255), RES, f"mipmap-{name}", "ic_launcher_foreground.png")
        save(mark(fg, 0.255, mono=True), RES, f"mipmap-{name}",
             "ic_launcher_monochrome.png")
        # Màn hình chờ trước Android 12
        save(lockup(round(200 * k)), RES, f"drawable-{name}", "launch_image.png")
        # Màn hình chờ Android 12+: 288dp, nội dung trong vòng tròn 192dp
        save(mark(round(288 * k), 0.27), RES, f"drawable-{name}", "splash_icon.png")
    print("Đã sinh xong logo, icon và ảnh màn hình chờ.")


if __name__ == "__main__":
    main()
