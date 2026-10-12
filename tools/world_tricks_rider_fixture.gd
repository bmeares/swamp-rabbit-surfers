extends "res://player/player.gd"
var floor_fixture:=true
var water_fixture:=false
func _ready():
 set_multiplayer_authority(1)
 _build_visual()
func _build_visual():
 stop_trick()
 if visual: visual.free()
 visual=Node3D.new()
 add_child(visual)
func _physics_process(_dt): pass
func grounded() -> bool: return floor_fixture
func _ix_air_mode() -> bool: return water_fixture
