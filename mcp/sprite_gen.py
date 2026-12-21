#!/usr/bin/env python3
"""
Lightweight zero-dependency procedural PNG sprite generator for betterDock (pure stdlib: zlib + struct).

Usage examples:
  python3 mcp/sprite_gen.py --preset alien --asset inv_demo --color "#22ff88" --outline "#ffffff" --scale 6
  python3 mcp/sprite_gen.py --preset wraith --asset dw_wraith --color "#22eeff" --glitch 0.35 --scale 8
  python3 mcp/sprite_gen.py --matrix ".XX.|XXXX|X..X|.XX." --asset custom_orb --color "#ff33cc" --scale 8
  python3 mcp/sprite_gen.py --preset ship --asset inv_hero --color rainbow --stage
"""
import argparse
import json
import random
import struct
import zlib
from pathlib import Path

BRIDGE_DIR = Path.home() / "Library/Application Support/LazyLauncher/ai_bridge"
STAGING_SPRITES = BRIDGE_DIR / "staging/sprites"
CMD_FILE = BRIDGE_DIR / "commands.jsonl"

PRESETS = {
    "alien": [
        "..X.....X..",
        "...X...X...",
        "..XXXXXXX..",
        ".XX.XXX.XX.",
        "XXXXXXXXXXX",
        "X.XXXXXXX.X",
        "X.X.....X.X",
        "...XX.XX...",
    ],
    "squid": [
        "...XX...",
        "..XXXX..",
        ".XXXXXX.",
        "XX.XX.XX",
        "XXXXXXXX",
        ".X.XX.X.",
        "X......X",
        ".X....X.",
    ],
    "ufo": [
        "....XXXX....",
        "..XXXXXXXX..",
        ".XXXXXXXXXX.",
        "XX.XX..XX.XX",
        "XXXXXXXXXXXX",
        "..XXX..XXX..",
        "...X....X...",
    ],
    "ship": [
        ".....X.....",
        "....XXX....",
        "....XXX....",
        ".XXXXXXXXX.",
        "XXXXXXXXXXX",
        "XX.XX.XX.XX",
        "X..X...X..X",
    ],
    "wraith": [
        "...XXXXX...",
        "..XXXXXXX..",
        ".XX.XXX.XX.",
        ".XXXXXXXXX.",
        ".XXX.X.XXX.",
        ".XXXXXXXXX.",
        "XX.XX.XX.XX",
        "X..X...X..X",
        "...X...X...",
    ],
    "skull": [
        "..XXXXXX..",
        ".XXXXXXXX.",
        "XX.XXXX.XX",
        "XX.XXXX.XX",
        ".XXXXXXXX.",
        "..X.XX.X..",
        "..XXXXXX..",
        "...X..X...",
    ],
    "heart": [
        ".XX...XX.",
        "XXXX.XXXX",
        "XXXXXXXXX",
        "XXXXXXXXX",
        ".XXXXXXX.",
        "..XXXXX..",
        "...XXX...",
        "....X....",
    ],
}


def parse_hex(col: str, default=(34, 255, 136)) -> tuple[int, int, int]:
    c = col.strip().lstrip("#")
    if len(c) == 3:
        c = "".join(ch * 2 for ch in c)
    if len(c) != 6:
        return default
    try:
        return (int(c[0:2], 16), int(c[2:4], 16), int(c[4:6], 16))
    except ValueError:
        return default


def hsv_to_rgb(h: float, s: float = 0.95, v: float = 1.0) -> tuple[int, int, int]:
    h = h % 1.0
    i = int(h * 6)
    f = h * 6 - i
    p = v * (1 - s)
    q = v * (1 - f * s)
    t = v * (1 - (1 - f) * s)
    r, g, b = [(v, t, p), (q, v, p), (p, v, t), (p, q, v), (t, p, v), (v, p, q)][i % 6]
    return (int(r * 255), int(g * 255), int(b * 255))


def encode_png(rgba: bytearray, w: int, h: int) -> bytes:
    def chunk(ctype: bytes, data: bytes) -> bytes:
        crc = zlib.crc32(ctype + data) & 0xFFFFFFFF
        return struct.pack(">I", len(data)) + ctype + data + struct.pack(">I", crc)

    raw_rows = bytearray()
    stride = w * 4
    for y in range(h):
        raw_rows.append(0)  # filter type 0
        raw_rows.extend(rgba[y * stride : (y + 1) * stride])

    ihdr = struct.pack(">IIBBBBB", w, h, 8, 6, 0, 0, 0)  # 8-bit RGBA
    return (
        b"\x89PNG\r\n\x1a\n"
        + chunk(b"IHDR", ihdr)
        + chunk(b"IDAT", zlib.compress(bytes(raw_rows), level=6))
        + chunk(b"IEND", b"")
    )


