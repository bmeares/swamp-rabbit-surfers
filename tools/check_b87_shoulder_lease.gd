extends "res://../tools/check_b87_track_queue.gd"

func run():
 for child in root.get_children():child.process_mode=Node.PROCESS_MODE_DISABLED
 var party:=Party.new();party.main=Node3D.new();root.add_child(party.main);root.add_child(party)
 var material:=ShaderMaterial.new();material.shader=load("res://world/trail.gdshader");material.set_shader_parameter("mode",2)
 for course: String in ["unity","downtown","falls"]:
  var track:=TRACK.new();root.add_child(track);track.setup(TRACK.profile(party,course))
  var at: Vector3=track.center[20];var world:=Node3D.new();root.add_child(world)
  # A broad tile can overlap the clearance volume even though its real
  # ground skin is beneath the lane. It must remain one intact surface.
  var plane:=PlaneMesh.new();plane.size=Vector2(60,20);plane.subdivide_width=90;plane.subdivide_depth=30
  var source:=ArrayMesh.new();source.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES,plane.surface_get_arrays(0))
  var shoulder:=prop(world,source,at+Vector3.UP*.3);shoulder.name="shoulder_-4_-2";shoulder.material_override=material
  var obstacle:=prop(world,BoxMesh.new(),at+Vector3.UP*.7);obstacle.name="shoulder_not_ground"
  var lease:=LEASE.new();root.add_child(lease);lease.setup(track,world);await drain(lease)
  check(shoulder.mesh==source and shoulder.visible and not shoulder.has_meta(LEASE.VISUAL_KEY),course+" preserves the exact crushed-stone mesh without starting a lease")
  check(not obstacle.visible,course+" a similarly named ordinary obstacle is still cleared from the lane")
  var streamed:=source.duplicate();shoulder.mesh=streamed;lease.consider(shoulder);lease.flush(2500)
  check(shoulder.mesh==streamed and not shoulder.has_meta(LEASE.VISUAL_KEY),course+" streamed shoulder replacement remains intact")
  lease.restore();check(shoulder.mesh==streamed and obstacle.visible,course+" cleanup preserves streamed ground and restores ordinary scenery")
  # A superseded older lease may still carry a clipped version. Rebase to
  # its original ground once; retirement must not overwrite a newer stream.
  var old:=LEASE.new();root.add_child(old);old.track=track;old.world=world
  var cut:=BoxMesh.new();old._remember(shoulder,"mesh",streamed,cut);shoulder.mesh=cut
  var next:=LEASE.new();root.add_child(next);next.setup(track,world);await drain(next)
  check(shoulder.mesh==streamed and not shoulder.has_meta(LEASE.VISUAL_KEY),course+" inherited cut ground rebases to its original surface")
  var newest:=source.duplicate();shoulder.mesh=newest;old.restore();next.restore()
  check(shoulder.mesh==newest,course+" old and current cleanup never overwrite a new ground resource")
  lease.free();old.free();next.free();world.free();track.free()
 party.main.free();party.free();await process_frame
 print("RACE87_SHOULDER_RESULT checks=",checks," failures=",failures);quit(int(failures>0))
