class_name SegmentQuery
extends RefCounted
## A/B segment timing planes and passage pairing (spec §4).
## A plane is {center:Vector3, normal:Vector3 (forward), half_width:float,
## y_min:float, y_max:float (relative to center), s_cm:int (-1 unknown)}.
## Crossings are interpolated between adjacent frames with a 0.25 m hysteresis
## band against jitter at the plane. Pairing: positive A starts (or restarts) a
## pending passage, negative A cancels it, positive B completes it; gaps always
## end a pending passage, teleports mark it has_reset (hidden by default).

const HYSTERESIS_M := 0.25
const PLANE_MARGIN_M := 6.0

static func make_plane(center: Vector3, normal: Vector3, half_width: float,
		y_min := -1.0, y_max := 4.0, s_cm := -1) -> Dictionary:
	return {"center": center, "normal": normal.normalized(),
		"half_width": half_width, "y_min": y_min, "y_max": y_max, "s_cm": s_cm}

static func plane_from_track(track: RaceTrack, s_m: float, half_width := -1.0) -> Dictionary:
	var center := track.position_at(s_m)
	var width := half_width
	if width < 0.0:
		width = track.half_width_at(fposmod(s_m, track.length)) + track.shoulder_width_at(fposmod(s_m, track.length))
	return make_plane(center, track.forward_at(s_m), width, -1.0, 4.0, int(round(fposmod(s_m, track.length) * 100.0)))

static func _axis(plane: Dictionary) -> Vector3:
	var n: Vector3 = plane["normal"]
	var lat := n.cross(Vector3.UP)
	if lat.length_squared() < 0.0001:
		lat = Vector3.RIGHT
	return lat.normalized()

static func _signed(plane: Dictionary, pos: Vector3) -> float:
	return (pos - (plane["center"] as Vector3)).dot(plane["normal"])

static func plane_box(plane: Dictionary, pad := PLANE_MARGIN_M) -> AABB:
	var center: Vector3 = plane["center"]
	var n: Vector3 = plane["normal"]
	var lat := _axis(plane)
	var hw := float(plane["half_width"]) + 2.0
	var corners: Array[Vector3] = []
	for sn in [-1.0, 1.0]:
		for sl in [-1.0, 1.0]:
			var p: Vector3 = center + n * float(sn) * pad + lat * float(sl) * hw
			corners.append(Vector3(p.x, center.y + float(plane["y_min"]) - 2.0, p.z))
			corners.append(Vector3(p.x, center.y + float(plane["y_max"]) + 2.0, p.z))
	var lo := corners[0]
	var hi := corners[0]
	for c in corners:
		lo = lo.min(c)
		hi = hi.max(c)
	return AABB(lo, hi - lo)

static func _inside(plane: Dictionary, pos: Vector3) -> bool:
	var rel := pos - (plane["center"] as Vector3)
	var lateral := absf(rel.dot(_axis(plane)))
	return lateral <= float(plane["half_width"]) and rel.y >= float(plane["y_min"]) \
		and rel.y <= float(plane["y_max"])

static func _crossing_between(plane: Dictionary, a: Dictionary, b: Dictionary,
		armed_neg: bool, armed_pos: bool) -> Dictionary:
	var pa: Vector3 = a["pos"]
	var pb: Vector3 = b["pos"]
	var d0 := _signed(plane, pa)
	var d1 := _signed(plane, pb)
	if d0 < -HYSTERESIS_M:
		armed_neg = true
	if d0 > HYSTERESIS_M:
		armed_pos = true
	var dir := 0
	if d0 < 0.0 and d1 >= 0.0 and armed_neg:
		dir = 1
	elif d0 > 0.0 and d1 <= 0.0 and armed_pos:
		dir = -1
	if dir == 0:
		return {"dir": 0, "armed_neg": armed_neg, "armed_pos": armed_pos}
	var f := clampf(d0 / (d0 - d1), 0.0, 1.0) if d0 != d1 else 0.0
	var point := pa.lerp(pb, f)
	if not _inside(plane, point):
		return {"dir": 0, "armed_neg": armed_neg, "armed_pos": armed_pos}
	var tickf := lerpf(float(a["tick"]), float(b["tick"]), f)
	var va: Vector3 = a["vel"]
	var vb: Vector3 = b["vel"]
	var speed := va.lerp(vb, f).length()
	return {"dir": dir, "armed_neg": armed_neg, "armed_pos": armed_pos,
		"t_us": ReplayChunkCodec.tick_to_us(int(round(tickf))) if f == 0.0 or f == 1.0 else int(round(tickf * 1000000.0 / 60.0)),
		"tick": tickf, "speed_kph": speed * 3.6, "pos": point}

