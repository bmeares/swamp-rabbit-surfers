# Shared Greenville palette

Regenerate with `python3 blender/palette.py`. This is an opaque sRGB PNG;
all exported models embed the same image and use one material per model.

The atlas is 256 × 256 pixels: 8 columns × 8 rows, each cell 32 × 32 pixels.
Rows below count from the **top** and columns from the left, both zero-based.
Use nearest filtering and sample cell centers; do not tile or sample boundaries.
Godot/glTF UV: `((column + 0.5)/8, (row + 0.5)/8)`.
Blender UV: `((column + 0.5)/8, 1 - (row + 0.5)/8)`; the exporter flips V.
For shader color constants, decode sRGB to linear before lighting.

| Row | Column | Name | sRGB hex |
|---|---|---|---|
| 0 | 0 | pine | `#244C3A` |
| 0 | 1 | forest | `#39704B` |
| 0 | 2 | leaf | `#659751` |
| 0 | 3 | lime | `#A3BC64` |
| 0 | 4 | river_deep | `#285B63` |
| 0 | 5 | river | `#43868A` |
| 0 | 6 | river_light | `#79B6AC` |
| 0 | 7 | foam | `#D7E7DC` |
| 1 | 0 | brick_dark | `#743C35` |
| 1 | 1 | brick | `#A65341` |
| 1 | 2 | terracotta | `#CA7852` |
| 1 | 3 | sandstone | `#D9B78C` |
| 1 | 4 | asphalt | `#343D44` |
| 1 | 5 | slate | `#5D6A70` |
| 1 | 6 | concrete | `#ADAFA7` |
| 1 | 7 | ivory | `#E8E5D7` |
| 2 | 0 | rust_dark | `#633B2A` |
| 2 | 1 | rust | `#99512F` |
| 2 | 2 | rust_light | `#C07A45` |
| 2 | 3 | bronze | `#746441` |
| 2 | 4 | bark | `#5A4433` |
| 2 | 5 | wood | `#97714D` |
| 2 | 6 | wood_light | `#C5A37B` |
| 2 | 7 | sand | `#E5D2A3` |
| 3 | 0 | navy | `#203D59` |
| 3 | 1 | blue | `#397AAA` |
| 3 | 2 | sky | `#84BCD7` |
| 3 | 3 | cloud | `#F1F0E7` |
| 3 | 4 | teal_dark | `#1B666A` |
| 3 | 5 | teal | `#229D9C` |
| 3 | 6 | mint | `#84CEC0` |
| 3 | 7 | water_glint | `#BDDDD7` |
| 4 | 0 | skin_dark | `#704630` |
| 4 | 1 | skin_medium | `#AE7452` |
| 4 | 2 | skin_warm | `#D6A079` |
| 4 | 3 | skin_light | `#EBC5A5` |
| 4 | 4 | berry | `#743D5B` |
| 4 | 5 | coral | `#DF725F` |
| 4 | 6 | peach | `#F3AA86` |
| 4 | 7 | pink | `#DEA6B8` |
| 5 | 0 | gold_dark | `#A2752C` |
| 5 | 1 | gold | `#DFA63D` |
| 5 | 2 | yellow | `#F4CD63` |
| 5 | 3 | cream | `#F7E8B8` |
| 5 | 4 | black | `#1B242B` |
| 5 | 5 | rubber | `#29313A` |
| 5 | 6 | steel | `#87999E` |
| 5 | 7 | silver | `#C2CECC` |
| 6 | 0 | purple | `#68588D` |
| 6 | 1 | lavender | `#A091BA` |
| 6 | 2 | denim | `#476477` |
| 6 | 3 | denim_light | `#7793A0` |
| 6 | 4 | flower_red | `#BD4547` |
| 6 | 5 | flower_orange | `#EE9149` |
| 6 | 6 | flower_yellow | `#E6BE4D` |
| 6 | 7 | flower_white | `#FFFAEB` |
| 7 | 0 | moss | `#536943` |
| 7 | 1 | grass | `#829C59` |
| 7 | 2 | meadow | `#B1BF76` |
| 7 | 3 | dry_grass | `#C8B777` |
| 7 | 4 | roof_dark | `#49474B` |
| 7 | 5 | roof | `#726B69` |
| 7 | 6 | warm_gray | `#A39789` |
| 7 | 7 | light_gray | `#CEC6B9` |
