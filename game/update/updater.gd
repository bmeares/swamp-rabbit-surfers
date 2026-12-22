extends Node
# This first autoload is the immutable native/content boundary. Bump ABI and ship
# an installer when changing it, autoloads, engine, permissions or native libraries.
# ABI 3 (b40): per-ABI channel file, signed launch banner, kept (not deleted) packs after a failed launch,
# user://updates3/, Windows reads the channel for messages. See docs/CHECKPOINT-b40-abi3.md.
# ABI 7 ships the 4.8 stable engine. Keep slot data in the same user directory.
const ABI := 7
const BASE := "https://swamprabbitsurfers.com/update/"
const DIR := "user://updates7/"
const LEGACY_DIRS := ["user://updates2/", "user://updates3/", "user://updates4/", "user://updates5/", "user://updates6/"]
const ACTIVE := DIR + "active.json"
const TRIAL := DIR + "starting"
const FAILED := DIR + "failed.json"        # a selection that did not reach the title; its pack is kept
const CHANNEL := DIR + "channel.json"      # last signature-verified channel envelope (offline banner)
const DISMISSED := DIR + "dismissed.json"  # banner ids the player dismissed (info / warning)
const MAX_BYTES := 2 * 1024 * 1024 * 1024
const UPDATABLE := ["android", "macos", "linux"]
var bundled := ""
var thin := false
var check_after := 1800.0
var running := ""
var public_key := ""
var notice := ""
var launch_issue := ""   # "", "rollback", "failed", "retry", "incomplete", "load_failed", "incompatible"
var failed_version := ""
var manifest := {}
var envelope := ""
var artifact := {}
var channel := {}        # signature-verified payload of the channel, any schema / ABI (banner source)
var request: HTTPRequest
var phase := ""
var status := "Check for the latest Greenville improvements."
var panel: Control
var layer: CanvasLayer
var status_label: Label
var progress: ProgressBar
var primary: Button
var cancel_button: Button
var checking := false
var ready_to_restart := false
var worker: Thread
var focus_return: Control
var _arrival: Script
var auto_checked := false
var repair_requested := false  # the banner's Repair: the content patcher focuses its Repair button
var banner: Control
var banner_id := ""
var _banner_t := 0.0
var _dismissed := {}
var _session_dismissed := {}
var _retry_tries := 0

func platform_id() -> String:
	return "android" if OS.has_feature("android") else "macos" if OS.has_feature("macos") else "linux" if OS.has_feature("linux") else "windows" if OS.has_feature("windows") else "unsupported"

func updatable() -> bool:
	return platform_id() in UPDATABLE

static func channel_name() -> String:
	return "stable.json" if ABI <= 2 else "stable-abi%d.json" % ABI

