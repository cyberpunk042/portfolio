#!/usr/bin/env python3
"""Generates public/og-image.png (1200x630 Open Graph card).

Matches the site's dark theme and favicon: near-black background, green
accent border, monospace identity. Regenerate with:
    python3 scripts/make-og-image.py
"""
from PIL import Image, ImageDraw, ImageFont

W, H = 1200, 630
BG = (11, 15, 20)        # #0b0f14, same as the favicon
ACCENT = (74, 222, 128)  # #4ade80
TEXT = (226, 232, 240)
MUTED = (148, 163, 184)

MONO = "/usr/share/fonts/truetype/dejavu/DejaVuSansMono-Bold.ttf"
SANS = "/usr/share/fonts/truetype/dejavu/DejaVuSans.ttf"
SANS_BOLD = "/usr/share/fonts/truetype/dejavu/DejaVuSans-Bold.ttf"

img = Image.new("RGB", (W, H), BG)
d = ImageDraw.Draw(img)

# Accent border, favicon-style rounded frame.
d.rounded_rectangle([24, 24, W - 24, H - 24], radius=28, outline=ACCENT, width=3)

# Terminal-style prompt line, top-left.
prompt_font = ImageFont.truetype(MONO, 30)
d.text((72, 72), "$ whoami", font=prompt_font, fill=ACCENT)

# Name.
name_font = ImageFont.truetype(SANS_BOLD, 84)
d.text((72, 190), "Jean Fortin-Moreau", font=name_font, fill=TEXT)

# Role.
role_font = ImageFont.truetype(SANS, 40)
d.text(
    (72, 310),
    "DevSecOps · Platform · Full-Stack",
    font=role_font,
    fill=MUTED,
)

# Catalogue line.
cat_font = ImageFont.truetype(SANS, 34)
d.text(
    (72, 390),
    "9 CI/CD pipeline examples · 9 Terraform stacks",
    font=cat_font,
    fill=TEXT,
)
d.text(
    (72, 440),
    "DevOps · DevSecOps · MLOps — Startup to Enterprise",
    font=cat_font,
    fill=MUTED,
)

# URL, bottom-left, monospace.
url_font = ImageFont.truetype(MONO, 28)
d.text((72, H - 110), "cyberpunk042.github.io/portfolio", font=url_font, fill=ACCENT)

# JFM mark, bottom-right (mirrors the favicon).
mark_font = ImageFont.truetype(MONO, 44)
d.rounded_rectangle([W - 190, H - 160, W - 72, H - 72], radius=16, outline=ACCENT, width=2)
bbox = d.textbbox((0, 0), "JFM", font=mark_font)
tw = bbox[2] - bbox[0]
d.text((W - 131 - tw // 2, H - 138), "JFM", font=mark_font, fill=ACCENT)

img.save("public/og-image.png", optimize=True)
print("wrote public/og-image.png", img.size)