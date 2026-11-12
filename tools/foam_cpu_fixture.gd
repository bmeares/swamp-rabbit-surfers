extends RefCounted
# The fixture's local seat is a CPU rider too, so a CPU match can field any
# crew size: it uses the ordinary Party bot brain and rider physics.
class Human extends "res://party/party_bot_rider.gd":
 func _ready():
  super()
  set_physics_process(false)
