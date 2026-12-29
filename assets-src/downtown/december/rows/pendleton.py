"""Pendleton Street in the Village of West Greenville.

City roof steps and building outlines, with bay order and colour breaks from
P. Hughes' 2025 Greenville – Pendleton Street views 01 through 06 on Commons.
https://commons.wikimedia.org/wiki/File:Greenville_-_Pendleton_Street_06.jpg
The model uses original lettering and omits the murals. Tenants outside the
photographs and game index are left unsigned.
"""

# Shallow parapets, large display windows and close-set painted brick piers.
# These fronts generally have no upper storey, even across a long joined block.
def shop(wall, sign=False, width=0, **changes):
    return dict(dict(style="white", wall=wall, trim=wall, crown="cap", crown_colour="ink",
                     parapet=.29, shop="brick", wood="black", board=wall, blade=False,
                     sign=sign, ink="white", sign_size=.36, shop_h=3.14, belt_h=1.14,
                     riser=.38, shop_bays=2, pier=.37, floors=1, awning=None, w=width,
                     plants=False, bench=False, flowers=False, shutters=False, lamps="none"),
                **changes)


# The city model joins several different buildings in one mesh. Follow the
# roof perimeter from the plaza toward Pace Jewelers, west to east.
CORNER = dict(awning="shed", cloth="54524e", cloth2="54524e", trim="white", shop_h=2.89)
BAY = dict(style="plain", wall="b79577", finish="brick", windows=False)

ROWS = {
    "dt_m2541_m0232": dict(
        kind="shops", side="clay",
        walls={
            "W1": [shop("383934", width=11.5, awning="steel", shop_bays=3),
                   shop("eae4d8", width=7.6, awning="steel"),
                   shop("efebe2", door=False, **CORNER)],
            "SW3": shop("efebe2", shop_bays=1, leaves=2, parapet=.64, **CORNER),
            "S3": shop("efebe2", "ARTISAN TRADERS", ink="black", door=False,
                       sign_size=.30, lamps="goose", **CORNER),
            "S2": [shop("eeeae1", width=11.9, shop_bays=3, shop_h=3.24,
                        lamps="lantern", wood="ink"),
                   shop("9c6554", finish="brick", shop_bays=1, awning="steel")],
            "SW2": [
                shop("956453", width=5.15, awning="steel", finish="brick", shop_bays=1),
                shop("415361", "RISE BAKERY", 6.6, board="191d21", shop_bays=1,
                     wood="2a3037", riser=.55, trim="27343f", sign_size=.44),
                shop("f2eee2", "PAGE & POST", 7.05, shop_bays=3, leaf="walnut",
                     ink="222d36", wood="f9f4e7", riser=.25),
                shop("273e63", "THE VILLAGE GRIND", 13.5, wood="965f3a", leaf="honey",
                     trim="1c3255", lamps="lantern", riser=.26, sign_size=.42),
                shop("9faea9", width=5.6, wood="252d34", shop_bays=1),
                shop("a5b2aa", width=5.5, wood="e487a1", leaf="f8a8bc", shop_bays=1),
                shop("edf0eb", "COASTAL CRUST", ink="white", board="583e31", lamps="goose"),
            ],
            "S1": shop("cfb992", door=False, awning="steel", shop_bays=1,
                       shop_h=2.38, belt_h=.88, wood="c6c8c2", parapet=.81),
            "SW1": shop("cfb992", "PACE JEWELERS", shop_h=2.38, belt_h=.88,
                        trim="white", ink="295f65", board="white", sign_size=.28,
                        wood="c6c8c2", parapet=.81, shop_bays=1),
            "N3": BAY, "N5": BAY, "N6": BAY, "N8": BAY, "N9": BAY, "N10": BAY,
            "N11": BAY, "N12": [dict(BAY, w=5.1), BAY], "E5": BAY,
        }),
    # The tall ochre studio at the Lois Avenue junction and the lower
    # red-brick shopfronts continuing up Pendleton (Commons view 05).
    "dt_m2663_m0238": dict(
        kind="shops", side="tan",
        walls={
            "S1": shop("e4ce9e", floors=2, wood="202731", shop_h=3.70, belt_h=.84,
                       parapet=.32, crown_colour="c6ac78", lamps="lantern", riser=.58,
                       win=(1.21, 2.08), bay=2.35, group=2, window="steel"),
            "S2": [shop("935040", width=10.2, finish="brick", lamps="goose"),
                   shop("823f36", "VARSITY GOODS", 10.5, finish="brick", awning="steel"),
                   shop("9a4636", finish="brick", awning="steel", trim="sand")],
            "N3": [dict(BAY, w=12.5), BAY],
        }),
    # Looking west from the plaza, the first 8.8 m of E2 is two floors
    # high. Three industrial panes sit above the large French doors.
    # https://cgdarch.com/work/the-anchorage/
    "dt_m2622_m0258": dict(
        kind="shops", side="clay",
        walls={
            "S1": [dict(BAY, w=2.2), shop("244465", door=False, shop_bays=4,
                        floors=2, group=2, bays=3, wood="303b40", win=(1.18, 2.05))],
            "E2": [
                shop("224464", width=8.8, floors=2, shop_bays=3, shop_h=3.36,
                     wood="384044", leaf="3e494e", riser=.05, leaves=2, pier=.93,
                     group=3, bays=1, belt_h=.45, lintel=False, win=(1.33, 2.03),
                     vertical_sign=("ANCHORAGE", .20, 3.65, .59)),
                shop("254867", width=3.3, shop_bays=1, lamps="goose", leaf="444f55"),
                shop("ede5cf", awning="shed", cloth="black", cloth2="black",
                     shop_h=2.95, shop_bays=3),
            ],
            "SW1": [dict(BAY, w=13.1), dict(BAY, w=8.9), shop("c6b18a", shop_bays=4, lamps="goose")],
            "NE1": [shop("d8c8ad", width=12.6, shop_bays=3), shop("eee6d9", lamps="goose")],
            "SW3": BAY,
        }),
    # Across Pendleton the building follows the bend down Traction.
    # Keep the low roofline and the entrance on the angled corner.
    "dt_m2534_m0179": dict(
        kind="shops", side="rust",
        walls={
            "NW1": shop("754336", "BAR MARGARET", finish="brick", shop_h=2.56,
                        shop_bays=1, board="26352d", sign_size=.26, lamps="goose"),
            "N1": shop("754336", finish="brick", shop_h=2.64, door=False, shop_bays=3),
            "N2": shop("eee5cc", shop_h=2.74, lamps="lantern", wood="forest"),
            "NE2": shop("a45a42", finish="brick", shop_h=2.48, awning="steel"),
            "NE3": [shop("d6c5b1", width=10., shop_h=2.32, belt_h=.62),
                    shop("8f473c", finish="brick", shop_h=2.56, shop_bays=3),
                    shop("e8dfca", shop_h=2.54, shop_bays=3, wood="navy")],
            "NE1": shop("e2d5bd", shop_h=2.27, belt_h=.58, shop_bays=4),
            "SW1": BAY, "SW2": BAY,
            "SW3": [shop("754336", finish="brick", width=10., shop_h=2.41, door=False), BAY],
        }),
}
