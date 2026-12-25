extends RefCounted
# What lobby_hands.gd needs to know about the co-op roster: one card and button per seat.
class Session extends RefCounted:
 var main: Node
var session:=Session.new()
var panel: Control
var buttons: Array[Button]=[]
var cards: Array=[]
var editor: Control
var dp:=1.0
