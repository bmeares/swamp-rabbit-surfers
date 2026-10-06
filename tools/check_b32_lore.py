#!/usr/bin/env python3
"""b32 lore data: every quest teaches sourced Greenville history; every lore card cites a URL.
Prints problems, then B32_LORE_DATA PASS/FAIL with counts."""
import json, re
from pathlib import Path
from urllib.parse import urlparse

ROOT = Path(__file__).resolve().parents[1]
J = lambda p: json.loads((ROOT / p).read_text())
bad = []
for a, b in [("data/activities/quests.json", "game/data/content/quests.json"), ("data/activities/lore.json", "game/data/content/lore.json"),
             ("data/npc/dialogue.json", "game/data/content/dialogue.json"), ("data/npc/npcs.json", "game/data/content/npcs.json")]:
    if J(a) != J(b): bad.append(f"{a} and {b} differ")
quests = J("game/data/content/quests.json")["quests"]
lore = J("game/data/content/lore.json")
cards = {c["id"]: c for c in lore["cards"]}
def url_ok(u): return urlparse(u).scheme == "https" and "." in (urlparse(u).hostname or "")
steps = taught = 0
key_steps = key_taught = 0
for q in quests:
    if not any("lore" in s for s in q["steps"]): bad.append(f"{q['id']}: no step teaches lore")
    for i, s in enumerate(q["steps"]):
        steps += 1
        key = q.get("story") or q.get("world_mission")
        if key and s["type"] != "talk_to": key_steps += 1
        if "lore" not in s: continue
        taught += 1
        if key and s["type"] != "talk_to": key_taught += 1
        n, w = s["lore"], f"{q['id']}:{i}"
        for k in ("title", "text", "source", "url"):
            if not n.get(k): bad.append(f"{w}: lore.{k} missing")
        if not url_ok(n.get("url", "")): bad.append(f"{w}: bad url {n.get('url')}")
        if len(n["text"].split()) > 45: bad.append(f"{w}: note over 45 words")
        if re.search(r"trivia|quiz", n["text"], re.I): bad.append(f"{w}: notes teach, they don't test")
        for c in n.get("cards", []):
            if c not in cards: bad.append(f"{w}: unknown card {c}")
if key_taught < 0.75 * key_steps: bad.append(f"story/world steps taught {key_taught}/{key_steps} (< 75%)")
for c in lore["cards"]:
    if not url_ok(c.get("url", "")) or not c.get("source_title"): bad.append(f"{c['id']}: card needs url + source_title")
new = [c for c in lore["cards"] if c.get("added") == "b32"]
if len(new) < 15: bad.append(f"only {len(new)} new b32 cards")
dialogue = J("game/data/content/dialogue.json")
history = [k for k, t in dialogue.items() if "history" in t["nodes"] and any(c.get("next") == "history" for n in t["nodes"].values() for c in n["choices"])]
if len(history) < 20: bad.append(f"only {len(history)} reachable history branches")
if any("Spinx" in json.dumps(x) for x in (quests, dialogue)): bad.append("Spinx: the bridge is the Spinks Bridge")
for b in bad: print("B32_LORE_DATA FAIL", b)
print(f"B32_LORE_DATA {'PASS' if not bad else 'FAIL'} {taught}/{steps} steps teach a sourced fact; story+world {key_taught}/{key_steps}; "
      f"{len(lore['cards'])} cards all sourced ({len(new)} new); {len(history)} history branches")
raise SystemExit(1 if bad else 0)
