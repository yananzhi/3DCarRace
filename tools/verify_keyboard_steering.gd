extends SceneTree
## godot --headless --path . --script res://tools/verify_keyboard_steering.gd

const SteerFile := preload("res://game/keyboard_steer_file.gd")
const PROFILE_PATH := "user://driver.cfg"
const TEST_DIR := "user://keyboard_steer_verify"

class TestProfile extends DriverProfile:
	var saves := 0

	func load_local() -> void:
		pass

	func save_local() -> void:
		saves += 1

var _failures := 0

func _initialize() -> void:
	_run.call_deferred()

func _run() -> void:
	_wipe_dir(TEST_DIR)
	DirAccess.make_dir_recursive_absolute(ProjectSettings.globalize_path(TEST_DIR))
	_test_profile_library()
	_test_persistence()
	_test_file_format()
	await _test_editor_ui()
	_wipe_dir(TEST_DIR)
	print("KEYBOARD_STEER_VERIFY failures=%d" % _failures)
	quit(0 if _failures == 0 else 1)

func _curve(anchors: Array) -> PackedFloat64Array:
	return DriverProfile._expand_legacy_keyboard_steer_curve(PackedFloat64Array(anchors))

func _test_profile_library() -> void:
	var p := TestProfile.new()
	var curve_a := _curve([15, 35, 65, 100])
	var curve_b := _curve([45, 100])
	p.keyboard_steer_curve = curve_a.duplicate()
	var saved := p.save_keyboard_steer_profile("高速稳")
	_expect(bool(saved.get("ok", false)) and str(saved.get("name", "")) == "高速稳"
		and p.keyboard_steer_profiles.size() == 1, "save first named profile")
	_expect(p.saves == 1, "saving a profile persists the local profile once")

	p.keyboard_steer_curve = curve_b.duplicate()
	var duplicate := p.save_keyboard_steer_profile("高速稳")
	_expect(not bool(duplicate.get("ok", true)) and str(duplicate.get("reason", "")) == "duplicate"
		and str(duplicate.get("suggested", "")) == "高速稳 (2)", "duplicate save reports a unique suggestion")
	_expect(p.keyboard_steer_profiles.size() == 1, "duplicate save does not append before confirmation")

	var replaced := p.save_keyboard_steer_profile("高速稳", true)
	_expect(bool(replaced.get("ok", false)) and bool(replaced.get("replaced", false))
		and p.keyboard_steer_profiles.size() == 1
		and p.keyboard_steer_profiles[0]["curve"] == curve_b, "overwrite replaces the curve only")

	var suffixed := p.save_keyboard_steer_profile("高速稳 (2)")
	_expect(bool(suffixed.get("ok", false)) and p.keyboard_steer_profiles.size() == 2,
		"auto-suffixed name saves as a new profile")
	var lower_dup := p.save_keyboard_steer_profile("高速稳 (2)".to_lower())
	_expect(not bool(lower_dup.get("ok", true)) and str(lower_dup.get("reason", "")) == "duplicate",
		"name uniqueness ignores case")
	var blank := p.save_keyboard_steer_profile("   ")
	_expect(not bool(blank.get("ok", true)) and str(blank.get("reason", "")) == "empty_name",
		"blank name is rejected")
	_expect(p.keyboard_steer_profile_index(" 高速稳 ") == 0 and p.keyboard_steer_profile_index("不存在") == -1,
		"profile lookup trims names and misses unknown names cleanly")

	var long_name := "一二三四五六七八九十一二三四五六七八九十一二三四五六"
	_expect(long_name.length() > DriverProfile.KEYBOARD_STEER_NAME_MAX, "fixture longer than max name")
	var long_saved := p.save_keyboard_steer_profile(long_name)
	_expect(bool(long_saved.get("ok", false))
		and str(long_saved.get("name", "")).length() == DriverProfile.KEYBOARD_STEER_NAME_MAX,
		"long names are truncated to the display limit")
	var long_dup := p.save_keyboard_steer_profile(long_name)
	var long_suggested := str(long_dup.get("suggested", ""))
	_expect(str(long_dup.get("reason", "")) == "duplicate"
		and long_suggested.length() == DriverProfile.KEYBOARD_STEER_NAME_MAX
		and long_suggested.ends_with(" (2)"), "auto-suffix keeps long names within the limit")

	# Rename rules.
	var rename_missing := p.rename_keyboard_steer_profile("不存在", "新名字")
	_expect(str(rename_missing.get("reason", "")) == "missing", "rename reports missing profile")
	var rename_empty := p.rename_keyboard_steer_profile("高速稳", "  ")
	_expect(str(rename_empty.get("reason", "")) == "empty_name", "rename rejects blank names")
	var rename_dup := p.rename_keyboard_steer_profile("高速稳", "高速稳 (2)")
	_expect(str(rename_dup.get("reason", "")) == "duplicate", "rename rejects another profile's name")
	var rename_same := p.rename_keyboard_steer_profile("高速稳", "高速稳")
	_expect(bool(rename_same.get("ok", false)) and not bool(rename_same.get("changed", true)),
		"rename to the same name is a no-op")
	var rename_ok := p.rename_keyboard_steer_profile("高速稳", "湿地")
	_expect(bool(rename_ok.get("ok", false)) and bool(rename_ok.get("changed", false))
		and p.keyboard_steer_profile_index("湿地") == 0 and p.keyboard_steer_profile_index("高速稳") < 0,
		"rename updates the saved profile in place")
	var rename_case := p.rename_keyboard_steer_profile("湿地", "湿地")
	_expect(bool(rename_case.get("ok", false)), "rename allows same-name check")
	var ascii_a := p.save_keyboard_steer_profile("Drift")
	_expect(bool(ascii_a.get("ok", false)), "save ascii profile")
	var rename_case_only := p.rename_keyboard_steer_profile("Drift", "DRIFT")
	_expect(bool(rename_case_only.get("ok", false)) and str(rename_case_only.get("name", "")) == "DRIFT"
		and p.keyboard_steer_profile_index("drift") >= 0, "rename can change letter case")

	# Apply and delete.
	p.keyboard_steer_curve = _curve([30, 100])
	_expect(p.apply_keyboard_steer_profile("湿地") and p.keyboard_steer_curve == curve_b,
		"apply copies the saved curve into the active curve")
	_expect(p.keyboard_steer_curve.size() == DriverProfile.KEYBOARD_STEER_POINTS,
		"active curve has the full point count")
	_expect(not p.apply_keyboard_steer_profile("不存在"), "applying unknown profile fails quietly")
	var count_before_delete := p.keyboard_steer_profiles.size()
	_expect(p.delete_keyboard_steer_profile("湿地") and p.keyboard_steer_profiles.size() == count_before_delete - 1,
		"delete removes the saved profile")
	_expect(p.keyboard_steer_curve == curve_b, "deleting a profile keeps the active curve")
	_expect(not p.delete_keyboard_steer_profile("湿地"), "deleting missing profile returns false")

	# Import merging.
	var imported := p.import_keyboard_steer_profiles([
		{"name": "DRIFT", "curve": curve_a},
		{"name": "新配置", "curve": curve_b},
		{"name": "  ", "curve": curve_a},
		{"name": "坏曲线", "curve": PackedFloat64Array([1.0, 2.0])},
	], false)
	_expect(int(imported.get("added", 0)) == 2 and int(imported.get("renamed", 0)) == 1
		and int(imported.get("replaced", 0)) == 0, "import without overwrite adds and auto-renames duplicates")
	var auto_name_idx := p.keyboard_steer_profile_index("DRIFT (2)")
	_expect(auto_name_idx >= 0 and p.keyboard_steer_profiles[auto_name_idx]["curve"] == curve_a,
		"auto-renamed import keeps the file's curve")
	var before_overwrite := p.keyboard_steer_profiles.size()
	var overwritten := p.import_keyboard_steer_profiles([{"name": "新配置", "curve": curve_a}], true)
	_expect(int(overwritten.get("replaced", 0)) == 1 and int(overwritten.get("added", 0)) == 0
		and p.keyboard_steer_profiles.size() == before_overwrite
		and p.keyboard_steer_profile("新配置")["curve"] == curve_a, "import overwrite replaces in place")
	var nothing := p.import_keyboard_steer_profiles([{"name": "x"}], true)
	_expect(not bool(nothing.get("ok", true)) and int(nothing.get("added", 0)) == 0,
		"invalid import entries are ignored")

	# Saved profiles loaded from a malformed config entry are normalized.
	var normalized := DriverProfile._normalize_keyboard_steer_profiles([
		"not a dictionary",
		{"name": "  ", "curve": curve_a},
		{"name": "重复", "curve": curve_a},
		{"name": "重复", "curve": curve_b},
		{"name": "坏", "curve": [1, 2]},
		{"name": "有效", "curve": curve_b},
	])
	_expect(normalized.size() == 3 and str(normalized[0]["name"]) == "重复"
		and str(normalized[1]["name"]) == "重复 (2)" and normalized[1]["curve"] == curve_b
		and str(normalized[2]["name"]) == "有效", "saved profiles drop junk and deduplicate names")

