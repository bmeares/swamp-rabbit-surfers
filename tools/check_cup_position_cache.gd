extends "res://../tools/check_b87_racing_progress.gd"
# Real road geometry and actual pickup/feature rules; only query counting is instrumented.
class Track extends "res://party/race_track.gd":
 var queries:=0
 func surface_y(at: Vector2) -> float:
  queries+=1
  return super.surface_y(at)
class Venue extends Node3D:
 var track: Node3D
class GroundRider extends Node3D:
 var supported:=true
 var motion_hint:=Vector2(0,1)
 func grounded() -> bool:return supported
var observations: Array=[]
var corrected_estimate:=false
func check(ok: bool,label: String):
 checks+=1;failures+=int(not ok);print("CUP_CACHE ","PASS " if ok else "FAIL ",label)
func samples() -> Array[Vector3]:
 var out: Array[Vector3]=[]
 for i in game.features.size():out.append(game.feature_position(i))
 for i in game.supplies.size():out.append(game.supply_position(i))
 return out
func install_track(data: Dictionary) -> Track:
 if not is_instance_valid(game._venue):
  game._venue=Venue.new();owner.main.add_child(game._venue)
 var track:=Track.new();game._venue.add_child(track);track.setup(data)
 var old: Node=game._venue.track if is_instance_valid(game._venue.track) else null
 game._venue.track=track
 if old:old.free()
 return track
func case_course(course: String):
 reset();owner.state.course=course;owner.state.erase("racing");game=RACE.new(owner);game._ensure()
 var estimates:=samples()
 check(game._position_track_id==0 and game._feature_positions.is_empty() and game._supply_positions.is_empty(),course+" pre-venue estimates never populate the physical cache")
 var venue:=Venue.new();owner.main.add_child(venue);game._venue=venue
 venue.track=Track.new();venue.add_child(venue.track)
 var provisional:=samples()
 check(provisional.all(func(p):return p.is_finite()) and game._position_track_id==0 and game._feature_positions.is_empty() and game._supply_positions.is_empty(),course+" unbuilt track cannot cache provisional heights")
 var track:=install_track(owner.state.racing.track)
 var at:=samples();var sampled:=track.queries
 check(at.size()==game.features.size()+game.supplies.size() and sampled==at.size() and game._feature_positions.size()+game._supply_positions.size()==at.size(),course+" first use samples each bounded physical set-piece position exactly once")
 var exact:=true
 # Vector3 stores the result at the same precision as production coordinates.
 for index in at.size():
  var p: Vector3=at[index];var lift:=float(game.features[index].get("height",0.0)) if index<game.features.size() else 0.0
  exact=exact and p.is_finite() and is_equal_approx(p.y,track.surface_y(Vector2(p.x,p.z))+lift)
 check(exact,course+" every cached coordinate equals the actual physical road surface")
 corrected_estimate=corrected_estimate or at!=estimates
 track.queries=0;var stable:=true
 for i in 120:stable=stable and samples()==at
 game._ensure();stable=stable and samples()==at
 check(stable and track.queries==0,course+" repeated lookups and unchanged round never resample the road")
 owner.host=false
 check(samples()==at and track.queries==0,course+" clients use the same immutable coordinates without authoring state")
 owner.host=true
 var shifted: Dictionary=owner.state.racing.track.duplicate(true)
 for i in shifted.center.size():shifted.center[i]+=Vector3.UP*3
 var prior_id:=track.get_instance_id();track=install_track(shifted)
 var moved:=samples();var translated:=true
 for i in at.size():translated=translated and moved[i].distance_to(at[i]+Vector3.UP*3)<.00001
 check(translated and track.queries==game.features.size()+game.supplies.size() and game._position_track_id!=prior_id,course+" same-course replacement track invalidates all old heights")
 owner.state.round+=1;game._ensure()
 check(game._position_track_id==0 and game._feature_positions.is_empty(),course+" new round clears even a surviving track's samples")
 track.queries=0
 check(samples()==moved and track.queries==game.features.size()+game.supplies.size(),course+" new round resamples the surviving physical track once")
 track.free()
 check(samples()==estimates and game._position_track_id==0 and game._feature_positions.is_empty() and game._supply_positions.is_empty(),course+" freed track releases cache identity and safely restores uncached fallback")
 observations.append({"course":course,"positions":at})
func feature_cases():
 reset();owner.state.erase("racing");game=RACE.new(owner);game._ensure()
 var track:=install_track(owner.state.racing.track);samples()
 var actor:=GroundRider.new();actor.name="FeatureRider";owner.main.add_child(actor)
 var row: Dictionary=owner.state.roster["1"]
 owner._clock=100;owner.state.elapsed=100
 actor.position=game.feature_position(0);game._features("1",actor)
 var boosts:=int(row.race.boosts)
 check(row.boost==1.2 and boosts==1,"cached boost position grants the original 1.2-second boost")
 game._features("1",actor)
 check(int(row.race.boosts)==boosts,"feature cooldown still prevents duplicate boost credit")
 for i in game.features.size():row.race.feature_ready[str(i)]=owner._clock+10
 game._clear_position_cache();track.queries=0;game._features("1",actor)
 check(track.queries==0 and game._position_track_id==0,"cooling-down features skip even the first position query")
 row.race.feature_ready.clear()
 var spring:=-1
 for i in game.features.size():
  if spring<0 and str(game.features[i].kind)=="jump":spring=i
 var at: Vector3=game.feature_position(spring);var forward: Vector3=game.forward_at(float(game.features[spring].fraction)*game.length);var side:=forward.cross(Vector3.UP)
 actor.position=at+forward*(game.PAD_LENGTH+.01);game._features("1",actor)
 check(owner.effects.is_empty(),"spring's forward boundary remains closed")
 actor.position=at+side*1.61;game._features("1",actor)
 check(owner.effects.is_empty(),"spring's original 1.6-metre side boundary remains closed")
 actor.position=at;actor.supported=false;game._features("1",actor)
 check(owner.effects.is_empty(),"airborne rider cannot activate cached spring")
 actor.supported=true;row.race.jetpack_until=owner.state.elapsed+4;game._features("1",actor)
 check(owner.effects.is_empty(),"guided Jetpack remains excluded from spring activation")
 row.race.jetpack_until=0;game._features("1",actor)
 check(owner.effects.size()==1 and owner.effects[0].kind=="trampoline" and owner.effects[0].at==at and owner.effects[0].extra=="8.6","ground contact uses the identical spring position and impulse")
 row.item="";row.race.pickup_ready.clear();game._pickups("1",game.supply_position(0))
 check(row.item!="" and row.race.pickups==1,"cached supply position grants one actual item")
 row.item="";game._pickups("1",game.supply_position(0))
 check(row.item=="" and row.race.pickups==1,"supply cooldown remains rider-owned after item consumption")
 owner.state.course="falls";owner.state.round+=1;owner.state.erase("racing");game._ensure()
 samples()
 check(game._position_track_id==0 and game._feature_positions.is_empty(),"course change cannot cache the previous venue's track")
 track=install_track(owner.state.racing.track)
 check(samples().size()==game.features.size()+game.supplies.size() and track.queries==samples().size(),"replacement course owns a fresh position cache")
func run():
 for node in root.get_children():node.process_mode=Node.PROCESS_MODE_DISABLED
 for course in ["unity","downtown","falls"]:case_course(course)
 check(corrected_estimate,"real raised road replaces pre-venue centreline estimates")
 feature_cases()
 owner.main.free();await process_frame
 print("CUP_CACHE_RESULT checks=",checks," failures=",failures);quit(int(failures>0))
