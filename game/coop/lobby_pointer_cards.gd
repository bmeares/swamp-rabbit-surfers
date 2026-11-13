extends RefCounted
# Adapt the co-op roster to the same per-controller hand navigation as Party.
class Session extends RefCounted:
 var main: Node
var party:=Session.new()
var panel: Control
var buttons: Array[Button]=[]
var cards: Array=[]
var editor: Control
var dp:=1.0
