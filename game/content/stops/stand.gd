extends Node3D
# Something she does at one place of a World Mission that simply stands there, with nothing to start: the ramps (ramps.gd),
# the oak (oak.gd), the bells (bells.gd). stops.gd puts it up, asks it for its line and gives it the button.
const FX := preload("res://content/handwork/fx.gd")
const SOUNDS := preload("res://content/handwork/sounds.gd")
const BODY := preload("res://content/handwork/body.gd")
const ART := "res://content/stops/art/"
var stops: Node3D
var quest := ""
var step := 0
var row := {}                # its row in table.gd
var working := false         # the mission is at this step; otherwise it is only there to be enjoyed
var got: Array = []          # what is done already; kept in the save

func main() -> Node: return stops.main()
func rider() -> Node3D: return stops.rider()
func count() -> int: return 3
func build(): pass
func tick(_dt: float): pass
func see(_dt: float): pass
func leave(): pass           # she is called away in the middle of it
func busy() -> bool: return false
func line() -> String: return ""
func press(_p: Node3D) -> bool: return false
func aim() -> Vector3: return global_position
func says() -> String: return str(row.goal)      # the goal line

func ground(at: Vector3) -> float: return stops.height(Vector2(at.x, at.z))
func away(p: Node3D) -> float: return Vector2(p.global_position.x - global_position.x, p.global_position.z - global_position.z).length()

func did(what):
	if what in got: return
	got.append(what)
	if not working: return
	stops.keep(self)
	if got.size() >= count(): stops.stand_done(self)
	else: main().content._objective_jingle()

func piece(what: String, at := Vector3.ZERO, on: Node3D = null, far := 150.0) -> MeshInstance3D:
	var m := MeshInstance3D.new()
	m.name = what
	m.mesh = load(ART + what + ".res")
	m.visibility_range_end = far
	(on if on else self).add_child(m)
	m.position = at
	return m

func solid(shape: Shape3D, at := Transform3D.IDENTITY, on: Node3D = null) -> StaticBody3D:
	var b := StaticBody3D.new()
	var c := CollisionShape3D.new()
	c.shape = shape
	b.add_child(c)
	(on if on else self).add_child(b)
	b.transform = at
	return b
