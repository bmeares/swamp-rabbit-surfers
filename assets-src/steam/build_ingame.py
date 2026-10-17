#!/usr/bin/env python3
"""Build Steam library art from gameplay captures and copy the current game icon."""
from pathlib import Path
import hashlib
import json
import shutil
from PIL import Image, ImageDraw, ImageFont, ImageOps

ROOT = Path(__file__).resolve().parents[2]
ART = Path(__file__).resolve().parent / "ingame"


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def build():
    wide = Image.open(ART / "raw/falls-wide.png").convert("RGB")
    portrait = Image.open(ART / "raw/falls-portrait.png").convert("RGB")
    logo = Image.new("RGBA", (1100, 360))
    draw = ImageDraw.Draw(logo)
    font = ImageFont.truetype(str(ROOT / "game/ui/fonts/fraunces/Fraunces.ttf"), 128)
    draw.multiline_text((550, 172), "Swamp Rabbit\nSurfers", font=font, anchor="mm",
                        align="center", spacing=-12, fill="#fff0bb", stroke_width=10,
                        stroke_fill="#173e2b")
    logo = logo.crop(logo.getbbox())
    logo.save(ART / "logo.png")
    ImageOps.fit(wide, (3840, 1240), Image.Resampling.LANCZOS).save(ART / "hero.png")
    for name, source, size in [("wide.png", wide, (920, 430)),
                               ("portrait.png", portrait, (600, 900))]:
        canvas = ImageOps.fit(source, size, Image.Resampling.LANCZOS).convert("RGBA")
        title = logo.copy()
        title.thumbnail((round(size[0] * .85), round(size[1] * .24)), Image.Resampling.LANCZOS)
        canvas.alpha_composite(title, ((size[0] - title.width) // 2, round(size[1] * .045)))
        canvas.convert("RGB").save(ART / name)
    shutil.copy2(ROOT / "game/icon.png", ART / "icon.png")
    manifest = {
        "source": "Original b40 Mac Ultra gameplay renders; Falls Park and Liberty Bridge, no HUD",
        "reference": "docs/CHECKPOINT-b40-deck.md section 5; steam_art_desktop2.png",
        "original_captures": {
            "raw/falls-wide.png": "/mnt/data_pool/srs-scratch/b40/polish2/mac/final2/steam_hero2_h182.png",
            "raw/falls-portrait.png": "/mnt/data_pool/srs-scratch/b40/polish2/mac/steam1/steam_portrait.png",
        },
        "composition": "Cropped/resized gameplay captures with Fraunces text; icon copied from game/icon.png",
        "icon_source": "game/icon.png",
        "sha256": {p.name: digest(p) for p in sorted(ART.glob("*.png"))},
        "capture_sha256": {str(p.relative_to(ART)): digest(p) for p in sorted((ART / "raw").glob("*.png"))},
    }
    (ART / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")


if __name__ == "__main__":
    build()
