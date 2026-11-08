extends Node3D
# Render-time attachment avoids a physics-frame lag during jumps and floppy poses.
var party: Node
func _init():
 top_level=true
 process_priority=120
 physics_interpolation_mode=Node.PHYSICS_INTERPOLATION_MODE_OFF
func _process(_dt: float):
 if not is_instance_valid(party) or party.state.get("kind","")!="crown_chase": return
 var game: Dictionary=party.state.get("playground",{})
 var holder: Node3D=party._riders().get(str(game.get("holder","")))
 if not is_instance_valid(holder): return
 var pose: Transform3D=party._game_module().head_transform(holder)
 pose.basis=pose.basis.orthonormalized()*.70
 global_transform=pose