func _test_persistence() -> void:
	var backup := _backup(PROFILE_PATH)
	var p := DriverProfile.new()
	p.keyboard_steer_profiles.clear()
	p.keyboard_steer_curve = _curve([15, 35, 65, 100]).duplicate()
	var curve_a := p.keyboard_steer_curve.duplicate()
	p.save_keyboard_steer_profile("保存测试")
	p.keyboard_steer_curve = _curve([45, 100]).duplicate()
	var curve_b := p.keyboard_steer_curve.duplicate()
	p.save_keyboard_steer_profile("第二套")
	p.apply_keyboard_steer_profile("保存测试")

	var loaded := DriverProfile.new()
	loaded.load_local()
	_expect(loaded.keyboard_steer_profiles.size() == 2, "saved profiles persist in driver.cfg")
	if loaded.keyboard_steer_profiles.size() == 2:
		_expect(str(loaded.keyboard_steer_profiles[0]["name"]) == "保存测试"
			and loaded.keyboard_steer_profiles[0]["curve"] == curve_a, "first profile round-trips")
		_expect(str(loaded.keyboard_steer_profiles[1]["name"]) == "第二套"
			and loaded.keyboard_steer_profiles[1]["curve"] == curve_b, "second profile round-trips")
		_expect(loaded.keyboard_steer_curve == curve_a, "active curve round-trips with saved profiles")
	_restore(PROFILE_PATH, backup)

