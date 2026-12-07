#!/usr/bin/env python3
"""
Generate custom Molten Forge 32-bit uncompressed RGBA .tga assets for GoHam! v2.0.
Every texture uses power-of-two dimensions and uncompressed TGA format (type 2, 32-bit)
for maximum compatibility with World of Warcraft: Forever (Interface 16001).
"""

import math
import os
from PIL import Image, ImageDraw, ImageFilter

MEDIA_DIR = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "GoHam", "Media")


def ensure_dir(path):
    os.makedirs(path, exist_ok=True)


def save_tga(img, filename):
    out_path = os.path.join(MEDIA_DIR, filename)
    rgba = img.convert("RGBA")
    rgba.save(out_path, format="TGA", compression=None)
    return out_path


def clamp_byte(v):
    return max(0, min(255, int(round(v))))


def make_goham_icon(size=128):
    s = size * 2
    cx, cy = s / 2.0, s / 2.0
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    px = img.load()

    outer_r = s * 0.46
    rim_inner = s * 0.40
    core_r = s * 0.39

    for y in range(s):
        for x in range(s):
            dx = x - cx
            dy = y - cy
            dist = math.hypot(dx, dy)
            if dist > outer_r + 1.5:
                continue

            alpha = 255
            if dist > outer_r - 1.5:
                alpha = clamp_byte(255 * (outer_r + 1.5 - dist) / 3.0)

            if dist >= rim_inner:
                t = (dist - rim_inner) / (outer_r - rim_inner)
                angle = math.atan2(dy, dx)
                sheen = 0.75 + 0.25 * math.sin(angle * 2.0 - 0.8)
                bevel = 1.0 - abs(t - 0.45) * 1.1
                r = clamp_byte((190 * sheen + 60 * bevel))
                g = clamp_byte((135 * sheen + 45 * bevel))
                b = clamp_byte((45 * sheen + 15 * bevel))
                px[x, y] = (r, g, b, alpha)
            else:
                t = dist / core_r
                swirl = 0.5 + 0.5 * math.sin(math.atan2(dy, dx) * 5.0 + t * 6.0)
                if t > 0.72:
                    f = (t - 0.72) / 0.28
                    r = clamp_byte(90 + 155 * f + 20 * swirl)
                    g = clamp_byte(22 + 75 * f + 15 * swirl)
                    b = clamp_byte(12 + 12 * f)
                else:
                    f = t / 0.72
                    r = clamp_byte(26 + 65 * f + 18 * swirl * f)
                    g = clamp_byte(16 + 18 * f + 10 * swirl * f)
                    b = clamp_byte(18 + 6 * f)
                px[x, y] = (r, g, b, alpha)

    draw = ImageDraw.Draw(img, "RGBA")
    r_in = int(s * 0.36)
    draw.ellipse([cx - r_in, cy - r_in, cx + r_in, cy + r_in], outline=(255, 165, 50, 140), width=3)

    glow_layer = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    gd = ImageDraw.Draw(glow_layer, "RGBA")
    bolt = [
        (cx + s * 0.04, cy - s * 0.28),
        (cx - s * 0.14, cy + s * 0.02),
        (cx - s * 0.01, cy + s * 0.02),
        (cx - s * 0.07, cy + s * 0.28),
        (cx + s * 0.16, cy - s * 0.04),
        (cx + s * 0.02, cy - s * 0.04),
    ]
    gd.polygon(bolt, fill=(255, 110, 15, 220))
    glow_layer = glow_layer.filter(ImageFilter.GaussianBlur(radius=8))
    img = Image.alpha_composite(img, glow_layer)

    draw = ImageDraw.Draw(img, "RGBA")
    draw.polygon(bolt, fill=(255, 210, 65, 255), outline=(60, 20, 5, 255))

    inner_bolt = [
        (cx + s * 0.03, cy - s * 0.21),
        (cx - s * 0.09, cy + s * 0.00),
        (cx + s * 0.01, cy + s * 0.00),
        (cx - s * 0.04, cy + s * 0.20),
        (cx + s * 0.11, cy - s * 0.02),
        (cx + s * 0.01, cy - s * 0.02),
    ]
    draw.polygon(inner_bolt, fill=(255, 248, 195, 255))

    final = img.resize((size, size), Image.Resampling.LANCZOS)
    return save_tga(final, "GoHamIcon.tga")


