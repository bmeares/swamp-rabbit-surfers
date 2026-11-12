extends RefCounted
# Act 1 · Rally the crew (b95, restored from the pre-2.61 round-up; Bennett: "the player just visits the NPCs at their
# locations"). Each friend stays at their own place in town (their npcs.json home, where their resident stands); the
# rider rides to them and stops briefly to invite them. Nobody rides along. VISITS is the suggested order (the shortest
# ride from the site gate: the river first, then up Main Street, Tina last); any order counts.
const VISITS := [
	{"id": "mary_mcgowan", "line": "We're in. I'll set up the bike valet."},
	{"id": "steve_eager", "line": "Count me in. I'll bring my guitar."},
	{"id": "shannon_lavrine", "line": "I'll be there. See you at the site."},
	{"id": "main_st_mike", "line": "I'm in. Pizza for the whole crew."},
	{"id": "tima_belge", "line": "We'll come. The kids want to plant the park."},
]
# The site gate the rally ends at (the "Future home" sign at Falls St and E Camperdown Way).
const HOME := Vector2(164.0, 73.0)
