extends "res://home/home.gd"
# Title-only save test. Use the real key check and commit without building a cottage.
func _ready():
	data = JSON.parse_string(FileAccess.get_file_as_string(DECOR))
	for item in data.items: items[item.id] = item
	set_process(false)
