#!/usr/bin/env python3
"""Rebuild data/activities/restaurants.json from data/geo/restaurants.geojson (OSM eateries, real names).
Menus are plausible by cuisine (generic: true); a few well-known places get a hand-written blurb and signature items."""
import json, re, zlib
from pathlib import Path

import os as _o, sys as _s; _s.path.insert(0, _o.path.join(_o.path.dirname(_o.path.abspath(__file__)), "..")); import srs_write_gate; srs_write_gate.require("data/activities/restaurants.json")  # b36: real data build only with --write (docs/TESTING.md)
ROOT = Path(__file__).resolve().parents[2]
I = lambda item, price, stat, amt, mins: dict(item=item, price=price, buff=dict(stat=stat, amount=amt, minutes=mins))

POOL = {  # family -> candidate items (item, price, stat, amount, minutes); 3 picked per place, stable by OSM id
 "coffee": [("Latte", 5, "speed", 6, 10), ("Drip coffee", 3, "speed", 5, 8), ("Cold brew", 5, "speed", 7, 10), ("Blueberry muffin", 4, "stamina", 12, 8), ("Butter croissant", 4, "stamina", 14, 8), ("Chai latte", 5, "speed", 5, 10)],
 "ice_cream": [("Scoop in a cone", 5, "speed", 5, 10), ("Milkshake", 7, "speed", 6, 10), ("Hot fudge sundae", 8, "stamina", 18, 10), ("Waffle cone", 6, "speed", 5, 10)],
 "bakery": [("Cinnamon roll", 5, "stamina", 20, 10), ("Sourdough loaf", 7, "stamina", 25, 15), ("Chocolate chip cookie", 3, "stamina", 10, 6), ("Butter croissant", 4, "stamina", 14, 8), ("Coffee", 3, "speed", 5, 8)],
 "bar": [("Soft pretzel", 8, "stamina", 20, 10), ("Wings", 12, "stamina", 30, 15), ("Loaded nachos", 11, "stamina", 28, 15), ("Craft soda", 4, "speed", 4, 8), ("Burger", 13, "stamina", 40, 20)],
 "mexican": [("Street tacos", 10, "stamina", 30, 15), ("Burrito", 11, "stamina", 38, 20), ("Chips and queso", 6, "stamina", 12, 8), ("Quesadilla", 9, "stamina", 25, 12), ("Horchata", 4, "speed", 5, 8), ("Churros", 5, "speed", 5, 10)],
 "southern": [("Fried chicken plate", 14, "stamina", 45, 20), ("Buttermilk biscuits", 6, "stamina", 20, 10), ("Pimento cheese sandwich", 8, "stamina", 22, 12), ("Shrimp and grits", 18, "stamina", 48, 22), ("Sweet tea", 3, "speed", 4, 8), ("Banana pudding", 6, "speed", 4, 10)],
 "american": [("Cheeseburger", 12, "stamina", 40, 20), ("Club sandwich", 11, "stamina", 30, 15), ("Fries", 5, "stamina", 12, 8), ("Pancake stack", 9, "stamina", 30, 15), ("Iced tea", 3, "speed", 4, 8), ("Grilled chicken salad", 12, "speed", 6, 12)],
 "pizza": [("Pepperoni slice", 5, "stamina", 20, 10), ("Whole pie", 18, "stamina", 50, 25), ("Garlic knots", 6, "stamina", 15, 8), ("Calzone", 12, "stamina", 35, 18), ("Caesar salad", 9, "speed", 5, 10)],
 "japanese": [("California roll", 10, "speed", 6, 12), ("Hibachi chicken", 16, "stamina", 42, 20), ("Miso soup", 4, "stamina", 10, 8), ("Edamame", 5, "speed", 4, 8), ("Salmon nigiri", 12, "speed", 7, 12), ("Tonkotsu ramen", 15, "stamina", 45, 20)],
 "italian": [("Spaghetti and meatballs", 15, "stamina", 45, 20), ("Lasagna", 17, "stamina", 50, 22), ("Bruschetta", 9, "speed", 4, 10), ("Tiramisu", 8, "speed", 6, 10), ("Margherita pizza", 14, "stamina", 40, 20)],
 "sandwich": [("Turkey club", 11, "stamina", 30, 15), ("Reuben", 12, "stamina", 32, 15), ("Everything bagel", 5, "stamina", 18, 10), ("Chicken salad sandwich", 10, "stamina", 28, 15), ("Kettle chips", 2, "speed", 2, 5), ("Pickle spear", 2, "speed", 2, 5)],
 "burger": [("Cheeseburger", 12, "stamina", 40, 20), ("Double smash burger", 14, "stamina", 48, 22), ("Fries", 5, "stamina", 12, 8), ("Milkshake", 7, "speed", 5, 10)],
 "seafood": [("Fish tacos", 13, "stamina", 32, 15), ("Shrimp basket", 15, "stamina", 38, 18), ("Crab cake", 18, "stamina", 40, 20), ("Hushpuppies", 5, "stamina", 12, 8), ("Clam chowder", 8, "stamina", 20, 10)],
 "chinese": [("Fried rice", 10, "stamina", 30, 15), ("General Tso's chicken", 12, "stamina", 38, 18), ("Pork dumplings", 8, "stamina", 20, 10), ("Egg roll", 3, "stamina", 10, 6), ("Hot and sour soup", 5, "speed", 4, 8)],
 "thai": [("Pad thai", 13, "stamina", 38, 18), ("Green curry", 14, "stamina", 40, 20), ("Spring rolls", 6, "speed", 5, 10), ("Thai iced tea", 4, "speed", 6, 10)],
 "vietnamese": [("Pho", 13, "stamina", 40, 20), ("Banh mi", 10, "stamina", 28, 15), ("Fresh spring rolls", 6, "speed", 5, 10), ("Vietnamese iced coffee", 5, "speed", 10, 10)],
 "korean": [("Bibimbap", 14, "stamina", 40, 20), ("Bulgogi plate", 16, "stamina", 45, 20), ("Kimchi pancake", 9, "speed", 5, 10)],
 "indian": [("Chicken tikka masala", 15, "stamina", 45, 20), ("Vegetable samosas", 6, "stamina", 15, 8), ("Mango lassi", 5, "speed", 6, 10), ("Garlic naan", 4, "stamina", 12, 8), ("Momo dumplings", 9, "stamina", 22, 12)],
 "barbecue": [("Pulled pork plate", 15, "stamina", 45, 20), ("Brisket sandwich", 14, "stamina", 42, 20), ("Mac and cheese", 5, "stamina", 15, 8), ("Banana pudding", 6, "speed", 5, 10), ("Mustard slaw", 4, "stamina", 8, 6)],
 "steak": [("Ribeye", 32, "stamina", 60, 30), ("Wedge salad", 12, "speed", 5, 12), ("Creme brulee", 9, "speed", 6, 10), ("Loaded baked potato", 8, "stamina", 20, 12)],
 "french": [("Croque monsieur", 14, "stamina", 32, 15), ("French onion soup", 10, "stamina", 25, 12), ("Crepe", 9, "speed", 6, 10), ("Cafe au lait", 5, "speed", 6, 10)],
 "mediterranean": [("Gyro", 11, "stamina", 32, 15), ("Falafel plate", 10, "stamina", 28, 15), ("Hummus and pita", 8, "stamina", 18, 10), ("Kebab plate", 15, "stamina", 42, 20), ("Baklava", 5, "speed", 5, 10)],
 "latin": [("Arepa", 8, "stamina", 25, 12), ("Empanadas", 7, "stamina", 20, 10), ("Rice and beans", 9, "stamina", 28, 15), ("Fried plantains", 5, "speed", 5, 10), ("Cuban sandwich", 11, "stamina", 32, 15), ("Jerk chicken", 13, "stamina", 38, 18)],
 "chicken": [("Chicken wings", 12, "stamina", 32, 15), ("Chicken tenders", 10, "stamina", 28, 15), ("Crinkle fries", 5, "stamina", 12, 8), ("Lemonade", 3, "speed", 4, 8)],
 "sweets": [("Bubble tea", 6, "speed", 6, 10), ("Fruit smoothie", 7, "speed", 8, 12), ("Frozen yogurt", 6, "speed", 5, 10), ("Belgian waffle", 8, "stamina", 20, 10), ("Avocado toast", 9, "stamina", 22, 12), ("Bone broth", 7, "stamina", 18, 12)],
 "german": [("Bratwurst plate", 13, "stamina", 38, 18), ("Soft pretzel", 7, "stamina", 18, 10), ("Apple strudel", 7, "speed", 5, 10)],
}
FAMILY = {"coffee": "coffee", "coffee_shop": "coffee", "crepe": "french", "ice_cream": "ice_cream", "frozen_yogurt": "sweets", "bubble_tea": "sweets",
 "juice": "sweets", "toast": "sweets", "broth": "sweets", "belgian": "sweets", "breakfast": "american", "pancake": "american", "mexican": "mexican",
 "tex-mex": "mexican", "regional": "southern", "southern": "southern", "cajun": "seafood", "american": "american", "pizza": "pizza", "pasta": "italian",
 "japanese": "japanese", "sushi": "japanese", "ramen": "japanese", "hibachi": "japanese", "italian": "italian", "sandwich": "sandwich", "bagel": "sandwich",
 "burger": "burger", "seafood": "seafood", "asian": "chinese", "chinese": "chinese", "cambodian": "thai", "thai": "thai", "vietnamese": "vietnamese",
 "korean": "korean", "indian": "indian", "nepalese": "indian", "barbecue": "barbecue", "steak_house": "steak", "steak": "steak", "fondue": "steak",
 "french": "french", "mediterranean": "mediterranean", "greek": "mediterranean", "lebanese": "mediterranean", "middle_eastern": "mediterranean",
 "persian": "mediterranean", "afghan": "mediterranean", "georgian": "mediterranean", "tapas": "mediterranean", "spanish": "mediterranean",
 "colombian": "latin", "cuban": "latin", "dominican": "latin", "honduran": "latin", "peruvian": "latin", "brazilian": "latin", "caribbean": "latin",
 "jamaican": "latin", "african": "latin", "chicken": "chicken", "wings": "chicken", "german": "german", "buffet": "american"}
