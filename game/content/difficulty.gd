# Story difficulty (b39, Bennett: "Add difficulty setting to story mode"). A static helper; nothing is cached, every
# value reads the live level from the save so a pause-menu change applies at once.
#   const DIFF := preload("res://content/difficulty.gd")
# Level 0 Easy is exactly the 2.17 game (saves without the "difficulty" key are Easy). Hard is "more engaging", never
# punishing: more lanes, farther errands, a little less hand-holding, and better pay.
extends RefCounted

const EASY := 0
const MEDIUM := 1
const HARD := 2
const NAMES := ["Easy", "Medium", "Hard"]
const BLURBS := [
	"", "", "",  # b40: Bennett removed the descriptions; the names say enough
]

static func _save(main) -> Dictionary:
	if main == null: return {}
	# Host-side econ is authoritative for a running world; it is copied back into main.save on every set_save.
	if "econ" in main and main.multiplayer != null and main.econ.has(main.multiplayer.get_unique_id()):
		return main.econ[main.multiplayer.get_unique_id()]
	return main.save if "save" in main else {}

static func level(main) -> int:
	var s := _save(main)
	if s.get("free_play", false): return EASY  # creative mode has no tiers
	return clampi(int(s.get("difficulty", EASY)), EASY, HARD)

static func name(l: int) -> String:
	return NAMES[clampi(l, EASY, HARD)]

static func blurb(l: int) -> String:
	return BLURBS[clampi(l, EASY, HARD)]

# Writes the level into the save (and the host econ copy) and persists it. Safe mid-mission: an active step keeps
# its already-resolved destination; only values read afterwards change.
static func set_level(main, l: int) -> void:
	if main == null: return
	l = clampi(l, EASY, HARD)
	var old := level(main)
	if main.get("content") and main.content and main.content.has_method("on_level_change"):
		main.content.on_level_change(old, l)  # active objectives stay put; rewards use the lowest tier played
	var s := _save(main)  # the host econ copy when the world runs (set_save copies it back into main.save)
	s["difficulty"] = l
	main.save["difficulty"] = l
	if not bool(main.get("party_session")) and "SAVE" in main and main.SAVE != "" and FileAccess.file_exists(main.SAVE):
		var f := FileAccess.open(main.SAVE, FileAccess.WRITE)
		if f: f.store_string(JSON.stringify(s))

# --- the knobs -------------------------------------------------------------------------------------------------------
# Rhythm lanes for Steve's concert and Mary's parade (RHYTHM reads this).
static func lanes(main) -> int:
	return [3, 4, 4][level(main)]

# Rabbit Bucks and Swamp Rabbit Ear multiplier for story rewards.
static func reward_mult(main) -> float:
	return [1.0, 1.25, 1.5][level(main)]

# Generic distance multiplier for procedurally placed objectives (data-driven story places use place_medium/place_hard).
static func distance_mult(main) -> float:
	return [1.0, 1.35, 1.7][level(main)]

# l: the tier a mission was played at (content.gd keeps the lowest tier seen during the mission); -1 = live level.
static func bucks(main, base: int, l := -1) -> int:
	if l < 0: l = level(main)
	return base if l <= EASY else int(round(base * [1.0, 1.25, 1.5][clampi(l, EASY, HARD)] / 5.0)) * 5

# Ears a story chapter hands over: its own ear, plus the Ear Keeper's gift on some chapters (see EAR_GIFTS).
static func chapter_ears(main, quest_id: String, l := -1) -> int:
	return 1 + (1 if ear_gift(main, quest_id, l) else 0)

# Rhythm pass thresholds (fraction of cues). The extra lanes already make Medium/Hard harder, so the goal barely moves.
static func concert_pass_ratio(main) -> float:
	return [0.40, 0.42, 0.45][level(main)]

static func parade_pass_ratio(main) -> float:
	return [0.55, 0.55, 0.58][level(main)]

static func pass_ratio(main, base: float) -> float:
	return base + [0.0, 0.02, 0.05][level(main)]

# Timed par / goal scaling: par times shrink a little, score targets grow a little.
static func par_mult(main) -> float:
	return [1.0, 0.92, 0.85][level(main)]

static func target_mult(main) -> float:
	return [1.0, 1.2, 1.4][level(main)]

# Guidance: Easy keeps every arrow and hint; Hard shows the route arrow only near the start and when lost.
static func full_guidance(main) -> bool:
	return level(main) == EASY