## Omitting car_ids allows all cars. An explicit empty list selects none.
## Runs a query. opts: {car_ids:Array, layout_revision:int,
## include_resets:bool, include_hidden:bool, include_others:bool, flying_only:bool}
static func query(store: ReplayStore, plane_a: Dictionary, plane_b: Dictionary,
		opts: Dictionary = {}) -> Dictionary:
	store.begin_bulk_read()
	var passages: Array = []
	var excluded := {"reset": 0, "incomplete": 0, "hidden": 0, "filter": 0}
	var scanned := 0
	var cancel_token: Variant = opts.get("_cancel", null)
	var streams := _streams(store, opts)
	var box := plane_box(plane_a).merge(plane_box(plane_b))
	var cancelled := false
	for stream in streams:
		if _is_cancelled(cancel_token):
			cancelled = true
			break
		scanned += 1
		var found := _query_stream(store, stream, plane_a, plane_b, box, opts,
			excluded, cancel_token)
		passages.append_array(found)
		if _is_cancelled(cancel_token):
			cancelled = true
			break
	passages.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["duration_us"]) != int(b["duration_us"]):
			return int(a["duration_us"]) < int(b["duration_us"])
		if int(a["recorded_at_ms"]) != int(b["recorded_at_ms"]):
			return int(a["recorded_at_ms"]) < int(b["recorded_at_ms"])
		if str(a["recording_ids"][0]) != str(b["recording_ids"][0]):
			return str(a["recording_ids"][0]) < str(b["recording_ids"][0])
		return int(a["t_a_us"]) < int(b["t_a_us"]))
	store.end_bulk_read()
	if cancelled:
		return {"passages": [], "total": 0, "excluded": excluded,
			"scanned_streams": scanned, "cancelled": true}
	return {"passages": passages, "total": passages.size(),
		"excluded": excluded, "scanned_streams": scanned}

static func _is_cancelled(token: Variant) -> bool:
	return token is Dictionary and bool((token as Dictionary).get("cancelled", false))

static func stream_groups(store: ReplayStore, opts: Dictionary) -> Array:
	return _streams(store, opts)

static func sort_passages(passages: Array) -> void:
	passages.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["duration_us"]) != int(b["duration_us"]):
			return int(a["duration_us"]) < int(b["duration_us"])
		if int(a["recorded_at_ms"]) != int(b["recorded_at_ms"]):
			return int(a["recorded_at_ms"]) < int(b["recorded_at_ms"])
		if str(a["recording_ids"][0]) != str(b["recording_ids"][0]):
			return str(a["recording_ids"][0]) < str(b["recording_ids"][0])
		return int(a["t_a_us"]) < int(b["t_a_us"]))

## Worker-thread entry: opens its own read-only store snapshot from disk.
## rec_ids restricts the stream set. The caller assigns whole streams to shards.
static func query_shard(root: String, rec_ids: Array, plane_a: Dictionary,
		plane_b: Dictionary, opts: Dictionary, cancel_token: Variant = null) -> Dictionary:
	if _is_cancelled(cancel_token):
		return {"passages": [], "cancelled": true}
	var store := ReplayStore.new()
	store.set_root(root)
	store.set_read_only(true)
	store.set_recording_filter(rec_ids)
	var shard_opts := opts.duplicate(true)
	shard_opts["_only_recordings"] = rec_ids
	shard_opts["_cancel"] = cancel_token
	return query(store, plane_a, plane_b, shard_opts)

