extends SceneTree
# b4: the lossless WebP terrain data must decode to the same bytes as the deflated originals.
# Run: gd --headless --path game --script res://../tools/check_terrain_data.gd
func _init():
	var fails := 0
	var meta = JSON.parse_string(FileAccess.get_file_as_string("res://data/heightmap_4m.json"))
	var a := FileAccess.get_file_as_bytes("res://data/heightmap_4m.bin").decompress(int(meta.bytes), FileAccess.COMPRESSION_DEFLATE)
	var wp := Image.new()
	var err := wp.load_webp_from_buffer(FileAccess.get_file_as_bytes("res://data/heightmap_4m.rgba.bin"))
	var b := wp.get_data()
	var ok: bool = err == OK and wp.get_format() == Image.FORMAT_RGBA8 and a == b
	print("heightmap: deflate %d bytes, webp %d bytes, equal=%s" % [a.size(), b.size(), ok])
	if not ok: fails += 1
	var s := FileAccess.open("res://data/control_4m_regions.bin", FileAccess.READ)
	var w := FileAccess.open("res://data/control_4m_regions.webp.bin", FileAccess.READ)
	assert(s.get_buffer(4).get_string_from_ascii() == "SRC1" and w.get_buffer(4).get_string_from_ascii() == "SRW1")
	var rs := s.get_32(); var fs := s.get_32(); var cnt := s.get_32()
	w.get_32(); w.get_32(); w.get_32()
	var k := rs / fs + 1
	var bad := 0
	for i in cnt:
		var sx := s.get_32(); var sy := s.get_32(); var sl := s.get_32()
		var sb := s.get_buffer(sl); var sids := s.get_buffer(k * k)
		var wx := w.get_32(); var wy := w.get_32(); var wl := w.get_32()
		var wb := w.get_buffer(wl); var wids := w.get_buffer(k * k)
		var im := Image.new()
		var raw := sb.decompress(rs * rs * 4, FileAccess.COMPRESSION_DEFLATE)
		if sx != wx or sy != wy or sids != wids or im.load_webp_from_buffer(wb) != OK or im.get_format() != Image.FORMAT_RGBA8 or im.get_data() != raw:
			bad += 1
	print("control regions: %d, mismatches %d" % [cnt, bad])
	if bad > 0: fails += 1
	print("CHECK_TERRAIN_DATA ", "PASS" if fails == 0 else "FAIL")
	quit(fails)
