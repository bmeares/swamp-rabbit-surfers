#!/usr/bin/env python3
"""Compose gameplay Steam art using the recovered original Deck brand assets."""
from pathlib import Path
import hashlib
import json
import shutil
from PIL import Image, ImageOps

ROOT = Path(__file__).resolve().parents[2]
ART = Path(__file__).resolve().parent / "ingame"


def digest(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def build():
    wide = Image.open(ART / "raw/falls-wide.png").convert("RGB")
    logo = Image.open(ART / "raw/deck-logo.png").convert("RGBA")
    # The recovered transparent export has alpha=1 speckles in otherwise empty
    # margins. Use the actual brand bounds, preserving all pixels inside them.
    bounds = logo.getchannel("A").point(lambda value: 255 if value > 2 else 0).getbbox()
    if bounds is None:
        raise ValueError("Recovered Deck logo is empty")
    logo = logo.crop(bounds)
    logo.save(ART / "logo.png")
    # Steam overlays logo.png itself. Keep the hero free of a baked second title.
    ImageOps.fit(wide, (3840, 1240), Image.Resampling.LANCZOS).save(ART / "hero.png")
    size = (920, 430)
    canvas = ImageOps.fit(wide, size, Image.Resampling.LANCZOS).convert("RGBA")
    title = logo.copy()
    title.thumbnail((round(size[0] * .60), round(size[1] * .50)), Image.Resampling.LANCZOS)
    canvas.alpha_composite(title, ((size[0] - title.width) // 2, (size[1] - title.height) // 2))
    canvas.convert("RGB").save(ART / "wide.png")
    # This is the user's existing branded Deck portrait, recovered byte-for-byte.
    shutil.copy2(ART / "raw/deck-portrait.png", ART / "portrait.png")
    shutil.copy2(ROOT / "game/icon.png", ART / "icon.png")
    position = {"nVersion": 1, "logoPosition": {
        "pinnedPosition": "CenterCenter", "nWidthPct": 50, "nHeightPct": 50,
    }}
    (ART / "logo-position.json").write_text(json.dumps(position, indent=2) + "\n")
    manifest = {
        "source": "Original b40 Mac Ultra gameplay renders and original Steam Deck gold/green swash branding",
        "reference": "Recovered installed Deck artwork, appid 3952275896; build/b67-review/deck-art-before",
        "original_captures": {
            "raw/falls-wide.png": "/mnt/data_pool/srs-scratch/b40/polish2/mac/final2/steam_hero2_h182.png",
            "raw/falls-portrait.png": "/mnt/data_pool/srs-scratch/b40/polish2/mac/steam1/steam_portrait.png",
            "raw/deck-logo.png": "Steam Deck grid/3952275896_logo.png, recovered 2026-10-17",
            "raw/deck-portrait.png": "Steam Deck grid/3952275896p.png, recovered 2026-10-17",
        },
        "composition": "Original branded Deck portrait preserved exactly; centered original logo in wide cover; original gameplay hero with separate centered Steam logo overlay; icon copied from game/icon.png",
        "logo_position_schema": "https://jsr.io/@steamclienthomebrew/millennium/doc/~/LogoPositionForApp",
        "icon_source": "game/icon.png",
        "sha256": {p.name: digest(p) for p in sorted([*ART.glob("*.png"), ART / "logo-position.json"])},
        "capture_sha256": {str(p.relative_to(ART)): digest(p) for p in sorted((ART / "raw").glob("*.png"))},
    }
    (ART / "manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")


if __name__ == "__main__":
    build()
