# Stylised wildlife contract check (docs/CHECKPOINT-wildlife.md).
# XDG_DATA_HOME=$(mktemp -d /tmp/srs-data.XXXXXX) godot --headless --path game -s ../assets-src/wildlife/validate_wildlife.gd
# For every rebuilt glb: the imported res:// scene vs Codex's original (assets-src/wildlife/codex_original, read through
# GLTFDocument): same skeleton bone names and rests, same clip names and lengths, the marker nodes (front_reference,
# leash_attach, perch, the log collider); triangles within budget (LOD0 <= 6000, LOD1 <= 2400); textures <= 1024 px.
extends SceneTree

const ASSETS = ["great_blue_heron", "great_blue_heron_lod1", "cardinal", "cardinal_lod1", "blue_jay", "blue_jay_lod1",
	"mockingbird", "mockingbird_lod1", "mallard", "mallard_lod1", "grey_squirrel", "dog", "dog_lod1", "turtle_on_log",
	"butterfly_monarch", "butterfly_swallowtail", "mallard_hen", "mallard_hen_lod1", "swamp_rabbit"]
const SIBLING = {"mallard_hen": "mallard", "mallard_hen_lod1": "mallard_lod1"}
# clips added on purpose (new rigs): the turtle had none, the rabbit is new
const ADDED = {"turtle_on_log": ["bask", "slide"], "swamp_rabbit": ["sit", "nibble", "hop", "run"]}

func _orig(n: String, dir := "../assets-src/wildlife/codex_original") -> Node:
	var p := ProjectSettings.globalize_path("res://").path_join("%s/%s.glb" % [dir, n]).simplify_path()
	if not FileAccess.file_exists(p):
		return null
	var doc := GLTFDocument.new()
	var st := GLTFState.new()
	if doc.append_from_file(p, st) != OK:
		return null
	return doc.generate_scene(st)

func _bdiff(a: Basis, b: Basis) -> float:  # max column difference (angle_to's acos is float32-noisy near 0)
	return maxf((a.x - b.x).length(), maxf((a.y - b.y).length(), (a.z - b.z).length()))

func _skel(n: Node) -> Skeleton3D:
	var s := n.find_children("*", "Skeleton3D", true, false)
	return s[0] if s else null

func _anims(n: Node) -> Dictionary:
	var out := {}
	for ap in n.find_children("*", "AnimationPlayer", true, false):
		for c in ap.get_animation_list():
			out[c] = snappedf(ap.get_animation(c).length, 0.0001)
	return out

func _tris(n: Node) -> int:
	var t := 0
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		if mi.name.ends_with("-colonly"):
			continue
		for s in mi.mesh.get_surface_count():
			var a := mi.mesh.surface_get_arrays(s)
			t += (a[Mesh.ARRAY_INDEX].size() if a[Mesh.ARRAY_INDEX] else a[Mesh.ARRAY_VERTEX].size()) / 3
	return t

func _tex_max(n: Node) -> int:
	var m := 0
	for mi: MeshInstance3D in n.find_children("*", "MeshInstance3D", true, false):
		for s in mi.mesh.get_surface_count():
			var mat = mi.get_active_material(s)
			if mat is BaseMaterial3D and mat.albedo_texture:
				m = maxi(m, maxi(mat.albedo_texture.get_width(), mat.albedo_texture.get_height()))
	return m

func _names(n: Node) -> Array:
	var out := []
	for c in n.find_children("*", "", true, false):
		out.append(String(c.name))
	return out

func _initialize():
	var fails := 0
	for a in ASSETS:
		var errs := []
		var path := "res://assets/v2/wildlife/%s.glb" % a
		if not ResourceLoader.exists(path):
			print("FAIL %s: missing" % a)
			fails += 1
			continue
		var n: Node = load(path).instantiate()
		var o := _orig(SIBLING.get(a, a))
		var sk := _skel(n)
		var raw := _orig(a, "assets/v2/wildlife")  # same GLTFDocument path as the original: rests compare like for like
		var skr := _skel(raw) if raw else null
		var tris := _tris(n)
		var an := _anims(n)
		var budget := 2400 if a.ends_with("_lod1") else 6000
		if tris > budget:
			errs.append("tris %d > %d" % [tris, budget])
		var tm := _tex_max(n)
		if tm > 1024:
			errs.append("texture %d px" % tm)
		if o:
			var so := _skel(o)
			if so:
				if sk == null:
					errs.append("no skeleton")
				else:
					var bn := []
					var bo := []
					for i in sk.get_bone_count(): bn.append(sk.get_bone_name(i))
					for i in so.get_bone_count(): bo.append(so.get_bone_name(i))
					if bn != bo:
						errs.append("bones %s != %s" % [bn, bo])
					else:
						var worst := 0.0
						var wb := ""
						for i in sk.get_bone_count():
							var r1 := skr.get_bone_rest(i)
							var r2 := so.get_bone_rest(i)
							var d := maxf((r1.origin - r2.origin).length(), _bdiff(r1.basis, r2.basis))
							if d > worst:
								worst = d
								wb = "%s dpos %.6f drot %.6f" % [sk.get_bone_name(i), (r1.origin - r2.origin).length(), _bdiff(r1.basis, r2.basis)]
						if worst > 1e-4:
							errs.append("bone rests differ by %f (%s)" % [worst, wb])
			var ao := _anims(o)
			var want := ao.duplicate()
			for c in ADDED.get(a, []):
				want[c] = an.get(c, -1.0)
			if an != want:
				errs.append("clips %s != %s" % [an, want])
			for nm in ["front_reference", "leash_attach", "perch", "log-colonly", "log"]:
				if nm in _names(o) and not (nm in _names(n) or (nm == "log-colonly" and n.find_children("*", "CollisionShape3D", true, false).size() > 0)):
					errs.append("marker %s missing" % nm)
			o.free()
		print("%s %-24s tris %5d  clips %s  bones %d  tex %d%s" % ["OK  " if errs.is_empty() else "FAIL", a, tris, an, sk.get_bone_count() if sk else 0, tm,
			"" if errs.is_empty() else "  " + "; ".join(errs)])
		fails += int(not errs.is_empty())
		n.free()
		if raw: raw.free()
	print("PASS" if fails == 0 else "FAIL (%d)" % fails)
	quit(fails)
