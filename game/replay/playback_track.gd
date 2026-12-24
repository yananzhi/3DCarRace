class_name PlaybackTrack
extends RefCounted
## Reads one recording by simulation time (spec §5): locates the covering chunk,
## decodes it (plus neighbours across seams), and interpolates pose between
## adjacent frames. Discontinuities (gaps, resets, deleted chunks) report
## {"ok":false, "gap":true} so callers can hide the car instead of smearing.
## Times are integer microseconds on the recording's race/elapsed timeline.

const FRAME_TOLERANCE_US := 20000

var store: ReplayStore
var recording: Dictionary = {}
var _metas: Array = []
var _cache: Dictionary = {}  # chunk_no -> frames Array
var _cache_order: Array = []
var _cache_capacity := 6

func _init(p_store: ReplayStore, recording_id: String) -> void:
	store = p_store
	# Read-only views: query/playback may construct thousands of readers.
	recording = p_store.recording_view(recording_id)
	_metas = p_store.chunks_of_recording_view(recording_id)
	for i in range(1, _metas.size()):
		if int(_metas[i]["first_tick"]) < int(_metas[i - 1]["first_tick"]):
			# Older client revisions sometimes left out-of-order chunk numbers.
			_metas = _metas.duplicate()
			_metas.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
				return int(a["first_tick"]) < int(b["first_tick"]))
			break

func recording_id() -> String:
	return str(recording.get("recording_id", ""))

func start_us() -> int:
	if _metas.is_empty():
		return 0
	return int(_metas[0]["t0_us"])

func end_us() -> int:
	if _metas.is_empty():
		return 0
	return int(_metas.back()["t1_us"])

func coverage() -> Array:
	# [[t0,t1], ...] continuous covered intervals in us.
	var out: Array = []
	var last_tick := -2
	for meta in _metas:
		var t0 := int(meta["t0_us"])
		var t1 := int(meta["t1_us"])
		var first_tick := int(meta["first_tick"])
		var end_tick := first_tick + int(meta["frame_count"]) - 1
		if not out.is_empty() and first_tick <= last_tick + 1:
			out.back()[1] = maxi(int(out.back()[1]), t1)
		else:
			out.append([t0, t1])
		last_tick = maxi(last_tick, end_tick)
	return out

func has_gap_between(a_us: int, b_us: int) -> bool:
	for span in coverage():
		if int(span[0]) <= a_us and int(span[1]) >= b_us:
			return false
		if int(span[0]) > b_us:
			break
	return true

func next_covered_us(after_us: int) -> int:
	for span in coverage():
		if int(span[1]) >= after_us:
			return maxi(after_us, int(span[0]))
	return -1

## True when [a_us, b_us] is covered by one continuous chain, allowing half a
## physics frame of anchor slack at both ends (lap anchors sit between frames).
func covers_span(a_us: int, b_us: int, tolerance_us := FRAME_TOLERANCE_US) -> bool:
	if _metas.is_empty():
		return false
	if int(_metas[0]["t0_us"]) > a_us + tolerance_us:
		return false
	if int(_metas.back()["t1_us"]) < b_us - tolerance_us:
		return false
	return not has_gap_between(a_us + tolerance_us, maxi(a_us + tolerance_us, b_us - tolerance_us))

func chunk_frames(chunk_no: int) -> Array:
	if _cache.has(chunk_no):
		_touch(chunk_no)
		return _cache[chunk_no]
	var bytes := store.chunk_bytes(recording_id(), chunk_no)
	var decoded := ReplayChunkCodec.decode(bytes)
	var frames: Array = decoded.get("frames", []) if bool(decoded.get("ok", false)) else []
	_cache[chunk_no] = frames
	_cache_order.append(chunk_no)
	while _cache_order.size() > _cache_capacity:
		var old: int = _cache_order.pop_front()
		_cache.erase(old)
	return frames

## Pin the chunks spanning a lap so its regular ghost playback never reopens
## and decodes a recording block on the render thread.
func cache_time_range(a_us: int, b_us: int, padding_us := FRAME_TOLERANCE_US) -> Array:
	var selected: Array = []
	for meta in _metas:
		if int(meta["t1_us"]) >= a_us - padding_us \
				and int(meta["t0_us"]) <= b_us + padding_us:
			selected.append(meta)
	if selected.is_empty():
		return []
	_cache_capacity = maxi(_cache_capacity, selected.size())
	var out: Array = []
	for meta in selected:
		out.append_array(chunk_frames(int(meta["chunk_no"])))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["tick"]) < int(b["tick"]))
	var deduped: Array = []
	var previous_tick := -1
	for frame in out:
		var tick := int(frame["tick"])
		if tick == previous_tick:
			continue
		deduped.append(frame)
		previous_tick = tick
	return deduped

func _touch(chunk_no: int) -> void:
	_cache_order.erase(chunk_no)
	_cache_order.append(chunk_no)

func _meta_at_tick(tick: int) -> Dictionary:
	var lo := 0
	var hi := _metas.size()
	while lo < hi:
		var mid := (lo + hi) >> 1
		var meta: Dictionary = _metas[mid]
		var first := int(meta["first_tick"])
		if tick < first:
			hi = mid
		elif tick >= first + int(meta["frame_count"]):
			lo = mid + 1
		else:
			return meta
	return {}

