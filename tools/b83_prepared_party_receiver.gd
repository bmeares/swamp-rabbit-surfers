extends "res://party/competition.gd"
# Runtime-loaded fixture so autoload-dependent game scripts compile after startup.
var received: Array=[]
@rpc("authority","call_remote","reliable")
func receive_state(value: Dictionary,totals: Dictionary):
 received.append(value.duplicate(true))
 super.receive_state(value,totals)
