extends RefCounted
## Shared drawing vocabulary for the ride HUD, the guide and both scales of map.
const MENUS = preload("res://ui/menus.gd")
const ICONS = preload("res://ui/icons.gd")
const PINE := MENUS.PINE
const PAPER := MENUS.TEXT
const INK := MENUS.PINE
const JADE := MENUS.JADE
const HONEY := MENUS.ACCENT
const CORAL := MENUS.CORAL
const WATER := Color("77bebb")
const PARK := Color("b9d7a1")
# Onboarding names this line by colour. Preserve its blue against the jade trail.
const ROUTE := Color("72cef1")
const ROUTE_EDGE := PINE

static func heading() -> Font:
	return MENUS.UI_FONTS.heading()

static func body() -> Font:
	return MENUS.UI_FONTS.body()

static func bold() -> Font:
	return MENUS.UI_FONTS.bold()

static func type(l: Label, font: Font, px: int, color: Color):
	l.add_theme_font_override("font", font)
	l.add_theme_font_size_override("font_size", px)
	l.add_theme_color_override("font_color", color)
	l.add_theme_color_override("font_shadow_color", Color.TRANSPARENT)
	l.add_theme_constant_override("shadow_outline_size", 0)
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE

static func sign(bg: Color, radius := 22, mx := 16, my := 8) -> StyleBoxFlat:
	var s := MENUS._box(bg, Color.TRANSPARENT, 0, radius, mx, my)
	s.shadow_color = Color(PINE, 0.2)
	s.shadow_size = 8
	s.shadow_offset = Vector2(0, 4)
	return s

static func progress(bar: ProgressBar):
	bar.add_theme_stylebox_override("background", MENUS._box(MENUS.PALETTE.OAT, Color.TRANSPARENT, 0, 5, 0, 0))
	bar.add_theme_stylebox_override("fill", MENUS._box(JADE, Color.TRANSPARENT, 0, 5, 0, 0))

static func flower(ci: CanvasItem, at: Vector2, r: float, petals := PAPER):
	for i in 6:
		ci.draw_circle(at + Vector2.from_angle(i * PI / 3) * r * 0.58, r * 0.46, petals, true, -1, true)
	ci.draw_circle(at, r * 0.36, Color("e99731"), true, -1, true)

static func icon(ci: CanvasItem, at: Vector2, kind: String, width: float, color: Color):
	var extent := Vector2.ONE * width
	ci.draw_texture_rect(ICONS.texture(kind, 48, color, color), Rect2(at - extent * 0.5, extent), false)

# A paper rim keeps each rider legible over roads, trails and aerial imagery.
static func rider(ci: CanvasItem, at: Vector2, angle: float, scale: float, tint := HONEY):
	ci.draw_circle(at, 17 * scale, PAPER, true, -1, true)
	ci.draw_circle(at, 15 * scale, PINE, true, -1, true)
	var arrow := PackedVector2Array()
	for p in [Vector2(0, -12), Vector2(8.5, 8), Vector2(0, 4), Vector2(-8.5, 8)]:
		arrow.append(at + p.rotated(angle) * scale)
	ci.draw_colored_polygon(arrow, tint)
	ci.draw_polyline(arrow + PackedVector2Array([arrow[0]]), tint, 1.0, true)

static func destination(ci: CanvasItem, at: Vector2, radius: float):
	ci.draw_circle(at, radius + 2, PINE, true, -1, true)
	ci.draw_circle(at, radius, CORAL, true, -1, true)
	ci.draw_circle(at, radius * 0.43, PAPER, true, -1, true)