static func _streams(store: ReplayStore, opts: Dictionary) -> Array:
	var out: Array = []
	var by_practice := {}
	var filter_cars := opts.has("car_ids")
	var car_filter: Array = opts.get("car_ids", [])
	var layout_req := int(opts.get("layout_revision", -1))
	var track_req := str(opts.get("track_id", ""))
	var include_others := bool(opts.get("include_others", false))
	var only: Array = opts.get("_only_recordings", [])
	for rec in store.recordings_view():
		if not only.is_empty() and not only.has(str(rec.get("recording_id", ""))):
			continue
		if filter_cars and not car_filter.has(str(rec.get("car_id", ""))):
			continue
		if not track_req.is_empty() and str(rec.get("track_id", "")) != track_req:
			continue
		if layout_req >= 0 and int(rec.get("layout_revision", 1)) != layout_req:
			continue
		if not include_others and not bool(rec.get("driver_is_local", true)):
			continue
		var mode := str(rec.get("mode", ""))
		if mode == "practice_lap":
			var key := str(rec.get("practice_id", ""))
			var run_id := str((rec.get("rules", {}) as Dictionary).get("practice_run_id", ""))
			if not key.is_empty() and not run_id.is_empty():
				key += ":" + run_id
			if key.is_empty() or ReplayPackage.is_conflict_copy(rec):
				out.append([rec])
			else:
				if not by_practice.has(key):
					by_practice[key] = []
				by_practice[key].append(rec)
		else:
			out.append([rec])
	for key in by_practice:
		var group: Array = by_practice[key]
		group.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
			return int(a.get("first_lap_number", 0)) < int(b.get("first_lap_number", 0)))
		out.append(group)
	return out

static func _lap_lookup(store: ReplayStore, stream: Array) -> Array:
	# Sorted tick spans [first_tick, last_tick, lap_id]. Collapse all chunks of
	# one lap into a single span (a 90 s lap has ~45 blocks).
	var spans: Array = []
	for rec in stream:
		var rid := str(rec["recording_id"])
		var by_lap := {}
		for meta in store.chunks_of_recording_view(rid):
			var lap_id := str(meta.get("lap_id", ""))
			if lap_id.is_empty():
				continue
			var first := int(meta["first_tick"])
			var last := first + int(meta["frame_count"]) - 1
			if not by_lap.has(lap_id):
				by_lap[lap_id] = [first, last]
			else:
				var span: Array = by_lap[lap_id]
				if first < int(span[0]):
					span[0] = first
				if last > int(span[1]):
					span[1] = last
		for lap_id in by_lap:
			var lap_span: Array = by_lap[lap_id]
			spans.append([int(lap_span[0]), int(lap_span[1]), str(lap_id)])
	spans.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
	return spans

