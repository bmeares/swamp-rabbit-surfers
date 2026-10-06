# Deduplicate identical native bootstrap fields across quality tiers, and (b36) split big fields into chunks.
# Run after bake_launch_cache.py (it deletes the old *.bsc first). Workers reconstruct only the requested tier
# (world_builder._bc_read_worker / _bc_part).
#
# b36 chunking (docs/CHECKPOINT-b36-fixes.md): b35's parts were whole state keys (`_specs` 6.4 MB, `nature` 3.3 MB ...),
# so any world change rewrote every part and a rebake cost ~45 MB of patch. Now a value over MAX_PART bytes is split:
#   Dictionary with few keys  -> one ref per key ("dkeys"), recursively
#   Dictionary with many keys -> runs of keys ("dchunks"); a run ends after a key whose hash hits the mask (content
#                                defined: adding / changing one tile's key only changes its own run)
#   Array                     -> runs of elements ("achunks"), cut where an element's bytes hash hits the mask;
#                                an element bigger than MAX_PART is its own entry {"k": "one", "v": ref} (recursive)
#   Packed*Array              -> byte runs ("packed") cut by a gear rolling hash at element boundaries
# Each chunk is a content-addressed .bsc (sha256 of its bytes), so a chunk whose data did not change keeps its file name
# and bytes, and the patch copies it from the installed pack. Every tier is rebuilt and compared byte for byte
# (var_to_bytes, so types and key order too) before the old files are replaced.
extends SceneTree
const MAX_PART := 512 * 1024   # uncompressed bytes: anything bigger is split
const MIN_CHUNK := 96 * 1024   # no cut before this many bytes in a run
const MAX_CHUNK := 768 * 1024  # a run is cut here whatever the hash says
const MASK := 0x3              # dict / array cut probability per element once past MIN_CHUNK (elements are big)
const KEY_MASK := 0x3FF        # dict-with-many-small-keys: ~1 cut in 1024 keys past MIN_CHUNK
const GEAR_MASK := 0x3FFFF     # packed bytes: ~1 cut per 256 KB past MIN_CHUNK
var gear := PackedInt64Array()
var stats := {"chunks": 0, "split_values": 0, "kept_whole": 0}
# Parts a published release already ships (tools/launch_cache_shipped.py): a big value whose whole part is in this list
# stays one part (players have it: a patch copies it), so the switch to chunks only costs the values that changed.
var shipped := {}

func _initialize():
	if not ("--write" in OS.get_cmdline_user_args() or OS.get_environment("SRS_ALLOW_DATA_WRITE") == "1"):  # b36 write gate (docs/TESTING.md)
		printerr("compact_launch_cache.gd: refusing to rewrite game/data/bootstrap without `-- --write` or SRS_ALLOW_DATA_WRITE=1 (docs/TESTING.md)")
		quit(3)
		return
	call_deferred("run")