func _test_file_format() -> void:
	var entries := [
		{"name": "高速稳", "curve": _curve([15, 35, 65, 100])},
		{"name": "AE86 漂移", "curve": _curve([45, 100])},
	]
	var text := SteerFile.serialize(entries)
	var json: Variant = JSON.parse_string(text)
	_expect(json is Dictionary and str(json.get("format", "")) == SteerFile.FORMAT
		and int(json.get("version", 0)) == SteerFile.VERSION, "exported JSON carries format and version")
	_expect(json is Dictionary and json.get("profiles", []) is Array
		and (json.get("profiles", []) as Array).size() == 2, "exported JSON bundles multiple profiles")
	if json is Dictionary and json.get("profiles", []) is Array \
			and (json.get("profiles", []) as Array).size() == 2:
		var row: Dictionary = (json.get("profiles", []) as Array)[0]
		_expect(str(row.get("name", "")) == "高速稳" and row.get("curve", []) is Array
			and (row.get("curve", []) as Array).size() == DriverProfile.KEYBOARD_STEER_POINTS,
			"each exported profile stores the full curve")

	var parsed := SteerFile.parse(text)
	_expect(bool(parsed.get("ok", false)) and (parsed.get("profiles", []) as Array).size() == 2,
		"serialized bundle parses back")
	if bool(parsed.get("ok", false)) and (parsed.get("profiles", []) as Array).size() == 2:
		var parsed_rows: Array = parsed["profiles"]
		_expect(str(parsed_rows[0]["name"]) == "高速稳"
			and DriverProfile.keyboard_steer_curves_match(parsed_rows[0]["curve"], entries[0]["curve"]),
			"profile curve round-trips within 0.01")
		_expect(str(parsed_rows[1]["name"]) == "AE86 漂移"
			and DriverProfile.keyboard_steer_curves_match(parsed_rows[1]["curve"], entries[1]["curve"]),
			"second profile curve round-trips within 0.01")

	# File write / read and extension handling.
	var base_path := ProjectSettings.globalize_path(TEST_DIR + "/export_bundle")
	var written := SteerFile.write_file(base_path, entries)
	_expect(bool(written.get("ok", false)) and int(written.get("count", 0)) == 2
		and str(written.get("path", "")).ends_with(".json"), "export appends .json when no extension is typed")
	var written_path := str(written.get("path", ""))
	_expect(FileAccess.file_exists(written_path), "export writes the chosen file")
	var read_back := SteerFile.read_file(written_path)
	_expect(bool(read_back.get("ok", false)) and (read_back.get("profiles", []) as Array).size() == 2,
		"import reads the exported bundle")
	_expect(not bool(SteerFile.write_file("", entries).get("ok", true)), "empty export path is rejected")
	_expect(not bool(SteerFile.write_file(ProjectSettings.globalize_path(TEST_DIR + "/missing/dir/x.json"),
		entries).get("ok", true)), "unwritable export path reports an error")
	_expect(not bool(SteerFile.write_file(ProjectSettings.globalize_path(TEST_DIR + "/empty.json"),
		[]).get("ok", true)), "empty bundle export is rejected")
	_expect(not bool(SteerFile.read_file(ProjectSettings.globalize_path(TEST_DIR + "/nope.json")).get("ok", true)),
		"missing import file reports an error")

	# Invalid documents are rejected with specific errors.
	var bad_docs := {
		"empty": "",
		"invalid json": "{not json",
		"array root": "[]",
		"wrong format": JSON.stringify({"format": "other", "version": 1, "profiles": [entries[0]]}),
		"missing version": JSON.stringify({"format": SteerFile.FORMAT, "profiles": [entries[0]]}),
		"string version": JSON.stringify({"format": SteerFile.FORMAT, "version": "1", "profiles": [entries[0]]}),
		"future version": JSON.stringify({"format": SteerFile.FORMAT, "version": 2, "profiles": [entries[0]]}),
		"zero version": JSON.stringify({"format": SteerFile.FORMAT, "version": 0, "profiles": [entries[0]]}),
		"fraction version": JSON.stringify({"format": SteerFile.FORMAT, "version": 1.5, "profiles": [entries[0]]}),
		"no profiles": JSON.stringify({"format": SteerFile.FORMAT, "version": 1, "profiles": []}),
		"bad entry": JSON.stringify({"format": SteerFile.FORMAT, "version": 1, "profiles": ["x"]}),
		"bad name": JSON.stringify({"format": SteerFile.FORMAT, "version": 1,
			"profiles": [{"name": 5, "curve": Array(entries[0]["curve"])}]}),
		"blank name": JSON.stringify({"format": SteerFile.FORMAT, "version": 1,
			"profiles": [{"name": "  ", "curve": Array(entries[0]["curve"])}]}),
		"short curve": JSON.stringify({"format": SteerFile.FORMAT, "version": 1,
			"profiles": [{"name": "短", "curve": [0, 100]}]}),
		"non numeric curve": JSON.stringify({"format": SteerFile.FORMAT, "version": 1,
			"profiles": [{"name": "字母", "curve": ["x"] + Array(entries[0]["curve"]).slice(1)}]}),
		"bool curve": JSON.stringify({"format": SteerFile.FORMAT, "version": 1,
			"profiles": [{"name": "布尔", "curve": [true] + Array(entries[0]["curve"]).slice(1)}]}),
		"duplicate names": JSON.stringify({"format": SteerFile.FORMAT, "version": 1,
			"profiles": [{"name": "同名", "curve": Array(entries[0]["curve"])},
				{"name": "同名", "curve": Array(entries[1]["curve"])}]}),
	}
	for label: String in bad_docs:
		var result := SteerFile.parse(str(bad_docs[label]))
		_expect(not bool(result.get("ok", true)) and not str(result.get("error", "")).is_empty(),
			"invalid document rejected: " + label)
	_expect(str(SteerFile.parse(str(bad_docs["future version"])).get("error", "")).contains("版本过新"),
		"future version error explains incompatibility")

	# Values are clamped and made nondecreasing on import.
	var wild_curve := PackedFloat64Array()
	wild_curve.resize(DriverProfile.KEYBOARD_STEER_POINTS)
	wild_curve.fill(50.0)
	wild_curve[0] = 10.0
	wild_curve[1] = 200.0
	wild_curve[2] = -5.0
	wild_curve[3] = 30.0
	var wild_text := JSON.stringify({"format": SteerFile.FORMAT, "version": 1,
		"profiles": [{"name": "手改", "curve": Array(wild_curve)}]})
	var wild := SteerFile.parse(wild_text)
	_expect(bool(wild.get("ok", false)), "hand-edited numeric curve parses")
	if bool(wild.get("ok", false)):
		var fixed: PackedFloat64Array = (wild["profiles"] as Array)[0]["curve"]
		_expect(fixed[0] == 10.0 and fixed[1] == 100.0 and fixed[2] == 100.0
			and is_equal_approx(fixed[-1], 100.0), "imported curves are clamped monotonic and reach 100%")
	var nan_curve := PackedFloat64Array()
	nan_curve.resize(DriverProfile.KEYBOARD_STEER_POINTS)
	nan_curve.fill(NAN)
	_expect(DriverProfile.keyboard_steer_curve_from_data(nan_curve).is_empty(),
		"non-finite curve values are rejected")

	# Rounding keeps exported numbers readable without losing steering precision.
	var fractional := PackedFloat64Array()
	fractional.resize(DriverProfile.KEYBOARD_STEER_POINTS)
	for i in fractional.size():
		fractional[i] = minf(100.0, float(i + 1) * 100.0 / DriverProfile.KEYBOARD_STEER_POINTS + 0.1234)
	fractional[-1] = 100.0
	var rounded_text := SteerFile.serialize([{"name": "小数", "curve": fractional}])
	var rounded_json: Variant = JSON.parse_string(rounded_text)
	var rounded_curve: Array = (rounded_json["profiles"] as Array)[0]["curve"]
	for i in DriverProfile.KEYBOARD_STEER_POINTS:
		_expect(absf(float(rounded_curve[i]) - fractional[i]) <= 0.011,
			"export rounding keeps curve step %d within 0.01" % i)