# --- objective places --------------------------------------------------------------------------------------------
# story_places.json: an entry may name farther alternates, "medium": "<key>", "hard": "<key>" (real places on dry,
# reachable ground; tools/check_b39_difficulty.gd verifies them). The tier a place resolves at is latched the first
# time a mission step uses it (save "place_tiers"), so a pause-menu change never moves an active objective, and a
# finished project (Tina's play yard) stays where it was built. Unlatched places follow the live level.
static var _places: Dictionary = {}
static func places() -> Dictionary:
	if _places.is_empty():
		var d = JSON.parse_string(FileAccess.get_file_as_string("res://data/content/story_places.json"))
		_places = d if d is Dictionary else {}
	return _places

static func has_tiers(key: String) -> bool:
	var p: Dictionary = places().get(key, {})
	return p.has("medium") or p.has("hard")

static func place_level(main, key: String) -> int:
	var latched: Dictionary = _save(main).get("place_tiers", {})
	return clampi(int(latched[key]), EASY, HARD) if latched.has(key) else level(main)

# "pizza_5" -> the key to use at this tier (no "story:" prefix in or out).
static func tier_key(main, key: String, l := -1) -> String:
	var p: Dictionary = places().get(key, {})
	if not (p.has("medium") or p.has("hard")): return key
	if l < 0: l = place_level(main, key)
	if l >= HARD and p.has("hard"): return str(p.hard)
	if l >= MEDIUM: return str(p.get("medium", key))
	return key

static func latch(main, key: String, l := -1) -> void:
	key = key.trim_prefix("story:")
	if not has_tiers(key): return
	var s := _save(main)
	var latched: Dictionary = s.get_or_add("place_tiers", {})
	if not latched.has(key): latched[key] = level(main) if l < 0 else l
	if main and not is_same(main.save, s): main.save.get_or_add("place_tiers", {})[key] = latched[key]

# Player-facing text naming a tiered place ("One pizza to 5 McHan Street") follows the tier: each alternate lists
# "replaces": {easy phrase: its own phrase}. quest_ids: base Rabbit Bucks amounts of those quests are scaled too.
static func text(main, s: String, quest_ids: Array = []) -> String:
	if main == null or s == "": return s
	for key in places():
		if not has_tiers(key): continue
		var alt := tier_key(main, key)
		if alt == key: continue
		var rep: Dictionary = places().get(alt, {}).get("replaces", {})
		for a in rep: s = s.replace(a, rep[a])
	if level(main) != EASY and main.get("content") and main.content:
		for id in quest_ids:
			var q: Dictionary = main.content.data.quests.get(id, {})
			var base := int(q.get("reward_bucks", 0))
			if base > 0: s = s.replace("%d Rabbit Bucks" % base, "%d Rabbit Bucks" % bucks(main, base))
	return s

# --- Swamp Rabbit ears --------------------------------------------------------------------------------------------
# Medium and Hard: some story chapters also bring a gift from the Ear Keeper (the next ear from her cart, free).
const EAR_GIFTS := [[], ["q_shannon_tour", "q_knox_district"], ["q_steve_concert", "q_mary_parade", "q_knox_district"]]
static func ear_gift(main, quest_id: String, l := -1) -> bool:
	return quest_id in EAR_GIFTS[clampi(level(main) if l < 0 else l, EASY, HARD)]

# --- timed / scored goals -----------------------------------------------------------------------------------------
static func time_limit(main, base: float) -> float:
	return INF if level(main) == EASY else round(base * par_mult(main))

static func score_target(main, base: int) -> int:
	return base if level(main) == EASY else int(round(base * target_mult(main) / 10.0)) * 10

# Fluor Field batting: contacts needed out of ten pitches.
static func batting_contacts(main) -> int:
	return [4, 5, 6][level(main)]

# Race the Swamp Rabbit: the rabbit's pace.
static func race_speed(main, base: float) -> float:
	return base * [1.0, 1.07, 1.14][level(main)]

# Full missions allow time to travel and complete each step; optional medals use their own pars.
static func mission_seconds(main, q: Dictionary) -> float:
	if level(main) == EASY: return INF
	return float(q.get("mission_seconds", maxf(600.0, q.get("steps", []).size() * 300.0))) * (0.75 if level(main) == HARD else 1.0)

static func pickup_available(main, row: Dictionary) -> bool:
	return level(main) <= int(row.get("max_difficulty", HARD))

static func hop_spacing(main) -> float:
	return [1.2, 1.55, 1.9][level(main)]