func run():
	var rng := RandomNumberGenerator.new()
	rng.seed = 0x5352535F43484B  # fixed: the gear table (and so every cut) is the same on every bake
	gear.resize(256)
	for i in 256: gear[i] = rng.randi()
	var directory := "res://data/bootstrap/"
	var sp := ProjectSettings.globalize_path("res://").path_join("../tools/launch_cache_shipped.json").simplify_path()
	if "--no-shipped" not in OS.get_cmdline_user_args() and FileAccess.file_exists(sp):
		var j = JSON.parse_string(FileAccess.get_file_as_string(sp))
		if j is Dictionary:
			for n in j.get("parts", []): shipped[str(n)] = true
	var before := 0
	var after := 0
	var pool := {}
	var originals := {}
	for name in DirAccess.get_files_at(directory):
		if not name.ends_with(".bin"): continue
		var file := FileAccess.open(directory + name, FileAccess.READ)
		var size := file.get_32()
		var data: Dictionary
		if size == 0:  # already compacted (b35 parts, or chunks): re-chunk what it reconstructs
			var io := {}
			load("res://world/world_builder.gd")._bc_read_worker(directory + name, io)
			if not io.get("data") is Dictionary: continue
			data = io.data
		else:
			var blob := file.get_buffer(file.get_length() - 4).decompress(size, FileAccess.COMPRESSION_ZSTD)
			data = bytes_to_var(blob)
		originals[name] = data
		before += file.get_length()
	var heads := {}
	for name in originals:
		var data: Dictionary = originals[name]
		var refs := {"state": {}, "parts": {}}
		for key in data.state:
			refs.state[key] = save_value(data.state[key], pool, directory)
		for key in ["ver", "objs", "journal", "rng"]:
			refs.parts[key] = save_value(data[key], pool, directory)
		heads[name] = var_to_bytes(refs)
	# Verify every reconstructed Variant before discarding the old representation.
	var old_parts := {}
	for f in DirAccess.get_files_at(directory):
		if f.ends_with(".bsc") and not pool.has(f): old_parts[f] = true
	for f in old_parts: before += FileAccess.get_file_as_bytes(directory + f).size()
	for name in originals:
		var tmp: String = directory + name + ".verify"
		var file := FileAccess.open(tmp, FileAccess.WRITE)
		var blob: PackedByteArray = heads[name]
		file.store_32(0); file.store_32(blob.size()); file.store_buffer(blob.compress(FileAccess.COMPRESSION_ZSTD))
		file.close()
		var io := {}
		load("res://world/world_builder.gd")._bc_read_worker(tmp, io)
		DirAccess.remove_absolute(tmp)
		assert(io.has("data") and var_to_bytes(io.data) == var_to_bytes(originals[name]), "Bootstrap reconstruction mismatch: " + name)
	for name in originals:
		var blob: PackedByteArray = heads[name]
		var file := FileAccess.open(directory + name, FileAccess.WRITE)
		file.store_32(0); file.store_32(blob.size()); file.store_buffer(blob.compress(FileAccess.COMPRESSION_ZSTD))
		after += file.get_position()
	for f in old_parts: DirAccess.remove_absolute(directory + f)  # parts no tier references any more (verified above)
	for path in pool: after += int(pool[path])
	var biggest := 0
	for path in pool: biggest = maxi(biggest, int(pool[path]))
	print("COMPACT_CACHE verified=", originals.size(), " before_bytes=", before, " after_bytes=", after, " shared_parts=", pool.size(),
		" split_values=", stats.split_values, " chunks=", stats.chunks, " kept_whole_shipped=", stats.kept_whole, " largest_part=", biggest)
	quit()

func _part_name(bytes: PackedByteArray) -> String:
	var digest := HashingContext.new(); digest.start(HashingContext.HASH_SHA256); digest.update(bytes)
	return digest.finish().hex_encode() + ".bsc"

func save_part(value, pool: Dictionary, directory: String) -> String:
	var bytes := var_to_bytes(value)
	var name := _part_name(bytes)
	if not pool.has(name):
		var file := FileAccess.open(directory + name, FileAccess.WRITE)
		file.store_32(bytes.size()); file.store_buffer(bytes.compress(FileAccess.COMPRESSION_ZSTD))
		pool[name] = file.get_position()
	return name

