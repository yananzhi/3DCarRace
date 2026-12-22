class_name ReplayPackage
extends RefCounted
## .drr v1 exchange format (spec §3): fixed 16-byte header (DRR1, major:u16,
## minor:u16, manifest_bytes:u32, block_count:u32), UTF-8 JSON manifest, then the
## block directory's binary blocks in order. Import validates everything before
## writing; duplicate (recording_id, chunk_no) imports dedupe, conflicting chunk
## content either blocks the import or lands as a clearly-sourced copy.

const MAJOR := 1
const MINOR := 1
const HEADER_BYTES := 16

static func can_merge(a: Dictionary, b: Dictionary) -> bool:
	if is_conflict_copy(a) or is_conflict_copy(b):
		return false
	var race_id := str(a.get("race_id", ""))
	if race_id.is_empty() or race_id != str(b.get("race_id", "")):
		return false
	if str(a.get("track_id", "")) != str(b.get("track_id", "")):
		return false
	if int(a.get("layout_revision", 1)) != int(b.get("layout_revision", 1)):
		return false
	if str(a.get("time_base", "")) != str(b.get("time_base", "")):
		return false
	var rules_a: Variant = a.get("rules", {})
	var rules_b: Variant = b.get("rules", {})
	if rules_a is Dictionary and rules_b is Dictionary \
			and not (rules_a as Dictionary).is_empty() and not (rules_b as Dictionary).is_empty() \
			and rules_a != rules_b:
		return false
	return int(a.get("participant_slot", 0)) != int(b.get("participant_slot", 0))

static func race_session_key(rec: Dictionary) -> String:
	var race_id := str(rec.get("race_id", ""))
	if race_id.is_empty() or is_conflict_copy(rec):
		return ""
	return "%s|%s@%d|%s" % [race_id, str(rec.get("track_id", "")),
		int(rec.get("layout_revision", 1)), str(rec.get("time_base", ""))]

static func is_conflict_copy(rec: Dictionary) -> bool:
	return not str(rec.get("source_recording_id", "")).is_empty()

static func shadow_eligibility(store: ReplayStore, lap_id: String) -> Dictionary:
	var lap := store.lap(lap_id)
	if lap.is_empty():
		return {"ok": false, "reason": "记录不存在"}
	if bool(lap.get("trace_deleted", false)):
		return {"ok": false, "reason": "这圈的轨迹已删除"}
	if str(lap.get("status", "")) != "complete":
		return {"ok": false, "reason": "只有完整圈可以作影子"}
	if (lap.get("start_anchor", {}) as Dictionary).is_empty() or (lap.get("end_anchor", {}) as Dictionary).is_empty():
		return {"ok": false, "reason": "这圈缺少起终点锚点"}
	var track := PlaybackTrack.new(store, str(lap.get("recording_id", "")))
	var start_us := int(lap.get("lap_start_us", 0))
	var end_us := int(lap.get("lap_end_us", 0))
	if end_us <= start_us:
		return {"ok": false, "reason": "这圈时间不完整"}
	# Anchors sit between samples; allow half a frame of slack at both ends.
	if not track.covers_span(start_us, end_us):
		return {"ok": false, "reason": "这圈有缺录，不能作影子"}
	return {"ok": true, "reason": ""}

