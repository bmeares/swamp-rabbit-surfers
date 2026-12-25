extends SceneTree
## New plants for the flower troughs of the civic walks. Reads the baked troughs (world/market/*_beds.res, bake_greenville_walks.gd and
## bake_civic_paths.gd), leaves their crude leafy balls out, sets the plants of assets/v3/town/bed_plants.glb in the same places and
## writes assets/v3/town/<id>.res. Lamps and pots stay as they are. Needs neither terrain nor city: run it again after those bakes.
## godot --headless --path game -s ../tools/replant_beds.gd -- [--write]
const IDS := ["noma_beds", "sirrine_beds", "lanneau_beds", "civic_beds"]
const SOIL := "361b0d"
const STONE := "ad7b43"
const LEAVES := ["071609", "193208", "2d470b", "5c770f"]
const BLOOMS := ["ff6310", "e88b2a", "ffdc94", "c91608", "ffa848"]
const BALL := 24          # triangles of the round heart each old plant begins with

func _init():
	var kit: Node = load("res://assets/v3/town/bed_plants.glb").instantiate()
	var plants := kit.find_children("bed_plant_*", "MeshInstance3D", true, false)
	for id: String in IDS: _replant(id, plants)
	kit.free()
	quit()

func _replant(id: String, plants: Array):
	var old: Mesh = load("res://world/market/%s.res" % id)
	var a := old.surface_get_arrays(0)
	var ix: PackedInt32Array = a[Mesh.ARRAY_INDEX]
	var colors: PackedColorArray = a[Mesh.ARRAY_COLOR]
	var pos: PackedVector3Array = a[Mesh.ARRAY_VERTEX]
	var keep := PackedInt32Array()
	var spots: Array[Transform3D] = []
	var bed := false
	var beds := 0
	var strange := {}
	var t := 0
	while t < ix.size() / 3:
		var c := colors[ix[t * 3]].to_html(false)
		if c == SOIL:
			bed = true
			beds += 1
		elif bed and c != STONE and c not in LEAVES and c not in BLOOMS:
			strange[c] = int(strange.get(c, 0)) + 1
			bed = false
		if bed and c in LEAVES:
			var box := AABB(pos[ix[t * 3]], Vector3.ZERO)
			for k in BALL * 3: box = box.expand(pos[ix[t * 3 + k]])
			var size := box.size.y / 1.35           # the new plant is 0.6 m round
			var at := box.get_center()
			at.y -= box.size.y * .5 * .32          # down to the soil
			spots.append(Transform3D(Basis(Vector3.UP, spots.size() * 2.4).scaled(Vector3.ONE * clampf(size, .75, 1.12)), at))
			t += BALL
			var left := 7                           # its seven leaves, some with a flower
			while t < ix.size() / 3:
				c = colors[ix[t * 3]].to_html(false)
				if c in LEAVES:
					if left == 0: break
					left -= 1
					t += 2
				elif c in BLOOMS: t += 1
				else: break
			continue
		for k in 3: keep.append(ix[t * 3 + k])
		t += 1
	var st := SurfaceTool.new()
	var trough := ArrayMesh.new()
	a[Mesh.ARRAY_INDEX] = keep
	trough.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.append_from(trough, 0, Transform3D.IDENTITY)
	for i in spots.size(): st.append_from((plants[i % plants.size()] as MeshInstance3D).mesh, 0, spots[i])
	st.index()
	var mesh := st.commit()
	mesh.surface_set_material(0, old.surface_get_material(0))
	print("REPLANT %s: %d troughs, %d plants, %d -> %d triangles, box %s -> %s, after a bed: %s" % [id, beds, spots.size(), ix.size() / 3,
		mesh.surface_get_array_index_len(0) / 3, old.get_aabb(), mesh.get_aabb(), strange])
	if spots.size() and OS.get_cmdline_user_args().has("--write"):
		print("  written ", ResourceSaver.save(mesh, "res://assets/v3/town/%s.res" % id, ResourceSaver.FLAG_COMPRESS))
