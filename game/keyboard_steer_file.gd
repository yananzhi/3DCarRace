class_name KeyboardSteerFile
extends RefCounted
## JSON exchange format for saved keyboard steering curves.
## One file is a bundle (`profiles` array), so exporting several profiles stays a single file.

const FORMAT := "duskridge.keyboard_steer"
const VERSION := 1
const EXTENSION := "json"
const MAX_FILE_BYTES := 1024 * 1024

static func serialize(profiles: Array) -> String:
	return _serialize_entries(_clean_entries(profiles))

static func parse(text: String) -> Dictionary:
	if text.strip_edges().is_empty():
		return _error("文件是空的。")
	var parser := JSON.new()
	if parser.parse(text) != OK:
		return _error("不是有效的 JSON 文件（第 %d 行：%s）。" % [
			parser.get_error_line(), parser.get_error_message()])
	var root: Variant = parser.data
	if not root is Dictionary:
		return _error("不是键盘转向配置文件。")
	var data: Dictionary = root
	if not data.get("format", null) is String or str(data.get("format", "")) != FORMAT:
		return _error("不是键盘转向配置文件。")
	var version_value: Variant = data.get("version", null)
	var version_type := typeof(version_value)
	if version_type != TYPE_INT and version_type != TYPE_FLOAT:
		return _error("配置文件缺少版本号。")
	var version := float(version_value)
	if not is_finite(version) or version != roundf(version) or version < 1.0:
		return _error("配置文件版本号无效。")
	if int(version) > VERSION:
		return _error("配置文件版本过新（v%d），当前游戏只支持 v%d。" % [int(version), VERSION])
	var raw_profiles: Variant = data.get("profiles", null)
	if not raw_profiles is Array or (raw_profiles as Array).is_empty():
		return _error("文件里没有配置。")
	var entries: Array[Dictionary] = []
	var seen := {}
	for raw in (raw_profiles as Array):
		if not raw is Dictionary:
			return _error("配置条目格式错误。")
		var item: Dictionary = raw
		var raw_name: Variant = item.get("name", null)
		if not raw_name is String:
			return _error("配置名称格式错误。")
		var name := DriverProfile.normalize_keyboard_steer_name(str(raw_name))
		if name.is_empty():
			return _error("配置名称不能为空。")
		var curve := DriverProfile.keyboard_steer_curve_from_data(item.get("curve", null))
		if curve.is_empty():
			return _error("配置「%s」的曲线数据无效，需要 %d 个 0–100 的数值。" % [
				name, DriverProfile.KEYBOARD_STEER_POINTS])
		var key := name.to_lower()
		if seen.has(key):
			return _error("文件里有重名配置「%s」。" % name)
		seen[key] = true
		entries.append({"name": name, "curve": curve})
	return {"ok": true, "profiles": entries, "error": ""}

static func write_file(path: String, profiles: Array) -> Dictionary:
	var target := path.strip_edges()
	if target.is_empty():
		return _error("未选择保存路径。")
	if target.get_extension().is_empty():
		target += "." + EXTENSION
	var entries := _clean_entries(profiles)
	if entries.is_empty():
		return _error("没有可导出的配置。")
	var file := FileAccess.open(target, FileAccess.WRITE)
	if file == null:
		return _error("无法写入文件：%s。" % error_string(FileAccess.get_open_error()))
	file.store_string(_serialize_entries(entries))
	file.close()
	return {"ok": true, "path": target, "count": entries.size(), "error": ""}

static func read_file(path: String) -> Dictionary:
	if path.strip_edges().is_empty():
		return _error("未选择文件。")
	if not FileAccess.file_exists(path):
		return _error("找不到文件。")
	var file := FileAccess.open(path, FileAccess.READ)
	if file == null:
		return _error("无法读取文件：%s。" % error_string(FileAccess.get_open_error()))
	if file.get_length() > MAX_FILE_BYTES:
		file.close()
		return _error("文件过大，不是键盘转向配置文件。")
	var text := file.get_as_text()
	file.close()
	return parse(text)

static func _clean_entries(profiles: Array) -> Array[Dictionary]:
	var entries: Array[Dictionary] = []
	for raw in profiles:
		if not raw is Dictionary:
			continue
		var item: Dictionary = raw
		var raw_name: Variant = item.get("name", null)
		if not raw_name is String:
			continue
		var name := DriverProfile.normalize_keyboard_steer_name(str(raw_name))
		var curve := DriverProfile.keyboard_steer_curve_from_data(item.get("curve", null))
		if name.is_empty() or curve.is_empty():
			continue
		entries.append({"name": name, "curve": curve})
	return entries

static func _serialize_entries(entries: Array[Dictionary]) -> String:
	if entries.is_empty():
		return ""
	var rows: Array = []
	for entry in entries:
		var values: Array = []
		for value in (entry["curve"] as PackedFloat64Array):
			values.append(roundf(value * 100.0) / 100.0)
		rows.append({"name": entry["name"], "curve": values})
	return JSON.stringify({"format": FORMAT, "version": VERSION, "profiles": rows}, "  ") + "\n"

static func _error(message: String) -> Dictionary:
	return {"ok": false, "error": message, "profiles": []}