static func export_package(store: ReplayStore, recording_ids: Array, path: String,
		include_local_notes := false, lap_ids: Array = []) -> Dictionary:
	var manifest := {"format": MAJOR, "minor": MINOR,
		"exported_at_ms": int(Time.get_unix_time_from_system() * 1000.0),
		"recordings": [], "laps": [], "events": [], "blocks": []}
	var blobs: Array = []
	var offset := 0
	# lap_ids selects an independent lap export; recording_ids without lap_ids
	# exports the whole recording (a practice lap or a fixed-lap race timeline).
	var lap_scope := {}
	for raw_lap_id in lap_ids:
		var scoped_lap := store.lap(str(raw_lap_id))
		if scoped_lap.is_empty():
			continue
		var scoped_rec := str(scoped_lap.get("recording_id", ""))
		if not lap_scope.has(scoped_rec):
			lap_scope[scoped_rec] = {}
		(lap_scope[scoped_rec] as Dictionary)[str(scoped_lap.get("lap_id", ""))] = true
	var requested: Array = []
	for raw_rec_id in recording_ids:
		requested.append(str(raw_rec_id))
	if requested.is_empty() and not lap_ids.is_empty():
		for scoped_rec in lap_scope:
			requested.append(str(scoped_rec))
	for raw_rec_id in requested:
		var rec_id := str(raw_rec_id)
		var rec := store.recording(rec_id)
		if rec.is_empty():
			continue
		if not lap_ids.is_empty() and not lap_scope.has(rec_id):
			continue
		rec = rec.duplicate(true)
		var selected_laps: Array = []
		for lap in store.laps_of_recording(rec_id):
			if lap_ids.is_empty() or (lap_scope[rec_id] as Dictionary).has(str(lap.get("lap_id", ""))):
				selected_laps.append((lap as Dictionary).duplicate(true))
		if not lap_ids.is_empty() and selected_laps.is_empty():
			continue
		if not include_local_notes:
			rec.erase("name_local")
			rec.erase("note_local")
			rec["favorite"] = false
		rec["byte_len"] = 0
		manifest["recordings"].append(rec)
		var selected_lap_ids := {}
		var prefix_lap_starts := {}
		for lap in selected_laps:
			var row: Dictionary = (lap as Dictionary).duplicate(true)
			if not include_local_notes:
				row.erase("name_local")
				row.erase("note_local")
				row["favorite"] = false
			manifest["laps"].append(row)
			selected_lap_ids[str(row.get("lap_id", ""))] = true
			if bool(row.get("has_prefix", false)):
				prefix_lap_starts[str(row.get("lap_id", ""))] = int(row.get("lap_start_us", 0))
		for ev in store.events_of_recording(str(rec_id)):
			manifest["events"].append((ev as Dictionary).duplicate(true))
		for meta in store.chunks_of_recording_view(rec_id):
			if not lap_ids.is_empty():
				var meta_lap := str(meta.get("lap_id", ""))
				var include := selected_lap_ids.has(meta_lap)
				if not include and meta_lap.is_empty():
					# Run-up prefix of a selected start lap belongs to that lap.
					for _start_lap in prefix_lap_starts:
						if int(meta.get("t1_us", 0)) <= int(prefix_lap_starts[_start_lap]) + 20000:
							include = true
							break
				if not include:
					continue
			var bytes := store.chunk_bytes_by_meta(meta)
			if bytes.is_empty():
				continue
			var entry := {"recording_id": rec_id, "chunk_no": int(meta["chunk_no"]),
				"offset": offset, "byte_len": bytes.size(),
				"first_tick": int(meta["first_tick"]), "frame_count": int(meta["frame_count"]),
				"t0_us": int(meta["t0_us"]), "t1_us": int(meta["t1_us"]),
				"lap_id": str(meta.get("lap_id", "")),
				"gap_reason": str(meta.get("gap_reason", "")),
				"crc": int(meta.get("crc", 0))}
			manifest["blocks"].append(entry)
			blobs.append(bytes)
			offset += bytes.size()
	if (manifest["recordings"] as Array).is_empty():
		return {"ok": false, "error": "没有可导出的记录", "blocks": 0, "recordings": 0}
	var manifest_text := JSON.stringify(manifest)
	var out := PackedByteArray()
	out.resize(HEADER_BYTES)
	out[0] = 0x44
	out[1] = 0x52
	out[2] = 0x52
	out[3] = 0x31
	out.encode_u16(4, MAJOR)
	out.encode_u16(6, MINOR)
	out.encode_u32(8, manifest_text.to_utf8_buffer().size())
	out.encode_u32(12, blobs.size())
	out.append_array(manifest_text.to_utf8_buffer())
	for blob in blobs:
		out.append_array(blob)
	var tmp := path + ".tmp"
	var file := FileAccess.open(tmp, FileAccess.WRITE)
	if not file:
		return {"ok": false, "error": "无法写入导出文件：%s" % FileAccess.get_open_error()}
	file.store_buffer(out)
	file.flush()
	file.close()
	var err := DirAccess.rename_absolute(ProjectSettings.globalize_path(tmp),
		ProjectSettings.globalize_path(path))
	if err != OK:
		DirAccess.remove_absolute(ProjectSettings.globalize_path(tmp))
		return {"ok": false, "error": "导出文件发布失败"}
	return {"ok": true, "error": "", "blocks": blobs.size(),
		"recordings": manifest["recordings"].size()}

