extends Node
# Content-updatable patch transport. The immutable ABI2 loader still activates and
# verifies one complete signed pack; this worker reconstructs that exact pack locally.
const LIMIT := 64 * 1048576
var update: Node
var request: HTTPRequest
var bound: Button
var selected := {}
var applying := false
var downloading := false
var offered := ""
var attempted := false
var patch_path := ""
# b40 repair: "Repair game data" re-downloads the complete current pack for this platform through the
# bootstrap's own full-download path (download.part, SHA-256 + length check on a worker, rename, atomic
# active.json), so the installed pack stays selected until the new one is verified. It also clears the
# derived world caches (user://cache/tiles, user://cache/build) on the next launch, before the world builds.
# Content-only: updater.gd (the ABI2 bootstrap) is unchanged, so every launcher in the field keeps working.
const REPAIR_MARK := "repair_caches"
const WORLD_CACHES := ["user://cache/tiles", "user://cache/build"]
var repair_button: Button
var repair_armed := false    # first press explains, second press starts
var repair_waiting := false  # the manifest check a repair started is running
var repairing := false       # the repair's full download / verify is running
var auto_offer := false      # the bootstrap reported a failed integrity check or rollback this launch
var auto_offered := false
var caches_cleared := -1     # files removed at launch for a repair marker (-1: no marker)
func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	update = get_parent()
	patch_path = update.DIR + "patch.part"
	if FileAccess.file_exists(update.DIR + REPAIR_MARK):
		caches_cleared = clear_world_caches()
		DirAccess.remove_absolute(update.DIR + REPAIR_MARK)
	var note := str(update.notice)
	auto_offer = str(update.running) != "0.0.0" and (note.contains("incomplete") or note.contains("could not load") or note.contains("did not reach the title"))
	request = HTTPRequest.new()
	request.use_threads = true
	request.max_redirects = 0
	request.timeout = 180
	request.request_completed.connect(_downloaded)
	add_child(request)
func candidate() -> Dictionary:
	var signed: Dictionary = update.verify_envelope(update.envelope)
	if not update.compatible(signed): return {}
	var target: Dictionary = signed.platforms.get(update.platform_id(),{})
	if not update.valid_artifact(target): return {}
	var best := {}
	for item in target.get("patches",[]):
		if not item is Dictionary or item.get("format") != "srs-copy-v1" or not update.valid_artifact(item): continue
		if int(item.bytes)>LIMIT or int(item.bytes)>=int(target.bytes) or int(item.get("base_bytes",0))<=0: continue
		var digest := str(item.get("base_sha256",""))
		if digest.length()!=64 or digest.to_lower()!=digest or not digest.is_valid_hex_number(): continue
		var base: String = update.DIR+digest+(".zip" if str(target.url).ends_with(".zip") else ".pck")
		var file := FileAccess.open(base,FileAccess.READ)
		if file==null or file.get_length()!=int(item.base_bytes): continue
		if best.is_empty() or int(item.bytes)<int(best.bytes): best=item.duplicate();best.base_path=base
	return best
func _process(_dt):
	if is_instance_valid(update.panel) and update.primary != bound:
		bound = update.primary
		for connection in bound.pressed.get_connections(): bound.pressed.disconnect(connection.callable)
		bound.pressed.connect(func(): download() if not update.manifest.is_empty() and not update.ready_to_restart else update.check_now())
		for connection in update.cancel_button.pressed.get_connections(): update.cancel_button.pressed.disconnect(connection.callable)
		update.cancel_button.pressed.connect(cancel)
		add_repair_button()
	elif not is_instance_valid(update.panel) and wants_repair(): offer_at_title()
	repair_step()
	if applying and not update.checking:
		applying = false
		DirAccess.remove_absolute(patch_path)
		if not update.ready_to_restart: fallback()
	if downloading and is_instance_valid(update.progress):
		update.progress.value = 100.0 * request.get_downloaded_bytes()/maxf(1,float(selected.get("bytes",1)))
	if update.checking or update.ready_to_restart or update.manifest.is_empty(): return
	var key: String = update.envelope
	if offered!=key:
		offered=key
		selected=candidate()
		if not selected.is_empty():
			update.status="Version %s · %.1f MiB patch instead of %.0f MiB full download\n%s\nApplies when you reopen the game. Slots and saves are preserved." % [update.manifest.version,float(selected.bytes)/1048576.0,float(update.artifact.bytes)/1048576.0,update.manifest.get("notes","")]
			update.refresh()
	if is_instance_valid(update.primary) and not selected.is_empty(): update.primary.text="Download patch · %.1f MiB" % (float(selected.bytes)/1048576.0)
func download():
	if update.checking or update.manifest.is_empty(): return
	selected=candidate()
	if selected.is_empty(): update.download(); return
	var directory := DirAccess.open(update.DIR)
	if directory==null or directory.get_space_left()<int(update.artifact.bytes)+int(selected.bytes)+64*1048576:
		update.fail("Free space for the reconstructed game data and patch, then try again.")
		return
	attempted=true
	downloading=true
	update.checking=true
	update.phase="patch"
	update.status="Downloading %.1f MiB patch…" % (float(selected.bytes)/1048576.0)
	request.download_file=patch_path
	request.body_size_limit=int(selected.bytes)
	if request.request(str(selected.url))!=OK: fallback(); return
	update.refresh()
