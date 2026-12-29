"""Paint the street-name blades used by the Godot street furniture batches."""
import json
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

GAME = Path(__file__).resolve().parents[1] / "game"
OUT = GAME / "assets/v3/town"
ABBR = {
    "Street": "St", "Avenue": "Av", "Drive": "Dr", "Court": "Ct", "Road": "Rd",
    "Lane": "Ln", "Place": "Pl", "Circle": "Cir", "Boulevard": "Blvd", "Terrace": "Ter",
    "Extension": "Ext", "Parkway": "Pkwy", "Highway": "Hwy", "Square": "Sq",
}


def label(name):
    # The dark Main Street loops show "E. Coffee St" and "E. McBee Av".
    parts = name.split()
    if len(parts) >= 3 and parts[0] in ("East", "West", "North", "South"):
        parts[0] = parts[0][0] + "."
    parts[-1] = ABBR.get(parts[-1], parts[-1])
    if len(parts) >= 3 and parts[-1] == "Ext":
        parts[-2] = ABBR.get(parts[-2], parts[-2])
    return " ".join(parts)


def tokens(text):
    # A shared slice for common suffixes cuts the number of quads per sign.
    stem, gap, suffix = text.rpartition(" ")
    if gap and suffix in ABBR.values():
        return ["<", *stem, " " + suffix, ">"]
    return ["<", *text, ">"]


def main():
    roads = json.loads((GAME / "data/world.json").read_text())["roads"]
    names = sorted({r["name"] for r in roads if r.get("name") and
                    r["class"] not in {"cycleway", "pedestrian", "footway", "path"}})
    font = ImageFont.truetype(GAME / "ui/fonts/sourcesans3/SourceSans3.ttf", 64)
    font.set_variation_by_name("Bold")
    page = Image.new("RGB", (1024, 1024), "#0c5946")
    draw = ImageDraw.Draw(page)
    ink, border = "#fffbed", "#d3ead8"
    height, gutter = 84, 12
    rows, pieces = {}, []
    keys = sorted({t for name in names for t in tokens(label(name))})
    ids = {key: i for i, key in enumerate(keys)}
    # Every slice shares a baseline and a white rim. Carry each rim through
    # its gutter, so mip filtering at a seam sees more rim on either side.
    x = y = gutter
    for token in keys:
        width = 25 if token in ("<", ">") else round(font.getlength(token)) + 2
        if x + width + gutter > page.width:
            x, y = gutter, y + height + 2 * gutter
        if y + height + gutter > page.height:
            raise ValueError("Street-name atlas out of space")
        l = x + 5 if token == "<" else x - gutter
        r = x + width - 5 if token == ">" else x + width + gutter - 1
        draw.rounded_rectangle((l, y + 5, r, y + height - 6), radius=9, outline=border, width=3)
        if token not in ("<", ">"):
            draw.text((x + 1, y + 61), token, anchor="ls", font=font, fill=ink)
        pieces.append([x, y, width])
        x += width + 2 * gutter
    for name in names:
        text = label(name)
        slices = [ids[t] for t in tokens(text)]
        rows[name] = [text, slices, sum(pieces[i][2] for i in slices)]
    OUT.mkdir(parents=True, exist_ok=True)
    page.save(OUT / "street_names.png", optimize=True)
    data = {"atlas_size": page.size, "height": height, "pieces": pieces, "rows": rows}
    (OUT / "street_names.json").write_text(json.dumps(data, separators=(",", ":")) + "\n")
    print(f"{len(rows)} names on {len(pieces)} shared slices, used {y + height} of {page.height} px")


if __name__ == "__main__":
    main()