static func _read_package(path: String) -> Dictionary:
	var bad := {"ok": false, "error": "", "manifest": {}, "blobs": []}
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		bad["error"] = "打不开文件（可能已被移动或删除）"
		return bad
	var data := file.get_buffer(int(file.get_length()))
	file.close()
	if data.size() < HEADER_BYTES or data[0] != 0x44 or data[1] != 0x52 or data[2] != 0x52 or data[3] != 0x31:
		bad["error"] = "不是有效的 .drr 记录包"
		return bad
	var major := data.decode_u16(4)
	var manifest_bytes := data.decode_u32(8)
	var block_count := data.decode_u32(12)
	if major != MAJOR:
		bad["error"] = "记录包版本过新（主版本 %d），当前版本不支持" % major
		bad["unsupported_major"] = true
		return bad
	if HEADER_BYTES + int(manifest_bytes) > data.size():
		bad["error"] = "记录包已损坏（清单长度异常）"
		return bad
	var manifest: Variant = JSON.parse_string(data.slice(HEADER_BYTES, HEADER_BYTES + manifest_bytes).get_string_from_utf8())
	if not manifest is Dictionary:
		bad["error"] = "记录包清单损坏"
		return bad
	var manifest_dict: Dictionary = manifest
	var recordings: Variant = manifest_dict.get("recordings", [])
	var laps: Variant = manifest_dict.get("laps", [])
	var events: Variant = manifest_dict.get("events", [])
	var dir: Variant = manifest_dict.get("blocks", [])
	if not (recordings is Array) or not (laps is Array) or not (events is Array) or not (dir is Array):
		bad["error"] = "记录包清单结构损坏"
		return bad
	if (dir as Array).size() != block_count:
		bad["error"] = "记录包块目录不一致"
		return bad
	var rec_ids := {}
	for rec in recordings:
		if not rec is Dictionary:
			bad["error"] = "记录清单损坏"
			return bad
		var rec_id := str((rec as Dictionary).get("recording_id", ""))
		if rec_id.is_empty() or rec_ids.has(rec_id):
			bad["error"] = "记录清单包含空 ID 或重复 ID"
			return bad
		rec_ids[rec_id] = true
	var lap_ids := {}
	for lap in laps:
		if not lap is Dictionary:
			bad["error"] = "圈清单损坏"
			return bad
		var lap_id := str((lap as Dictionary).get("lap_id", ""))
		var rec_id := str((lap as Dictionary).get("recording_id", ""))
		if lap_id.is_empty() or lap_ids.has(lap_id) or not rec_ids.has(rec_id):
			bad["error"] = "圈清单引用了无效录制或重复圈 ID"
			return bad
		lap_ids[lap_id] = true
	for ev in events:
		if not ev is Dictionary or not rec_ids.has(str((ev as Dictionary).get("recording_id", ""))):
			bad["error"] = "事件清单引用了不存在的录制"
			return bad
	var bin_start := HEADER_BYTES + int(manifest_bytes)
	var spans: Array = []
	var blobs: Array = []
	var seen_keys := {}
	for entry in dir:
		if not entry is Dictionary:
			bad["error"] = "记录包块目录损坏"
			return bad
		var e: Dictionary = entry
		var off := int(e.get("offset", -1))
		var len := int(e.get("byte_len", -1))
		if off < 0 or len <= 0 or bin_start + off + len > data.size():
			bad["error"] = "记录包块越界"
			return bad
		var entry_rec := str(e.get("recording_id", ""))
		var entry_chunk := int(e.get("chunk_no", -1))
		var key := "%s|%d" % [entry_rec, entry_chunk]
		if entry_rec.is_empty() or entry_chunk < 0 or seen_keys.has(key):
			bad["error"] = "记录包块目录包含重复或无效块键"
			return bad
		seen_keys[key] = true
		if not rec_ids.has(entry_rec):
			bad["error"] = "记录包块引用了不存在的录制"
			return bad
		var entry_lap := str(e.get("lap_id", ""))
		if not entry_lap.is_empty() and not lap_ids.has(entry_lap):
			bad["error"] = "记录包块引用了不存在的圈"
			return bad
		if int(e.get("t0_us", 0)) > int(e.get("t1_us", 0)):
			bad["error"] = "记录包块时间范围无效"
			return bad
		spans.append([off, off + len])
		var blob := data.slice(bin_start + off, bin_start + off + len)
		var decoded := ReplayChunkCodec.decode(blob)
		if not bool(decoded.get("ok", false)):
			bad["error"] = "记录包中有块校验失败"
			return bad
		if int(decoded["first_tick"]) != int(e.get("first_tick", -1)) \
				or int(decoded["frame_count"]) != int(e.get("frame_count", -1)):
			bad["error"] = "记录包块与清单不一致"
			return bad
		blobs.append(blob)
	spans.sort()
	for i in range(1, spans.size()):
		if int(spans[i][0]) < int(spans[i - 1][1]):
			bad["error"] = "记录包块目录重叠"
			return bad
	bad["ok"] = true
	bad["manifest"] = manifest
	bad["blobs"] = blobs
	return bad