def render_sprite(
    rows: list[str],
    color: str = "#22ff88",
    outline: str | None = None,
    scale: int = 8,
    padding: int = 1,
    glitch: float = 0.0,
    seed: int = 42,
) -> tuple[bytes, int, int]:
    rng = random.Random(seed)
    gh = len(rows)
    gw = max(len(r) for r in rows)
    grid = [[1 if (x < len(rows[y]) and rows[y][x] not in (".", " ", "0")) else 0 for x in range(gw)] for y in range(gh)]

    out_w = (gw + padding * 2) * scale
    out_h = (gh + padding * 2) * scale
    rgba = bytearray(out_w * out_h * 4)

    use_rainbow = color.lower() == "rainbow"
    base_rgb = parse_hex(color)
    out_rgb = parse_hex(outline, default=(255, 255, 255)) if outline else None

    def put_block(gx: int, gy: int, r: int, g: int, b: int, a: int = 255, dx_px: int = 0) -> None:
        x0 = gx * scale + dx_px
        y0 = gy * scale
        for py in range(y0, y0 + scale):
            if py < 0 or py >= out_h:
                continue
            row_off = py * out_w * 4
            for px in range(x0, x0 + scale):
                if 0 <= px < out_w:
                    idx = row_off + px * 4
                    rgba[idx] = r
                    rgba[idx + 1] = g
                    rgba[idx + 2] = b
                    rgba[idx + 3] = a

    # Optional 1-pixel outline around solid pixels
    if out_rgb:
        for y in range(gh):
            for x in range(gw):
                if grid[y][x]:
                    continue
                if any(
                    0 <= y + dy < gh and 0 <= x + dx < gw and grid[y + dy][x + dx]
                    for dx, dy in [(-1, 0), (1, 0), (0, -1), (0, 1)]
                ):
                    put_block(x + padding, y + padding, *out_rgb, 255)

    # Solid body with optional rainbow gradient + horizontal glitch tear
    for y in range(gh):
        shift = 0
        if glitch > 0.01 and rng.random() < glitch:
            shift = int(rng.choice([-1, 1]) * scale * rng.uniform(0.3, 1.1) * glitch)
        for x in range(gw):
            if not grid[y][x]:
                continue
            if use_rainbow:
                r, g, b = hsv_to_rgb((x + y * 0.6) / max(1, gw))
            else:
                r, g, b = base_rgb
            put_block(x + padding, y + padding, r, g, b, 255, dx_px=shift)
            if glitch > 0.25 and rng.random() < glitch * 0.35:
                put_block(x + padding, y + padding, 255, 40, 140, 180, dx_px=shift - max(1, scale // 3))
                put_block(x + padding, y + padding, 30, 245, 255, 180, dx_px=shift + max(1, scale // 3))

    return encode_png(rgba, out_w, out_h), out_w, out_h


def main() -> None:
    ap = argparse.ArgumentParser(description="Lightweight pure-Python PNG sprite generator for betterDock")
    ap.add_argument("--preset", choices=sorted(PRESETS.keys()), default="wraith")
    ap.add_argument("--matrix", help="Custom rows separated by '|', e.g. '.XX.|XXXX|.XX.'")
    ap.add_argument("--asset", required=True, help="Output sprite name without extension, e.g. dw_wraith")
    ap.add_argument("--color", default="#22ff88", help="Hex color or 'rainbow'")
    ap.add_argument("--outline", default=None, help="Optional hex outline color, e.g. '#ffffff'")
    ap.add_argument("--scale", type=int, default=8)
    ap.add_argument("--padding", type=int, default=1)
    ap.add_argument("--glitch", type=float, default=0.0)
    ap.add_argument("--seed", type=int, default=42)
    ap.add_argument("--out", help="Optional explicit output PNG path")
    ap.add_argument("--stage", action="store_true", help="Copy directly into ai_bridge/staging/sprites/ and trigger live reload")
    args = ap.parse_args()

    rows = args.matrix.split("|") if args.matrix else PRESETS[args.preset]
    png_bytes, w, h = render_sprite(
        rows,
        color=args.color,
        outline=args.outline,
        scale=max(1, args.scale),
        padding=max(0, args.padding),
        glitch=max(0.0, min(1.0, args.glitch)),
        seed=args.seed,
    )

    if args.stage:
        STAGING_SPRITES.mkdir(parents=True, exist_ok=True)
        out_path = STAGING_SPRITES / f"{args.asset}.png"
    elif args.out:
        out_path = Path(args.out).expanduser()
        out_path.parent.mkdir(parents=True, exist_ok=True)
    else:
        out_path = Path(f"{args.asset}.png")

    out_path.write_bytes(png_bytes)

    if args.stage:
        BRIDGE_DIR.mkdir(parents=True, exist_ok=True)
        with open(CMD_FILE, "a", encoding="utf-8") as f:
            f.write(json.dumps({"cmd": "reload_staging"}) + "\n")

    print(json.dumps({"ok": True, "path": str(out_path), "width": w, "height": h, "bytes": len(png_bytes), "staged": args.stage}))


if __name__ == "__main__":
    main()
