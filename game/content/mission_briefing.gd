extends RefCounted
# One set of concrete expectations for the guide, Help and mission board.
# Input phrases come from the same adapter as the rest of the native UI.

static func action(id: String) -> String:
	return load("res://ui/input_prompts.gd").action(id)

static func mode_names(modes: Array) -> String:
	if "walk" in modes and modes.size() > 2: return "on foot or on wheels"
	var labels: Array[String] = []
	for mode in modes:
		labels.append({"walk": "on foot", "ebike": "e-bike", "cargo_bike": "cargo bike"}.get(str(mode), str(mode).replace("_", " ")))
	return " or ".join(labels)

# She is here, but not in the way this part is done.
static func change_hint(allowed: Array) -> String:
	if "walk" in allowed: return "This part is a walk. %s to park your ride." % action("cycle_mode")
	return "This part is a ride. %s for your bike, or hold it to choose." % action("cycle_mode")

static func panel_controls() -> String:
	match load("res://ui/input_prompts.gd").device():
		"touch": return "Tap a choice · Swipe to scroll"
		"pad": return "D-pad to choose · A to select · B to close"
	return "Click a choice · Tab to move · Enter to select"

# b32: where a scheduled neighbor is when they aren't out right now.
static func npc_whereabouts(content, id: String) -> String:
	if content.npcs.has(id): return ""
	var n: Dictionary = content.npc(id)
	var hour := float(content.main.hour)
	var best := {}
	for slot in n.get("schedule", []):
		if content.place(slot.place) == null: continue
		if hour >= float(slot.start_hour) and hour < float(slot.end_hour): return ""  # due here now; the marker shows them
		var wait := fposmod(float(slot.start_hour) - hour, 24.0)
		if best.is_empty() or wait < best.wait: best = {"wait": wait, "slot": slot}
	if best.is_empty(): return ""
	return " %s is away right now; look for them at %s from %d:00. Resting in a hammock or on a bench passes the time." % [n.get("name", id), content._name(best.slot.place), int(best.slot.start_hour)]

static func ride_hint(main: Node, mode: String) -> String:
	var p = main.me()
	if p == null or p.mode == mode: return ""
	var owned: Array = main.save.get("owned", [])
	if mode == "bus": return " Board a Greenlink bus at any stop sign; %s beside the door when it stops." % action("board")
	if mode == "walk": return " %s until you're on foot." % action("cycle_mode")
	if not main.free_play() and mode not in owned and not (mode == "bike" and p.mode == "bike"):
		return " You don't have a %s yet: it's sold in the ride store and unlocked by friends' missions." % mode_names([mode])
	return " Switch to the %s: %s to swap rides, or hold it to choose." % [mode_names([mode]), action("cycle_mode")]

# A mission's words from her neighbor's own mouth: what is said, without the stage directions around it.
static func spoken(text: String) -> String:
	var said: Array[String] = []
	for part in text.split("“").slice(1): said.append(part.get_slice("”", 0).strip_edges())
	var out := " ".join(said)
	return out if out.length() * 2 > text.length() else text.strip_edges()

# b39: tiered places and rewards read at their difficulty (content/difficulty.gd text()).
static func instruction(main: Node, id: String) -> String:
	return load("res://content/difficulty.gd").text(main, _instruction(main, id), [id])

