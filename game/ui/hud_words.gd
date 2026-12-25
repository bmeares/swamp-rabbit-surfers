extends RefCounted
# The words on the riding screen, kept few: what a passing message, the goal line and the button say, and how long they
# need. A message that only repeats what the picture, the goal line or a card shows is not shown at all.
const SECONDS := 1.6         # a message stays so long ...
const SECOND_A_WORD := 0.27  # ... and so much longer for each word
const LONGEST := 6.5
const GOAL_ROOM := 58        # letters

# Beginnings of messages that something else on the screen already says.
const SAID := ["Welcome to Greenville", "Welcome back to Greenville", "Welcome to Reedy Rides", "New quest: ", "Unlocked! ", "Back outside", "Off the bus",
	"Out of the plane", "First-person view", "Third-person view", "Mission accomplished: ", "Photo delivered: ", "Tracking: ", "Nice landing", "Tutorial skipped", "That's the basics", "Golden cache! "]

static var _regs := {}
static func _reg(pattern: String) -> RegEx:
	if not _regs.has(pattern): _regs[pattern] = RegEx.create_from_string(pattern)
	return _regs[pattern]

# "" for a message that need not be shown.
static func message(text: String) -> String:
	for start: String in SAID:
		if text.begins_with(start): return ""
	return text.strip_edges()

static func seconds(text: String) -> float:
	return minf(LONGEST, SECONDS + SECOND_A_WORD * text.split(" ", false).size())

# The goal in one short line: "Meet Main St Mike at Belladina's Pizzeria". No street address (the blue line leads there), no
# second sentence (the button for it appears on the spot), no full stop.
static func goal(text: String) -> String:
	var t := text.strip_edges().get_slice("\n", 0)
	var street := "(,| ·| \\() *\\b\\d+ (N|S|E|W|North|South|East|West)?\\.? ?[A-Z][\\w']*( [A-Z][\\w']*)* (St|Street|Ave|Avenue|Rd|Road|Dr|Drive|Blvd|Way|Ln|Lane|Hwy|Highway|Ct|Pl)\\b\\)?"
	t = _reg(street + "\\.? (?=[A-Z])").sub(t, ". ")
	t = _reg(street + "\\.?").sub(t, "")
	var stop := _reg("(?<!\\bSt|\\bDr|\\bMr|\\bMt|\\bN|\\bS|\\bE|\\bW|\\bNo|\\bMrs|\\bAve)[.!?] ").search(t)
	if stop and stop.get_start() >= 12: t = t.left(stop.get_start())
	if t.length() > GOAL_ROOM and not "→" in t:
		for part in [": ", " · ", ", then ", "; ", ", "]:
			var at := t.find(part)
			if at >= 18 and at <= GOAL_ROOM:
				t = t.left(at)
				break
	return t.strip_edges().trim_suffix(".")

# What the button does, without what she sees anyway.
static func action(words: String) -> String:
	var t := words.get_slice("  ·  ", 0)
	t = _reg(" *\\(\\+\\d+\\)$").sub(t, "")
	for pair in [["Talk · new mission with ", "Talk to "], ["Talk · mission complete with ", "Talk to "], ["Talk · final chapter with ", "Talk to "], ["Talk · Rabbit Bucks gig with ", "Talk to "], ["Talk with ", "Talk to "]]:
		if t.begins_with(pair[0]): return pair[1] + t.substr(pair[0].length())
	return t