## All frames of a recording in tick order (used by segment query / curves).
## Optionally limited to chunks whose bbox intersects a padded AABB.
func all_frames(bbox_filter: AABB = AABB()) -> Array:
	var out: Array = []
	var use_filter := bbox_filter.size.x > 0.0
	for meta in _metas:
		if use_filter and not _bbox_intersects(meta, bbox_filter):
			continue
		out.append_array(chunk_frames(int(meta["chunk_no"])))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a["tick"]) < int(b["tick"]))
	var deduped: Array = []
	var seen := {}
	for f in out:
		var t := int(f["tick"])
		if seen.has(t):
			continue
		seen[t] = true
		deduped.append(f)
	return deduped

## Query hot path: frames of every chunk intersecting any of the boxes, in
## stored chunk/tick order (no sort and no per-frame dictionary dedupe).
func frames_in_boxes(boxes: Array) -> Array:
	var out: Array = []
	for meta in _metas:
		var hit := false
		for box in boxes:
			if _bbox_intersects(meta, box as AABB):
				hit = true
				break
		if hit:
			var decoded := ReplayChunkCodec.decode_query(
				store.chunk_bytes(recording_id(), int(meta["chunk_no"])))
			if bool(decoded.get("ok", false)):
				out.append_array(decoded["frames"])
	return out

static func _bbox_intersects(meta: Dictionary, box: AABB) -> bool:
	var lo_arr: Array = meta.get("bbox_min", [])
	var hi_arr: Array = meta.get("bbox_max", [])
	if lo_arr.size() < 3 or hi_arr.size() < 3:
		return false
	var lo := Vector3(float(lo_arr[0]), float(lo_arr[1]), float(lo_arr[2]))
	var hi := Vector3(float(hi_arr[0]), float(hi_arr[1]), float(hi_arr[2]))
	return AABB(lo, hi - lo).intersects(box)

## Pose at time t_us. Returns {ok, gap, pos, quat, basis, vel, steer, thr, brk,
## status, appear, rpm, prog_cm, tick(float), frame_a, frame_b}
func pose_at(t_us: int) -> Dictionary:
	var gap := {"ok": false, "gap": true, "t_us": t_us}
	if _metas.is_empty():
		return gap
	var first_us := int(_metas[0]["t0_us"])
	var last_us := int(_metas.back()["t1_us"])
	if t_us < first_us - FRAME_TOLERANCE_US or t_us > last_us + FRAME_TOLERANCE_US:
		return gap
	var tickf := ReplayChunkCodec.us_to_tick(t_us)
	var nearest_tick := roundi(tickf)
	if ReplayChunkCodec.tick_to_us(nearest_tick) == t_us:
		tickf = float(nearest_tick)
	var base_tick := int(floor(tickf))
	var meta := _meta_at_tick(base_tick)
	if meta.is_empty():
		# Half-frame slack at the recording's ends clamps to its first/last frame;
		# a real internal hole is a gap.
		if t_us <= first_us + FRAME_TOLERANCE_US:
			meta = _metas[0]
			base_tick = int(meta["first_tick"])
		elif t_us >= last_us - FRAME_TOLERANCE_US:
			meta = _metas.back()
			base_tick = int(meta["first_tick"]) + int(meta["frame_count"]) - 1
		else:
			return gap
	var frames := chunk_frames(int(meta["chunk_no"]))
	if frames.is_empty():
		return gap
	var first := int(meta["first_tick"])
	var idx := clampi(base_tick - first, 0, frames.size() - 1)
	var a: Dictionary = frames[idx]
	var b: Dictionary = a
	var alpha := clampf(tickf - float(int(a["tick"])), 0.0, 1.0)
	if idx + 1 < frames.size():
		b = frames[idx + 1]
	elif tickf > float(int(a["tick"])):
		# Seam: look into the next chunk for the interpolation partner.
		var next_meta := _meta_at_tick(base_tick + 1)
		if not next_meta.is_empty():
			var next := chunk_frames(int(next_meta["chunk_no"]))
			if not next.is_empty() and int(next[0]["tick"]) == base_tick + 1:
				b = next[0]
	var discontinuous := false
	if a != b:
		var pa: Vector3 = a["pos"]
		var pb: Vector3 = b["pos"]
		# Reset teleports must snap, not smear across the track.
		if int(b["tick"]) != int(a["tick"]) + 1 or pa.distance_to(pb) > RecordingSession.TELEPORT_METERS:
			discontinuous = true
	var pos: Vector3 = (a["pos"] as Vector3).lerp(b["pos"], 0.0 if discontinuous else alpha)
	var qa: Quaternion = a["quat"]
	var qb: Quaternion = b["quat"]
	var quat := qa.slerp(qb, 0.0 if discontinuous else alpha).normalized()
	var vel: Vector3 = (a["vel"] as Vector3).lerp(b["vel"], 0.0 if discontinuous else alpha)
	return {
		"ok": true, "gap": false, "t_us": t_us, "tick": tickf,
		"pos": pos, "quat": quat, "basis": Basis(quat), "vel": vel,
		"steer": lerpf(float(a.get("steer", 0.0)), float(b.get("steer", 0.0)), alpha),
		"thr": float((a if alpha < 0.5 else b).get("thr", 0.0)),
		"brk": float((a if alpha < 0.5 else b).get("brk", 0.0)),
		"status": int((a if alpha < 0.5 else b).get("status", 0)),
		"appear": int((a if alpha < 0.5 else b).get("appear", 0)),
		"rpm": int((a if alpha < 0.5 else b).get("rpm", 0)),
		"prog_cm": int((a if alpha < 0.5 else b).get("prog_cm", ReplayChunkCodec.PROGRESS_UNKNOWN)),
		"frame_a": a, "frame_b": b,
	}
