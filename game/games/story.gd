extends RefCounted
## What Clover says. Clover is the rabbit who runs the party: made up, dry, and very serious about the Golden Carrot. One short line at a time.
const GAMES := {
	"soccer": ["The ball is bigger than you. Be polite to it.", "Somebody ordered the ball in feet instead of inches.", "No hands. I will be watching the hands."],
	"market": ["The tomatoes were promised to three different people.", "You break it, you still have to deliver it.", "Everybody wants peaches. Of course they do."],
	"lily": ["The river is refreshing. Try not to find out.", "The lily pads hold one guest. Sometimes less.", "I counted the towels. There are two."],
	"fort": ["They stacked it all morning. Knock it down.", "Aim for the bottom row. You did not hear it from me.", "It is only foam. Mostly."],
	"dark": ["The fox was not invited. The fox came anyway.", "Fireflies first. Running second. Screaming third.", "Hold your lights low and your ears high."],
	"ducks": ["Everything counts double from here.", "The ducks know the way. They do not care about it.", "Last stop. Mind the waterfall."],
	"cup_trail": ["The bell means move over. The horn means too late.", "A trail rule: pass on the left. Or on the grass."],
	"cup_main": ["Main Street is closed. Main Street is thrilled.", "Mind the café tables. I just wiped them."],
	"cup_falls": ["The bridge sways. That is a feature.", "The river cuts the corner. You can, too."],
}
const START := ["Whoever gets farthest down the trail takes the Golden Carrot.", "One Golden Carrot. One trail. No refunds."]
const LEAD := ["%s is ahead. I did not see that coming.", "%s smells the carrot already.", "%s in front. Somebody do something."]
const TIE := ["A tie in front. I love trouble.", "Neck and neck, ear and ear."]
const LAST := ["Last stop. It counts double.", "One stop left, and it counts double."]
const PRIZE := ["The Golden Carrot goes to %s!", "%s takes the Golden Carrot home!"]

static func _pick(show, list: Array) -> String: return list[show.rng.randi() % list.size()]
static func said(show, line: String) -> String:       # friends online read the same line as the host
	if show.remote: return show.told
	show.told = line
	return line
static func before(show, id: String) -> String: return said(show, _pick(show, GAMES.get(id, [""])))
static func front(show) -> Array:
	var best := 0
	for s in show.seats: best = maxi(best, s.carrots)
	return show.seats.filter(func(s): return s.carrots == best)
static func trail(show) -> String: return said(show, _trail(show))
static func _trail(show) -> String:
	if show.plan.at == 0: return _pick(show, START)
	if show.plan.at == show.plan.games.size() - 1: return _pick(show, LAST)
	var f := front(show)
	return _pick(show, LEAD) % f[0].name if f.size() == 1 else _pick(show, TIE)
static func prize(show) -> String: return said(show, _prize(show))
static func _prize(show) -> String:
	var f := front(show)
	if f.size() > 2: return "%d guests share the Golden Carrot. Bites are being counted." % f.size()
	return _pick(show, PRIZE) % " & ".join(f.map(func(s): return s.name)) if f.size() == 1 else "%s and %s share the Golden Carrot!" % [f[0].name, f[1].name]