static func preview(path: String, store: ReplayStore) -> Dictionary:
	var read := _read_package(path)
	if not bool(read.get("ok", false)):
		return {"ok": false, "error": str(read.get("error", "读取失败")),
			"unsupported_major": bool(read.get("unsupported_major", false))}
	var manifest: Dictionary = read["manifest"]
	var summary := {"recordings": [], "blocks": int((manifest["blocks"] as Array).size()),
		"new_recordings": 0, "duplicate_blocks": 0, "new_blocks": 0, "conflicts": [],
		"locally_deleted_blocks": 0,
		"new_laps": 0, "laps": (manifest.get("laps", []) as Array).size()}
	var blobs: Array = read["blobs"]
	var existing_by_rec := {}
	for raw_rec in manifest.get("recordings", []):
		var rid := str((raw_rec as Dictionary).get("recording_id", ""))
		var known := {}
		for meta in store.chunks_of_recording(rid):
			known[int(meta.get("chunk_no", 0))] = meta
		existing_by_rec[rid] = known
	for i in (manifest["blocks"] as Array).size():
		var entry: Dictionary = (manifest["blocks"] as Array)[i]
		var rid := str(entry["recording_id"])
		var chunk_no := int(entry["chunk_no"])
		var key := "%s|%d" % [rid, chunk_no]
		var known: Dictionary = existing_by_rec.get(rid, {})
		if _is_locally_deleted_block(store, entry):
			summary["locally_deleted_blocks"] += 1
		elif not known.has(chunk_no):
			summary["new_blocks"] += 1
		else:
			var have := store.chunk_bytes_by_meta(known[chunk_no])
			if have == blobs[i]:
				summary["duplicate_blocks"] += 1
			else:
				summary["conflicts"].append(key)
	for lap in manifest.get("laps", []):
		if store.lap(str((lap as Dictionary).get("lap_id", ""))).is_empty():
			summary["new_laps"] += 1
	for rec in manifest["recordings"]:
		summary["recordings"].append({
			"recording_id": str(rec.get("recording_id", "")),
			"driver_name": str(rec.get("driver_name", "")),
			"car_id": str(rec.get("car_id", "")),
			"track_id": str(rec.get("track_id", "")),
			"layout_revision": int(rec.get("layout_revision", 1)),
			"mode": str(rec.get("mode", "")),
			"race_id": str(rec.get("race_id", "")),
			"exists": not store.recording(str(rec.get("recording_id", ""))).is_empty(),
		})
		if not summary["recordings"].back()["exists"]:
			summary["new_recordings"] += 1
	return {"ok": true, "error": "", "summary": summary}