func _test_editor_ui() -> void:
	var p := TestProfile.new()
	p.keyboard_steer_curve = _curve([15, 35, 65, 100]).duplicate()
	p.save_keyboard_steer_profile("高速稳")
	p.keyboard_steer_curve = _curve([45, 100]).duplicate()
	p.save_keyboard_steer_profile("雨战")
	p.keyboard_steer_curve = _curve([30, 100]).duplicate()
	p.saves = 0

	var holder := Control.new()
	holder.size = Vector2(1280, 720)
	root.add_child(holder)
	var editor := RaceSteeringEditor.new()
	holder.add_child(editor)
	editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	editor.setup(p)
	await process_frame
	await process_frame

	var card := editor.get_child(0) as Control
	_expect(card != null and card.get_global_rect().size.y > 0.0, "editor card lays out")
	if card:
		var card_rect := card.get_global_rect()
		_expect(card_rect.position.y >= 0.0 and card_rect.end.y <= 720.0
			and card_rect.position.x >= 0.0 and card_rect.end.x <= 1280.0,
			"editor fits 1280x720: %s" % str(card_rect))
		_expect(editor._graph.get_global_rect().size.x >= 430.0
			and editor._graph.get_global_rect().size.y >= 336.0,
			"curve graph keeps its minimum size: %s" % str(editor._graph.get_global_rect()))
		var card_right := card_rect.end.x
		_expect(editor._export_button.get_global_rect().end.x <= card_right
			and editor._save_button.get_global_rect().end.x <= card_right,
			"library controls stay inside the card")
	_expect(editor._rows.size() == 2 and editor._profile_count.text == "2 套",
		"editor lists saved profiles")
	_expect(editor._export_button.disabled and editor._export_button.text == "导出所选 (0)",
		"export starts disabled until rows are checked")
	_expect(not editor._select_all.disabled, "select-all is available when profiles exist")
	_expect(not _row_applied(editor, "高速稳") and not _row_applied(editor, "雨战"),
		"profiles that differ from the active curve are not marked applied")
	var full_time_before := editor._full_time.text
	_expect(full_time_before == "0.20 秒打满", "header shows the active curve full-steer time")

	# Save from the UI, including the duplicate prompt.
	editor._name_edit.text = "   "
	editor._save_button.pressed.emit()
	_expect(editor._rows.size() == 2 and editor._notice_label.text.contains("起个名字"),
		"blank save shows a hint")
	editor._name_edit.text = "街道"
	editor._save_button.pressed.emit()
	_expect(editor._rows.size() == 3 and editor._name_edit.text.is_empty()
		and editor._notice_label.text.contains("已保存配置「街道」"), "save from UI adds a named profile")
	editor._name_edit.text = "街道"
	editor._save_button.pressed.emit()
	_expect(is_instance_valid(editor._modal) and _find_button(editor._modal, "自动改名") != null
		and _find_button(editor._modal, "覆盖") != null, "duplicate save opens overwrite/auto-rename prompt")
	if is_instance_valid(editor._modal):
		await process_frame
		var cancel := _find_button(editor._modal, "取消")
		if cancel:
			cancel.pressed.emit()
	_expect(not is_instance_valid(editor._modal) and editor._rows.size() == 3
		and editor._name_edit.text == "街道", "cancelling duplicate save keeps the name and profiles")
	editor._save_button.pressed.emit()
	if is_instance_valid(editor._modal):
		await process_frame
		var auto_rename := _find_button(editor._modal, "自动改名")
		if auto_rename:
			auto_rename.pressed.emit()
	_expect(not is_instance_valid(editor._modal) and editor._rows.size() == 4
		and editor._profile.keyboard_steer_profile_index("街道 (2)") >= 0
		and editor._name_edit.text.is_empty(), "auto-rename saves a suffixed copy from the UI")

	# Apply from the row button.
	var applied_button := _row_button(editor, "高速稳", "应用")
	_expect(applied_button != null, "profile row exposes an apply button")
	if applied_button:
		applied_button.pressed.emit()
		_expect(editor._profile.keyboard_steer_curve == _curve([15, 35, 65, 100]),
			"applied curve equals selected profile curve")
		_expect(editor._full_time.text == "0.40 秒打满" and editor._full_time.text != full_time_before,
			"apply refreshes the full-steer time in the header")
		_expect(_row_applied(editor, "高速稳") and _row_button(editor, "高速稳", "已应用") != null,
			"applied profile is marked and its apply button is disabled")
		_expect(editor._notice_label.text.contains("已应用「高速稳」"), "apply shows a notice")
	_expect(_row_button(editor, "雨战", "应用") != null, "other profiles remain applicable")

	# Rename from the UI and keep export selection attached to the renamed profile.
	var rain_check := _row_check(editor, "雨战")
	if rain_check:
		rain_check.button_pressed = true
	_expect(editor._export_button.text == "导出所选 (1)" and not editor._export_button.disabled,
		"checking a row enables export")
	editor._prompt_rename("雨战")
	_expect(is_instance_valid(editor._modal), "rename opens a modal")
	if is_instance_valid(editor._modal):
		await process_frame
		var edit := _find_line_edit(editor._modal)
		var confirm := _find_button(editor._modal, "确定")
		_expect(edit != null and confirm != null, "rename modal has a name field and confirm button")
		if edit and confirm:
			edit.text = "高速稳"
			confirm.pressed.emit()
			_expect(is_instance_valid(editor._modal) and editor._profile.keyboard_steer_profile_index("雨战") >= 0,
				"rename to an existing name stays in the modal")
			edit.text = "湿地"
			confirm.pressed.emit()
			_expect(not is_instance_valid(editor._modal) and editor._profile.keyboard_steer_profile_index("湿地") >= 0
				and editor._profile.keyboard_steer_profile_index("雨战") < 0, "rename commits the new name")
			_expect(editor._export_button.text == "导出所选 (1)" and editor._rows.size() == 4,
				"export selection follows the renamed profile")

	# Select-all toggles every checkbox.
	editor._select_all.pressed.emit()
	_expect(editor._export_button.text == "导出所选 (4)", "select-all selects every profile")
	editor._select_all.pressed.emit()
	_expect(editor._export_button.text == "导出所选 (0)" and editor._export_button.disabled,
		"select-all toggles back to none")

	# Delete confirmation.
	editor._prompt_delete("湿地")
	_expect(is_instance_valid(editor._modal), "delete opens a confirmation")
	if is_instance_valid(editor._modal):
		await process_frame
		var cancel_delete := _find_button(editor._modal, "取消")
		if cancel_delete:
			cancel_delete.pressed.emit()
	_expect(not is_instance_valid(editor._modal) and editor._profile.keyboard_steer_profile_index("湿地") >= 0,
		"cancelling delete keeps the profile")
	editor._prompt_delete("湿地")
	if is_instance_valid(editor._modal):
		await process_frame
		var confirm_delete := _find_button(editor._modal, "删除")
		if confirm_delete:
			confirm_delete.pressed.emit()
	_expect(not is_instance_valid(editor._modal) and editor._profile.keyboard_steer_profile_index("湿地") < 0
		and editor._rows.size() == 3, "confirming delete removes the profile")

	# Multi-select export to one file, then import back with duplicate prompt and auto-rename.
	var check_a := _row_check(editor, "高速稳")
	var check_b := _row_check(editor, "街道")
	if check_a:
		check_a.button_pressed = true
	if check_b:
		check_b.button_pressed = true
	_expect(editor._export_button.text == "导出所选 (2)", "multiple profiles can be selected for export")
	var export_path := ProjectSettings.globalize_path(TEST_DIR + "/ui_bundle.json")
	editor._export_to(export_path, editor._selected_profiles())
	_expect(FileAccess.file_exists(export_path) and editor._notice_label.text.contains("已导出 2 套配置"),
		"UI export writes the selected profiles together")
	var parsed_export := SteerFile.read_file(export_path)
	_expect(bool(parsed_export.get("ok", false))
		and (parsed_export.get("profiles", []) as Array).size() == 2, "UI export file contains both profiles")

	var rows_before_import := editor._rows.size()
	editor._import_from_path(export_path)
	_expect(is_instance_valid(editor._modal) and _find_button(editor._modal, "覆盖同名") != null
		and _find_button(editor._modal, "自动改名") != null,
		"importing duplicate names opens overwrite/auto-rename prompt")
	if is_instance_valid(editor._modal):
		await process_frame
		var import_rename := _find_button(editor._modal, "自动改名")
		if import_rename:
			import_rename.pressed.emit()
	_expect(not is_instance_valid(editor._modal) and editor._rows.size() == rows_before_import + 2
		and editor._profile.keyboard_steer_profile_index("高速稳 (2)") >= 0
		and editor._notice_label.text.contains("已导入配置"), "import keeps both by auto-renaming")

	# Import overwrite path replaces saved curve without applying it.
	p.keyboard_steer_curve = _curve([15, 35, 65, 100]).duplicate()
	p.save_keyboard_steer_profile("待覆盖")
	var saved_before: PackedFloat64Array = p.keyboard_steer_profile("待覆盖")["curve"]
	p.keyboard_steer_curve = _curve([30, 100]).duplicate()
	p.save_keyboard_steer_profile("目标曲线")
	var target_curve: PackedFloat64Array = p.keyboard_steer_profile("目标曲线")["curve"]
	editor._after_profile_change()
	var overwrite_path := ProjectSettings.globalize_path(TEST_DIR + "/overwrite.json")
	SteerFile.write_file(overwrite_path, [{"name": "待覆盖", "curve": target_curve}])
	editor._import_from_path(overwrite_path)
	if is_instance_valid(editor._modal):
		await process_frame
		var overwrite := _find_button(editor._modal, "覆盖同名")
		if overwrite:
			overwrite.pressed.emit()
	_expect(DriverProfile.keyboard_steer_curves_match(p.keyboard_steer_profile("待覆盖")["curve"], target_curve)
		and p.keyboard_steer_curve == _curve([30, 100]), "import overwrite updates saved curve without applying it")
	_expect(not DriverProfile.keyboard_steer_curves_match(saved_before, target_curve), "overwrite fixture curves differ")

	# Invalid import file reports an error inline.
	var bad_path := ProjectSettings.globalize_path(TEST_DIR + "/bad.json")
	var f := FileAccess.open(bad_path, FileAccess.WRITE)
	if f:
		f.store_string("{broken")
		f.close()
	var rows_before_bad := editor._rows.size()
	editor._import_from_path(bad_path)
	_expect(not is_instance_valid(editor._modal) and editor._notice_label.text.contains("导入失败")
		and editor._rows.size() == rows_before_bad, "bad import file shows an inline error")

	# Empty profile list state.
	var empty := TestProfile.new()
	editor._profile = empty
	editor._export_selected.clear()
	editor._after_profile_change()
	_expect(editor._rows.is_empty() and editor._profile_count.text == "0 套"
		and editor._export_button.disabled and editor._select_all.disabled,
		"empty library disables selection and export")
	_expect(editor._notice_label.visible and editor._notice_label.custom_minimum_size.y == 20,
		"notice row keeps its layout height")

	# File dialog configuration (without opening the native window in headless mode).
	var dlg := editor._new_file_dialog(FileDialog.FILE_MODE_SAVE_FILE, "导出键盘转向配置")
	_expect(dlg.file_mode == FileDialog.FILE_MODE_SAVE_FILE
		and dlg.access == FileDialog.ACCESS_FILESYSTEM
		and dlg.use_native_dialog and dlg.current_file == RaceSteeringEditor.EXPORT_FILENAME
		and dlg.filters.size() == 1 and dlg.filters[0].contains("*.json"),
		"export dialog defines JSON filter, filename, and filesystem access")
	editor._close_file_dialog()
	await process_frame
	_expect(editor._file_dialog == null and not is_instance_valid(dlg), "file dialog closes cleanly")

	# During-race layout uses the same card and fits.
	holder.size = Vector2(1280, 960)
	editor._profile = p
	editor._after_profile_change()
	editor._open_choice("提示", "四比三窗口下检查弹窗布局。", [
		{"text": "确定", "primary": true},
	])
	await process_frame
	await process_frame
	if card:
		var tall_rect := card.get_global_rect()
		_expect(tall_rect.end.y <= 960.0, "editor fits a taller 4:3 viewport: %s" % str(tall_rect))
	editor._close_modal()
	holder.queue_free()
	await process_frame

	# During-race setup path adds a shade behind the card and still fits.
	var race_holder := Control.new()
	race_holder.size = Vector2(1280, 720)
	root.add_child(race_holder)
	var race_editor := RaceSteeringEditor.new()
	race_holder.add_child(race_editor)
	race_editor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	race_editor.setup(p, true)
	await process_frame
	await process_frame
	_expect(race_editor.get_child_count() >= 2 and race_editor.get_child(0) is ColorRect,
		"during-race editor draws its own shade")
	var race_card := race_editor.get_child(1) as Control
	if race_card:
		var race_rect := race_card.get_global_rect()
		_expect(race_rect.position.y >= 0.0 and race_rect.end.y <= 720.0
			and race_rect.position.x >= 0.0 and race_rect.end.x <= 1280.0,
			"during-race editor fits 1280x720: %s" % str(race_rect))
	race_holder.queue_free()
	await process_frame