KIND = {"cafe": "coffee", "bar": "bar", "bakery": "bakery", "ice_cream": "ice_cream", "restaurant": "american"}

KNOWN = {  # well-known places only: (blurb, [signature items]); nothing invented about their history
 "Swamp Rabbit Cafe": ("Trailside cafe and grocery on the Swamp Rabbit Trail with a bakery, coffee and local produce.",
   [I("Buttermilk biscuit", 6, "stamina", 20, 10), I("Cold brew", 5, "speed", 6, 10), I("Trail cookie", 4, "stamina", 15, 8)]),
 "The Swamp Rabbit Coffee Bar": ("The coffee counter at the Swamp Rabbit Cafe, right on the trail.",
   [I("Latte", 5, "speed", 6, 10), I("Cold brew", 5, "speed", 7, 10), I("Pastry from the bakery", 4, "stamina", 14, 8)]),
 "Spill the Beans": ("Coffee and ice cream beside Falls Park and the Liberty Bridge.",
   [I("Ice cream cone", 5, "speed", 5, 10), I("Latte", 5, "speed", 6, 10), I("Milkshake", 7, "speed", 6, 10)]),
 "Coffee Underground": ("Downtown coffeehouse on Main Street serving coffee and desserts.",
   [I("Espresso", 4, "speed", 8, 8), I("Slice of cake", 7, "stamina", 18, 10), I("Hot chocolate", 5, "stamina", 12, 8)]),
 "Soby's": ("A long-running Main Street restaurant serving New South cooking.",
   [I("Shrimp and grits", 22, "stamina", 50, 25), I("Fried green tomatoes", 11, "stamina", 20, 12), I("Pecan pie", 9, "speed", 5, 10)]),
 "Tupelo Honey Cafe": ("Asheville-born Southern kitchen on Main, known for biscuits with honey and fried chicken.",
   [I("Biscuits with honey", 6, "stamina", 20, 10), I("Fried chicken plate", 17, "stamina", 45, 20), I("Sweet potato pancakes", 12, "stamina", 30, 15)]),
 "Sidewall Pizza": ("Travelers Rest pizzeria a short walk from the Swamp Rabbit Trail.",
   [I("Pizza by the slice", 5, "stamina", 20, 10), I("Whole pie", 19, "stamina", 50, 25), I("House salad", 8, "speed", 5, 10)]),
 "Grill Marks": ("Downtown burger joint known for over-the-top burgers and milkshakes.",
   [I("Signature burger", 15, "stamina", 48, 22), I("Fries", 5, "stamina", 12, 8), I("Milkshake", 8, "speed", 6, 10)]),
 "The Lazy Goat": ("Mediterranean small plates on the Reedy near Falls Park.",
   [I("Hummus plate", 9, "stamina", 18, 10), I("Lamb small plate", 16, "stamina", 35, 18), I("Mezze board", 18, "stamina", 40, 20)]),
 "Willy Taco": ("Taco spot with a long menu of creative tacos and queso.",
   [I("Taco trio", 12, "stamina", 32, 15), I("Chips and queso", 7, "stamina", 14, 8), I("Street corn", 6, "speed", 5, 10)]),
 "Halls Chophouse": ("A Charleston-born steakhouse near Falls Park.",
   [I("Ribeye", 32, "stamina", 60, 30), I("Creamed spinach", 10, "stamina", 15, 10), I("Chocolate cake", 11, "speed", 6, 10)]),
 "Passerelle Bistro": ("French bistro in Falls Park, next to the Liberty Bridge.",
   [I("Croque madame", 15, "stamina", 34, 15), I("French onion soup", 10, "stamina", 25, 12), I("Cafe au lait", 5, "speed", 6, 10)]),
 "Methodical Coffee": ("Greenville specialty coffee roaster and cafe.",
   [I("Pour-over", 5, "speed", 8, 10), I("Cortado", 5, "speed", 7, 10), I("Pastry", 4, "stamina", 14, 8)]),
 "Methodical Downtown": ("Greenville specialty coffee roaster's downtown cafe.",
   [I("Pour-over", 5, "speed", 8, 10), I("Cortado", 5, "speed", 7, 10), I("Pastry", 4, "stamina", 14, 8)]),
 "Tandem Creperie and Coffeehouse": ("Crepes and coffee in Travelers Rest, steps from the trail.",
   [I("Sweet crepe", 8, "speed", 6, 10), I("Savory crepe", 11, "stamina", 30, 15), I("Latte", 5, "speed", 6, 10)]),
 "Topsoil Restaurant": ("Farm-to-table restaurant in Travelers Rest.",
   [I("Seasonal plate", 20, "stamina", 45, 22), I("Market salad", 11, "speed", 5, 12), I("Biscuit", 5, "stamina", 18, 10)]),
 "Pomegranate on Main": ("Persian cooking on Main Street.",
   [I("Kabob plate", 17, "stamina", 45, 20), I("Saffron rice", 5, "stamina", 15, 8), I("Hummus", 7, "stamina", 15, 8)]),
 "Swamp Rabbit Brewery and Taproom": ("Travelers Rest brewery and taproom beside the trail.",
   [I("Soft pretzel", 8, "stamina", 20, 10), I("Craft root beer", 4, "speed", 4, 8), I("Snack board", 12, "stamina", 25, 12)]),
 "Jianna": ("Italian restaurant on Main known for house-made pasta.",
   [I("House-made pasta", 19, "stamina", 45, 22), I("Oysters", 16, "speed", 6, 12), I("Olive oil cake", 9, "speed", 5, 10)]),
}