static func import_package(path: String, store: ReplayStore,
		keep_conflicts_as_copy := false) -> Dictionary:
	var read := _read_package(path)
	if not bool(read.get("ok", false)):
		return {"ok": false, "error": str(read.get("error", "读取失败"))}
	var manifest: Dictionary = read["manifest"]
	var blobs: Array = read["blobs"]
	var done := {"ok": true, "error": "", "imported_recordings": 0,
		"added_blocks": 0, "skipped_blocks": 0, "conflicts": []}
	var blob_by_key := {}
	var entries: Array = manifest["blocks"]
	for i in entries.size():
		var e: Dictionary = entries[i]
		blob_by_key["%s|%d" % [str(e["recording_id"]), int(e["chunk_no"])]] = blobs[i]
	var laps_by_rec := {}
	for lap in manifest.get("laps", []):
		var rid := str((lap as Dictionary).get("recording_id", ""))
		if not laps_by_rec.has(rid):
			laps_by_rec[rid] = []
		(laps_by_rec[rid] as Array).append(lap)
	var events_by_rec := {}
	for ev in manifest.get("events", []):
		var rid := str((ev as Dictionary).get("recording_id", ""))
		if not events_by_rec.has(rid):
			events_by_rec[rid] = []
		(events_by_rec[rid] as Array).append(ev)
	# Preflight every recording before writing anything. Conflicts never leave a
	# partially imported package behind.
	var planned: Array = []
	var all_conflicts: Array = []
	for rec in manifest.get("recordings", []):
		var rec_id := str(rec.get("recording_id", ""))
		var existing := store.recording(rec_id)
		var my_entries: Array = []
		for e in entries:
			if str((e as Dictionary)["recording_id"]) == rec_id:
				my_entries.append(e)
		my_entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a["chunk_no"]) < int(b["chunk_no"]))
		var conflict_keys: Array = []
		for e in my_entries:
			if _is_locally_deleted_block(store, e):
				continue
			var key := "%s|%d" % [rec_id, int(e["chunk_no"])]
			var have := store.chunk_bytes(rec_id, int(e["chunk_no"]))
			var blob: PackedByteArray = blob_by_key[key]
			if not have.is_empty() and have != blob:
				conflict_keys.append(key)
		if not conflict_keys.is_empty() and not keep_conflicts_as_copy:
			all_conflicts.append_array(conflict_keys)
		planned.append({"rec": rec, "existing": existing, "entries": my_entries,
			"conflict_keys": conflict_keys})
	if not all_conflicts.is_empty():
		done["ok"] = false
		done["error"] = "导入内容与本机已有记录冲突（%d 块），未写入" % all_conflicts.size()
		done["conflicts"] = all_conflicts
		return done
	var batches: Array = []
	for item in planned:
		var rec: Dictionary = item["rec"]
		var rec_id := str(rec.get("recording_id", ""))
		var existing: Dictionary = item["existing"]
		var my_entries: Array = item["entries"]
		var conflict_keys: Array = item["conflict_keys"]
		var copying := not conflict_keys.is_empty() and keep_conflicts_as_copy and not existing.is_empty()
		var target_rec: Dictionary
		var lap_remap := {}
		if copying:
			target_rec = rec.duplicate(true)
			var new_rec_id := ReplayStore.new_id("rec")
			target_rec["recording_id"] = new_rec_id
			target_rec["source_recording_id"] = rec_id
			target_rec["origin"] = "import_copy"
			target_rec["driver_is_local"] = false
			target_rec["byte_len"] = 0
			for lap in laps_by_rec.get(rec_id, []):
				lap_remap[str((lap as Dictionary).get("lap_id", ""))] = ReplayStore.new_id("lap")
		elif existing.is_empty():
			target_rec = rec.duplicate(true)
			target_rec["origin"] = "import"
			target_rec["driver_is_local"] = false
			target_rec["byte_len"] = 0
		else:
			target_rec = _merge_import_recording(existing, rec)
		var target_rec_id := str(target_rec.get("recording_id", ""))
		var fresh: Array = []
		for e in my_entries:
			if not copying and _is_locally_deleted_block(store, e):
				done["skipped_blocks"] += 1
				continue
			var key := "%s|%d" % [rec_id, int(e["chunk_no"])]
			var have := store.chunk_bytes(rec_id, int(e["chunk_no"]))
			if copying or have.is_empty():
				fresh.append(e)
			else:
				done["skipped_blocks"] += 1
		var chunks_out: Array = []
		for e in fresh:
			var key := "%s|%d" % [rec_id, int(e["chunk_no"])]
			var meta := _import_chunk_meta(e, blob_by_key[key], target_rec_id, lap_remap)
			chunks_out.append({"meta": meta, "bytes": blob_by_key[key]})
			done["added_blocks"] += 1
		var lap_rows: Array = []
		for lap in laps_by_rec.get(rec_id, []):
			var row: Dictionary
			if copying:
				row = (lap as Dictionary).duplicate(true)
				var old_lap_id := str(row.get("lap_id", ""))
				row["source_lap_id"] = old_lap_id
				row["lap_id"] = lap_remap.get(old_lap_id, ReplayStore.new_id("lap"))
				row["recording_id"] = target_rec_id
			else:
				row = _merge_import_lap(store.lap(str((lap as Dictionary).get("lap_id", ""))),
					lap as Dictionary)
				row["recording_id"] = target_rec_id
			lap_rows.append(row)
		var event_rows: Array = []
		for ev in events_by_rec.get(rec_id, []):
			var row: Dictionary = (ev as Dictionary).duplicate(true)
			if copying:
				row["event_id"] = ReplayStore.new_id("evt")
			row["recording_id"] = target_rec_id
			event_rows.append(row)
		batches.append({"recording": target_rec, "laps": lap_rows,
			"chunks": chunks_out, "events": event_rows})
		done["imported_recordings"] += 1
		if copying:
			done["conflicts"].append_array(conflict_keys)
	if not batches.is_empty() and not store.commit_batches(batches):
		done["ok"] = false
		done["error"] = "写回记录库失败"
		done["added_blocks"] = 0
		return done
	return done