static func _query_stream(store: ReplayStore, stream: Array, plane_a: Dictionary,
		plane_b: Dictionary, _box: AABB, opts: Dictionary, excluded: Dictionary,
		cancel_token: Variant = null) -> Array:
	if _is_cancelled(cancel_token):
		return []
	var frames: Array = []
	var a_box := plane_box(plane_a)
	var b_box := plane_box(plane_b)
	var needs_sort := false
	var last_stream_tick := -1
	for rec in stream:
		if _is_cancelled(cancel_token):
			return []
		var track := PlaybackTrack.new(store, str(rec["recording_id"]))
		var got := track.frames_in_boxes([a_box, b_box])
		if not got.is_empty() and int((got[0] as Dictionary)["tick"]) < last_stream_tick:
			needs_sort = true
		if not got.is_empty():
			last_stream_tick = int((got.back() as Dictionary)["tick"])
		frames.append_array(got)
	if needs_sort:
		frames.sort_custom(func(x: Dictionary, y: Dictionary) -> bool:
			return int(x["tick"]) < int(y["tick"]))
	var lap_lookup := _lap_lookup(store, stream)
	var lap_cache := {}
	var covered := _covered_intervals(store, stream)
	var reset_ticks := _reset_ticks(store, stream)
	var boundary_ticks := _boundary_ticks(store, stream)
	var out: Array = []
	var pending: Dictionary = {}
	var marker_start := _marker_crossing(store, stream, plane_a, "start_anchor")
	var marker_end := _marker_crossing(store, stream, plane_b, "end_anchor")
	var pending_has_reset := false
	var a_center: Vector3 = plane_a["center"]
	var a_normal: Vector3 = plane_a["normal"]
	var b_center: Vector3 = plane_b["center"]
	var b_normal: Vector3 = plane_b["normal"]
	var armed_a_neg := false
	var armed_a_pos := false
	var armed_b_neg := false
	var armed_b_pos := false
	var prev: Dictionary = {}
	var last_seen_tick := -1
	var cancel_check := 0
	for frame in frames:
		cancel_check += 1
		if (cancel_check & 2047) == 0 and _is_cancelled(cancel_token):
			return []
		var frame_tick := int(frame["tick"])
		if frame_tick == last_seen_tick:
			continue
		last_seen_tick = frame_tick
		if prev.is_empty() and not marker_start.is_empty() and frame_tick == roundi(float(marker_start["tick"])):
			pending = marker_start
		if not prev.is_empty():
			var tick_gap := frame_tick != int(prev["tick"]) + 1
			# Teleports are only judged between consecutive ticks; a filtered
			# span (tick gap) is judged by coverage + recorded reset events.
			var jump := false
			if not tick_gap:
				jump = (frame["pos"] as Vector3).distance_to(prev["pos"]) > RecordingSession.TELEPORT_METERS
			if tick_gap:
				# Candidate frames are bbox-filtered, so a tick span may simply be
				# unloaded middle distance. It only ends a passage when the ticks
				# are genuinely missing from the store (real gap / deleted lap).
				if _is_real_gap(covered, int(prev["tick"]), int(frame["tick"])):
					pending = {}
					pending_has_reset = false
				elif not pending.is_empty() and _any_tick_in(reset_ticks, int(prev["tick"]), int(frame["tick"])):
					pending_has_reset = true
			if jump:
				# A pose jump exactly at a lap boundary is the loop wrapping to the
				# next lap (shared anchor), not a reset: keep the pending passage and
				# simply skip crossing interpolation on that one seam segment.
				var boundary_seam := boundary_ticks.has(int(prev["tick"])) \
					or boundary_ticks.has(frame_tick)
				if not boundary_seam:
					pending_has_reset = true
			if not tick_gap and not jump:
				# Fast signed-distance gate: the full crossing routine (and its
				# dictionary allocation) only runs when the segment can cross.
				var pa: Vector3 = prev["pos"]
				var pb: Vector3 = frame["pos"]
				var ad0 := (pa - a_center).dot(a_normal)
				var ad1 := (pb - a_center).dot(a_normal)
				if ad0 < -HYSTERESIS_M:
					armed_a_neg = true
				elif ad0 > HYSTERESIS_M:
					armed_a_pos = true
				var a_cross := (ad0 < 0.0 and ad1 >= 0.0 and armed_a_neg) \
					or (ad0 > 0.0 and ad1 <= 0.0 and armed_a_pos)
				var bd0 := (pa - b_center).dot(b_normal)
				var bd1 := (pb - b_center).dot(b_normal)
				if bd0 < -HYSTERESIS_M:
					armed_b_neg = true
				elif bd0 > HYSTERESIS_M:
					armed_b_pos = true
				var b_cross := (bd0 < 0.0 and bd1 >= 0.0 and armed_b_neg) \
					or (bd0 > 0.0 and bd1 <= 0.0 and armed_b_pos)
				var ca: Dictionary = {"dir": 0}
				if a_cross:
					ca = _crossing_between(plane_a, prev, frame, armed_a_neg, armed_a_pos)
					armed_a_neg = ca["armed_neg"]
					armed_a_pos = ca["armed_pos"]
				var cb: Dictionary = {"dir": 0}
				if b_cross:
					cb = _crossing_between(plane_b, prev, frame, armed_b_neg, armed_b_pos)
					armed_b_neg = cb["armed_neg"]
					armed_b_pos = cb["armed_pos"]
				if int(ca["dir"]) == 1:
					pending = ca
					pending_has_reset = false
				elif int(ca["dir"]) == -1:
					pending = {}
					pending_has_reset = false
				if int(cb["dir"]) == 1 and not pending.is_empty():
					if not _crosses_multiple_lap_boundaries(boundary_ticks, pending["tick"], cb["tick"]):
						var passage := _make_passage(store, stream, lap_lookup, lap_cache,
							pending, cb, pending_has_reset, opts, excluded)
						if not passage.is_empty():
							out.append(passage)
					pending = {}
					pending_has_reset = false
		prev = frame
	if not pending.is_empty() and not marker_end.is_empty() \
			and float(marker_end["tick"]) > float(pending["tick"]) \
			and not _crosses_multiple_lap_boundaries(boundary_ticks, pending["tick"], marker_end["tick"]):
		var passage := _make_passage(store, stream, lap_lookup, lap_cache,
			pending, marker_end, pending_has_reset, opts, excluded)
		if not passage.is_empty():
			out.append(passage)
	return out

