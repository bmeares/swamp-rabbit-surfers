extends "res://world/world_builder.gd"
var split := {}
func tally(key: String, started: int):
	split[key] = split.get(key, 0.0) + (Time.get_ticks_usec() - started) / 1000.0
func _landmarks():
	var began:=Time.get_ticks_usec();super._landmarks();tally("landmarks",began)
func _authored_detail(key: String,build_geometry: Callable) -> Dictionary:
	var began:=Time.get_ticks_usec();var result: Dictionary=super._authored_detail(key,build_geometry);tally("authored/"+key,began);return result
func _dress(id: String, xf: Transform3D, inst: Node3D, path: String, em := ""):
	var began:=Time.get_ticks_usec();super._dress(id,xf,inst,path,em);tally("dress/"+id,began)
func _falls_setup(inst: Node3D):
	var began:=Time.get_ticks_usec();super._falls_setup(inst);tally("falls_setup",began)
func _trail_features(w: Dictionary):
	var began:=Time.get_ticks_usec();super._trail_features(w);tally("trail_features",began)
func _srt_bank_rails(w: Dictionary):
	var began:=Time.get_ticks_usec();super._srt_bank_rails(w);tally("srt_bank_rails",began)
func _span_rails(node: Node3D,lm: Dictionary):
	var began:=Time.get_ticks_usec();super._span_rails(node,lm);tally("span_rails",began)
func _liberty_edge_guards(node: Node3D):
	var began:=Time.get_ticks_usec();super._liberty_edge_guards(node);tally("liberty_guards",began)
