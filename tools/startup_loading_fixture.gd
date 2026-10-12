extends "res://main.gd"
var begin_calls := []
func begin(new_game: bool, joining := false):
	begin_calls.append({"new_game":new_game,"joining":joining})
