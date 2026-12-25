extends RefCounted
# What a bump does to a rider: how far it pushes, how hard they push others, and whether they go over.
const PERKS := {
 "walk":{"push":1.0,"ram":.8,"threshold":5.5,"duration":1.9,"topple":true},
 "bike":{"push":1.0,"ram":1.0,"threshold":5.5,"duration":1.9,"topple":true},
 "ebike":{"push":1.45,"ram":.8,"threshold":4.0,"duration":2.2,"topple":true},
 "cargo_bike":{"push":.65,"ram":1.3,"threshold":6.2,"duration":1.6,"topple":true},
 "scooter":{"push":1.15,"ram":.9,"threshold":5.0,"duration":1.9,"topple":true},
 "skates":{"push":1.2,"ram":.8,"threshold":5.0,"duration":1.7,"topple":true},
 "longboard":{"push":1.15,"ram":.9,"threshold":5.0,"duration":1.7,"topple":true},
 "bmx":{"push":.8,"ram":1.1,"threshold":6.0,"duration":1.5,"topple":true},
 "trishaw":{"push":.24,"ram":1.6,"threshold":5.5,"duration":1.9,"topple":false}
}
static func profile(mode: String) -> Dictionary:
 return PERKS.get(mode,PERKS.bike)
static func contact(rider: Node, push: Vector2) -> Dictionary:
 var perk: Dictionary=profile(str(rider.get("mode")))
 return {"push":push*float(perk.push),"topple":bool(perk.topple),"duration":float(perk.duration)}