func _downloaded(result:int,code:int,_headers:PackedStringArray,_body:PackedByteArray):
	if not downloading:return
	downloading=false
	if result!=HTTPRequest.RESULT_SUCCESS or code!=200: fallback();return
	applying=true
	update.phase="verify"
	update.status="Applying patch and verifying game data… You can keep playing."
	update.refresh()
	var patch := selected.duplicate()
	var target: Dictionary = update.artifact.duplicate()
	var input: String = patch_path
	var output: String = update.DIR+"download.part"
	update.worker=Thread.new()
	update.worker.start(func(): return reconstruct(input,str(patch.base_path),output,patch,target))
func fallback():
	downloading=false
	applying=false
	DirAccess.remove_absolute(patch_path)
	if not attempted:return
	attempted=false
	update.checking=false
	update.phase=""
	update.download()
	if update.checking:
		update.status="Patch unavailable or incompatible. Downloading the verified full game data instead…"
		update.refresh()
func cancel():
	if downloading:
		downloading=false
		attempted=false
		request.cancel_request()
		DirAccess.remove_absolute(patch_path)
		update.fail("Update canceled. Your installed game was not changed.")
	else: update.cancel_download()
static func matches(path:String,expected:Dictionary)->bool:
	var file := FileAccess.open(path,FileAccess.READ)
	return file!=null and file.get_length()==int(expected.get("bytes",-1)) and FileAccess.get_sha256(path)==str(expected.get("sha256",""))
static func reconstruct(patch_path:String,base_path:String,output:String,patch:Dictionary,target:Dictionary)->bool:
	if not matches(patch_path,patch) or not matches(base_path,{"bytes":patch.base_bytes,"sha256":patch.base_sha256}): return false
	var archive := ZIPReader.new()
	if archive.open(patch_path)!=OK:return false
	var raw := archive.read_file("recipe.json")
	if raw.size()>8*1048576:return false
	var recipe = JSON.parse_string(raw.get_string_from_utf8())
	if not recipe is Dictionary or recipe.get("format")!=1:return false
	if recipe.get("base_sha256")!=patch.base_sha256 or int(recipe.get("base_bytes",-1))!=int(patch.base_bytes):return false
	if recipe.get("target_sha256")!=target.sha256 or int(recipe.get("target_bytes",-1))!=int(target.bytes):return false
	if int(recipe.get("data_bytes",-1))<0 or int(recipe.data_bytes)>LIMIT:return false
	if not recipe.get("ops") is Array or recipe.ops.size()>100000:return false
	var data := archive.read_file("data.bin")
	archive.close()
	if data.size()!=int(recipe.data_bytes):return false
	# Validate the entire recipe before opening/truncating the temporary output.
	var total:=0
	for op in recipe.ops:
		if not op is Array or op.size()!=3:return false
		for value in op:
			if not (value is int or value is float) or not is_finite(float(value)) or float(value)!=floorf(float(value)):return false
		var kind:=int(op[0]);var offset:=int(op[1]);var count:=int(op[2])
		if kind not in [0,1] or offset<0 or count<=0:return false
		var source_size:int=int(patch.base_bytes) if kind==0 else data.size()
		if offset>source_size or count>source_size-offset or count>int(target.bytes)-total:return false
		total+=count
	if total!=int(target.bytes):return false
	var base := FileAccess.open(base_path,FileAccess.READ)
	var result := FileAccess.open(output,FileAccess.WRITE)
	if base==null or result==null:return false
	for op in recipe.ops:
		var offset:=int(op[1]);var left:=int(op[2])
		if int(op[0])==0:base.seek(offset)
		while left>0:
			var count:=mini(left,1048576)
			var block:PackedByteArray=base.get_buffer(count) if int(op[0])==0 else data.slice(offset,offset+count)
			if block.size()!=count:return false
			result.store_buffer(block)
			if result.get_error()!=OK:return false
			left-=count;offset+=count
	result.flush()
	var good:=result.get_error()==OK
	result.close();base.close()
	return good and matches(output,target)
# --- repair ------------------------------------------------------------------------------------------------
func add_repair_button():
	repair_armed = false
	if str(update.running) == "0.0.0" or update.platform_id() == "unsupported": return
	var column: Node = update.primary.get_parent()
	repair_button = Button.new()
	repair_button.name = "RepairGameData"
	repair_button.custom_minimum_size.y = update.primary.custom_minimum_size.y
	repair_button.pressed.connect(press_repair)
	column.add_child(repair_button)
	column.move_child(repair_button, update.cancel_button.get_index() + 1)
	var offer: bool = wants_repair() and not repairing and not repair_waiting and not update.checking and not update.ready_to_restart
	auto_offered = auto_offered or auto_offer
	if offer:
		update.status = ("The previous game data is in use. Check for updates to try the new version again, or choose Repair game data for a fresh verified copy." if str(update.notice).contains("did not reach the title")
			else "Your game data did not pass its check at launch. Choose Repair game data to download a fresh verified copy.") + " Your slots are kept."
	update.refresh()
	if offer: repair_button.grab_focus.call_deferred()