## A saved fragment can start/end exactly on the requested timing plane.
## Only explicit practice markers qualify; ordinary cut-off coverage cannot
## invent a crossing. Interior planes still require the usual forward crossing.
static func _marker_crossing(store: ReplayStore, stream: Array, plane: Dictionary, key: String) -> Dictionary:
	var result := {}
	for rec in stream:
		for lap in store.laps_of_recording_view(str(rec["recording_id"])):
			var anchor: Dictionary = lap.get(key, {})
			if not bool(anchor.get("practice_marker", false)) or not anchor.get("pos") is Array:
				continue
			var raw: Array = anchor["pos"]
			if raw.size() != 3:
				continue
			var pos := Vector3(float(raw[0]), float(raw[1]), float(raw[2]))
			if absf(_signed(plane, pos)) > 0.03 or not _inside(plane, pos):
				continue
			var velocity: Array = anchor.get("vel", [0.0, 0.0, 0.0])
			if velocity.size() != 3:
				continue
			if Vector3(float(velocity[0]), float(velocity[1]), float(velocity[2])).dot(plane["normal"]) < 0.0:
				continue
			if result.is_empty() or (float(anchor["tick"]) < float(result["tick"]) if key == "start_anchor" else float(anchor["tick"]) > float(result["tick"])):
				result = {"tick": float(anchor["tick"]), "t_us": int(anchor["t_us"]),
					"dir": 1, "speed_kph": float(anchor.get("speed_kph", 0.0))}
	return result

static func _covered_intervals(store: ReplayStore, stream: Array) -> Array:
	var spans: Array = []
	for rec in stream:
		for meta in store.chunks_of_recording_view(str(rec["recording_id"])):
			spans.append([int(meta["first_tick"]), int(meta["first_tick"]) + int(meta["frame_count"]) - 1])
	var sorted := true
	for i in range(1, spans.size()):
		if int((spans[i] as Array)[0]) < int((spans[i - 1] as Array)[0]):
			sorted = false
			break
	if not sorted:
		spans.sort_custom(func(a: Array, b: Array) -> bool: return int(a[0]) < int(b[0]))
	var merged: Array = []
	for span in spans:
		if not merged.is_empty() and int(span[0]) <= int(merged.back()[1]) + 1:
			merged.back()[1] = maxi(int(merged.back()[1]), int(span[1]))
		else:
			merged.append([int(span[0]), int(span[1])])
	return merged

static func _is_real_gap(covered: Array, from_tick: int, to_tick: int) -> bool:
	var cursor := from_tick + 1
	for span in covered:
		if int(span[1]) < cursor:
			continue
		if int(span[0]) > cursor:
			return cursor < to_tick
		cursor = maxi(cursor, int(span[1]) + 1)
		if cursor >= to_tick:
			return false
	return cursor < to_tick

