extends RefCounted
# Party borrows the world's clock; it never writes a season/time preference.
const LOOKS := [
 {"season":"summer","hour":14.0,"name":"Summer splash"},
 {"season":"fall","hour":17.0,"name":"Autumn gold"},
 {"season":"winter","hour":12.5,"name":"Winter carnival"},
 {"season":"spring","hour":19.5,"name":"Spring under the lights"}
]
var original := {}
var applied := -1
static func look_for(round_number: int,kind: String) -> Dictionary:
 var look: Dictionary=LOOKS[posmod(maxi(1,round_number)-1,LOOKS.size())].duplicate()
 if kind=="manhunt": look.hour=21.0;look.name="Downtown After Dark"
 return look
func sync(party: Node):
 if not party.main or not party.main.get("env"): return
 var env: Node=party.main.env
 if original.is_empty(): original=env.state()
 if applied==int(party.state.round): return
 applied=int(party.state.round)
 var look: Dictionary=party.state.get("atmosphere",LOOKS[0])
 env.frozen=true
 env.set_season(str(look.season)); env.set_hour(float(look.hour))
func restore(party: Node):
 if not original.is_empty() and party.main and party.main.get("env"):
  party.main.env.load_state(original)
 original={}; applied=-1
