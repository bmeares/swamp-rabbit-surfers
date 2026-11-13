extends "res://main.gd"
func _ready():
 lm={"unity_park":Vector3(-950,0,-455)}
 players.name="Players";add_child(players)
 players.child_entered_tree.connect(func(rider):rider.set_physics_process.call_deferred(false))
 spawner.name="Spawner";spawner.spawn_path=^"../Players";spawner.spawn_function=_spawn_player;add_child(spawner)
 set_process(false);set_physics_process(false)
func ground(at: Vector2,_under:=false,_lift:=true,_near:=NAN) -> Vector3:return Vector3(at.x,0,at.y)