static func _instruction(main: Node, id: String) -> String:
	var content = main.content
	var q: Dictionary = content.data.quests.get(id, {})
	if q.is_empty(): return "Choose a mission, then follow its marker."
	var s: Dictionary = content.st()
	if not s.quests.has(id):
		return "Meet %s at %s. %s to talk and accept the mission." % [content.npc(q.giver).name, content._name(content.npc(q.giver).home), action("use")]
	var sp: Dictionary = content.step(id)
	var qs: Dictionary = s.quests[id]
	match sp.type:
		"community_ride": return content.community_ride.instruction() if is_instance_valid(content.get("community_ride")) else str(sp.get("label", "Prepare the community ride"))
		"trail_network": return content.describe(sp)  # b93: the task's own short objective
		"room_to_grow": return content.describe(sp)  # b93: Tina's chapter beats (content/room_to_grow/)
		"greenville_welcome": return content.describe(sp)  # b93: Shannon's chapter tour (content/greenville_welcome/)
		"district_finale": return content.describe(sp)  # b93: Knox's finale jobs (district/jobs/)
		"deliver":
			if sp.has("say") and content.deliver_target(id) in [sp.from, sp.to]: return str(sp.say[0 if float(qs.get("n", 0.0)) == 0.0 else 1])   # the two halves in words of their own
			if float(qs.get("n", 0.0)) == 0.0:
				return "Pick up the %s at %s." % [sp.item.replace("_", " "), content._name(sp.from)]
			if id == content.FIRST_RIDE.QUEST and content.FIRST_RIDE.pending(content): return content.FIRST_RIDE.instruction(main)  # b93
			var via: String = content.deliver_target(id)  # b39: waypoints first
			if via != sp.to: return "Carry %s past %s on the way to %s. Reach each marker in turn." % [sp.item.replace("_", " "), content._name(via), content._name(sp.to)]
			return "Bring the %s to %s." % [sp.item.replace("_", " "), content._name(sp.to)]
		"photo":
			if sp.has("label"): return "%s %s for the camera." % [str(sp.label).trim_suffix(".") + ".", action("photo")]
			return "At %s, %s to open the camera, then save one postcard." % [content._name(sp.place), action("photo")]
		"talk_to":
			var words := "Talk to %s. %s nearby.%s" if sp.npc == q.giver else "Meet %s. %s nearby to talk.%s"   # whoever sent you is no stranger
			return words % [content.npc(sp.npc).get("name", sp.npc), action("use"), npc_whereabouts(content, sp.npc)]
		"eat_at": return "Eat at %s. Walk up to the counter, %s for the menu and buy anything." % [content._name(sp.business), action("use")]
		"hang_hammock" when content.places.hammock_spots.has(sp.near): return "Rest in the hammock at %s. %s at the hammock sign." % [content._name(sp.near), action("use")]
		"hang_hammock": return "Rest in a hammock near %s. Stand on foot between two trees about 10 to 20 ft apart and %s." % [content._name(sp.near), action("hammock")]
		"fly_through", "land_at": return content.flight.instruction(id)
		"go_to": return str(sp.label) if sp.has("label") else "Reach %s. This step completes on arrival." % content._name(sp.place)
		"service":
			if main.get("world_missions") and main.world_missions.hands.by_hand(sp): return main.world_missions.hands.instruction(id)  # content/handwork/
			if main.get("world_missions") and main.world_missions.stops.stands(id): return main.world_missions.stops.goal(id)  # content/stops/
			var allowed: Array = sp.get("allowed_modes", [sp.get("mode", "walk")])
			if sp.get("activity", "") in ["hop", "tricks"]: return "%s at %s. %s at the marker to start the round." % [sp.label, content._name(sp.place), action("use")]
			if main.me() and main.me().mode not in allowed: return change_hint(allowed)
			return "%s at %s. %s at the marker to begin." % [sp.label, content._name(sp.place), action("use")]
		"concert":
			var DIFF = load("res://content/difficulty.gd")  # b39: the live tier's note goal
			return "%s near Steve%s to perform. Play through the song and reach the note goal shown on the track (%d%% of the notes on %s)." % [action("use"), " at the TD Stage" if id != "q_steve_concert" else " by the TD Stage", roundi(DIFF.concert_pass_ratio(main) * 100.0), DIFF.name(DIFF.level(main))]
		"valet": return main.lifestyle.valet.instruction()  # content/valet/mission.gd
		"ride_mode_distance":
			if sp.has("label"):
				if sp.mode == "bus": return str(sp.label) if content.riding else "Board the Greenlink bus when it stops."
				var other := ride_hint(main, str(sp.mode)).strip_edges()
				return str(sp.label) if other == "" or sp.mode == "trishaw" else other   # Miss Lottie's trishaw is right there
			var remaining := maxf(0.0, float(sp.meters) - float(qs.n))
			var verb: String = {"skates": "Skate", "bus": "Ride the bus", "bike": "Ride your bike"}.get(str(sp.mode), "Travel " + mode_names([sp.mode]))
			return "%s: %s to go.%s" % [verb, preload("res://ui/units.gd").distance(remaining), ride_hint(main, str(sp.mode))]
	return load("res://ui/input_prompts.gd").adapt(content.describe(sp))