func _init():
	process_mode = Node.PROCESS_MODE_ALWAYS
	bundled = str(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	thin = bool(ProjectSettings.get_setting("launcher/download_only", false))
	running = "0.0.0" if thin else bundled
	public_key = FileAccess.get_file_as_string("res://update/public.pem")
	# Source/editor sessions and test runners never mount a user's release update.
	if OS.has_feature("editor") or OS.has_feature("web"): return
	DirAccess.make_dir_recursive_absolute(DIR)
	clean_legacy()
	if FileAccess.file_exists(TRIAL): _failed_launch()
	if "--safe-updates" in OS.get_cmdline_user_args():
		notice = "Safe launch: using the bundled game."
		return
	if not FileAccess.file_exists(ACTIVE):
		clean_packs()
		_check_failed()
		return
	var verified := verify_envelope(FileAccess.get_file_as_string(ACTIVE))
	var item: Dictionary = verified.get("platforms", {}).get(platform_id(), {})
	if not compatible(verified) or not valid_artifact(item):
		notice = "An incompatible update was skipped. Using the bundled game."
		launch_issue = "incompatible"
		return
	if not thin and version_number(str(verified.version)) <= version_number(bundled):
		DirAccess.remove_absolute(ACTIVE)
		clean_packs()
		_check_failed()
		return
	var path := pack_path(item)
	if not file_matches(path, item):
		notice = "The downloaded update is incomplete. Using the bundled game."
		launch_issue = "incomplete"
		return
	# Keep the previous verified pack for offline recovery, and a failed one for "Try again".
	clean_packs(path)
	var flag := FileAccess.open(TRIAL, FileAccess.WRITE)
	if flag == null: return
	flag.store_string(JSON.stringify({"version": str(verified.version), "sha256": str(item.sha256), "tries": _retry_tries + 1}))
	flag.close()
	if not ProjectSettings.load_resource_pack(path, true):
		DirAccess.remove_absolute(TRIAL)
		notice = "The update could not load. Using the bundled game."
		launch_issue = "load_failed"
		return
	running = str(verified.version)
	ProjectSettings.set_setting("application/config/version", running)
	_check_failed()

# The last launch mounted a pack but never reached the title (crash, or the OS closed the app during the long first
# world build). ABI 2 deleted that pack silently; ABI 3 keeps it and says so on the launch banner.
func _failed_launch():
	var raw := FileAccess.get_file_as_string(TRIAL)
	DirAccess.remove_absolute(TRIAL)
	if not FileAccess.file_exists(ACTIVE): return
	var trial = JSON.parse_string(raw)
	var tries := int(trial.get("tries", 1)) if trial is Dictionary else 1
	failed_version = str(trial.get("version", "")) if trial is Dictionary else raw.strip_edges()
	if FileAccess.file_exists(DIR + "previous.json"):
		DirAccess.remove_absolute(FAILED)
		DirAccess.rename_absolute(ACTIVE, FAILED)
		DirAccess.copy_absolute(DIR + "previous.json", ACTIVE)
		launch_issue = "rollback"
		notice = "Version %s did not reach the title screen last time. Using the previous game data for now; the new data is kept." % failed_version
	elif tries < 2:
		_retry_tries = tries  # nothing older to fall back to (first download): try the same verified pack once more
		launch_issue = "retry"
		notice = "The last launch did not reach the title screen. Trying again."
	else:
		DirAccess.remove_absolute(FAILED)
		DirAccess.rename_absolute(ACTIVE, FAILED)
		launch_issue = "failed"
		notice = "Version %s did not reach the title screen twice. It is kept; try it again or repair the game data." % failed_version

# A kept failed selection that the running game has already passed is obsolete.
func _check_failed():
	if not FileAccess.file_exists(FAILED): return
	var data := verify_envelope(FileAccess.get_file_as_string(FAILED))
	if data.is_empty() or (running != "0.0.0" and version_number(str(data.version)) <= version_number(running)):
		DirAccess.remove_absolute(FAILED)
		failed_version = ""
		return
	failed_version = str(data.version)

func clean_legacy():
	for legacy in LEGACY_DIRS:
		if not DirAccess.dir_exists_absolute(legacy): continue
		for name in DirAccess.get_files_at(legacy):
			if (name.get_basename().length() == 64 and name.get_extension() in ["pck", "zip"]) or name in ["active.json", "active.json.tmp", "previous.json", "starting", "download.part", "patch.part", "repair_caches"]:
				DirAccess.remove_absolute(legacy + name)
		DirAccess.remove_absolute(legacy)  # only succeeds when empty

func _selection_path(file: String) -> String:
	if not FileAccess.file_exists(file): return ""
	var item: Dictionary = verify_envelope(FileAccess.get_file_as_string(file)).get("platforms", {}).get(platform_id(), {})
	return pack_path(item) if valid_artifact(item) else ""

func clean_packs(keep := ""):
	var kept := [keep, _selection_path(DIR + "previous.json"), _selection_path(FAILED), _selection_path(ACTIVE)]
	# Only our content-addressed update files; never touch save slots or caches.
	for name in DirAccess.get_files_at(DIR):
		if name.get_basename().length() == 64 and name.get_extension() in ["pck", "zip"] and not (DIR + name) in kept:
			DirAccess.remove_absolute(DIR + name)

func title_ready():
	mark_healthy()
	if not auto_checked and not OS.has_feature("editor") and not OS.has_feature("web") and DisplayServer.get_name() != "headless":
		auto_checked = true
		check_now.call_deferred()

func mark_healthy():
	if not OS.has_feature("editor"): DirAccess.remove_absolute(TRIAL)

static func version_number(value: String) -> int:
	var parts := value.split(".")
	if parts.size() != 3: return -1
	for p in parts:
		if not p.is_valid_int() or int(p) < 0 or int(p) >= 1000: return -1
	return int(parts[0]) * 1000000 + int(parts[1]) * 1000 + int(parts[2])

# Signature only: any schema, ABI or engine. The banner reads messages from here, so a release this client cannot use
# can still tell it what to do.
func verified_payload(raw: String) -> Dictionary:
	if raw.length() > 131072: return {}
	var outer = JSON.parse_string(raw)
	if not outer is Dictionary or not outer.get("payload") is String or not outer.get("signature") is String: return {}
	var key := CryptoKey.new()
	if key.load_from_string(public_key, true) != OK: return {}
	var payload: String = outer.payload
	if not Crypto.new().verify(HashingContext.HASH_SHA256, payload.sha256_buffer(), Marshalls.base64_to_raw(outer.signature), key): return {}
	var data = JSON.parse_string(payload)
	return data if data is Dictionary else {}

func verify_envelope(raw: String) -> Dictionary:
	var data := verified_payload(raw)
	if data.get("schema") != 1 or version_number(str(data.get("version", ""))) < 0: return {}
	if not data.get("platforms") is Dictionary: return {}
	return data

func compatible(data: Dictionary) -> bool:
	return not data.is_empty() and data.get("abi") == ABI and data.get("engine") == Engine.get_version_info().string

func valid_artifact(item: Dictionary) -> bool:
	var digest := str(item.get("sha256", ""))
	if digest.length() != 64: return false
	for c in digest:
		if not c in "0123456789abcdef": return false
	var url := str(item.get("url", ""))
	return url.begins_with(BASE + "releases/") and not ".." in url and (url.ends_with(".pck") or url.ends_with(".zip")) and int(item.get("bytes", 0)) > 0 and int(item.get("bytes", 0)) <= MAX_BYTES

func pack_path(item: Dictionary) -> String:
	return DIR + str(item.sha256) + (".zip" if str(item.url).ends_with(".zip") else ".pck")

static func file_matches(path: String, item: Dictionary) -> bool:
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null: return false
	var size := f.get_length()
	f.close()
	return size == int(item.get("bytes", -1)) and FileAccess.get_sha256(path) == str(item.get("sha256", ""))

func _ready():
	request = HTTPRequest.new()
	request.use_threads = true
	request.max_redirects = 0
	add_child(request)
	request.request_completed.connect(_completed)
	if FileAccess.file_exists(CHANNEL): channel = verified_payload(FileAccess.get_file_as_string(CHANNEL))
	var d = JSON.parse_string(FileAccess.get_file_as_string(DISMISSED)) if FileAccess.file_exists(DISMISSED) else null
	_dismissed = d if d is Dictionary else {}

func check_now():
	if checking: return
	if OS.has_feature("web"):
		status = "This edition updates through its download page."
		refresh()
		return
	check_after = 1800.0
	phase = "manifest"
	checking = true
	manifest = {}
	status = "Checking for updates…"
	request.download_file = ""
	request.body_size_limit = 131072
	request.timeout = 8
	var error := request.request(BASE + channel_name(), ["Cache-Control: no-cache"])
	if error != OK: fail("Cannot start the update check. Try again later.")
	refresh()

func fail(message: String):
	checking = false
	phase = ""
	status = message
	DirAccess.remove_absolute(DIR + "download.part")
	refresh()

func _completed(result: int, code: int, _headers: PackedStringArray, body: PackedByteArray):
	if result != HTTPRequest.RESULT_SUCCESS or code != 200:
		fail("Download service unavailable (HTTP %d). Check your connection and try again." % code if running == "0.0.0" else "Update service unavailable. Your installed game is ready to play offline.")
		return
	if phase == "manifest":
		envelope = body.get_string_from_utf8()
		var signed := _channel_seen(envelope)
		manifest = verify_envelope(envelope)
		checking = false
		phase = ""
		if not updatable():
			var newer: bool = version_number(str(channel.get("version", ""))) > version_number(bundled)
			status = "This edition updates through its download page." + ("\nVersion %s is out at swamprabbitsurfers.com." % channel.version if newer else "")
			manifest = {}
			refresh()
			return
		if manifest.is_empty():
			if not signed: fail("The update signature could not be verified. Nothing was changed."); return
			status = "This release needs a newer app. Download the installer at swamprabbitsurfers.com."
		elif not compatible(manifest):
			status = "This release needs a newer app. Download the installer at swamprabbitsurfers.com."
			manifest = {}
		elif version_number(str(manifest.version)) <= version_number(running):
			status = "You're up to date — version %s." % running
			manifest = {}
		else:
			artifact = manifest.platforms.get(platform_id(), {})
			if not valid_artifact(artifact): fail("No compatible download is available for this device."); manifest = {}; return
			status = "Version %s is available · %.0f MB\n%s\nApplies when you reopen the game. Your game slots are preserved." % [manifest.version, float(artifact.bytes) / 1048576.0, str(manifest.get("notes", ""))]
		refresh()
	elif phase == "download":
		phase = "verify"
		status = "Verifying download…"
		worker = Thread.new()
		worker.start(func(): return file_matches(DIR + "download.part", artifact))
		refresh()

func _channel_seen(raw: String) -> bool:
	var data := verified_payload(raw)
	if data.is_empty(): return false
	channel = data
	var f := FileAccess.open(CHANNEL + ".tmp", FileAccess.WRITE)
	if f == null: return true
	f.store_string(raw)
	f.close()
	DirAccess.rename_absolute(CHANNEL + ".tmp", CHANNEL)
	return true

func download():
	if checking or manifest.is_empty(): return
	DirAccess.make_dir_recursive_absolute(DIR)
	var directory := DirAccess.open(DIR)
	if directory == null: fail("Cannot create the update folder."); return
	if directory.get_space_left() < int(artifact.bytes) + 64 * 1048576:
		fail("Not enough free storage. Free %.0f MB, then try again." % (float(artifact.bytes) / 1048576.0 + 64)); return
	request.download_file = DIR + "download.part"
	request.body_size_limit = int(artifact.bytes)
	request.timeout = 1800
	phase = "download"
	checking = true
	status = "Downloading version %s…" % manifest.version
	if request.request(str(artifact.url)) != OK: fail("Cannot start the download. Try again later.")
	refresh()

func finish_download():
	var ok: bool = worker.wait_to_finish()
	worker = null
	if not ok: fail("Download verification failed. Your installed game was not changed."); return
	var path := pack_path(artifact)
	if DirAccess.rename_absolute(DIR + "download.part", path) != OK:
		fail("Could not save the update. Check available storage."); return
	var f := FileAccess.open(ACTIVE + ".tmp", FileAccess.WRITE)
	if f == null: fail("Could not save the update selection."); return
	f.store_string(envelope)
	f.flush()
	var write_error := f.get_error()
	f.close()
	if write_error != OK:
		fail("Could not save the update selection. Check available storage."); return
	if FileAccess.file_exists(ACTIVE):
		DirAccess.copy_absolute(ACTIVE, DIR + "previous.json")
	if DirAccess.rename_absolute(ACTIVE + ".tmp", ACTIVE) != OK:
		fail("Could not activate the update. Your installed game was not changed."); return
	DirAccess.remove_absolute(FAILED)  # a newer verified selection supersedes the failed one
	failed_version = ""
	checking = false
	phase = ""
	ready_to_restart = true
	status = "Version %s is ready. Close and reopen Greenville to apply it. Your game slots are saved as usual." % manifest.version
	refresh()

func cancel_download():
	if phase == "verify": return
	request.cancel_request()
	fail("Update canceled. Your installed game was not changed.")

func restore_bundled():
	if checking: return
	if thin:
		if not FileAccess.file_exists(DIR + "previous.json"):
			status = "No previous download is available. Your installed data is unchanged."
			refresh()
			return
		DirAccess.copy_absolute(DIR + "previous.json", ACTIVE)
	else: DirAccess.remove_absolute(ACTIVE)
	DirAccess.remove_absolute(TRIAL)
	DirAccess.remove_absolute(FAILED)
	failed_version = ""
	ready_to_restart = false
	manifest = {}
	status = "Recovery selected. Close and reopen the game. Your slots are preserved."
	refresh()

# The banner's "Try again": select the kept pack that did not reach the title.
func retry_failed():
	if checking or not FileAccess.file_exists(FAILED): return
	if FileAccess.file_exists(ACTIVE): DirAccess.copy_absolute(ACTIVE, DIR + "previous.json")
	DirAccess.remove_absolute(ACTIVE)
	if DirAccess.rename_absolute(FAILED, ACTIVE) != OK: return
	ready_to_restart = true
	status = "Version %s is selected again. Close and reopen Greenville to try it. Your slots are preserved." % failed_version
	failed_version = ""
	refresh()

# The banner's "Repair": open the update screen; the content patcher puts focus on its Repair button.
func request_repair():
	repair_requested = true
	var m := get_node_or_null("/root/Main")
	var menus = m.get("menus") if m else null
	if is_instance_valid(panel): refresh()
	elif menus != null and is_instance_valid(menus) and menus.has_method("open_updates"): menus.open_updates()
	else: open_menu(Theme.new(), 1.0)
	if running == "0.0.0" and manifest.is_empty(): check_now()

func open_menu(theme: Theme, dp := 1.0):
	if is_instance_valid(panel): return
	focus_return = get_viewport().gui_get_focus_owner()
	layer = CanvasLayer.new()
	layer.layer = 60
	add_child(layer)
	panel = Control.new()
	panel.name = "Updates"
	panel.theme = theme
	panel.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(panel)
	# b93 UI polish: the same dimmed veil + centred themed panel as the title's other dialogs (was a full-screen sheet
	# with the heading in the corner and the buttons stretched across the bottom edge).
	var shade := ColorRect.new()
	shade.color = Color(0.07, 0.045, 0.03, 0.82) if running != "0.0.0" else Color(0.025, 0.035, 0.03, 0.96)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_child(shade)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_child(center)
	var card := PanelContainer.new()
	card.name = "Card"
	var view := get_viewport().get_visible_rect().size
	card.custom_minimum_size.x = minf(view.x - 32 * dp, 600 * dp)
	center.add_child(card)
	var column := VBoxContainer.new()
	column.name = "Column"
	column.add_theme_constant_override("separation", int(10 * dp))
	card.add_child(column)
	var heading := Label.new()
	heading.theme_type_variation = "Heading"
	heading.text = "Download Greenville" if running == "0.0.0" else "Game updates · %s" % running
	if not theme.has_font_size("font_size", "Heading"): heading.add_theme_font_size_override("font_size", int(26 * dp))
	column.add_child(heading)
	status_label = Label.new()
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.custom_minimum_size.y = 48 * dp
	column.add_child(status_label)
	progress = ProgressBar.new()
	progress.custom_minimum_size.y = 22
	column.add_child(progress)
	primary = Button.new()
	primary.custom_minimum_size.y = 48 * dp
	primary.pressed.connect(func(): download() if not manifest.is_empty() and not ready_to_restart else check_now())
	column.add_child(primary)
	cancel_button = Button.new()
	cancel_button.text = "Cancel download"
	cancel_button.custom_minimum_size.y = 48 * dp
	cancel_button.pressed.connect(cancel_download)
	column.add_child(cancel_button)
	var restore := Button.new()
	restore.text = "Restore previous download" if thin else "Restore bundled game"
	restore.visible = running != "0.0.0"
	restore.custom_minimum_size.y = 48 * dp
	restore.pressed.connect(restore_bundled)
	column.add_child(restore)
	var close := Button.new()
	close.text = "Close app · reopen after download" if running == "0.0.0" else "Back"
	close.custom_minimum_size.y = 48 * dp
	close.pressed.connect(func(): get_tree().quit() if running == "0.0.0" else close_menu())
	column.add_child(close)
	if running=="0.0.0" and ResourceLoader.exists("res://launcher/first_ride.gd"):
		_arrival=load("res://launcher/first_ride.gd")
		_arrival.setup(self,shade,card,heading,close)
	refresh()
	if primary.visible and not primary.disabled: primary.grab_focus()
	_place_banner()
	var cui := get_node_or_null("/root/ControllerUI")
	if cui and cui.has_method("focus_screen"): cui.focus_screen(panel)

func close_menu():
	if running == "0.0.0": return
	if is_instance_valid(layer): layer.queue_free()
	panel = null
	if is_instance_valid(focus_return) and focus_return.is_visible_in_tree(): focus_return.grab_focus()

func refresh():
	if not is_instance_valid(panel): return
	status_label.text = (notice + "\n\n" if notice != "" else "") + status
	primary.text = "Ready — reopen game to apply" if ready_to_restart else "Download update" if not manifest.is_empty() else "Check for updates"
	primary.disabled = checking or ready_to_restart
	cancel_button.visible = checking and phase != "verify"
	progress.visible = checking
	if _arrival: _arrival.refresh(self)
	var cui := get_node_or_null("/root/ControllerUI")
	if cui and cui.has_method("focus_screen"): cui.focus_screen(panel)

func _process(_dt):
	check_after -= _dt
	if check_after <= 0 and not checking and not ready_to_restart and running != "0.0.0" and not OS.has_feature("editor"):
		check_now()
	if worker != null and not worker.is_alive(): finish_download()
	if is_instance_valid(panel) and phase == "download":
		progress.value = 100.0 * request.get_downloaded_bytes() / maxf(1.0, float(artifact.bytes))
		if _arrival:
			var mark := "Downloading Greenville · %d%%" % floori(progress.value)
			if status_label.text != mark: status_label.text = mark
	_banner_t -= _dt
	if _banner_t <= 0.0:
		_banner_t = 0.25
		_place_banner()

func _input(event):
	if is_instance_valid(panel) and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		close_menu()
		get_viewport().set_input_as_handled()

func _exit_tree():
	if worker != null: worker.wait_to_finish()

# --- launch banner ---------------------------------------------------------------------------------------------
# One line of news on the title / launcher screen: a signed channel message, "this needs a fresh install" when a newer
# installer ABI exists, or a launch that did not reach the title. Never blocks or pauses; Dismiss / link / Repair are
# ordinary buttons (pad and keyboard reach them through the screen's focus cycle, touch taps them).

func _safe_url(value) -> String:
	var url := str(value) if value is String else ""
	return url if url.begins_with("https://") and url.length() < 512 and not " " in url and not "\n" in url else ""

func message_spec() -> Dictionary:
	var m = channel.get("message")
	if not m is Dictionary: return {}
	var text := str(m.get("text", "")).strip_edges().left(400)
	if text == "": return {}
	if m.get("abis") is Array and not m.abis.any(func(a): return (a is int or a is float) and int(a) == ABI): return {}
	if m.get("platforms") is Array and not platform_id() in m.platforms: return {}
	var v := version_number(running)
	if m.has("min_version") and v < version_number(str(m.min_version)): return {}
	if m.has("max_version") and v > version_number(str(m.max_version)): return {}
	var url := _safe_url(m.urls.get(platform_id())) if m.get("urls") is Dictionary else ""
	if url == "": url = _safe_url(m.get("url"))
	var sev := str(m.get("severity", "info"))
	return {"id": "msg:" + str(m.get("id", text.sha256_text().left(16))).left(64), "text": text, "url": url,
		"severity": sev if sev in ["info", "warning", "critical"] else "info", "link": str(m.get("link_label", "Download")).left(32)}

func installer_spec() -> Dictionary:
	var newest := int(channel.get("installer_abi", 0)) if (channel.get("installer_abi") is int or channel.get("installer_abi") is float) else 0
	var own := int(channel.get("abi", ABI)) if (channel.get("abi") is int or channel.get("abi") is float) else ABI
	newest = maxi(newest, own)
	var url := ""
	if channel.get("installers") is Dictionary: url = _safe_url(channel.installers.get(platform_id()))
	if newest > ABI:
		return {"id": "installer-abi-%d" % newest, "severity": "critical", "url": url if url != "" else BASE, "link": "Download",
			"text": "A new version of Swamp Rabbit Surfers needs a fresh install. Download it and install it over this one (your slots are kept), then open it."}
	if not updatable() and platform_id() != "unsupported" and version_number(str(channel.get("version", ""))) > version_number(bundled):
		return {"id": "release-" + str(channel.version), "severity": "info", "url": url if url != "" else BASE, "link": "Download",
			"text": "Swamp Rabbit Surfers %s is out. This edition updates through its download page." % channel.version}
	return {}

func launch_spec() -> Dictionary:
	if failed_version != "" and FileAccess.file_exists(FAILED) and not ready_to_restart:
		var now := "the previous game data" if running == "0.0.0" else "version %s" % running
		return {"id": "launch:" + failed_version + ":" + launch_issue, "severity": "warning", "retry": true, "repair": running != "0.0.0",
			"text": "Version %s did not reach the title screen last time (closing the app during the first world build can do this). It is kept, and you are on %s for now." % [failed_version, now]}
	if launch_issue in ["incomplete", "load_failed"] and running != "0.0.0" and not ready_to_restart:
		return {"id": "launch:" + launch_issue, "severity": "warning", "repair": true,
			"text": "Your downloaded game data did not pass its check at launch, so the installed game is running. Repair downloads a fresh verified copy; your slots are kept."}
	return {}

func banner_specs() -> Array:
	var out := []
	for spec in [launch_spec(), message_spec()]:
		if not spec.is_empty(): out.append(spec)
	if message_spec().is_empty():
		var inst := installer_spec()
		if not inst.is_empty(): out.append(inst)
	return out.filter(func(s): return not _dismissed.has(s.id) and not _session_dismissed.has(s.id))

func dismiss_banner(id: String):
	_session_dismissed[id] = true
	var spec: Dictionary = {}
	for s in [launch_spec(), message_spec(), installer_spec()]:
		if not s.is_empty() and s.id == id: spec = s
	if spec.get("severity", "info") != "critical":
		_dismissed[id] = true
		var f := FileAccess.open(DISMISSED, FileAccess.WRITE)
		if f: f.store_string(JSON.stringify(_dismissed)); f.close()
	var owner := get_viewport().gui_get_focus_owner()
	var had_focus: bool = owner != null and is_instance_valid(banner) and banner.is_ancestor_of(owner)
	_drop_banner()
	_place_banner()
	if had_focus and is_instance_valid(banner):
		var first: Control = banner.find_child("Link", true, false)
		if first == null: first = banner.find_child("Dismiss", true, false)
		if first: first.grab_focus()

func _drop_banner():
	if is_instance_valid(banner):
		banner.get_parent().remove_child(banner)
		banner.queue_free()
	banner = null
	banner_id = ""

# The title Control when it is on screen (the title is content: found by path, no class references).
func _title_host() -> Control:
	var m := get_node_or_null("/root/Main")
	var menus = m.get("menus") if m else null
	if menus == null or not is_instance_valid(menus): return null
	var title = menus.get("title_ui")
	return title if title is Control and is_instance_valid(title) and title.is_visible_in_tree() and not title.is_queued_for_deletion() else null

func _place_banner():
	var specs := banner_specs()
	var host: Control = null
	if is_instance_valid(panel) and is_instance_valid(primary): host = primary.get_parent()
	elif running == "0.0.0" and not OS.has_feature("editor"): host = null  # launcher before its panel opens
	else: host = _title_host()
	if specs.is_empty() or host == null:
		_drop_banner()
		return
	var spec: Dictionary = specs[0]
	if is_instance_valid(banner) and banner_id == spec.id and banner.get_parent() == host: return
	_drop_banner()
	banner = _build_banner(spec, host is VBoxContainer)
	banner_id = spec.id
	host.add_child(banner)
	if host is VBoxContainer: host.move_child(banner, 1)  # under the panel heading
	var cui := get_node_or_null("/root/ControllerUI")
	if is_instance_valid(panel) and cui and cui.has_method("focus_screen"): cui.focus_screen(panel)

func _build_banner(spec: Dictionary, in_column: bool) -> Control:
	var accent: Color = {"info": Color("ffdf9e"), "warning": Color(0.96, 0.76, 0.38), "critical": Color(0.94, 0.5, 0.36)}.get(spec.severity, Color(0.56, 0.78, 0.66))
	var box := PanelContainer.new()
	box.name = "LaunchBanner"
	box.set_meta("banner_id", spec.id)
	box.mouse_filter = Control.MOUSE_FILTER_STOP
	var sb := StyleBoxFlat.new()
	sb.bg_color = Color("3b281ef9")
	sb.border_color = accent
	sb.border_width_left = 5
	sb.set_corner_radius_all(10)
	sb.content_margin_left = 16; sb.content_margin_right = 12; sb.content_margin_top = 10; sb.content_margin_bottom = 10
	box.add_theme_stylebox_override("panel", sb)
	var touch := DisplayServer.is_touchscreen_available()
	var view := get_viewport().get_visible_rect().size if get_viewport() else Vector2(1280, 720)
	if not in_column:
		var w := clampf(view.x * 0.5, 340.0, 640.0)
		if view.x < 1000.0:  # narrow / portrait: full width along the bottom, clear of the title column
			box.anchor_left = 0.0; box.anchor_right = 1.0; box.anchor_top = 1.0; box.anchor_bottom = 1.0
			box.offset_left = 12; box.offset_right = -12; box.offset_bottom = -12
			box.grow_vertical = Control.GROW_DIRECTION_BEGIN
		else:
			box.anchor_left = 1.0; box.anchor_right = 1.0
			box.offset_right = -24; box.offset_left = -24 - w; box.offset_top = 20
			box.grow_horizontal = Control.GROW_DIRECTION_BEGIN
			box.custom_minimum_size.x = w
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	box.add_child(col)
	var text := Label.new()
	text.name = "Text"
	text.text = spec.text
	text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	text.custom_minimum_size.x = 200
	text.add_theme_color_override("font_color", Color(1.0, 0.95, 0.85))
	col.add_child(text)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_END
	row.add_theme_constant_override("separation", 8)
	col.add_child(row)
	var url := str(spec.get("url", ""))
	if url != "":
		row.add_child(_banner_button("Link", str(spec.get("link", "Download")), touch, func(): OS.shell_open(url)))
	if spec.get("retry", false):
		row.add_child(_banner_button("Retry", "Try %s again" % failed_version, touch, retry_failed))
	if spec.get("repair", false):
		row.add_child(_banner_button("Repair", "Repair game data", touch, request_repair))
	row.add_child(_banner_button("Dismiss", "Dismiss", touch, dismiss_banner.bind(str(spec.id))))
	return box

func _banner_button(node_name: String, label: String, touch: bool, action: Callable) -> Button:
	var b := Button.new()
	b.name = node_name
	b.text = label
	b.custom_minimum_size = Vector2(96, 48 if touch else 36)
	b.focus_mode = Control.FOCUS_ALL
	b.pressed.connect(action)
	return b
