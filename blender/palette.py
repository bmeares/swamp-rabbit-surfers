"""Deterministic sRGB atlas; usable by stock Python and Blender alike."""
from pathlib import Path
import struct
import zlib

ROOT = Path(__file__).resolve().parents[1]
COLORS = [
    ('pine', '244C3A'), ('forest', '39704B'), ('leaf', '659751'), ('lime', 'A3BC64'),
    ('river_deep', '285B63'), ('river', '43868A'), ('river_light', '79B6AC'), ('foam', 'D7E7DC'),
    ('brick_dark', '743C35'), ('brick', 'A65341'), ('terracotta', 'CA7852'), ('sandstone', 'D9B78C'),
    ('asphalt', '343D44'), ('slate', '5D6A70'), ('concrete', 'ADAFA7'), ('ivory', 'E8E5D7'),
    ('rust_dark', '633B2A'), ('rust', '99512F'), ('rust_light', 'C07A45'), ('bronze', '746441'),
    ('bark', '5A4433'), ('wood', '97714D'), ('wood_light', 'C5A37B'), ('sand', 'E5D2A3'),
    ('navy', '203D59'), ('blue', '397AAA'), ('sky', '84BCD7'), ('cloud', 'F1F0E7'),
    ('teal_dark', '1B666A'), ('teal', '229D9C'), ('mint', '84CEC0'), ('water_glint', 'BDDDD7'),
    ('skin_dark', '704630'), ('skin_medium', 'AE7452'), ('skin_warm', 'D6A079'), ('skin_light', 'EBC5A5'),
    ('berry', '743D5B'), ('coral', 'DF725F'), ('peach', 'F3AA86'), ('pink', 'DEA6B8'),
    ('gold_dark', 'A2752C'), ('gold', 'DFA63D'), ('yellow', 'F4CD63'), ('cream', 'F7E8B8'),
    ('black', '1B242B'), ('rubber', '29313A'), ('steel', '87999E'), ('silver', 'C2CECC'),
    ('purple', '68588D'), ('lavender', 'A091BA'), ('denim', '476477'), ('denim_light', '7793A0'),
    ('flower_red', 'BD4547'), ('flower_orange', 'EE9149'), ('flower_yellow', 'E6BE4D'), ('flower_white', 'FFFAEB'),
    ('moss', '536943'), ('grass', '829C59'), ('meadow', 'B1BF76'), ('dry_grass', 'C8B777'),
    ('roof_dark', '49474B'), ('roof', '726B69'), ('warm_gray', 'A39789'), ('light_gray', 'CEC6B9'),
]
INDEX = {name: i for i, (name, _) in enumerate(COLORS)}


def uv(name):
    """Blender UV (bottom origin), with palette rows counted from image top."""
    i = INDEX[name]
    return ((i % 8 + 0.5) / 8, 1 - (i // 8 + 0.5) / 8)


def generate():
    def chunk(kind, data):
        return struct.pack('>I', len(data)) + kind + data + struct.pack('>I', zlib.crc32(kind + data))
    rows = bytearray()
    for y in range(256):
        rows.append(0)
        for x in range(256):
            rows.extend(bytes.fromhex(COLORS[(y // 32) * 8 + x // 32][1]))
    png = b'\x89PNG\r\n\x1a\n' + chunk(b'IHDR', struct.pack('>IIBBBBB', 256, 256, 8, 2, 0, 0, 0))
    png += chunk(b'IDAT', zlib.compress(rows, 9)) + chunk(b'IEND', b'')
    path = ROOT / 'game/assets/models/palette.png'
    path.parent.mkdir(parents=True, exist_ok=True)
    path.write_bytes(png)
    lines = [
        '# Shared Greenville palette', '',
        'Regenerate with `python3 blender/palette.py`. This is an opaque sRGB PNG;',
        'all exported models embed the same image and use one material per model.', '',
        'The atlas is 256 × 256 pixels: 8 columns × 8 rows, each cell 32 × 32 pixels.',
        'Rows below count from the **top** and columns from the left, both zero-based.',
        'Use nearest filtering and sample cell centers; do not tile or sample boundaries.',
        'Godot/glTF UV: `((column + 0.5)/8, (row + 0.5)/8)`.',
        'Blender UV: `((column + 0.5)/8, 1 - (row + 0.5)/8)`; the exporter flips V.',
        'For shader color constants, decode sRGB to linear before lighting.', '',
        '| Row | Column | Name | sRGB hex |', '|---|---|---|---|',
    ]
    lines += [f'| {i//8} | {i%8} | {name} | `#{value}` |' for i, (name, value) in enumerate(COLORS)]
    (ROOT / 'blender/PALETTE.md').write_text('\n'.join(lines) + '\n')
    print(path)


if __name__ == '__main__':
    generate()