func _row_for(editor: RaceSteeringEditor, name: String) -> Dictionary:
	for row in editor._rows:
		if str(row.get("name", "")) == name:
			return row
	return {}

func _row_applied(editor: RaceSteeringEditor, name: String) -> bool:
	var row := _row_for(editor, name)
	return not row.is_empty() and (row["applied"] as Label).visible

func _row_button(editor: RaceSteeringEditor, name: String, caption: String) -> Button:
	var row := _row_for(editor, name)
	if row.is_empty():
		return null
	var button := row["apply"] as Button
	return button if button.text == caption else null

func _row_check(editor: RaceSteeringEditor, name: String) -> CheckButton:
	var row := _row_for(editor, name)
	return row.get("check") as CheckButton if not row.is_empty() else null

func _find_button(scope: Node, caption: String) -> Button:
	for node in scope.find_children("*", "Button", true, false):
		var button := node as Button
		if button and button.text == caption and button.is_visible_in_tree():
			return button
	return null

func _find_line_edit(scope: Node) -> LineEdit:
	for node in scope.find_children("*", "LineEdit", true, false):
		var edit := node as LineEdit
		if edit and edit.is_visible_in_tree():
			return edit
	return null

func _expect(condition: bool, description: String) -> bool:
	if not condition:
		_failures += 1
		push_error("KEYBOARD_STEER_VERIFY %s" % description)
	return condition

func _backup(path: String) -> String:
	if not FileAccess.file_exists(path):
		return ""
	return FileAccess.get_file_as_string(path)

func _restore(path: String, backup: String) -> void:
	if backup.is_empty():
		if FileAccess.file_exists(path):
			DirAccess.remove_absolute(ProjectSettings.globalize_path(path))
		return
	var file := FileAccess.open(path, FileAccess.WRITE)
	if file:
		file.store_string(backup)
		file.close()

func _wipe_dir(path: String) -> void:
	var absolute := ProjectSettings.globalize_path(path)
	if not DirAccess.dir_exists_absolute(absolute):
		return
	for name in DirAccess.get_files_at(absolute):
		DirAccess.remove_absolute(absolute.path_join(name))
	DirAccess.remove_absolute(absolute)
