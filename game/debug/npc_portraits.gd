extends Node
# Render the actual mission givers once while the menu is paused. No external art.
const PEOPLE = preload("res://content/content.gd")
const ICONS = preload("res://ui/icons.gd")
var queue: Array = []
var busy := false
func request(target: TextureRect, person: Dictionary):
 target.texture=ICONS.texture("mission",64)
 if DisplayServer.get_name()!="headless": queue.append({"target":weakref(target),"person":person.duplicate(true)})
func _process(_dt: float):
 if not busy and not queue.is_empty(): render_portrait(queue.pop_front())
func render_portrait(job: Dictionary):
 busy=true
 await get_tree().process_frame
 if not is_inside_tree() or is_queued_for_deletion(): return
 var target: TextureRect=job.target.get_ref()
 if not is_instance_valid(target): busy=false; return
 var viewport:=SubViewport.new(); viewport.size=Vector2i(192,224); viewport.own_world_3d=true
 viewport.transparent_bg=true; viewport.msaa_3d=Viewport.MSAA_4X
 viewport.render_target_update_mode=SubViewport.UPDATE_ONCE; add_child(viewport)
 var stage:=Node3D.new(); stage.rotation.y=PI+.2; viewport.add_child(stage)
 var person: Node3D=PEOPLE.npc_body(job.person)
 var distant=person.get_meta("lod1") if person.has_meta("lod1") else null
 if is_instance_valid(distant): distant.free()
 person.remove_meta("lod1"); stage.add_child(person)
 var world:=WorldEnvironment.new(); world.environment=Environment.new()
 world.environment.background_mode=Environment.BG_COLOR; world.environment.background_color=Color(0,0,0,0)
 world.environment.ambient_light_source=Environment.AMBIENT_SOURCE_COLOR
 world.environment.ambient_light_color=Color("fff0db"); world.environment.ambient_light_energy=.8; viewport.add_child(world)
 var light:=DirectionalLight3D.new(); light.rotation_degrees=Vector3(-30,25,0); light.light_energy=1.5; viewport.add_child(light)
 var camera:=Camera3D.new(); camera.fov=30; camera.position=Vector3(0,1.5,2.5); viewport.add_child(camera); camera.look_at(Vector3(0,1.5,0))
 await RenderingServer.frame_post_draw
 if not is_inside_tree() or is_queued_for_deletion(): return
 target=job.target.get_ref()
 if is_instance_valid(target): target.texture=ImageTexture.create_from_image(viewport.get_texture().get_image())
 viewport.queue_free(); busy=false