static func step_label(main: Node, sp: Dictionary) -> String:
	var content = main.content
	match sp.type:
		"community_ride": return str(sp.get("label", "Prepare the community ride"))
		"service", "concert", "valet", "trail_network", "room_to_grow", "district_finale", "greenville_welcome": return sp.label
		"talk_to": return "Talk to " + content.npc(sp.npc).get("name", sp.npc)
		"photo": return "Save a postcard · " + content._name(sp.place)
		"go_to": return "Visit " + content._name(sp.place)
		"deliver": return "Deliver " + sp.item.replace("_", " ")
	return load("res://ui/input_prompts.gd").adapt(content.describe(sp))

static func activity_goal(sp: Dictionary) -> String:
	match sp.get("activity", ""):
		"timed_route":
			if is_inf(float(sp.time_limit)): return "Ride through all %d gates in order. Take all the time you like." % sp.checkpoints.size()
			return "Ride through all %d gates in order within %d seconds." % [sp.checkpoints.size(), int(sp.time_limit)]
		"batting": return "Swing when the ball gets to the plate."
		"route": return "Visit all %d stops." % sp.checkpoints.size()
		"hop", "tricks": return str(sp.get("brief", sp.get("label", "")))
	return "Complete the task at the marker, then follow the next objective."

static func arena_controls(sp: Dictionary) -> String:
	match sp.get("activity", ""):
		"hop": return "%s to jump. Find all %d %s." % [action("jump"), sp.collect.size(), sp.get("item_name", "items")]
		"tricks": return "Ride up a ramp. In the air, steer to spin. %s or %s for a trick. Two jumps soon after each other count double." % [action("jump").trim_prefix("Press "), action("sprint").trim_prefix("Press ")]
	return ""

static func help(main: Node, id: String) -> String:
	return load("res://content/difficulty.gd").text(main, _help(main, id), [id])

