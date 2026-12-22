# b93 UI polish: one glyph fallback chain for every font the game draws text with.
# Fraunces and Source Sans 3 (ui/fonts/) and Godot's built-in default font have no ★ ☆ ◎ ⏱ ⌕ ↺ ..., so labels that used
# them showed tofu boxes ("★ Bike unlocked! ★", the mission HUD stars) wherever no system font filled the gap (web,
# Android, a clean Steam Deck, the Xvfb test display). install() hangs bundled OFL symbol subsets
# (ui/fonts/notosymbols/) behind the FontFile resources themselves, so every FontVariation built on them (menus.gd
# _face) and every Label on the default theme inherits the fallbacks without per-label code. Idempotent and cheap.
# The subsets' vertical metrics are 0.95 / 0.25 em (below Source Sans and Fraunces): Godot sizes a line by the tallest
# font in the chain, so the stock Noto metrics had made every label and button in the game taller.
extends RefCounted

const FRAUNCES := "res://ui/fonts/fraunces/Fraunces.ttf"
const SOURCE_SANS := "res://ui/fonts/sourcesans3/SourceSans3.ttf"
const SYMBOLS := ["res://ui/fonts/notosymbols/NotoSansSymbols2-UI.ttf", "res://ui/fonts/notosymbols/NotoSansSymbols-UI.ttf",
	"res://ui/fonts/notosymbols/NotoSansMono-UI.ttf", "res://ui/fonts/notosymbols/Inter-UI.ttf"]  # mono: box drawing (the keyboard caret │); Inter: ↺ and a few arrows

static var _done := false
static var _chain: Array[Font] = []
static var _held: Array[Font] = []   # the patched FontFiles stay referenced: an unreferenced resource leaves the cache
                                     # and the next load() would hand out a fresh copy without the fallbacks

static func chain() -> Array[Font]:
	if _chain.is_empty():
		for p in SYMBOLS:
			if ResourceLoader.exists(p):
				var f: Font = load(p)
				if f: _chain.append(f)
	return _chain

static func _attach(f: Font):
	if f == null or f in chain(): return
	var fb: Array[Font] = []
	fb.assign(f.fallbacks)
	for s in chain():
		if s not in fb: fb.append(s)
	if fb.size() != f.fallbacks.size(): f.fallbacks = fb

static func install() -> bool:
	if _done: return true
	_done = true
	for p in [FRAUNCES, SOURCE_SANS]:
		if ResourceLoader.exists(p):
			var f: Font = load(p)
			_attach(f)
			_held.append(f)
	_attach(ThemeDB.fallback_font)
	var dt := ThemeDB.get_default_theme()
	if dt and dt.default_font: _attach(dt.default_font)
	var pt := ThemeDB.get_project_theme()
	if pt and pt.default_font: _attach(pt.default_font)
	return true

# The first font in `f`'s chain that has a real glyph for `ch` (checks: no tofu anywhere in UI text).
static func covers(f: Font, ch: int) -> bool:
	if f == null: return false
	if f.has_char(ch): return true
	for s in f.fallbacks:
		if covers(s, ch): return true
	return false

# Keep weights, optical sizes and spacing identical in controls and custom
# drawing. Reuse the FontVariations so reopening a panel reuses glyphs too.
static var _faces := {}

static func face(path: String, axes: Dictionary, spacing := 0, features := {}) -> FontVariation:
	install()
	var key := [path, axes, spacing, features]
	if not _faces.has(key):
		var f := FontVariation.new()
		f.base_font = load(path)
		var ts := TextServerManager.get_primary_interface()
		var tags := {}
		for k in axes: tags[ts.name_to_tag(k)] = axes[k]
		f.variation_opentype = tags
		f.spacing_glyph = spacing
		f.opentype_features = features
		_faces[key] = f
	return _faces[key]

static func heading() -> Font:
	return face(FRAUNCES, {"opsz": 54, "wght": 730, "SOFT": 95, "WONK": 1})

static func title() -> Font:
	return face(FRAUNCES, {"opsz": 108, "wght": 730, "SOFT": 95, "WONK": 1}, -1)

static func body() -> Font:
	return face(SOURCE_SANS, {"wght": 530})

static func bold() -> Font:
	return face(SOURCE_SANS, {"wght": 670})

static func caps() -> Font:
	return face(SOURCE_SANS, {"wght": 670}, 2)