func repair_label():
	if not is_instance_valid(repair_button): return
	repair_button.text = "Repairing game data…" if repairing or repair_waiting else ("Confirm repair · download all game data again" if repair_armed else "Repair game data")
	repair_button.disabled = update.checking or update.ready_to_restart or repairing or repair_waiting
	repair_button.visible = str(update.running) != "0.0.0"

func press_repair():
	if update.checking or update.ready_to_restart or repairing or repair_waiting: return
	if not repair_armed:
		repair_armed = true
		update.status = "Repair downloads the complete game data for this device again (a few hundred MB), checks it, and only then replaces the installed copy. World caches are rebuilt on the next launch. Your slots are kept. Press Confirm to start, or Back to leave it."
		update.refresh()
		repair_label()
		return
	start_repair()

# Step 1: fetch and verify the signed stable manifest (even when this version is current).
func start_repair():
	repair_armed = false
	repair_waiting = true
	update.envelope = ""  # stays "" if the check fails
	update.check_now()
	if is_instance_valid(update.panel): update.refresh()
	repair_label()

# Step 2 (from _process once the check is done): the full download of the stable pack for this platform.
func repair_step():
	repair_label()
	if repair_waiting and not update.checking:
		repair_waiting = false
		var signed: Dictionary = update.verify_envelope(update.envelope)
		if signed.is_empty(): return  # the check's own failure message stays on screen
		if not update.compatible(signed):
			update.status = "Repair needs a newer app. Download the installer at bmeares.com/greenville/update."
			update.refresh(); return
		var target: Dictionary = signed.platforms.get(update.platform_id(), {})
		if not update.valid_artifact(target):
			update.status = "No verified game data is available for this device. Nothing was changed."
			update.refresh(); return
		var stable: int = update.version_number(str(signed.version))
		if stable < update.version_number(str(update.running)):
			update.status = "Repair is unavailable while this version is newer than the published one. Nothing was changed."
			update.refresh(); return
		if not update.thin and stable <= update.version_number(str(update.bundled)):
			# A full install runs the game inside the app package; only its derived caches can be repaired here.
			mark_caches()
			update.status = "This game data is part of the installed app. World caches will be rebuilt when you reopen Greenville. If problems continue, reinstall from bmeares.com/greenville/update. Your slots are kept."
			update.refresh(); return
		update.manifest = signed
		update.artifact = target
		selected = {}
		offered = update.envelope  # no patch offer over the repair
		attempted = false
		repairing = true
		update.download()  # full pack -> download.part -> worker hash -> rename -> atomic active.json
		if update.checking:
			update.status = "Repairing: downloading the complete game data for version %s (%.0f MB). The installed copy stays in use until the new one is verified." % [signed.version, float(target.bytes) / 1048576.0]
			update.refresh()
	if repairing and not update.checking:
		repairing = false
		if update.ready_to_restart:
			mark_caches()
			update.status = "Repair complete: verified game data for version %s is ready. Close and reopen Greenville to use it. World caches rebuild on that launch; your slots are kept." % update.manifest.version
		else:
			if not update.status.contains("canceled"): update.status = "Repair did not finish. " + update.status
			if update.version_number(str(update.manifest.get("version", ""))) <= update.version_number(str(update.running)):
				update.manifest = {}  # nothing newer to offer: the primary button goes back to "Check for updates"
		update.refresh()

func mark_caches():
	var f := FileAccess.open(update.DIR + REPAIR_MARK, FileAccess.WRITE)
	if f: f.store_string("1"); f.close()

# True when the title should open the updates screen to offer a repair (once per launch).
func wants_repair() -> bool:
	return auto_offer and not auto_offered

# Opens Settings -> Game updates on the title screen once, through the menus' own entry point (themes, touch dp).
func offer_at_title():
	var m := get_node_or_null("/root/Main")
	var menus = m.get("menus") if m else null
	if not is_instance_valid(menus) or not menus.has_method("open_updates"): return
	var title = menus.get("title_ui")
	if not is_instance_valid(title) or not title is Control or not title.is_visible_in_tree(): return
	menus.open_updates()

static func clear_world_caches() -> int:
	var n := 0
	for root in WORLD_CACHES: n += _remove_tree(root)
	return n

static func _remove_tree(path: String) -> int:
	var d := DirAccess.open(path)
	if d == null: return 0
	var n := 0
	for sub in d.get_directories():
		n += _remove_tree(path.path_join(sub))
		DirAccess.remove_absolute(path.path_join(sub))
	for f in d.get_files():
		if DirAccess.remove_absolute(path.path_join(f)) == OK: n += 1
	return n

func _exit_tree():
	if downloading:request.cancel_request()
