extends Node
# This first autoload is the immutable native/content boundary. Bump ABI and ship
# an installer when changing it, autoloads, engine, permissions or native libraries.
const ABI := 2
const BASE := "https://bmeares.com/greenville/update/"
const DIR := "user://updates2/"
const ACTIVE := DIR + "active.json"
const TRIAL := DIR + "starting"
const MAX_BYTES := 2 * 1024 * 1024 * 1024
var bundled := ""
var thin := false
var check_after := 1800.0
var running := ""
var public_key := ""
var notice := ""
var manifest := {}
var envelope := ""
var artifact := {}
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
var auto_checked := false

func platform_id() -> String:
	return "android" if OS.has_feature("android") else "macos" if OS.has_feature("macos") else "linux" if OS.has_feature("linux") else "unsupported"

func _init():
	process_mode = Node.PROCESS_MODE_ALWAYS
	bundled = str(ProjectSettings.get_setting("application/config/version", "0.0.0"))
	thin = bool(ProjectSettings.get_setting("launcher/download_only", false))
	running = "0.0.0" if thin else bundled
	public_key = FileAccess.get_file_as_string("res://update/public.pem")
	# Source/editor sessions and test runners never mount a user's release update.
	if OS.has_feature("editor") or OS.has_feature("web"): return
	DirAccess.make_dir_recursive_absolute(DIR)
	if FileAccess.file_exists(TRIAL):
		DirAccess.remove_absolute(ACTIVE)
		if FileAccess.file_exists(DIR + "previous.json"):
			DirAccess.rename_absolute(DIR + "previous.json", ACTIVE)
		DirAccess.remove_absolute(TRIAL)
		notice = "The last update did not reach the title screen. Returning to the previous data download; your saves are preserved."
	if "--safe-updates" in OS.get_cmdline_user_args():
		notice = "Safe launch: using the bundled game."
		return
	if not FileAccess.file_exists(ACTIVE):
		clean_packs()
		return
	var verified := verify_envelope(FileAccess.get_file_as_string(ACTIVE))
	var item: Dictionary = verified.get("platforms", {}).get(platform_id(), {})
	if not compatible(verified) or not valid_artifact(item):
		notice = "An incompatible update was skipped. Using the bundled game."
		return
	if not thin and version_number(str(verified.version)) <= version_number(bundled):
		DirAccess.remove_absolute(ACTIVE)
		clean_packs()
		return
	var path := pack_path(item)
	if not file_matches(path, item):
		notice = "The downloaded update is incomplete. Using the bundled game."
		return
	# Keep the previous verified pack for offline recovery.
	clean_packs(path)
	var flag := FileAccess.open(TRIAL, FileAccess.WRITE)
	if flag == null: return
	flag.store_string(str(verified.version))
	flag.close()
	if not ProjectSettings.load_resource_pack(path, true):
		DirAccess.remove_absolute(TRIAL)
		notice = "The update could not load. Using the bundled game."
		return
	running = str(verified.version)
	ProjectSettings.set_setting("application/config/version", running)

func clean_packs(keep := ""):
	var previous := verify_envelope(FileAccess.get_file_as_string(DIR + "previous.json")) if FileAccess.file_exists(DIR + "previous.json") else {}
	var old_item: Dictionary = previous.get("platforms", {}).get(platform_id(), {})
	var old_path := pack_path(old_item) if valid_artifact(old_item) else ""
	# Only our content-addressed update files; never touch save slots or caches.
	for name in DirAccess.get_files_at(DIR):
		if name.get_basename().length() == 64 and name.get_extension() in ["pck", "zip"] and DIR + name != keep and DIR + name != old_path:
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

func verify_envelope(raw: String) -> Dictionary:
	if raw.length() > 131072: return {}
	var outer = JSON.parse_string(raw)
	if not outer is Dictionary or not outer.get("payload") is String or not outer.get("signature") is String: return {}
	var key := CryptoKey.new()
	if key.load_from_string(public_key, true) != OK: return {}
	var payload: String = outer.payload
	if not Crypto.new().verify(HashingContext.HASH_SHA256, payload.sha256_buffer(), Marshalls.base64_to_raw(outer.signature), key): return {}
	var data = JSON.parse_string(payload)
	if not data is Dictionary or data.get("schema") != 1 or version_number(str(data.get("version", ""))) < 0: return {}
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

func check_now():
	if checking: return
	if platform_id() == "unsupported" or OS.has_feature("web"):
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
	var error := request.request(BASE + "stable.json", ["Cache-Control: no-cache"])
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
		manifest = verify_envelope(envelope)
		checking = false
		phase = ""
		if manifest.is_empty(): fail("The update signature could not be verified. Nothing was changed."); return
		if not compatible(manifest):
			status = "This release needs a newer app. Download the installer at bmeares.com/greenville/update."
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
	ready_to_restart = false
	manifest = {}
	status = "Recovery selected. Close and reopen the game. Your slots are preserved."
	refresh()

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
	var shade := ColorRect.new()
	shade.color = Color(0.025, 0.035, 0.03, 0.96)
	shade.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	panel.add_child(shade)
	var margin := MarginContainer.new()
	margin.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	for side in ["left", "right", "top", "bottom"]: margin.add_theme_constant_override("margin_" + side, int(16 * dp))
	panel.add_child(margin)
	var column := VBoxContainer.new()
	column.add_theme_constant_override("separation", int(8 * dp))
	margin.add_child(column)
	var heading := Label.new()
	heading.text = "Download Greenville" if running == "0.0.0" else "Game updates · %s" % running
	heading.add_theme_font_size_override("font_size", int(26 * dp))
	column.add_child(heading)
	status_label = Label.new()
	status_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	status_label.size_flags_vertical = Control.SIZE_EXPAND_FILL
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
	close.text = "Close app · reopen after download" if running == "0.0.0" else "Back to game"
	close.custom_minimum_size.y = 48 * dp
	close.pressed.connect(func(): get_tree().quit() if running == "0.0.0" else close_menu())
	column.add_child(close)
	refresh()
	primary.grab_focus()
	if get_node("/root/ControllerUI").has_method("focus_screen"): get_node("/root/ControllerUI").focus_screen(panel)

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
	if get_node("/root/ControllerUI").has_method("focus_screen"): get_node("/root/ControllerUI").focus_screen(panel)

func _process(_dt):
	check_after -= _dt
	if check_after <= 0 and not checking and not ready_to_restart and running != "0.0.0" and not OS.has_feature("editor"):
		check_now()
	if worker != null and not worker.is_alive(): finish_download()
	if is_instance_valid(panel) and phase == "download":
		progress.value = 100.0 * request.get_downloaded_bytes() / maxf(1.0, float(artifact.bytes))

func _input(event):
	if is_instance_valid(panel) and (event.is_action_pressed("ui_cancel") or event.is_action_pressed("pause")):
		close_menu()
		get_viewport().set_input_as_handled()

func _exit_tree():
	if worker != null: worker.wait_to_finish()