static func _boundary_ticks(store: ReplayStore, stream: Array) -> Dictionary:
	var out := {}
	for rec in stream:
		for lap in store.laps_of_recording_view(str(rec["recording_id"])):
			for key in ["start_anchor", "end_anchor"]:
				if key == "end_anchor" and str(lap.get("status", "")) not in ["complete", "incomplete"]:
					continue
				var anchor: Dictionary = lap.get(key, {})
				if bool(anchor.get("practice_marker", false)):
					continue
				if not anchor.is_empty():
					var crossing := float(anchor.get("tick", 0.0))
					out[roundi(crossing)] = crossing
		for ev in store.events_of_recording_view(str(rec["recording_id"])):
			if str(ev.get("type", "")) == "lap_boundary":
				var tick := int(ev.get("tick", 0))
				if not out.has(tick):
					out[tick] = float(tick)
	return out

static func _crosses_multiple_lap_boundaries(boundaries: Dictionary, start: float, end: float) -> bool:
	var crossings := 0
	for boundary in boundaries.values():
		if float(boundary) > start and float(boundary) <= end:
			crossings += 1
			if crossings > 1:
				return true
	return false

static func _reset_ticks(store: ReplayStore, stream: Array) -> Array:
	var out: Array = []
	for rec in stream:
		for ev in store.events_of_recording_view(str(rec["recording_id"])):
			if str(ev.get("type", "")) == "reset":
				out.append(int(ev.get("tick", 0)))
	return out

static func _any_tick_in(ticks: Array, lo: int, hi: int) -> bool:
	for t in ticks:
		if int(t) > lo and int(t) <= hi:
			return true
	return false

static func _make_passage(store: ReplayStore, stream: Array, lap_lookup: Array,
		lap_cache: Dictionary, ca: Dictionary, cb: Dictionary, has_reset: bool,
		opts: Dictionary, excluded: Dictionary) -> Dictionary:
	if has_reset and not bool(opts.get("include_resets", false)):
		excluded["reset"] = int(excluded.get("reset", 0)) + 1
		return {}
	var tick_a := int(round(float(ca["tick"])))
	var tick_b := int(round(float(cb["tick"])))
	var lap_a := _lap_of(lap_cache, store, lap_lookup, tick_a)
	var lap_b := _lap_of(lap_cache, store, lap_lookup, tick_b)
	var first_rec: Dictionary = stream[0]
	if str(first_rec.get("mode", "")) in ["practice_lap", "race"] and (lap_a.is_empty() or lap_b.is_empty()):
		excluded["incomplete"] = int(excluded.get("incomplete", 0)) + 1
		return {}
	var include_hidden := bool(opts.get("include_hidden", false))
	var laps_involved: Array = []
	for row in [lap_a, lap_b]:
		if not row.is_empty() and not laps_involved.has(row):
			laps_involved.append(row)
	for row in laps_involved:
		if bool(row.get("trace_deleted", false)) or (bool(row.get("hidden", false)) and not include_hidden):
			excluded["hidden"] = int(excluded.get("hidden", 0)) + 1
			return {}
	for row in laps_involved:
		if str(row.get("status", "")) != "complete" and not (str(row.get("status", "")) == "incomplete" and bool(opts.get("include_incomplete", true))):
			excluded["incomplete"] = int(excluded.get("incomplete", 0)) + 1
			return {}
	var rec_ids: Array = []
	for rec in stream:
		rec_ids.append(str(rec["recording_id"]))
	var lap_ids: Array = []
	var lap_numbers: Array = []
	var is_start := false
	for row in laps_involved:
		lap_ids.append(str(row["lap_id"]))
		lap_numbers.append(int(row.get("lap_number", 0)))
		if bool(row.get("is_start_lap", false)):
			is_start = true
	if bool(opts.get("flying_only", false)) and is_start:
		excluded["filter"] = int(excluded.get("filter", 0)) + 1
		return {}
	var t_a := int(ca["t_us"])
	var t_b := int(cb["t_us"])
	# Passage identity must be shard-independent so lookahead duplicates dedupe:
	# anchor it to the recording that contains tick A, not the stream head.
	var anchor_rec := str(lap_a.get("recording_id", "")) if not lap_a.is_empty() else ""
	if anchor_rec.is_empty():
		anchor_rec = _recording_at_tick(store, stream, tick_a)
	if anchor_rec.is_empty():
		anchor_rec = str(first_rec["recording_id"])
	var passage_id := "%s@%d-%d" % [anchor_rec,
		int(round(float(ca["tick"]) * 100.0)), int(round(float(cb["tick"]) * 100.0))]
	return {
		"passage_id": passage_id,
		"recording_ids": rec_ids,
		"lap_ids": lap_ids,
		"lap_numbers": lap_numbers,
		# Whole-lap official time for the lap that contains A. Cross-lap passages
		# keep this A-lap reference so the ranking can be read against a full lap.
		"lap_official_us": int(lap_a.get("official_us", 0)) if not lap_a.is_empty() else 0,
		"is_start_lap": is_start,
		"has_reset": has_reset,
		"car_id": str(first_rec.get("car_id", "")),
		"driver_name": str(first_rec.get("driver_name", "")),
		"driver_is_local": bool(first_rec.get("driver_is_local", true)),
		"track_id": str(first_rec.get("track_id", "")),
		"layout_revision": int(first_rec.get("layout_revision", 1)),
		"race_id": str(first_rec.get("race_id", "")),
		"participant_slot": int(first_rec.get("participant_slot", 0)),
		"recorded_at_ms": int(first_rec.get("recorded_at_ms", 0)),
		"t_a_us": t_a,
		"t_b_us": t_b,
		"duration_us": t_b - t_a,
		"tick_a": float(ca["tick"]),
		"tick_b": float(cb["tick"]),
		"speed_in_kph": float(ca.get("speed_kph", 0.0)),
		"speed_out_kph": float(cb.get("speed_kph", 0.0)),
	}

