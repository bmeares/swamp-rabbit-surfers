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
func _ready():
	process_mode = Node.PROCESS_MODE_ALWAYS
	update = get_parent()
	patch_path = update.DIR + "patch.part"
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
func _exit_tree():
	if downloading:request.cancel_request()