# A String ref (one .bsc) or a chunk descriptor (see world_builder._bc_part).
func save_value(value, pool: Dictionary, directory: String):
	var bytes := var_to_bytes(value)
	if bytes.size() <= MAX_PART or shipped.has(_part_name(bytes)):
		if bytes.size() > MAX_PART: stats.kept_whole += 1
		return save_part(value, pool, directory)
	match typeof(value):
		TYPE_DICTIONARY:
			var d: Dictionary = value
			if d.get_typed_key_script() != null or d.get_typed_value_script() != null:
				return save_part(value, pool, directory)
			var t := [d.get_typed_key_builtin(), String(d.get_typed_key_class_name()), d.get_typed_value_builtin(), String(d.get_typed_value_class_name())]
			stats.split_values += 1
			if d.size() <= 64:
				var per := {}
				for key in d: per[key] = save_value(d[key], pool, directory)
				return {"k": "dkeys", "v": per, "t": t}
			var runs := []
			var run := {}
			var acc := 0
			for key in d:
				run[key] = d[key]
				acc += var_to_bytes(key).size() + var_to_bytes(d[key]).size()
				if acc >= MAX_CHUNK or (acc >= MIN_CHUNK and (hash(key) & KEY_MASK) == 0):
					runs.append(save_chunk(run, pool, directory)); run = {}; acc = 0
			if not run.is_empty(): runs.append(save_chunk(run, pool, directory))
			return {"k": "dchunks", "v": runs, "t": t}
		TYPE_ARRAY:
			var a: Array = value
			if a.get_typed_script() != null:
				return save_part(value, pool, directory)
			stats.split_values += 1
			var runs := []
			var lo := 0
			var acc := 0
			for i in a.size():
				var eb := var_to_bytes(a[i])
				if eb.size() > MAX_PART:  # a big element on its own, split further
					if i > lo: runs.append(save_chunk(a.slice(lo, i), pool, directory))
					runs.append({"k": "one", "v": save_value(a[i], pool, directory)})
					lo = i + 1; acc = 0
					continue
				acc += eb.size()
				if acc >= MAX_CHUNK or (acc >= MIN_CHUNK and (_bytes_hash(eb) & MASK) == 0):
					runs.append(save_chunk(a.slice(lo, i + 1), pool, directory)); lo = i + 1; acc = 0
			if lo < a.size(): runs.append(save_chunk(a.slice(lo), pool, directory))
			return {"k": "achunks", "v": runs, "t": [a.get_typed_builtin(), String(a.get_typed_class_name())]}
		TYPE_PACKED_BYTE_ARRAY, TYPE_PACKED_INT32_ARRAY, TYPE_PACKED_INT64_ARRAY, TYPE_PACKED_FLOAT32_ARRAY, TYPE_PACKED_FLOAT64_ARRAY, \
				TYPE_PACKED_VECTOR2_ARRAY, TYPE_PACKED_VECTOR3_ARRAY, TYPE_PACKED_COLOR_ARRAY, TYPE_PACKED_VECTOR4_ARRAY:
			stats.split_values += 1
			var stride: int = {TYPE_PACKED_BYTE_ARRAY: 1, TYPE_PACKED_INT32_ARRAY: 4, TYPE_PACKED_INT64_ARRAY: 8, TYPE_PACKED_FLOAT32_ARRAY: 4,
				TYPE_PACKED_FLOAT64_ARRAY: 8, TYPE_PACKED_VECTOR2_ARRAY: 8, TYPE_PACKED_VECTOR3_ARRAY: 12, TYPE_PACKED_COLOR_ARRAY: 16,
				TYPE_PACKED_VECTOR4_ARRAY: 16}[typeof(value)]
			var b: PackedByteArray = value if value is PackedByteArray else value.to_byte_array()
			var runs := []
			for cut in _gear_cuts(b, stride):
				runs.append(save_chunk(b.slice(cut[0], cut[1]), pool, directory))
			return {"k": "packed", "v": runs, "t": typeof(value)}
	return save_part(value, pool, directory)

func save_chunk(value, pool: Dictionary, directory: String) -> String:
	stats.chunks += 1
	return save_part(value, pool, directory)

func _bytes_hash(b: PackedByteArray) -> int:
	var h := HashingContext.new(); h.start(HashingContext.HASH_MD5); h.update(b)
	return h.finish().decode_u32(0)

# Content-defined cut points over bytes (gear hash, 32-bit), only at element boundaries: [[from, to], ...].
func _gear_cuts(b: PackedByteArray, stride: int) -> Array:
	var cuts := []
	var lo := 0
	var h := 0
	var n := b.size()
	var i := 0
	while i < n:
		h = ((h << 1) + gear[b[i]]) & 0xFFFFFFFF
		i += 1
		var len := i - lo
		if len >= MIN_CHUNK and (len % stride) == 0 and ((h & GEAR_MASK) == 0 or len >= MAX_CHUNK):
			cuts.append([lo, i]); lo = i; h = 0
	if lo < n: cuts.append([lo, n])
	return cuts
