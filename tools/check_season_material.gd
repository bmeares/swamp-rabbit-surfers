extends SceneTree
## Run with the desktop renderer. Sending the six terrain tints through
## Terrain3DTextureAsset.setting_changed used to recreate 50 live shader RIDs
## on a single transition. Headless covers CPU tints but has no material RIDs.
class ReleaseLog extends Logger:
	var invalid := 0
	func _log_error(_f: String,_file: String,_line: int,code: String,reason: String,_e: bool,_t: int,_bt: Array[ScriptBacktrace]) -> void:
		if "free_rid" in code or "free_rid" in reason: invalid+=1

func _initialize():
	run.call_deferred()

func run():
	var log_errors := ReleaseLog.new()
	OS.add_logger(log_errors)
	var ground = load("res://world/terrain.gd").new(true)
	ground.radius = 810.
	ground.focus0 = Vector2(-153.,-426.)
	root.add_child(ground)
	var camera := Camera3D.new()
	root.add_child(camera)
	camera.position = Vector3(-153.,46.,-369.)
	camera.look_at(Vector3(-153.,0.,-426.))
	camera.make_current()
	var graphic := DisplayServer.get_name()!="headless"
	for i in 12: await process_frame
	var material: RID = ground.t3d.material.get_material_rid()
	var count := 0
	var failed := 0
	var authored: PackedColorArray = ground.t3d.assets.get_texture_colors()
	for season in ["spring","summer","fall","winter","spring"]:
		for snow in [0.,.24,.6,1.,0.]:
			ground.apply_season(season,snow)
			for i in 4: await process_frame
			var layers = RenderingServer.material_get_param(material,&"_texture_color_array") if graphic else null
			var gain: float = ground.AERIAL_GAIN if ground._aer_on else 1.
			if authored!=ground.t3d.assets.get_texture_colors(): failed+=1
			if graphic and (not layers is PackedColorArray or layers.size()!=ground.MATS.size()):
				failed+=1
				continue
			for i in ground.MATS.size():
				var c: Color = ground.tint(i,season,snow)
				var target := Color(c.r*gain,c.g*gain,c.b*gain,c.a)
				if not Vector3(target.r,target.g,target.b).is_finite() or (graphic and not layers[i].is_equal_approx(target)):
					print("SEASON MATERIAL mismatch ",season," snow=",snow," layer=",i)
					failed+=1
				count+=1
	ground.queue_free()
	camera.queue_free()
	for i in 6: await process_frame
	OS.remove_logger(log_errors)
	failed+=log_errors.invalid
	print("SEASON MATERIAL graphical=",graphic," count=",count," wrong-thread releases=",log_errors.invalid," failures=",failed)
	quit(0 if count==150 and failed==0 else 1)
