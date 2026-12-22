extends RefCounted
# What hangs over one head (or one saddle) at the bike valet: what they say, for as long as it takes to read it, and the
# ribbon they are holding, for as long as they are waiting. This only remembers; cards.gd draws it into every view.
var at := Vector3.INF        # over the head
var here := true             # the person is around
var who := ""
var line := ""
var said := 0                # counts the lines, so that a view knows when to write a new one
var left := 0.0              # s
var ribbon := -1             # which one, -1: none
var half_side := 0           # 1 the owner's half, -1 the half on the saddle, 0 both together again
var ribbon_on := false
var saddle := false

func say(name_: String, words: String):
	who = name_
	line = words
	said += 1
	left = clampf(1.9 + words.length() * .062, 3.0, 7.0)

func hush():
	left = 0.0

func talking() -> bool:
	return here and left > 0.0

func show_ribbon(which: int, side: int):
	ribbon = which
	half_side = side
	saddle = side < 0
	ribbon_on = not saddle      # the one on the saddle waits until somebody looks for it

func drop_ribbon():
	ribbon_on = false
