from pathlib import Path
from PIL import Image, ImageDraw, ImageFilter
import io
import shutil
import struct
import subprocess

root = Path(__file__).resolve().parents[1]
iconset = root / "Resources" / "AppIcon.iconset"
iconset.mkdir(parents=True, exist_ok=True)
icns_path = root / "Resources" / "AppIcon.icns"

for old_file in iconset.glob("*.png"):
    old_file.unlink()

sizes = [16, 32, 128, 256, 512]

def draw_icon(size: int) -> Image.Image:
    scale = size / 1024
    image = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    draw = ImageDraw.Draw(image)
    radius = int(210 * scale)

    for y in range(size):
        t = y / max(size - 1, 1)
        color = (int(19 + 13 * t), int(35 - 12 * t), int(64 - 5 * t), 255)
        draw.line([(0, y), (size, y)], fill=color)

    outer_mask = Image.new("L", (size, size), 0)
    ImageDraw.Draw(outer_mask).rounded_rectangle([0, 0, size - 1, size - 1], radius=radius, fill=255)
    image.putalpha(outer_mask)

    glow = Image.new("RGBA", (size, size), (0, 0, 0, 0))
    glow_draw = ImageDraw.Draw(glow)
    glow_draw.ellipse([int(190 * scale), int(170 * scale), int(830 * scale), int(810 * scale)], fill=(57, 194, 255, 96))
    glow = glow.filter(ImageFilter.GaussianBlur(radius=max(1, int(82 * scale))))
    image.alpha_composite(glow)

    inset = int(150 * scale)
    panel = [inset, inset, size - inset, size - inset]
    draw = ImageDraw.Draw(image)
    draw.rounded_rectangle(panel, radius=int(150 * scale), fill=(21, 28, 48, 245))
    draw.rounded_rectangle(
        [panel[0] + int(24 * scale), panel[1] + int(24 * scale), panel[2] - int(24 * scale), panel[3] - int(24 * scale)],
        radius=int(126 * scale),
        outline=(255, 255, 255, 25),
        width=max(1, int(5 * scale)),
    )

    center = size / 2
    ring_radius = int(238 * scale)
    ring_bounds = [center - ring_radius, center - ring_radius, center + ring_radius, center + ring_radius]
    draw.ellipse(ring_bounds, outline=(193, 237, 255, 238), width=max(2, int(38 * scale)))

    point_radius = int(94 * scale)
    point_bounds = [center - point_radius, center - point_radius, center + point_radius, center + point_radius]
    draw.ellipse(point_bounds, fill=(66, 213, 255, 255))
    highlight_radius = int(29 * scale)
    highlight_bounds = [
        center - highlight_radius - int(19 * scale),
        center - highlight_radius - int(22 * scale),
        center + highlight_radius - int(19 * scale),
        center + highlight_radius - int(22 * scale),
    ]
    draw.ellipse(highlight_bounds, fill=(236, 251, 255, 245))
    return image

base = draw_icon(1024)
for size in sizes:
    img = base.resize((size, size), Image.Resampling.LANCZOS)
    img.convert("RGB").save(iconset / f"icon_{size}x{size}.png")
    retina = base.resize((size * 2, size * 2), Image.Resampling.LANCZOS)
    retina.convert("RGB").save(iconset / f"icon_{size}x{size}@2x.png")

if shutil.which("iconutil"):
    result = subprocess.run(
        ["iconutil", "-c", "icns", str(iconset), "-o", str(icns_path)],
        stdout=subprocess.DEVNULL,
        stderr=subprocess.DEVNULL,
        check=False,
    )
    if result.returncode == 0:
        raise SystemExit(0)

chunks = [
    ("icp4", 16),
    ("icp5", 32),
    ("icp6", 64),
    ("ic07", 128),
    ("ic08", 256),
    ("ic09", 512),
    ("ic10", 1024),
]

payload = bytearray()
for chunk_type, size in chunks:
    img = base.resize((size, size), Image.Resampling.LANCZOS)
    png = io.BytesIO()
    img.save(png, format="PNG")
    data = png.getvalue()
    payload.extend(chunk_type.encode("ascii"))
    payload.extend(struct.pack(">I", len(data) + 8))
    payload.extend(data)

icns = bytearray()
icns.extend(b"icns")
icns.extend(struct.pack(">I", len(payload) + 8))
icns.extend(payload)
icns_path.write_bytes(icns)
