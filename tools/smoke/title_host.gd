# The title UI fixture uses the real Main/menu/slot code. Only the asynchronous
# world-load handoff is recorded here: the dedicated boot module covers that path
# without destroying world/cutscene coroutines halfway through their awaits.
extends "res://main.gd"

var begin_requests: Array = []

func begin(new_game: bool, joining := false):
	begin_pending = true
	begin_requests.append({"new_game": new_game, "joining": joining, "slot": SAVE})
