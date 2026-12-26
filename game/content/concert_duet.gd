extends "res://ui/concert_track.gd"
# One chart and one score. P1 can play every lane as usual, or friends can
# cover lanes on their own pads. Only the pad that started a hold can end it.
const HELPERS = preload("res://content/story_helpers.gd")
var _playing: Dictionary = {}
var _last_seat := {}

func _hint() -> String:
	var buttons := " / ".join(pad_labels)
	if device_style == "keys": buttons = " / ".join(key_labels) + " or " + buttons
	return "Share the lanes · %s · Hold the long notes" % buttons

# Called here or by LocalCoop if it sees the event first. Friends never
# advance the tutorial, leave the show or dismiss the results.
func friend_input(e: InputEventJoypadButton) -> bool:
	for member in life.main.coop.members:
		if e.device != member.device: continue
		if member.get("disconnected", false) or not is_instance_valid(member.rider): return true
		if life.concert_phase != "song" or get_tree().paused: return true
		var slot := pad_slot(e.button_index)
		if slot < 0: return true
		_playing = member
		if e.pressed: strike(slot)
		else: release_lane(slot)
		_playing = {}
		return true
	return false

func _input(e):
	if e is InputEventJoypadButton and friend_input(e):
		get_viewport().set_input_as_handled()
		return
	super._input(e)

func strike(slot: int):
	if held.has(slot): return
	var seat := int(_playing.get("index", 1))
	if life.concert_phase == "song":
		# Both pads hitting the same note is one success, never a combo break.
		var last: Dictionary = _last_seat.get(slot, {})
		if not last.is_empty() and last.seat != seat and absf(clock() - last.time) < PERFECT_WINDOW:
			return
	var before := judged.size()
	super.strike(slot)
	if judged.size() == before: return
	_last_seat[slot] = {"seat": seat, "time": clock()}
	if held.has(slot): held[slot].seat = seat
	feedback = "P%d · %s" % [seat, feedback]

func release_lane(slot: int):
	if not held.has(slot): return
	if clock() < float(held[slot].end) and held[slot].get("seat", 1) != _playing.get("index", 1): return
	super.release_lane(slot)

func award(index: int):
	super.award(index)
	var slot := slot_for(notes[index])
	var seat := int(held.get(slot, {}).get("seat", _playing.get("index", 1)))
	if seat == 1: return
	for member in life.main.coop.members:
		if member.index == seat and is_instance_valid(member.rider):
			HELPERS.credit(life.main, member.rider, life.story_concert, "Note hit")
			return
