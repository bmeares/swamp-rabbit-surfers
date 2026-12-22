extends Control
# The round stamp an outing earns: a rabbit in mid hop, the town around it and the day. On the card that ends an outing it
# comes down with a thump; in the journal it simply is there. Once more is a second ring of dots.
const ART = preload("res://ui/hud_art.gd")
const FEEL = preload("res://player/feel_prefs.gd")
const PAPER := Color("fff1d6")
const AROUND := "SWAMP RABBIT TRAIL"
const INKS := {"mouse": "8a5626", "chimes": "7a4a9a", "river_ride": "2b6657", "campus": "a04432", "zoo": "a8691c", "walk": "2b6657",
	"trolley": "a4342e", "flyball": "ab3a30", "food": "b8502c", "coffee": "6f4a34", "architecture": "3d5f86", "festival": "b0446c", "garden": "3f7a40",
	"trishaw": "2f6f8a", "race": "8a5626", "trial": "b0702a"}

var ink := Color("2b6657")
var day := ""
var times := 1
var down := 1.0                # 0: still above the paper, 1: on it
var _tween: Tween

func _init(kind := "", date := "", count := 1, size_px := 96.0):
	mouse_filter = MOUSE_FILTER_IGNORE
	custom_minimum_size = Vector2.ONE * size_px
	set_stamp(kind, date, count)

func set_stamp(kind: String, date: String, count := 1):
	ink = Color(str(INKS.get(kind, "2b6657")))
	day = date
	times = count
	accessibility_name = "Stamped %s" % date if date != "" else "Stamped"
	queue_redraw()

func lift():
	if _tween: _tween.kill()
	down = 0.0
	queue_redraw()

func press():
	if _tween: _tween.kill()
	if FEEL.reduce_motion():
		_fall(1.0)
		return
	_tween = create_tween().set_ignore_time_scale(true)
	_tween.tween_method(_fall, 0.0, 1.0, .17).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)

func _fall(k: float):
	down = k
	queue_redraw()

func _draw():
	var r := minf(size.x, size.y) * .5 - 2.0
	var middle := size * .5
	if down <= 0.0:   # where it is going to land
		for i in 26: draw_arc(middle, r * .92, i * TAU / 26, (i + .5) * TAU / 26, 3, Color(ink, .32), 1.6, true)
		return
	draw_set_transform(middle, -.21, Vector2.ONE * (1.0 + .7 * (1.0 - down)))
	var c := PAPER.lerp(ink, .25 + .67 * down)   # opaque: the round shapes of the rabbit overlap
	draw_arc(Vector2.ZERO, r, 0, TAU, 64, c, maxf(2.0, r * .055), true)
	draw_arc(Vector2.ZERO, r * .67, 0, TAU, 52, c, maxf(1.0, r * .025), true)
	for i in mini(times - 1, 12):   # one dot for every time after the first
		draw_circle(Vector2.from_angle(PI * .5 + (i - (mini(times - 1, 12) - 1) * .5) * .24) * r * .84, maxf(1.6, r * .045), c, true, -1, true)
	var font := ART.bold()
	var px := maxi(7, roundi(r * .225))
	var step := 2.0 * PI * .70 / AROUND.length()
	for i in AROUND.length():
		var turn := (i - (AROUND.length() - 1) * .5) * step
		var wide := font.get_char_size(AROUND.unicode_at(i), px).x
		draw_set_transform(middle, 0, Vector2.ONE)
		draw_set_transform_matrix(Transform2D(-.21, Vector2.ONE * (1.0 + .7 * (1.0 - down)), 0, middle) * Transform2D(turn, Vector2.ZERO) * Transform2D(0, Vector2(-wide * .5, -r * .765)))
		draw_char(font, Vector2.ZERO, AROUND[i], px, c)
	draw_set_transform(middle, -.21, Vector2.ONE * (1.0 + .7 * (1.0 - down)))
	_rabbit(Vector2(0, -r * (.04 if day == "" else .13)), r * .80, c)
	if day != "":
		var size_px := maxi(8, roundi(r * .27))
		var wide := font.get_string_size(day, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px).x
		draw_string(font, Vector2(-wide * .5, r * .50), day, HORIZONTAL_ALIGNMENT_LEFT, -1, size_px, c)
	draw_set_transform(Vector2.ZERO)

# Mid hop, to the right: the same rabbit as on the pennants in her cottage (home/souvenirs.gd).
func _rabbit(at: Vector2, wide: float, c: Color):
	for part in [[Vector2(0, 0), Vector2(.30, .165), .22], [Vector2(.33, .17), Vector2(.13, .105), .15], [Vector2(-.24, -.05), Vector2(.17, .15), 0.0],
			[Vector2(.26, .37), Vector2(.045, .17), .42], [Vector2(.18, .35), Vector2(.045, .17), .66], [Vector2(-.40, -.22), Vector2(.19, .05), .62],
			[Vector2(.34, -.10), Vector2(.17, .043), -.38], [Vector2(-.33, .10), Vector2(.075, .075), 0.0]]:
		var ring := PackedVector2Array()
		for i in 18:
			var q: Vector2 = part[0] + (Vector2.from_angle(i * TAU / 18) * (part[1] as Vector2)).rotated(part[2])
			ring.append(at + Vector2(q.x, -q.y) * wide)
		draw_colored_polygon(ring, c)
