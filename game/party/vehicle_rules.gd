extends RefCounted
# Chosen wheels are a match loadout. Walking remains available; flying and playground
# rounds supply their own required mode instead of borrowing exploration unlocks.
const GROUND := ["bike","ebike","cargo_bike","scooter","skates","longboard","bmx","trishaw"]
const FOOT := ["manhunt","crown_chase","bulldog","cornhole","balloon_pop","platform_climb"]
const FLIGHT := ["jetpack_race","jetpack_battle"]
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
 if kind in FOOT: return ["walk"]
 if kind in FLIGHT: return ["jetpack"]
 return ["walk",selected if selected in GROUND else "bike"]
static func profile(mode: String) -> Dictionary:
 return PERKS.get(mode,PERKS.bike)
static func contact(rider: Node, push: Vector2) -> Dictionary:
 var perk: Dictionary=profile(str(rider.get("mode")))
 return {"push":push*float(perk.push),"topple":bool(perk.topple),"duration":float(perk.duration)}
static func configure(rider: Node, kind: String, selected: String):
 rider.allowed=choices(kind,selected)
 if rider.party_stats is Dictionary:
  rider.party_stats.vehicles=kind not in FOOT and kind not in FLIGHT
  rider.party_stats.selected_vehicle=selected if selected in GROUND else "bike"
static func drive(base: Dictionary, build: Dictionary, balanced: Dictionary) -> Dictionary:
 var result: Dictionary=base.duplicate()
 for key in ["speed","accel","turn"]:
  result[key]=float(base[key])*float(build.get(key,balanced[key]))/float(balanced[key])
 return result
