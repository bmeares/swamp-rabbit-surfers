extends SceneTree
# b40 RIDERCACHE: write <glb>.arrays.bin beside every character-kit glb (game/assets/characters/{npc,rider}): each
# part's surface arrays (char_kit.gd part_arrays format), zstd. char_kit.gd merges a body's parts from these, never by
# reading meshes back from the GPU (a synchronous stall, ~1 ms a surface on the M1). Headless, the dummy renderer keeps
# the arrays on the CPU, so this is cheap here. Rerun after every blender/characters/build_kit.py rebuild + Godot import;
# a stale sidecar falls back to the readback (char_kit stats().stale_parts / readbacks; check_b40_char fails on it).
#   godot --headless --path game -s res://../tools/bake_kit_arrays.gd -- [--write]     (without --write: report only)
func _initialize(): call_deferred("run")

func run():
	var KIT = load("res://content/char_kit.gd")
	var write := "--write" in OS.get_cmdline_user_args()
	var n := 0
	var stale := 0
	var bytes := 0
	for dir in ["res://assets/characters/npc/", "res://assets/characters/rider/"]:
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".glb"):
				continue
			var path: String = dir + f
			var g: Node3D = load(path).instantiate()
			var d := {}
			for mi: MeshInstance3D in g.find_children("*", "MeshInstance3D", true, false):
				d[String(mi.name)] = KIT.part_arrays(mi.mesh)
			g.free()
			var out: String = KIT.arrays_path(path)
			var old = null
			if FileAccess.file_exists(out):
				var r := FileAccess.open_compressed(out, FileAccess.READ, FileAccess.COMPRESSION_ZSTD)
				old = r.get_var() if r else null
			var same: bool = old is Dictionary and var_to_bytes(old) == var_to_bytes(d)
			if not same:
				stale += 1
			if write and not same:
				var fw := FileAccess.open_compressed(out, FileAccess.WRITE, FileAccess.COMPRESSION_ZSTD)
				fw.store_var(d)
				fw.close()
			n += 1
			if FileAccess.file_exists(out):
				bytes += FileAccess.get_file_as_bytes(out).size()
			print("%s %s (%d parts)" % ["same " if same else ("WROTE" if write else "STALE"), out, d.size()])
	print("BAKE_KIT_ARRAYS glbs=%d changed=%d write=%s bytes=%d" % [n, stale, write, bytes])
	quit(0)
