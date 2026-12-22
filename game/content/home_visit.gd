extends Node
# After Mike's chapter the way leads home before it leads to the shop: a letter in the mailbox, then the rocking chair
# on her own porch (content/porch_evening.gd). It is an offer: another chapter, once started, ends it, and nothing is lost.
# Reedy Rides (content/reedy_visit.gd) is due right after it.
const QUEST := "q_mike_pizza"
const KEY := "home_visit"               # save: LETTER, then CHAIR; gone when she has been home
const LETTER := "letter"
const CHAIR := "chair"
const MAIL := "mail_cameron_welcome"    # home_mail.json
const TITLE := "Your cottage"
const REACH := 4.0                      # m around the mailbox: she rolls up on a bike and does not stop on the spot

var content: Node
var porch: Node
var _t := 0.0

func _home() -> Node:
	return content.main.get_node_or_null("Home")

# content.advance, when Mike's chapter is done for the first time.
func begin(quest: String):
	if quest != QUEST: return
	content.st().erase("tomato")        # Mike has it now
	if _home() and not content.main.free_play(): content.st()[KEY] = LETTER

func due() -> bool:
	return content.st().has(KEY) and not content.main.free_play() and _home() != null

func stage() -> String:
	return str(content.st().get(KEY, "")) if due() else ""

func finish():
	content.st().erase(KEY)
	content.commit("")

func _process(dt: float):
	_t += dt
	if _t < 0.5: return
	_t = 0.0
	if not content.st().has(KEY) or content.main.me() == null: return
	for id in content.st().get("quests", {}):
		if content.is_chapter(id):
			content.st().erase(KEY)
			return
	var home := _home()
	if stage() != LETTER: return
	if bool(home.mail().get(MAIL, {}).get("read", false)): content.st()[KEY] = CHAIR   # read indoors, in the catalog
	# "There's a letter in the mailbox" stands on the card already: no second notice about the same letter
	home._toasts = home._toasts.filter(func(t): return str(t[0]) != "Mail at your cottage")

# --- what the guide says (content.story_marks, mission_text, active_mission_summary, victory_entry) --------------------------
func marks() -> Array:
	var home := _home()
	var spot: Vector3 = home.MAILBOX if stage() == LETTER else home.ROCKERS[0].origin
	var at: Vector3 = home.lot_xf * spot
	return [{"xz": Vector2(at.x, at.z), "position": at, "label": "The mailbox" if stage() == LETTER else "Your porch",
		"near_action": "Open the mailbox" if stage() == LETTER else "Sit down for a while"}]

func objective() -> String:
	return "Ride home to Pinckney Street. There's a letter in the mailbox." if stage() == LETTER else "Try the rocking chair on your porch."

func text() -> String:
	return TITLE + "\n" + objective()

func summary() -> Dictionary:
	return {"id": KEY, "title": TITLE, "giver": "", "objective": objective(), "step_text": "After the chapter", "progress": -1.0,
		"progress_label": "", "state": "next", "chapter": 0, "final": false, "gig": false}

# Shown before Mike hands her the key, so it keeps the secret.
func next_line() -> String:
	return "One more thing from Mike"

# --- F -----------------------------------------------------------------------------------------------------------------
func prompt(p: Node3D) -> String:
	if _by_the_mailbox(p): return "F: Check the mailbox"
	return "F: Sit down on your porch" if stage() == CHAIR and porch.near(p) else ""

func use(p: Node3D) -> bool:
	if not due() or p.parked: return false
	if _by_the_mailbox(p):
		if not content.main.cutscenes.active(): content.main.cutscenes.stage("home:letter", _read, _was_read)
		return true
	return stage() == CHAIR and porch.near(p) and porch.play(true)

# While the letter waits, the mailbox comes before the door (home.at_door reaches down the whole front walk on wheels).
func _by_the_mailbox(p: Node3D) -> bool:
	if stage() != LETTER or p == null: return false
	var home := _home()
	if home.inside or not home.on_ground(p) or not home.mail().has(MAIL): return false
	var at: Vector3 = home.lot_xf.affine_inverse() * p.global_position - home.MAILBOX
	return Vector2(at.x, at.z).length() < REACH and absf(at.y) < 2.5

# Cameron's second letter, on the same paper as the first one.
func _read():
	var home := _home()
	var cs: Node = content.main.cutscenes
	var xf: Transform3D = home.lot_xf
	var box: Vector3 = home.MAILBOX
	var p: Node3D = content.main.me()
	if p.mode != "walk": p.mode = "walk"             # the rest of the way is a few steps
	content.main._apply_play(p)
	p.global_position = content.main.ground(_flat(xf * (box + Vector3(-0.85, 0.0, 0.25))))
	var to: Vector3 = xf * box - p.global_position
	p.rotation.y = atan2(-to.x, -to.z)
	p.reset_physics_interpolation()
	cs.look(xf * (box + Vector3(1.7, 1.75, 2.9)), xf * Vector3(0.4, 1.7, 2.0), 50.0)
	await cs.pause(1.3)
	if cs.skipping(): return
	await cs.letter(home.letter_text(home.letter(MAIL)))
	await cs.pause(0.4)

func _was_read(ok: bool):
	if not ok: return
	_home().read_letter(MAIL)
	if content.st().has(KEY): content.st()[KEY] = CHAIR
	content.commit("")

static func _flat(v: Vector3) -> Vector2:
	return Vector2(v.x, v.z)
