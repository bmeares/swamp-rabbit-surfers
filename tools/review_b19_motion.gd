extends SceneTree
func _initialize(): call_deferred("run")
func run():
 root.size = Vector2i(1280,800)
 var scene := Node3D.new()
 root.add_child(scene)
 var env := WorldEnvironment.new()
 env.environment = Environment.new()
 env.environment.background_mode = Environment.BG_COLOR
 env.environment.background_color = Color("243b42")
 env.environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
 env.environment.ambient_light_color = Color.WHITE
 env.environment.ambient_light_energy = .85
 scene.add_child(env)
 var light := DirectionalLight3D.new()
 light.rotation_degrees = Vector3(-45,-25,0)
 scene.add_child(light)
 var camera := Camera3D.new()
 scene.add_child(camera)
 camera.position = Vector3(1.5,8.5,13)
 camera.look_at(Vector3(0,0,0))
 camera.projection = Camera3D.PROJECTION_ORTHOGONAL
 camera.size = 13
 var motion = load("res://player/locomotion.gd")
 for row in 3:
  var clip = ["walk","run","sprint"][row]
  for col in 5:
   var rig = load("res://assets/v2/rider/rider_casual.glb").instantiate()
   scene.add_child(rig)
   rig.position = Vector3((col-2)*2.0,0,(row-1)*3.0)
   rig.rotation.y = -.7
   var skeleton = rig.find_children("*","Skeleton3D",true,false)[0]
   var animator = rig.find_children("*","AnimationPlayer",true,false)[0]
   animator.callback_mode_process = AnimationMixer.ANIMATION_CALLBACK_MODE_PROCESS_MANUAL
   motion.install(animator,skeleton)
   animator.play("motion/"+clip,0)
   animator.seek(animator.get_animation("motion/"+clip).length * col/5.0,true)
   animator.advance(0)
   var label := Label3D.new()
   label.text = clip+" "+str(col+1)
   label.position = rig.position+Vector3(0,2.1,0)
   label.billboard = BaseMaterial3D.BILLBOARD_ENABLED
   label.font_size = 40
   scene.add_child(label)
 for i in 5: await process_frame
 await RenderingServer.frame_post_draw
 root.get_texture().get_image().save_png("res://../build/b19-qa/motion-poses.png")
 print("B19_MOTION_RENDER COMPLETE")
 quit()
