extends RefCounted
# What the neighbors say at the bike valet, one short line at a time. All of them are invented residents (npcs.json).
# Mary is a real person: she has no line in here, only the ones she already had.
#   come   when they hand over the bike            known  the same, once they have met her
#   back   when they return for it                 thanks when it is the right one
const LINES := {
	"june_okafor": {
		"come": "First day off in two weeks. I'm going to go look at a waterfall.",
		"known": "Oh good, it's you. Now I won't worry about the coffee.",
		"back": "I sat by the falls and did nothing. I was very good at it.",
		"thanks": "That's the one. Come by for a biscuit sometime."},
	"grace_holloway": {
		"come": "The falls got my saddle wet. The books are fine. I checked those first.",
		"known": "Oh, lovely, it's you. The falls got my saddle wet, I'm afraid.",
		"back": "I went out for some air and came back with three more books.",
		"thanks": "That's mine. You have a librarian's eye."},
	"elena_rivera": {
		"come": "Two kids, two bikes, one hour of sitting down. That's the plan.",
		"known": "You're here! Then this is going to work. Count them with me. One, two.",
		"back": "Nobody cried and nobody fell in. I'm calling that a perfect day.",
		"thanks": "That's ours. You just saved my afternoon."},
	"ivy_rivera": {
		"back": "It's a swamp rabbit. Real ones can swim."},
	"mateo_rivera": {
		"come": "Mine's the fast one. Don't let it get away.",
		"known": "You get to park my bike. No racing it without me.",
		"back": "I ran down the whole hill! Where's my bike?",
		"thanks": "Yes! That one! Did it miss me?"},
	"benji_tran": {
		"come": "Front tire's going soft. There's a pump right there. I owe you one.",
		"known": "Hey, you! Front tire's soft. You've got the better pumping arm.",
		"back": "I delivered that one on foot. My feet would like a word.",
		"thanks": "Full of air and right on time. Perfect."},
	"nan_whitaker": {
		"come": "Biscuit asked to wait here with you, dear.",
		"known": "Biscuit saw you from the bend. Now there's no moving that dog.",
		"back": "Did Biscuit behave? No, don't tell me.",
		"thanks": "That's the one. Biscuit says thank you, and so do I."},
	"walt_pruitt": {
		"come": "No rush with this one. It's never been in a rush in its life.",
		"known": "There's my friend. Put it wherever the light is good.",
		"back": "I walked out on the bridge and just stood there. Recommended.",
		"thanks": "There we go. You'd have done well in my shop class."},
	"hollis_kemp": {
		"come": "Could you roll it quietly? There's a heron down there.",
		"known": "Oh, it's you. You know how to be quiet. Good.",
		"back": "One heron, forty minutes. Neither of us moved.",
		"thanks": "That's mine. Softly now. Thank you."},
	"sofia_marsh": {
		"come": "I'm going to draw the bridge. The bike would only ask when we're leaving.",
		"known": "You again. Good. I'll draw you in, very small, next to the bridge.",
		"back": "I drew the bridge. It held still the whole time.",
		"thanks": "That's it. I should draw that one next."},
	"odessa_pike": {
		"come": "There's mud on it, sugar. That's honest mud.",
		"known": "Well, hey, sugar. You, I'd trust with my bike and my tomatoes.",
		"back": "I came to look at water and ended up talking about dirt.",
		"thanks": "Still muddy. Good. I'd know that mud anywhere."},
	"ray_mabry": {
		"come": "It's my rest day. I'm told I have to sit down.",
		"known": "Hey, it's my rest day! Don't tell the mountain.",
		"back": "I sat for an hour. Hardest thing I've done all week.",
		"thanks": "There's my ride. My legs say thank you."},
	"mira_castellanos": {
		"come": "It's heavy, it's electric, and it's never once been late.",
		"known": "Oh good, you're here. This one likes you.",
		"back": "I walked. On purpose. It's slower, but you see more.",
		"thanks": "There it is. Best parking spot in town."},
	"hattie_sims": {
		"come": "Mind the flowers on the front, child. They know me.",
		"known": "There you are, child. Mind the flowers. They remember you.",
		"back": "Somebody planted those beds just right. I told them so.",
		"thanks": "That's mine, child. Come and see the garden."},
	"marcus_bell": {
		"come": "Front row, if you've got it. I like to see the field.",
		"known": "My favorite usher! Front row, if you've got it.",
		"back": "My nephew's dog found the river. All of it.",
		"thanks": "Safe at home! That's the one."},
}
const NOT_MINE := "Pretty, but not mine."

static func of(id: String, what: String, met: bool) -> String:
	var row: Dictionary = LINES.get(id, {})
	if what == "come" and met and row.has("known"): return row.known
	return str(row.get(what, ""))
