"""Shared 1024 px atlas layout for the downtown trolley and the trolley_stop sign (Opus, 2026-09-25).

Pixel rects are (x0, y0, x1, y1) with a top-left origin (PIL). uv() converts to Blender UVs (bottom-left).
Painted panels hold the livery trim and lettering; everything else samples a flat 64 px swatch cell.
"""
SIZE = 1024

# Trolley body geometry that the painted panels are projected from (Blender metres, +Y front, Z up).
BODY_Y = (-4.20, 4.30)          # body shell front/back faces
PANEL_Y = (-4.35, 4.35)         # lower side panel UV span (u 0..1 along the length)
PANEL_Z = (0.55, 1.56)          # lower navy panel: skirt to belt rail
BAND_Z = (2.40, 2.74)           # red letterboard above the windows
AXLES = {'front': 2.85, 'rear': -2.55}
WHEEL_R = 0.50
ARCH_R = 0.62
DOOR_Y = (3.42, 4.30)           # right-side front door opening

PANELS = {
    'side_lower_R': (0, 0, 1024, 116),     # right (+X, curb) navy panel, pinstripes, GREENVILLE lettering
    'side_lower_L': (0, 120, 1024, 236),   # left (-X) panel, u runs front->back so the lettering reads correctly
    'side_band': (0, 240, 1024, 280),      # red letterboard, cream pinstripes, small gold lettering
    'dest_front': (0, 288, 512, 384),      # destination board, front
    'dest_rear': (512, 288, 1024, 384),    # destination board, rear
    'front_lower': (0, 392, 320, 520),     # front dash panel below the windshield
    'rear_lower': (320, 392, 640, 520),    # rear panel below the rear window
    'stop_blade': (0, 528, 256, 760),      # TROLLEY STOP sign blade (0.46 x 0.42 m)
    'stop_info': (256, 528, 448, 760),     # schedule plate under the blade (0.30 x 0.36 m)
    'glass_pane': (448, 528, 576, 656),    # glazing: sky-tinted gradient with two painted highlight streaks
}

# name: (srgb albedo, roughness, metallic, emissive srgb or None)
SWATCHES = {
    'navy': ((31, 42, 74), .55, 0, None),
    'navy_dark': ((20, 27, 50), .6, 0, None),
    'red': ((170, 44, 40), .5, 0, None),
    'red_dark': ((118, 30, 30), .55, 0, None),
    'cream': ((238, 226, 194), .6, 0, None),
    'gold': ((206, 164, 76), .4, .6, None),
    'brass': ((196, 150, 62), .3, 1, None),
    'chrome': ((214, 219, 224), .18, 1, None),
    'steel': ((150, 156, 164), .4, 1, None),
    'rubber': ((28, 28, 30), .9, 0, None),
    'black': ((22, 22, 24), .7, 0, None),
    'under': ((40, 40, 42), .85, 0, None),
    'wood': ((150, 96, 52), .6, 0, None),
    'wood_dark': ((98, 60, 34), .65, 0, None),
    'floor': ((112, 76, 48), .75, 0, None),
    'canvas': ((226, 212, 176), .9, 0, None),
    'strap': ((110, 78, 48), .8, 0, None),
    'glass': ((84, 112, 128), .08, 0, None),
    'ceiling': ((232, 218, 186), .7, 0, (190, 146, 84)),
    'wood_int': ((150, 96, 52), .6, 0, (58, 34, 14)),
    'roof': ((150, 38, 35), .55, 0, None),
    'cushion': ((140, 38, 36), .8, 0, None),
    'headlight': ((255, 246, 222), .1, 0, (255, 238, 200)),
    'taillight': ((200, 30, 28), .15, 0, (255, 40, 30)),
    'brakelight': ((150, 24, 22), .15, 0, (120, 12, 10)),
    'marker': ((245, 170, 60), .15, 0, (255, 160, 40)),
    'lamp': ((255, 236, 190), .2, 0, (255, 214, 150)),
    'gauge': ((230, 222, 200), .3, 0, (120, 90, 40)),
    'post_green': ((34, 56, 44), .5, .2, None),
    'sign_white': ((240, 236, 226), .5, 0, None),
    'concrete': ((168, 164, 156), .9, 0, None),
    'glass_clere': ((200, 150, 60), .15, 0, (150, 100, 40)),
}
CELL = 64
SWATCH_Y0 = 896


def swatch_rect(name):
    i = list(SWATCHES).index(name)
    x0 = (i % 16) * CELL
    y0 = SWATCH_Y0 + (i // 16) * CELL
    return (x0, y0, x0 + CELL, y0 + CELL)


def uv(rect, u, v):
    """Blender UV for normalized (u right, v up) inside a pixel rect."""
    x0, y0, x1, y1 = rect
    return ((x0 + u * (x1 - x0)) / SIZE, 1 - (y1 - v * (y1 - y0)) / SIZE)


def swatch_uv(name, k=0, n=4):
    """A small ring of UVs inside the swatch cell (non-degenerate for tangent generation)."""
    import math
    a = k * math.tau / max(n, 3)
    return uv(swatch_rect(name), .5 + .25 * math.cos(a), .5 + .25 * math.sin(a))