def slug(s): return re.sub(r"_+", "_", re.sub(r"[^a-z0-9]+", "_", s.lower().replace("’", "").replace("'", ""))).strip("_")

def area(la, lo):
    if la > 34.95: return "Travelers Rest"
    if 34.842 <= la <= 34.860 and -82.405 <= lo <= -82.393: return "Downtown"
    if 34.82 <= la < 34.842 and -82.418 <= lo <= -82.402: return "Augusta Road"
    if 34.840 <= la <= 34.856 and -82.420 <= lo < -82.405: return "West Greenville"
    return "Greenville"

rows, seen = [], {}
feats = sorted(json.loads((ROOT / "data/geo/restaurants.geojson").read_text())["features"], key=lambda f: f["properties"].get("osm", ""))
for f in feats:
    p = f["properties"]; n = p["name"]
    base = slug(n) or "eatery"; seen[base] = seen.get(base, 0) + 1
    rid = base if seen[base] == 1 else f"{base}_{seen[base]}"
    tokens = [t.strip() for t in (p.get("cuisine") or "").split(";") if t.strip()]
    fam = next((FAMILY[t] for t in tokens if t in FAMILY), KIND.get(p.get("kind"), "american"))
    if n in KNOWN:
        blurb, menu, generic = KNOWN[n][0], KNOWN[n][1], False
    else:
        pool = POOL[fam]; h = zlib.crc32((p.get("osm") or n).encode())
        picks = [pool[(h + i * 7) % len(pool)] for i in range(len(pool))]
        menu = [I(*m) for m in dict.fromkeys(picks)][:3]; blurb, generic = None, True
    avg = sum(m["price"] for m in menu) / 3
    rows.append(dict(id=rid, name=n, kind=p.get("kind"), area=area(p["lat"], p["lon"]), street=None, cuisine=(p.get("cuisine") or fam).replace(";", ", "),
                     price_tier=1 if avg < 8 else 2 if avg < 14 else 3, lat=round(p["lat"], 6), lon=round(p["lon"], 6), approx=False,
                     osm=p.get("osm"), blurb=blurb, generic=generic, menu=menu))
(ROOT / "data/activities/restaurants.json").write_text(json.dumps({"restaurants": rows}, indent=1, ensure_ascii=False) + "\n")
print(f"{len(rows)} restaurants, {sum(not r['generic'] for r in rows)} hand-written")
