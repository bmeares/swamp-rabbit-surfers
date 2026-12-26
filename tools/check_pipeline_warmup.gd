extends SceneTree
const WARM := preload("res://world/pipeline_warmup.gd")
var failed := false
func _initialize(): call_deferred("run")
func check(ok: bool, label: String):
	print("PIPELINE_WARMUP %s %s" % ["PASS" if ok else "FAIL",label])
	failed=failed or not ok
func run():
	var scene:=Node3D.new()
	root.add_child(scene)
	var hidden:=Node3D.new()
	hidden.visible=false
	scene.add_child(hidden)
	var tag:=Label3D.new()
	tag.text="Main Street Mike"
	tag.modulate.a=0.0
	tag.outline_modulate.a=0.0
	tag.visibility_range_end=14.0
	tag.alpha_cut=Label3D.ALPHA_CUT_OPAQUE_PREPASS
	hidden.add_child(tag)
	var sprite:=Sprite3D.new()
	sprite.texture=load("res://icon.png")
	hidden.add_child(sprite)
	var particles:=CPUParticles3D.new()
	particles.mesh=QuadMesh.new()
	particles.emitting=false
	hidden.add_child(particles)
	var gpu:=GPUParticles3D.new()
	gpu.draw_pass_1=QuadMesh.new()
	gpu.process_material=ParticleProcessMaterial.new()
	gpu.emitting=false
	gpu.amount_ratio=0.0
	hidden.add_child(gpu)
	var records:=WARM._collect(scene)
	check(records.size()==4,"hidden text, sprites and both particle emitter types participate in graphics preparation")
	var pooled:=MeshInstance3D.new()
	pooled.mesh=BoxMesh.new()
	scene.add_child(pooled)
	scene.remove_child(pooled)
	var seen:={}
	var candidates:=[]
	WARM._collect_node(pooled,seen,candidates)
	check(candidates.is_empty() and seen.is_empty(),"a pooled mesh detached between frames leaves the shader available for a live instance")
	scene.add_child(pooled)
	WARM._collect_node(pooled,seen,candidates)
	check(candidates.size()==1,"rejoining the scene makes the same mesh eligible again")
	var holder:=Node3D.new()
	scene.add_child(holder)
	for record in records:
		var sample:=WARM._spawn(record,holder,0)
		check(sample.is_visible_in_tree() and sample.visibility_range_end==0.0,"sample bypasses proximity fades")
		if sample is CPUParticles3D:
			check(sample.emitting and not particles.emitting,"particle preparation activates a copy and preserves the live effect")
		elif sample is GPUParticles3D:
			check(sample.emitting and sample.amount_ratio==1.0 and not gpu.emitting and gpu.amount_ratio==0.0,"GPU preparation bypasses the live effect's emission ratio without changing it")
		else:
			check(sample.modulate.a==1.0,"text and sprite preparation bypasses alpha fades")
	check(tag.modulate.a==0.0 and tag.outline_modulate.a==0.0 and tag.visibility_range_end==14.0 and not tag.is_visible_in_tree(),"preparation preserves the real sign's state")
	scene.free()
	quit(1 if failed else 0)
