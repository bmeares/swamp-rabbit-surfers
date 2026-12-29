#!/usr/bin/env python3
"""US-English guard for player-facing text (Bennett 2026-10-09: localize for US audiences).

Fails (exit 1) on British spellings and metric display units in:
  * string literals in game/**/*.gd (not addons, tests, debug; comment lines and log/stats lines are skipped),
  * string values (not keys, not id/look/source fields) of the content JSON (game/data/content, game/data/lifestyle.json,
    game/data/community.json, data/activities, data/npc, data/events, and the files of game/home, explore, events, interact
    and district),
  * string literals in tools/landing_page.py.
Real proper names keep their own spelling (ALLOW). World/physics stay in meters: convert at display with game/ui/units.gd.
Runs in about a second:  python3 tools/check_us_locale.py  [-v]
"""
import json, os, re, sys

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))

BRITISH = re.compile(r"\b(" + "|".join([
	r"colour(?:s|ed|ful|ing|less|way|ways)?",r"favour\w*", r"neighbour\w*", r"honour\w*", r"harbour\w*",
	r"behaviour\w*", r"humour\w*", r"flavour\w*", r"labour\w*", r"rumour\w*", r"armour\w*", r"vapour\w*",
	r"centre[sd]?", r"centreline\w*", r"metres?", r"kilometres?", r"litres?", r"fibres?", r"theatres?", r"sombre",
	r"travell(?:ed|er|ers|ing)", r"cancell(?:ed|ing)", r"labell(?:ed|ing)", r"modell(?:ed|ing)", r"fuell(?:ed|ing)",
	r"jewell(?:ery|er|ers)", r"grey(?:er|ish|s)?", r"cos(?:y|ier|iest|iness)", r"kerbs?", r"tyres?", r"programmes?",
	r"catalogue[sd]?", r"licences?", r"defence", r"offence", r"practis(?:e|ed|es|ing)", r"skilful\w*", r"manoeuvr\w*",
	r"mould\w*", r"plough\w*", r"aluminium", r"pyjamas", r"aeroplanes?", r"car parks?", r"whilst", r"amongst",
	r"(?:random|real|organ|recogn|apolog|custom|personal|minim|maxim|optim|priorit|visual|summar|memor|categor|final|"
	r"initial|normal|synchron|util|special|familiar|critic|emphas|standard|personal|stabil|harmon|sympath|symbol)is(?:e|ed|es|ing|ation|ations)",
	r"analys(?:e|ed|ing)", r"paralys(?:e|ed|ing)",
]) + r")\b", re.I)

# Metric display units (numbers or format specifiers followed by a metric unit; spelled-out kilometers/meters as distance).
METRIC = re.compile(r"(?:\d|%[0-9.]*[dfs]|\})(?: ?(?:km|cm|kg|kph|km/h|°C)| (?:m|m/s))(?![\w/])|\bkilomet\w*|\bmeters\b|\b(?:one|two|three|four|five|six|seven|eight|nine|ten|twenty|hundred|few|some) meter\b", re.I)

# Real proper names spelled the British way (places, streets, businesses): kept exactly as the real thing.
ALLOW = [r"Grey St(?:reet|\.)?", r"Harbour River", r"Fork & Plough", r"Fork and Plough", r"(?:Greenville|Furman|Gunter|Little|Children's) Theatre",
	r"CHILDREN'S THEATRE",
	r"Centre Stage", r"Earle Health Centre", r"Real Estate Centre", r"Greystone", r"Sulphur Springs", r"Cuppa Jones",
	r"Peace Center", r"Theatre (?:Company|Greenville)"]
ALLOW_RE = re.compile("|".join(ALLOW))

JSON_SKIP_KEYS = {"url", "id", "source", "source_url", "source_title", "npc", "giver", "place", "from", "to", "near", "business", "type",
	"activity", "requires", "requires_all", "unlock", "reward_unlocks", "species_any", "observation_species", "item", "mode",
	"allowed_modes", "landmark", "home", "dialogue_id", "speaker", "actors", "_doc", "pronouns", "sex",
	"hair", "face", "outfit_style", "body_type", "age_band", "skin_colour", "hair_colour", "outfit_colour", "badge", "if", "next",
	"effects", "condition", "task_for", "task_also", "access", "style", "backdrop", "anim", "shot", "give_quest", "color", "about", "_note",
	"massing_note", "what",
	"color_a", "color_b", "kind", "slot", "metric", "unit"}
# story_places.json "note" fields are placement notes for developers (quest "note" fields are player field notes).
DEV_NOTE_FILES = {"story_places.json"}
JSON_FILES_DIRS = ["game/data/content", "data/activities", "data/npc", "data/events", "game/home", "game/explore", "game/events",
	"game/events/christmas", "game/interact", "game/district"]
