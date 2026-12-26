extends RefCounted
## Desktop release staging compresses two large, read-only datasets. The editor,
## bakes and ZIP-based Android builds keep the original files and paths.
const LIMIT := 8 * 1024 * 1024

static func read(path: String) -> PackedByteArray:
	# A mounted update can sit over an older full installation with raw JSON.
	if FileAccess.file_exists(path + ".bin"):
		var file := FileAccess.open(path + ".bin", FileAccess.READ)
		if file == null or file.get_length() <= 4 or file.get_length() > LIMIT + 4:
			return PackedByteArray()
		var size := file.get_32()
		if size < 1 or size > LIMIT:
			return PackedByteArray()
		var data := file.get_buffer(file.get_length() - 4).decompress(size, FileAccess.COMPRESSION_ZSTD)
		return data if data.size() == size else PackedByteArray()
	return FileAccess.get_file_as_bytes(path) if FileAccess.file_exists(path) else PackedByteArray()

# The sign catalog fingerprints the original UTF-8 bytes, including whitespace.
static func sha256(path: String) -> String:
	if not FileAccess.file_exists(path + ".bin"):
		return FileAccess.get_sha256(path)
	var data := read(path)
	if data.is_empty():
		return ""
	var hash := HashingContext.new()
	hash.start(HashingContext.HASH_SHA256)
	hash.update(data)
	return hash.finish().hex_encode()
