extends "res://../tools/sunday_cast.gd"
## The small bronze sculptures use the same mesh for the outing stamp and Main Street.
## godot --headless --path game -s ../tools/sculpt_bronzes.gd -- --write
const W = preload("res://sunday/workshop.gd")
const WEATHERED := "795032"
const BRONZE := "a46535"
const RUBBED := "e2a255"
const DARK := "412a20"
const UP := Vector3.UP
const X := Vector3.RIGHT
const Z := Vector3.BACK
const PATH := "res://world/market/mouse_%d.res"

func run():
	var material := StandardMaterial3D.new()
	material.vertex_color_use_as_albedo = true
	material.metallic = .47
	material.roughness = .455
	for style in 3:
		var mouse := W.new()
		sculpt(mouse, style)
		assemble(mouse, Transform3D(Basis.from_scale(Vector3.ONE*.228),Vector3.ZERO))
		var arrays := Kit.merge_arrays(parts)
		parts.clear()
		if arrays.is_empty():
			quit(1)
			return
		arrays[Mesh.ARRAY_BONES] = null
		arrays[Mesh.ARRAY_WEIGHTS] = null
		arrays[Mesh.ARRAY_TEX_UV] = null
		var mesh := Kit.mesh_of(arrays)
		mesh.surface_set_material(0,material)
		var dest := PATH % style
		var count := mesh.surface_get_array_index_len(0) / 3
		print("MOUSE ",style," ",count," triangles ",mesh.get_aabb())
		if "--write" in OS.get_cmdline_user_args():
			var temp := dest+".new.res"
			if ResourceSaver.save(mesh,temp,ResourceSaver.FLAG_COMPRESS)!=OK or DirAccess.rename_absolute(temp,dest)!=OK:
				quit(1)
				return
	quit()

func sculpt(w, style:int):
	# Low on all fours, reading, or sitting up with paws together.
	var tall := style==2
	var book := style==1
	if book:
		for s in [-1.,1.]:
			var tilt:=Basis(Z,s*.078)
			w.box(Vector3(.43*s,.043,.0), Vector3(.88,.066,1.65),"537264",tilt)
			w.box(Vector3(.43*s,.105,.0), Vector3(.84,.087,1.57),"dfa864",tilt)
			w.box(Vector3(.432*s,.159,.0), Vector3(.849,.026,1.58),"efbe76",tilt)
			for line in 5:
				w.box(Vector3(.49*s,.202,.67-line*.087),Vector3(.468,.009,.022),WEATHERED,tilt)
		w.origin.origin.y=.164
	w.ball(Vector3(0,.469 if tall else .344,-.163),Vector3(.412,.509 if tall else .351,.461 if tall else .547),BRONZE,Basis(X,.23))
	w.ball(Vector3(0,.451 if tall else .32,.078),Vector3(.309,.371 if tall else .275,.28),"c88843")
	for s in [-1.,1.]:
		w.ball(Vector3(.322*s,.212,-.295),Vector3(.166,.181,.256),WEATHERED)
		w.ball(Vector3(.328*s,.083,-.105),Vector3(.123,.078,.244),RUBBED,Basis(UP,.16*s))
		if tall:
			w.ball(Vector3(.19*s,.477,.285),Vector3(.091,.111,.238),RUBBED,Basis(UP,-.49*s)*Basis(X,.42))
		else:
			w.ball(Vector3(.204*s,.099,.382),Vector3(.097,.092,.203),RUBBED,Basis(UP,.29*s))
	var sign_x := 1. if style!=1 else -1.
	var tail: Array=[]
	for q in [Vector3(.03,.174,-.631),Vector3(.31,.052,-.87),Vector3(.69,.047,-.873),Vector3(.841,.044,-.58),Vector3(.698,.038,-.31),Vector3(.697,.034,.045),Vector3(.809,.03,.218)]:
		tail.append(Vector3(q.x*sign_x,q.y,q.z))
	w.sweep(tail,[.066,.052,.041,.041,.036,.027,.016],BRONZE,1.,3,7)
	# Slightly different head tilts catch the light at curb height.
	w.origin *= Transform3D(Basis(UP,[.15,-.17,.08][style])*Basis(X,[-.08,.044,-.21][style])*Basis(Z,[.041,-.093,.064][style]),Vector3(0,.82 if tall else .454,.213 if tall else .326))
	w.ball(Vector3.ZERO,Vector3(.354,.341,.356),BRONZE)
	w.ball(Vector3(0,-.091,.203),Vector3(.272,.208,.292),"bf7f41")
	for s in [-1.,1.]:
		var ear := Basis(UP,s*.57)*Basis(X,-.3)
		var center := Vector3(.291*s,.23,-.117)
		w.ball(center,Vector3(.205,.231,.081),RUBBED,ear)
		w.ball(center+ear.z*.04,Vector3(.151,.169,.057),"804932",ear)
		w.ball(Vector3(.214*s,.042,.261),Vector3(.042,.055,.041),DARK)
		w.ball(Vector3(.212*s,.064,.295),Vector3(.014,.013,.013),"ffe6ab")
		w.ball(Vector3(.087*s,-.14,.402),Vector3(.088,.079,.091),"e0a059")
	w.ball(Vector3(0,-.065,.477),Vector3(.074,.056,.056),DARK)