static func _help(main: Node, id: String) -> String:
	var content = main.content
	var q: Dictionary = content.data.quests.get(id, {})
	if q.is_empty(): return "Choose a story from World Missions or meet a neighbor with a mission marker."
	var text := _instruction(main, id)
	var s: Dictionary = content.st()
	if not s.quests.has(id): return text + "\n\n" + q.description
	var sp: Dictionary = content.step(id)
	if main.get("coop") and main.coop.active():
		var together := _local_help(id, sp)
		if together != "": text += "\n\nPlaying together · " + together
	match sp.type:
		"community_ride": text += "\n\nStop briefly beside a gold route board or banner roll to help. During setup, each rider can carry one roll while another prepares the welcome table on the meeting lawn. Stay by the table until its preparation fills; your checked route and the rest area then appear. Each delivered banner raises its own side. You can do every job on your own, in either order.\n\nThere is no countdown. Checked connections, the ready welcome area and delivered banners save immediately. If a carrier disconnects, flies away or fast-travels, their undelivered roll returns to the Spinks approach stands. Returning friends keep credit for their finished work, even if the ride finished while they were away."
		"trail_network": text += "\n\n" + preload("res://content/trail_network_mission.gd").help(str(sp.get("task", "")))
		"room_to_grow": text += "\n\n" + preload("res://content/room_to_grow/rules.gd").help(str(sp.get("task", "")))
		"greenville_welcome": text += "\n\n" + preload("res://content/greenville_welcome/rules.gd").help(str(sp.get("task", "")))
		"district_finale": text += "\n\n" + preload("res://district/jobs/finale.gd").help(str(sp.get("task", ""))) + "\n\nEvery finished job stays finished; nothing fails and there is no timer."
		"deliver": text += "\n\nVisit the pickup first, then the destination. The card changes from ‘Collect’ to ‘Bring’ when the parcel is aboard. You can use an owned ride."
		"photo":
			var save_key := action("photo_save")
			text += "\n\nStand near the marked stop before opening the camera. Frame a view, then %s to save the postcard. Leave the camera to continue the mission." % save_key
			if sp.has("species_any"): text += "\n\nAn actual animal must be in the frame, nearby and unobstructed. The marked observation session is available at any game hour. The camera shows whether the subject is ready; an empty landscape does not complete this step."
		"talk_to": text += "\n\nWalk close enough for the Use prompt. The conversation counts when you open it; your next task then appears on the mission card."
		"go_to": text += "\n\nFollow the gold marker into the destination. There is no extra interaction button for an arrival step."
		"service" when main.get("world_missions") and main.world_missions.stops.stands(id): text += "\n\n" + str(sp.get("brief", ""))
		"service":
			if sp.get("activity", "") not in ["plan", "stencil"]: text += "\n\n" + activity_goal(main.world_missions.tiered(sp) if main.get("world_missions") else sp)  # b39 tiers
			if sp.has("brief"): text += "\n" + sp.brief
			elif sp.has("question"): text += "\n" + sp.question
			if sp.get("activity", "") in ["echo", "layout"]: text += "\n\nYour work is kept when you close the activity. Experimenting and retries have no cost."
			if sp.get("activity", "") in ["hop", "tricks"]: text += "\n\n" + arena_controls(sp) + "\n\nA round lasts only while you play. Leaving the area ends it, and retries are free."
		"concert": text += "\n\nPlay one note at a time as it reaches its matching ring. Each lane has its own color and shape. Keep holding long notes through their tails. Keys: D F J on Easy, D F J K on Medium and Hard (arrow keys work too). Gamepad: X A B on Easy, X A B Y on Medium and Hard (the D-pad works too). Start leaves the concert. Finish the song before the result is counted. You can retry as often as you like; the next step appears after you pass."
		"valet": text += "\n\nCut a ribbon with everybody who rides in. Half of it stays on the saddle, the other half goes along with them. Park the bike anywhere in the rack. When they come back, the ribbon in their hand tells you which bike is theirs.\n\nThere is no clock, and a wrong bike simply goes back to its spot. If you ride away, the bikes will wait for you."
	if sp.has("hint") and not str(sp.hint).is_empty(): text += "\n\nLocal direction: " + load("res://ui/input_prompts.gd").adapt(sp.hint)
	text += about(sp)
	return text

static func _local_help(id: String, sp: Dictionary) -> String:
	match sp.type:
		"deliver" when id == "q_mike_pizza":
			return "After P1 switches to the bike, press X beside P1 to carry the pizza. Press X at Walt's steps to leave the box or ring the bell when P1 is close."
		"trail_network":
			match sp.get("task", ""):
				"listen": return "Split up to hear all five wishes. Each rider's arrow suggests an unheard neighbor. Anyone can visit any gate."
				"trishaw": return "P1 drives. Ride ahead and press X at the bridge and trailhead cones. Your warning protects the passenger's comfort in that zone. A slow entry restores comfort."
				"link": return "Take turns lighting the next dark pair of lamps. Once all the lamps are lit, any rider can finish at the board."
		"concert": return "Pick a lane each or cover for one another after the count-in. Each note scores once. Whoever starts a long note holds it to the end."
		"greenville_welcome": return "P1 leads the tour and takes the photo. After P1 gets on the e-bike, any cyclist can pick up the bags at City Hall or meet the trolley."
		"valet": return "Walk up to a guest and press X to help. Split the jobs at the rack and match the ribbons when you return bikes."
		"room_to_grow" when sp.get("task", "") == "kit_run":
			return "P1 drives the cargo bike. Friends can scoop up fallen kits and press X while going slowly beside a waving family to hand out a flyer."
	return ""

# b32: the step's real Greenville history, with its source, so Help says where, how and why.
static func about(sp: Dictionary) -> String:
	var note: Dictionary = sp.get("lore", {})
	if note.is_empty(): return ""
	return "\n\nAbout this place · %s\n%s\nSource: %s" % [note.get("title", ""), note.text, note.get("source", "")]
