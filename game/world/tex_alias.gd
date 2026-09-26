class_name TexAlias
# Byte-identical textures across the Codex kits ship once (tools/dedupe_textures.py, docs/CHECKPOINT-pack.md): the
# glbs point at one canonical png, the duplicates are not imported, and res://data/texture_alias.json maps each
# duplicate's path to its canonical file. Code that derives a texture path from a glb or impostor name
# (<glb>_emissive.png, <impostor>.png, ...) resolves it here before exists() / load().

static var _map := {}
static var _read := false

static func of(path: String) -> String:
	if not _read:
		_read = true
		var f := "res://data/texture_alias.json"
		if FileAccess.file_exists(f):
			var d = JSON.parse_string(FileAccess.get_file_as_string(f))
			if d is Dictionary:
				_map = d
	return _map.get(path, path)

static func exists(path: String) -> bool:
	return ResourceLoader.exists(of(path))

static func tex(path: String) -> Texture2D:
	return load(of(path)) as Texture2D