def make_vignette_edge(size=256):
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    px = img.load()
    half = (size - 1) / 2.0

    for y in range(size):
        ny = abs(y - half) / half
        for x in range(size):
            nx = abs(x - half) / half
            edge = max(nx, ny)
            radial = math.hypot(nx, ny) / math.sqrt(2.0)
            dist = 0.65 * edge + 0.35 * radial
            if dist <= 0.42:
                continue
            t = min(1.0, (dist - 0.42) / 0.58)
            ease = t * t * (3.0 - 2.0 * t)
            px[x, y] = (255, clamp_byte(85 - 50 * ease), 12, clamp_byte(220 * (ease ** 1.25)))

    return save_tga(img, "VignetteEdge.tga")


def make_glow_disc(size=64):
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    px = img.load()
    cx, cy = (size - 1) / 2.0, (size - 1) / 2.0
    max_r = size * 0.48

    for y in range(size):
        for x in range(size):
            dist = math.hypot(x - cx, y - cy) / max_r
            if dist >= 1.0:
                continue
            core = max(0.0, 1.0 - dist)
            px[x, y] = (255, 255, 255, clamp_byte((core ** 1.8) * 255))

    return save_tga(img, "GlowDisc.tga")


def make_rank_emblem(size=128):
    s = size * 2
    cx, cy = s / 2.0, s / 2.0
    img = Image.new("RGBA", (s, s), (0, 0, 0, 0))
    px = img.load()

    for y in range(s):
        for x in range(s):
            nx = abs(x - cx) / (s * 0.45)
            ny = abs(y - cy) / (s * 0.45)
            d = 0.48 * (nx + ny) + 0.52 * max(nx, ny)
            if d > 1.02:
                continue
            alpha = 255
            if d > 0.98:
                alpha = clamp_byte(255 * (1.02 - d) / 0.04)

            if d >= 0.86:
                bevel = 1.0 - abs((d - 0.86) / 0.14 - 0.5) * 1.1
                v = clamp_byte(175 + 75 * bevel)
                px[x, y] = (v, clamp_byte(v * 0.92), clamp_byte(v * 0.78), alpha)
            else:
                t = d / 0.86
                px[x, y] = (
                    clamp_byte(18 + 38 * (t ** 2)),
                    clamp_byte(14 + 22 * (t ** 2)),
                    clamp_byte(16 + 14 * (t ** 2)),
                    alpha,
                )

    final = img.resize((size, size), Image.Resampling.LANCZOS)
    return save_tga(final, "RankEmblem.tga")


def make_spark_particle(size=64):
    img = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    px = img.load()
    cx, cy = (size - 1) / 2.0, (size - 1) / 2.0
    max_r = size * 0.46

    for y in range(size):
        for x in range(size):
            nx = abs(x - cx) / max_r
            ny = abs(y - cy) / max_r
            radial = math.hypot(nx, ny)
            if radial >= 1.0:
                continue
            star = max(0.0, 1.0 - (nx ** 0.55) * 1.1) * max(0.0, 1.0 - (ny ** 0.55) * 1.1)
            core = max(0.0, 1.0 - radial) ** 2.2
            val = min(1.0, core * 0.7 + star * 0.95)
            px[x, y] = (255, 255, 255, clamp_byte(val * 255))

    return save_tga(img, "SparkParticle.tga")


def main():
    ensure_dir(MEDIA_DIR)
    outputs = [
        make_goham_icon(128),
        make_vignette_edge(256),
        make_glow_disc(64),
        make_rank_emblem(128),
        make_spark_particle(64),
    ]
    for path in outputs:
        print(f"Generated {os.path.basename(path)} ({os.path.getsize(path) / 1024.0:.1f} KB)")


if __name__ == "__main__":
    main()
