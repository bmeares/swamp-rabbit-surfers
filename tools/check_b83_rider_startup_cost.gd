extends SceneTree
# CPU-only cold-in-process construction audit; no rendering or filesystem writes.
func _initialize(): call_deferred("run")
func row(label: String,elapsed: int,player: Script,actor: Node):
 var motion: Script=load("res://player/locomotion.gd");var water: Script=load("res://player/water_motion.gd")
 print("RIDER_STARTUP83 ",JSON.stringify({"label":label,"us":elapsed,"motion_libraries":motion.libraries.size(),"water_libraries":water.libraries.size(),"mesh_nodes":actor.visual.find_children("*","MeshInstance3D",true,false).size(),"kit":player.KIT.stats()}))
func run():
 for node in root.get_children(): node.process_mode=Node.PROCESS_MODE_DISABLED
 var start:=Time.get_ticks_usec();var player: Script=load("res://player/player.gd")
 print("RIDER_STARTUP83 script_load_us=",Time.get_ticks_usec()-start)
 var costumes: Array=load("res://player/gear_visuals.gd").PARTY_ITEMS.filter(func(item):return item.slot=="costume")
 var cases: Array=[["male-first",{"build":"male"}],["male-repeat",{"build":"male"}],["female-first",{"build":"female"}],["female-repeat",{"build":"female"}]]
 for index in mini(2,costumes.size()):
  var item: Dictionary=costumes[index]
  cases.append(["selected-"+item.id,{"build":"male","outfit":item.outfit,"gear":{"costume":item.id,"head":item.hat}}])
 for item in cases:
  start=Time.get_ticks_usec();var actor: Node=player.new();actor.appearance=player.normalize(item[1]);actor.mode="walk";actor._build_visual()
  row(item[0],Time.get_ticks_usec()-start,player,actor);actor.free()
 print("RIDER_STARTUP83 notes=Only selected looks were instantiated; cached locomotion/water libraries do not expand per costume. No graphics/Deck conclusions.")
 quit()