static func _recording_at_tick(store: ReplayStore, stream: Array, tick: int) -> String:
	for rec in stream:
		for meta in store.chunks_of_recording_view(str(rec["recording_id"])):
			var first := int(meta["first_tick"])
			if tick >= first and tick < first + int(meta["frame_count"]):
				return str(rec["recording_id"])
	return ""

static func _lap_of(cache: Dictionary, store: ReplayStore, spans: Array, tick: int) -> Dictionary:
	var lo := 0
	var hi := spans.size() - 1
	var lap_id := ""
	while lo <= hi:
		var mid := (lo + hi) / 2
		var span: Array = spans[mid]
		if tick < int(span[0]):
			hi = mid - 1
		elif tick > int(span[1]):
			lo = mid + 1
		else:
			lap_id = str(span[2])
			break
	if lap_id.is_empty():
		return {}
	if not cache.has(lap_id):
		cache[lap_id] = store.lap_view(lap_id)
	return cache[lap_id]

## Fastest (or slowest) N passages. Stable order matches query(): duration,
## then recording date, recording id, t_a.
static func rank(passages: Array, fastest: bool, n: int) -> Array:
	var sorted := passages.duplicate()
	sorted.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["duration_us"]) != int(b["duration_us"]):
			return int(a["duration_us"]) < int(b["duration_us"]) if fastest else int(a["duration_us"]) > int(b["duration_us"])
		if int(a["recorded_at_ms"]) != int(b["recorded_at_ms"]):
			return int(a["recorded_at_ms"]) < int(b["recorded_at_ms"])
		if str(a["recording_ids"][0]) != str(b["recording_ids"][0]):
			return str(a["recording_ids"][0]) < str(b["recording_ids"][0])
		return int(a["t_a_us"]) < int(b["t_a_us"]))
	if n > 0 and sorted.size() > n:
		sorted.resize(n)
	return sorted
