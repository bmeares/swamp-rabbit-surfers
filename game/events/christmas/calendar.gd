extends RefCounted
# Christmas by the real calendar: the date of the machine the game runs on. "--today=2026-12-25" after "--" is for tests.
const DAYS := ["12-24", "12-25", "12-26", "12-27", "12-28", "12-29", "12-30", "12-31", "01-01"]   # a present for each
const PUT_AWAY := 6             # January 6 is the last day of it all
static var pretend := ""        # "YYYY-MM-DD", tests only
static var _asked := false

static func today() -> Dictionary:
	if not _asked:
		_asked = true
		for a in OS.get_cmdline_user_args():
			if a.begins_with("--today="): pretend = a.trim_prefix("--today=")
	if pretend != "":
		var part := pretend.split("-")
		if part.size() == 3: return {"year": int(part[0]), "month": int(part[1]), "day": int(part[2])}
	return Time.get_date_dict_from_system()

# The winter a date belongs to, named after its December.
static func winter(d: Dictionary) -> String:
	return str(int(d.year) - (1 if int(d.month) < 7 else 0))

# How many presents have come by this date; none before December 24 and none after January 6.
static func brought(d: Dictionary) -> int:
	if int(d.month) == 12: return maxi(0, int(d.day) - 23)
	return DAYS.size() if int(d.month) == 1 and int(d.day) <= PUT_AWAY else 0

static func words(day: String) -> String:
	return ("December %d" if day.begins_with("12") else "January %d") % int(day.get_slice("-", 1))

# The weeks in which stars and garlands hang on her porch.
static func season(d: Dictionary) -> bool:
	return int(d.month) == 12 or (int(d.month) == 1 and int(d.day) <= PUT_AWAY)

# Santa's float is out: every December, in the calendar of the game, and in Free Play by the real one as well.
static func december(d: Dictionary, in_game: Dictionary, free: bool) -> bool:
	return int(in_game.month) == 12 or (free and int(d.month) == 12)
