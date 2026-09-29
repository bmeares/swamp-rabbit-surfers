#!/usr/bin/env python3
"""side-by-side sheets: [native Godot | web before | web after]  ->  build/web-compare/v3/pairs/*.png"""
import os, sys
from PIL import Image, ImageDraw
R = os.path.abspath(os.path.join(os.path.dirname(__file__), '..', '..'))
V = f'{R}/build/web-compare/v3'
G = f'{R}/build/b3-playtest/shots/final/low'
MAP = {  # web spot -> godot shot
 '01_start_liberty': f'{G}/01_liberty_bridge.png', '02_falls_pool': f'{G}/00_falls_lower_pool.png', '03_falls_upper': f'{G}/01_liberty_bridge.png',
 '04_main_st_a': f'{G}/05_main_st.png', '05_main_st_b': f'{G}/05_main_st.png', '06_riverplace': f'{G}/02_riverplace_plaza.png',
 '07_s_main_underpass': f'{G}/03_s_main_underpass.png', '08_auro_bridge': f'{G}/07_auro_bridge.png', '09_resid_a': f'{G}/08_residential_trees.png',
 '10_resid_b': f'{G}/08_residential_trees.png', '11_intersection': f'{G}/05_main_st.png', '12_park_cleveland': f'{G}/10_ella_mae_logan_playground.png', '13_srt': f'{G}/09_4_mchan_st.png',
}
after = sys.argv[1] if len(sys.argv) > 1 else 'after'
os.makedirs(f'{V}/pairs', exist_ok=True)
W = 900
def fit(p, label):
    if not os.path.exists(p): im = Image.new('RGB', (W, 400), (40, 40, 40))
    else:
        im = Image.open(p).convert('RGB'); im = im.resize((W, int(im.height * W / im.width)))
    d = ImageDraw.Draw(im); d.rectangle((0, 0, 260, 22), fill=(0, 0, 0)); d.text((6, 5), label, fill=(255, 255, 255))
    return im
for k, gp in MAP.items():
    ims = [fit(gp, 'Godot native'), fit(f'{V}/before/{k}.png', 'web before'), fit(f'{V}/{after}/{k}.png', 'web after')]
    h = max(i.height for i in ims)
    out = Image.new('RGB', (W * 3, h), (20, 20, 20))
    for j, i in enumerate(ims): out.paste(i, (j * W, 0))
    out.save(f'{V}/pairs/{k}.png')
print('pairs written')