static func _is_locally_deleted_block(store: ReplayStore, entry: Dictionary) -> bool:
	var lap := store.lap_view(str(entry.get("lap_id", "")))
	return bool(lap.get("trace_deleted", false)) and lap.get("recording_id") == entry["recording_id"]

static func _merge_import_recording(existing: Dictionary, imported: Dictionary) -> Dictionary:
	var target := existing.duplicate(true)
	for key in ["name_local", "note_local"]:
		if str(target.get(key, "")).is_empty() and not str(imported.get(key, "")).is_empty():
			target[key] = str(imported[key])
	var old_first := int(target.get("first_tick", -1))
	var new_first := int(imported.get("first_tick", -1))
	if new_first >= 0 and (old_first < 0 or new_first < old_first):
		target["first_tick"] = new_first
	target["last_tick"] = maxi(int(target.get("last_tick", -1)), int(imported.get("last_tick", -1)))
	if str(target.get("status", "")) in ["interrupted", "open"] \
			and not str(imported.get("status", "")).is_empty():
		target["status"] = str(imported["status"])
	target["content_rev"] = int(existing.get("content_rev", 0)) + 1
	return target

static func _merge_import_lap(existing: Dictionary, imported: Dictionary) -> Dictionary:
	if existing.is_empty():
		return imported.duplicate(true)
	var target := imported.duplicate(true)
	for key in ["name_local", "note_local"]:
		if not str(existing.get(key, "")).is_empty():
			target[key] = existing[key]
	for key in ["favorite", "hidden", "trace_deleted"]:
		if existing.has(key):
			target[key] = existing[key]
	if str(existing.get("status", "")) == "complete" and str(target.get("status", "")) != "complete":
		target = existing.duplicate(true)
	return target

static func _import_chunk_meta(entry: Dictionary, blob: PackedByteArray,
		target_recording_id: String, lap_remap: Dictionary) -> Dictionary:
	var decoded := ReplayChunkCodec.decode(blob)
	var frames: Array = decoded.get("frames", [])
	var lo := Vector3.ZERO
	var hi := Vector3.ZERO
	var prog_lo := ReplayChunkCodec.PROGRESS_UNKNOWN
	var prog_hi := ReplayChunkCodec.PROGRESS_UNKNOWN
	if not frames.is_empty():
		lo = frames[0]["pos"]
		hi = frames[0]["pos"]
		for f in frames:
			lo = lo.min(f["pos"])
			hi = hi.max(f["pos"])
			var pc := int(f.get("prog_cm", ReplayChunkCodec.PROGRESS_UNKNOWN))
			if pc != ReplayChunkCodec.PROGRESS_UNKNOWN:
				if prog_lo == ReplayChunkCodec.PROGRESS_UNKNOWN:
					prog_lo = pc
					prog_hi = pc
				else:
					prog_lo = mini(prog_lo, pc)
					prog_hi = maxi(prog_hi, pc)
	var old_lap := str(entry.get("lap_id", ""))
	return {
		"recording_id": target_recording_id,
		"chunk_no": int(entry["chunk_no"]),
		"first_tick": int(entry["first_tick"]),
		"frame_count": int(entry["frame_count"]),
		"t0_us": int(entry["t0_us"]),
		"t1_us": int(entry["t1_us"]),
		"lap_id": str(lap_remap.get(old_lap, old_lap)),
		"gap_reason": str(entry.get("gap_reason", "")),
		"gap_before": str(entry.get("gap_reason", "")) != "",
		"bbox_min": [lo.x, lo.y, lo.z],
		"bbox_max": [hi.x, hi.y, hi.z],
		"prog_min_cm": prog_lo if prog_lo != ReplayChunkCodec.PROGRESS_UNKNOWN else 0,
		"prog_max_cm": prog_hi if prog_hi != ReplayChunkCodec.PROGRESS_UNKNOWN else 0,
		"crc": int(entry.get("crc", 0)),
		"byte_len": blob.size(),
	}
