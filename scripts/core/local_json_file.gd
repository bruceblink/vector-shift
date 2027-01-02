extends RefCounted
## 在目标文件旁写完 JSON 后再替换，失败时清理临时文件。

static func write_atomic(data: Dictionary, path: String) -> Error:
	var temporary := path + "." + Crypto.new().generate_random_bytes(8).hex_encode() + ".tmp"
	var file := FileAccess.open(temporary, FileAccess.WRITE)
	if file == null:
		return FileAccess.get_open_error()
	file.store_string(JSON.stringify(data, "\t") + "\n")
	file.flush()
	var result := file.get_error()
	file.close()
	var absolute := ProjectSettings.globalize_path(temporary)
	if result == OK:
		result = DirAccess.rename_absolute(absolute, ProjectSettings.globalize_path(path))
	if result != OK:
		DirAccess.remove_absolute(absolute)
	return result
