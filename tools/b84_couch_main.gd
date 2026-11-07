extends "res://../tools/b83_party_loading_fixture.gd"
# Real menus and real Main loading/Party lifecycle; flat isolated test scenery.
class Crew extends "res://../tools/b83_party_loading_fixture.gd".LocalCrew:
	func host_device() -> int:return 3
	func riders() -> Array:return members.filter(func(member):return is_instance_valid(member.get("rider"))).map(func(member):return member.rider)
	func restore_pending():
		members=members.filter(func(member):return is_instance_valid(member.get("rider")))
		super.restore_pending()
func local_coop() -> Node:
	if coop==null:
		coop=Crew.new();coop.host=self;add_child(coop)
	return coop
func _ready():
	super._ready()
	menus.free()
	menus=load("res://ui/menus.gd").new()
	menus.main=self
	add_child(menus)
	menus.set_process(false)
