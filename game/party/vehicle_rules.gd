extends RefCounted
# Chosen wheels are a match loadout. Walking remains available; flying and playground
# rounds supply their own required mode instead of borrowing exploration unlocks.
const GROUND := ["bike","ebike","cargo_bike","scooter","skates","longboard","bmx","trishaw"]
const FOOT := ["soccer","shootout","market_relay","manhunt","crown_chase","bulldog","cornhole","balloon_pop","platform_climb","baseball","hot_potato","delivery_disaster"]
const FLIGHT := ["jetpack_race","jetpack_battle"]
const RACE_CHOICES := ["bike","ebike","skates","cart","bmx","scooter","longboard","cargo_bike","trishaw"]
const RACING := {
 "bike":{"name":"City bike","mode":"bike","speed":20.25,"accel":20.7,"turn":150.0,"hops":2,"hop_scale":1.02,"perk":"Steady handling · two air hops"},
 "ebike":{"name":"E-bike","mode":"ebike","speed":21.625,"accel":14.375,"turn":133.0,"hops":1,"hop_scale":.95,"perk":"Fast straights · brake before tight corners"},
 "skates":{"name":"Skates","mode":"skates","speed":19.25,"accel":25.3,"turn":192.0,"hops":2,"hop_scale":1.12,"perk":"Quick starts · sharp turns · high hops"},
 "cart":{"name":"Soapbox cart","mode":"longboard","speed":20.75,"accel":20.125,"turn":148.0,"hops":1,"hop_scale":1.02,"perk":"Sturdy corners · one big air hop"},
 "bmx":{"name":"BMX","mode":"bmx","speed":19.75,"accel":24.15,"turn":170.0,"hops":3,"hop_scale":1.10,"perk":"Three air hops · take the high line"},
 "scooter":{"name":"Scooter","mode":"scooter","speed":20.0,"accel":23.0,"turn":176.0,"hops":2,"hop_scale":.96,"perk":"Nimble chicanes · quick recovery"},
 "longboard":{"name":"Longboard","mode":"longboard","speed":21.25,"accel":13.8,"turn":138.0,"hops":1,"hop_scale":1.0,"perk":"Fast coasting · plan your braking"},
 "cargo_bike":{"name":"Cargo bike","mode":"cargo_bike","speed":20.125,"accel":18.4,"turn":145.0,"hops":2,"hop_scale":.94,"perk":"Stable frame · forgiving landings"},
 "trishaw":{"name":"Trishaw","mode":"trishaw","speed":19.875,"accel":17.25,"turn":152.0,"hops":1,"hop_scale":.98,"perk":"Heavy but steady · resists bumps"}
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
 if kind=="trail_sprint": return ["bike"]
 if kind=="cart_race": return ["longboard"]
 if kind in FOOT: return ["walk"]
 if kind in FLIGHT: return ["jetpack"]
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
  rider.party_stats.vehicles=kind not in FOOT and kind not in FLIGHT and kind!="cart_race"
  rider.party_stats.selected_vehicle=selected if selected in GROUND else "bike"
static func drive(base: Dictionary, build: Dictionary, balanced: Dictionary) -> Dictionary:
 var result: Dictionary=base.duplicate()
 for key in ["speed","accel","turn"]:
  result[key]=float(base[key])*float(build.get(key,balanced[key]))/float(balanced[key])
 return result
