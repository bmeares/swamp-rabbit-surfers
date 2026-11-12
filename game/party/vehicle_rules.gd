extends RefCounted
# Chosen wheels are a match loadout. Walking remains available; flying and playground
# rounds supply their own required mode instead of borrowing exploration unlocks.
const GROUND := ["bike","ebike","cargo_bike","scooter","skates","longboard","bmx","trishaw"]
const FOOT := ["duck_derby","soccer","shootout","manhunt","platform_climb","baseball"]
const RACE_CHOICES := ["bike","ebike","skates","cart","bmx","scooter","longboard","cargo_bike","trishaw"]
# Greenville Cup rides are playstyles for the street line and the rooftop line:
# air = air-control rad/s, wall_ride = fence scrape keep (boards grind), downhill
# = extra slope pull, sprint_capacity/refill = meter, grip = cornering, sturdy =
# a Trail Popper hit never knocks a power stack loose.
const RACING := {
 "bike":{"name":"City bike","mode":"bike","speed":20.25,"accel":20.7,"turn":150.0,"hops":2,"hop_scale":1.12,"air":1.6,"perk":"All-rounder · strong bunny hop for roof steps"},
 "ebike":{"name":"E-bike","mode":"ebike","speed":22.0,"accel":15.5,"turn":133.0,"hops":1,"hop_scale":.95,"air":1.0,"sprint_capacity":1.35,"perk":"Street-line rocket · big motor sprint, weak hops"},
 "skates":{"name":"Skates","mode":"skates","speed":19.25,"accel":25.3,"turn":192.0,"hops":2,"hop_scale":1.12,"air":2.8,"wall_ride":1.8,"perk":"Best air control · grinds along walls"},
 "cart":{"name":"Soapbox cart","mode":"longboard","speed":20.75,"accel":20.125,"turn":148.0,"hops":1,"hop_scale":1.0,"air":1.0,"downhill":2.1,"perk":"Downhill rocket · gravity is your engine"},
 "bmx":{"name":"BMX","mode":"bmx","speed":19.75,"accel":24.15,"turn":170.0,"hops":3,"hop_scale":1.14,"air":2.2,"perk":"Three air hops · born for the rooftops"},
 "scooter":{"name":"Scooter","mode":"scooter","speed":20.0,"accel":23.0,"turn":176.0,"hops":2,"hop_scale":.98,"air":1.8,"sprint_refill":1.7,"perk":"Nimble · sprint meter refills fastest"},
 "longboard":{"name":"Longboard","mode":"longboard","speed":21.25,"accel":13.8,"turn":138.0,"hops":1,"hop_scale":1.0,"air":2.4,"wall_ride":1.6,"downhill":1.5,"perk":"Carves downhill · wall rides · floaty air"},
 "cargo_bike":{"name":"Cargo bike","mode":"cargo_bike","speed":20.125,"accel":18.4,"turn":145.0,"hops":2,"hop_scale":.94,"air":1.3,"sprint_capacity":1.6,"perk":"Huge sprint tank · steady landings"},
 "trishaw":{"name":"Trishaw","mode":"trishaw","speed":19.875,"accel":17.25,"turn":152.0,"hops":1,"hop_scale":.98,"air":1.0,"sturdy":true,"grip":1.1,"perk":"Heavy · shrugs off hits, keeps its power"}
}
const PERKS := {
 "walk":{"push":1.0,"ram":.8,"threshold":5.5,"duration":1.9,"topple":true,"perk":"Agile on foot"},
 "bike":{"push":1.0,"ram":1.0,"threshold":5.5,"duration":1.9,"topple":true,"perk":"Steady all-rounder"},
 "ebike":{"push":1.45,"ram":.8,"threshold":4.0,"duration":2.2,"topple":true,"perk":"Fast, but easily toppled"},
 "cargo_bike":{"push":.65,"ram":1.3,"threshold":6.2,"duration":1.6,"topple":true,"perk":"Sturdy frame, stronger bumps"},
 "scooter":{"push":1.15,"ram":.9,"threshold":5.0,"duration":1.9,"topple":true,"perk":"Quick, light frame"},
 "skates":{"push":1.2,"ram":.8,"threshold":5.0,"duration":1.7,"topple":true,"perk":"Tight turns, light on impact"},
 "longboard":{"push":1.15,"ram":.9,"threshold":5.0,"duration":1.7,"topple":true,"perk":"Smooth coasting, light frame"},
 "bmx":{"push":.8,"ram":1.1,"threshold":6.0,"duration":1.5,"topple":true,"perk":"Quick acceleration and recovery"},
 "trishaw":{"push":.24,"ram":1.6,"threshold":5.5,"duration":1.9,"topple":false,"perk":"Slow and heavy; cannot overturn"}
}
static func choices(kind: String, selected: String) -> Array:
 if kind=="greenville_race": return [race_profile(selected).mode]
 if kind in FOOT: return ["walk"]
 return ["walk",selected if selected in GROUND else "bike"]
static func profile(mode: String) -> Dictionary:
 return PERKS.get(mode,PERKS.bike)
static func race_profile(vehicle: String) -> Dictionary:
 var stats: Dictionary=RACING.get(vehicle,RACING.bike).duplicate(true)
 stats.vehicle=vehicle if RACING.has(vehicle) else "bike"
 stats.racing=true;stats.vehicles=false;stats.selected_vehicle=stats.mode;stats.race_vehicle=stats.vehicle
 return stats
static func contact(rider: Node, push: Vector2) -> Dictionary:
 var perk: Dictionary=profile(str(rider.get("mode")))
 if rider.get("party_stats") is Dictionary and rider.party_stats.get("racing",false):
  return {"push":push*clampf(float(perk.push),.55,1.25),"topple":false,"duration":.55}
 return {"push":push*float(perk.push),"topple":bool(perk.topple),"duration":float(perk.duration)}
static func configure(rider: Node, kind: String, selected: String):
 if kind=="greenville_race":
  var stats:=race_profile(selected)
  rider.allowed=[stats.mode]
  if rider.party_stats is Dictionary:
   rider.party_stats.racing=true;rider.party_stats.vehicles=false;rider.party_stats.selected_vehicle=stats.mode;rider.party_stats.race_vehicle=stats.vehicle
  return
 rider.allowed=choices(kind,selected)
 if rider.party_stats is Dictionary:
  rider.party_stats.vehicles=kind not in FOOT
  rider.party_stats.selected_vehicle=selected if selected in GROUND else "bike"
static func drive(base: Dictionary, build: Dictionary, balanced: Dictionary) -> Dictionary:
 var result: Dictionary=base.duplicate()
 for key in ["speed","accel","turn"]:
  result[key]=float(base[key])*float(build.get(key,balanced[key]))/float(balanced[key])
 return result