JSON_FILES = ["game/data/lifestyle.json", "game/data/community.json"]
GD_SKIP_DIRS = ("addons", ".godot", "tests", "debug", "android")
# Developer-only text (automated check reasons, the net test peer), never shown to players.
GD_SKIP_FILES = {"game/content/framing.gd", "game/net/net_check.gd"}
GD_SKIP_LINE = re.compile(r"\b(print|prints|printerr|print_debug|push_warning|push_error|assert)\s*\(|\bstats\.\w+\s*=|\bstats\[|add_task\(|_log\(|\.note\(")
STRING = re.compile(r'"((?:[^"\\\n]|\\.)*)"')


def prose(s: str) -> bool:
	# Player text has a space, or is a single capitalised word ("Randomise"); snake_case keys and CamelCase node names are not.
	return " " in s or re.fullmatch(r"[A-Z][a-z'\-]+[.!?:]?", s) is not None


def scan(text: str):
	text = ALLOW_RE.sub(" ", text)
	for m in BRITISH.finditer(text): yield "spelling", m.group(0)
	for m in METRIC.finditer(text): yield "metric", m.group(0)


def json_strings(o, key, out, dev_notes=False):
	if isinstance(o, dict):
		for k, v in o.items():
			if k in JSON_SKIP_KEYS or (dev_notes and k in ("note", "heading_note")): continue
			json_strings(v, k, out, dev_notes)
	elif isinstance(o, list):
		for v in o: json_strings(v, key, out, dev_notes)
	elif isinstance(o, str):
		out.append((key, o))


def main() -> int:
	verbose = "-v" in sys.argv
	hits = []
	nfiles = 0
	# 1. GDScript string literals.
	for d, dirs, files in os.walk(os.path.join(ROOT, "game")):
		dirs[:] = [x for x in dirs if x not in GD_SKIP_DIRS and not x.startswith(".")]
		for f in files:
			if not f.endswith(".gd"): continue
			p = os.path.join(d, f)
			if os.path.relpath(p, ROOT) in GD_SKIP_FILES or f.startswith("check_"): continue
			nfiles += 1
			with open(p, encoding="utf-8", errors="replace") as fh:
				for i, line in enumerate(fh, 1):
					s = line.lstrip()
					if s.startswith("#") or GD_SKIP_LINE.search(line): continue
					# A mesh's near and far node identifiers are internal. Keep
					# checking the real landmark label and every UI string.
					if re.match(r'\w+\.name\s*=\s*"\w+"\s+if\s+lod\s*==\s*0\s+else\s+"\w+Far"\s*$', s): continue
					for lit in STRING.findall(line):
						if not prose(lit): continue
						for kind, w in scan(lit):
							hits.append((os.path.relpath(p, ROOT), i, kind, w, lit))
	# 2. Content JSON string values.
	paths = [os.path.join(ROOT, f) for f in JSON_FILES]
	for d in JSON_FILES_DIRS:
		full = os.path.join(ROOT, d)
		if os.path.isdir(full):
			paths += [os.path.join(full, f) for f in sorted(os.listdir(full)) if f.endswith(".json")]
	for p in paths:
		if not os.path.isfile(p): continue
		nfiles += 1
		try:
			with open(p, encoding="utf-8") as fh: data = json.load(fh)
		except Exception as e:
			hits.append((os.path.relpath(p, ROOT), 0, "json", str(e)[:80], "")); continue
		out = []
		json_strings(data, "", out, os.path.basename(p) in DEV_NOTE_FILES)
		for key, s in out:
			if not prose(s): continue
			for kind, w in scan(s):
				hits.append((os.path.relpath(p, ROOT), key, kind, w, s))
	# 3. The landing page / release notes.
	lp = os.path.join(ROOT, "tools/landing_page.py")
	if os.path.isfile(lp):
		nfiles += 1
		with open(lp, encoding="utf-8") as fh:
			for i, line in enumerate(fh, 1):
				if line.lstrip().startswith("#"): continue
				for lit in STRING.findall(line):
					for kind, w in scan(lit):
						hits.append(("tools/landing_page.py", i, kind, w, lit))
	for h in hits:
		ctx = h[4]
		at = ctx.lower().find(h[3].lower())
		ctx = ctx[max(0, at - 50): at + 50] if at >= 0 else ctx[:100]
		print(f"US-LOCALE {h[2]}: {h[0]}:{h[1]}: '{h[3]}'  …{ctx}…")
	if hits:
		print(f"check_us_locale: FAIL, {len(hits)} British spellings / metric units in player text ({nfiles} files). "
			"Use American spelling and game/ui/units.gd (ft / mi / mph); real proper names go in ALLOW.")
		return 1
	print(f"check_us_locale: PASS ({nfiles} files)" if not verbose else f"check_us_locale: PASS ({nfiles} files scanned)")
	return 0


if __name__ == "__main__":
	sys.exit(main())
