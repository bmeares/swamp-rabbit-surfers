extends RefCounted
## Short, world-space accents. Use the same paper as trail finds and the same
## SFX bus in both views. No extra banner, camera move or save mutation.
const FX = preload("res://content/handwork/fx.gd")
const FEEL = preload("res://player/feel_prefs.gd")

static func spot(world: Node3D, at: Vector3, frame: Dictionary):
	# A few flecks of the newly unlocked postcard's paper and trim.
	var audio := world.get_node_or_null("/root/Audio")
	if audio:
		audio.play_event("park_discovered", null, -8.0, .92 + .025 * posmod(hash(frame.id), 7))
	if not FEEL.reduce_motion():
		FX.burst(world, at + Vector3.UP * 1.1, FX.DOT, [frame.border, frame.rule, "fff4d6"], 12, 1.8, .095, -.6, 1.15)

static func mouse(world: Node3D, at: Vector3):
	var audio := world.get_node_or_null("/root/Audio")
	if audio: audio.play_event("coin_pickup", null, -8.0, 1.45)
	if not FEEL.reduce_motion():
		FX.burst(world, at + Vector3.UP * .35, FX.STAR, ["bd7a44", "fdd798"], 6, 1.45, .1, -1.0, .7)

static func pickup(parent: Node3D, at: Vector3, kind: String, balance := -1):
	# Ears already chime on grant. A remote token claim already rang when
	# the server's save arrived, so it only needs the visual here.
	var audio := parent.get_node_or_null("/root/Audio")
	if audio and balance >= 0:
		# As with trail coins, keep Audio's wallet poll from ringing twice.
		if audio.get("_last") is Dictionary and audio._last.has("player"): audio._last.bucks = balance
		audio.play_event("coin_pickup", null, -5.0, {"daily": .85, "cache": 1.22, "token": 1.06}[kind])
	if FEEL.reduce_motion(): return
	var center := at + Vector3.UP * 1.15
	match kind:
		"tail": FX.burst(parent, center, FX.DOT, ["8de6bd", "fff4d6"], 9, 1.4, .12, -.8, .85)
		"leg": FX.burst(parent, center, FX.STAR, ["8de6bd", "fff4d6"], 8, 2.4, .11, -3.0, .7)
		"ear": FX.burst(parent, center, FX.STAR, ["ffb07a", "fff4d6"], 8, 1.65, .13, -.5, .9)
		"token": FX.burst(parent, center, FX.STAR, ["ffd15c", "fff4d6"], 7, 1.7, .11, -2.0, .65)
		"cache": FX.stars(parent, center)
		"daily": FX.burst(parent, center, FX.HEART, ["ffd15c", "fff4d6"], 6, 1.65, .15, -.6, 1.0)
