class_name LapRankHistory
extends RefCounted
## Live lap-rank pools built from recorded laps in ReplayStore.
##
## Rules:
## - Only complete laps with an official time from visible recordings/laps
##   with a trace are eligible. The pool matches car_id + track_id +
##   layout_revision.
## - First laps (is_start_lap) and non-first laps are separate pools, each
##   keeping only its fastest MAX_POOL laps by official time.
## - Every lap is reduced to BINS equal-distance cumulative split times (ms).
##   A live check then only interpolates MAX_POOL splits at the player's
##   current distance and counts how many are strictly faster.

const BINS := 100
const MAX_POOL := 50
const CURRENT_KEY := "__current__"
const SPLIT_TOLERANCE_MS := 10
const MIN_PROGRESS := 0.0

class LoadResult:
	extends RefCounted
	var result: Dictionary = {}
	var cancel_token := {"cancelled": false}

## Worker-thread entry: opens its own read-only snapshot of the store.
static func load_from_root(root_path: String, track_id: String, layout_revision: int,
		track_length_m: float, car_id: String, cancel_token: Variant = null) -> Dictionary:
	var store := ReplayStore.new()
	store.set_root(root_path)
	store.set_read_only(true)
	return load_from_store(store, track_id, layout_revision, track_length_m, car_id, cancel_token)

## Synchronous entry used by tests and as the worker's body.
## Returns {ok, first:Array, nonfirst:Array, skipped:int, error:String}.
static func load_from_store(store: ReplayStore, track_id: String, layout_revision: int,
		track_length_m: float, car_id: String, cancel_token: Variant = null) -> Dictionary:
	var out := {"ok": false, "first": [], "nonfirst": [], "skipped": 0, "error": ""}
	if store == null or track_length_m <= 0.0:
		out["error"] = "invalid arguments"
		return out
	if not store.schema_supported():
		out["error"] = store.schema_error()
		return out
	var length_cm := maxi(1, roundi(track_length_m * 100.0))
	var candidates: Array = [[], []]  # 0 = non-first laps, 1 = first laps
	var rec_cache := {}
	var lap_meta_cache := {}
	for lap: Dictionary in store.laps():
		if _cancelled(cancel_token):
			out["error"] = "cancelled"
			return out
		if str(lap.get("status", "")) != "complete" or int(lap.get("official_us", 0)) <= 0:
			continue
		if bool(lap.get("hidden", false)) or bool(lap.get("trace_deleted", false)):
			continue
		var rid := str(lap.get("recording_id", ""))
		var rec: Dictionary = rec_cache.get(rid, {})
		if rec.is_empty():
			rec = store.recording(rid)
			rec_cache[rid] = rec
		if rec.is_empty() or bool(rec.get("hidden", false)):
			continue
		if str(rec.get("track_id", "")) != track_id \
				or int(rec.get("layout_revision", 1)) != layout_revision \
				or str(rec.get("car_id", "")) != car_id:
			continue
		var lap_id := str(lap.get("lap_id", ""))
		var metas: Array = lap_meta_cache.get(rid, [])
		if not lap_meta_cache.has(rid):
			for meta: Dictionary in store.chunks_of_recording_view(rid):
				if not str(meta.get("lap_id", "")).is_empty():
					metas.append(meta)
			lap_meta_cache[rid] = metas
		var has_chunk := false
		for meta: Dictionary in metas:
			if str(meta.get("lap_id", "")) == lap_id:
				has_chunk = true
				break
		if not has_chunk:
			continue
		var lane := 1 if bool(lap.get("is_start_lap", false)) else 0
		candidates[lane].append({
			"lap": lap, "rec": rec, "lap_id": lap_id, "recording_id": rid,
			"official_ms": roundi(float(lap["official_us"]) / 1000.0),
		})
	var by_time := func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["lap"]["official_us"]) != int(b["lap"]["official_us"]):
			return int(a["lap"]["official_us"]) < int(b["lap"]["official_us"])
		var ad := int((a["rec"] as Dictionary).get("recorded_at_ms", 0))
		var bd := int((b["rec"] as Dictionary).get("recorded_at_ms", 0))
		if ad != bd:
			return ad < bd
		return str(a["lap_id"]) < str(b["lap_id"])
	for lane in 2:
		(candidates[lane] as Array).sort_custom(by_time)

	var blob_cache := {}
	var pools: Array = [[], []]
	store.begin_bulk_read()
	for lane in 2:
		var pool: Array = []
		for cand: Dictionary in candidates[lane]:
			if _cancelled(cancel_token) or pool.size() >= MAX_POOL:
				break
			var profile := _profile_for(store, cand, length_cm, blob_cache)
			if profile.is_empty():
				out["skipped"] = int(out["skipped"]) + 1
				continue
			pool.append(profile)
		pools[lane] = pool
	store.end_bulk_read()
	out["first"] = pools[1]
	out["nonfirst"] = pools[0]
	out["ok"] = true
	return out

static func _profile_for(store: ReplayStore, cand: Dictionary, length_cm: int,
		blob_cache: Dictionary) -> Dictionary:
	var rid := str(cand["recording_id"])
	var blob_map: Dictionary = blob_cache.get(rid, {})
	if not blob_cache.has(rid):
		blob_map = store.chunk_blobs_map(rid)
		blob_cache[rid] = blob_map
	var lap: Dictionary = cand["lap"]
	var lap_id := str(cand["lap_id"])
	var lap_number := maxi(0, int(lap.get("lap_number", 0)))
	var base_cm := lap_number * length_cm
	var start_tick := float(lap.get("lap_start_us", 0)) * 60.0 / 1000000.0
	var target_cm := PackedInt32Array()
	target_cm.resize(BINS)
	for k in range(1, BINS):
		target_cm[k] = roundi(float(length_cm) * float(k) / float(BINS))

	var splits := PackedInt32Array()
	splits.resize(BINS + 1)
	splits.fill(-1)
	splits[0] = 0
	var next_bin := 1
	var has_prev := false
	var prev_tick := 0.0
	var prev_prog := 0
	for meta: Dictionary in store.chunks_of_recording_view(rid):
		if str(meta.get("lap_id", "")) != lap_id:
			continue
		var blob: PackedByteArray = blob_map.get(int(meta.get("chunk_no", 0)), PackedByteArray())
		if blob.is_empty():
			return {}
		var decoded := ReplayChunkCodec.decode_progress(blob)
		if not bool(decoded.get("ok", false)):
			return {}
		var first_tick := int(decoded["first_tick"])
		var progress: PackedInt32Array = decoded["progress"]
		for i in progress.size():
			var prog := progress[i]
			if prog == ReplayChunkCodec.PROGRESS_UNKNOWN:
				continue
			var rel_cm := prog - base_cm
			if rel_cm < -length_cm / 4 or rel_cm > length_cm * 5 / 4:
				return {}
			var tick := float(first_tick + i)
			if has_prev:
				if rel_cm > prev_prog:
					while next_bin < BINS and rel_cm >= target_cm[next_bin] \
							and prev_prog < target_cm[next_bin]:
						var frac := float(target_cm[next_bin] - prev_prog) / float(rel_cm - prev_prog)
						var tickf := prev_tick + frac * (tick - prev_tick)
						var ms := roundi((tickf - start_tick) * 1000.0 / 60.0)
						splits[next_bin] = maxi(splits[next_bin - 1], ms)
						next_bin += 1
				# Backward progress (reset / teleport) restarts interpolation from
				# the restored spot. Already filled bins stay as first reached.
				prev_tick = tick
				prev_prog = rel_cm
			else:
				has_prev = true
				prev_tick = tick
				prev_prog = rel_cm
			if next_bin >= BINS:
				break
		if next_bin >= BINS:
			break
	if next_bin < BINS:
		return {}
	var final_ms := int(cand["official_ms"])
	if final_ms <= 0:
		return {}
	for k in range(1, BINS):
		if splits[k] < 0 or splits[k] > final_ms:
			return {}
	splits[BINS] = final_ms
	return {
		"lap_id": lap_id, "recording_id": rid, "final_ms": final_ms, "splits": splits,
		"recorded_at_ms": int((cand["rec"] as Dictionary).get("recorded_at_ms", 0)),
	}

## Interpolate a recorded lap's cumulative time (ms) at a distance fraction.
static func split_at_ms(splits: PackedInt32Array, progress: float) -> int:
	if splits.size() != BINS + 1:
		return 0
	if progress >= 1.0:
		return splits[BINS]
	var x := clampf(progress, 0.0, 1.0) * float(BINS)
	var k := mini(BINS - 1, int(floor(x)))
	var f := x - float(k)
	return roundi(float(splits[k]) + float(splits[k + 1] - splits[k]) * f)

## Compare the in-progress lap at `progress` (0..1) with one recorded pool.
## `current_ms` is the official in-progress lap time (elapsed since the start
## line plus current penalty). Returns the ordered competition ranks, the
## visible window, and the gap to the adjacent rank / cut line.
static func compare_at(pool: Array, current_ms: int, progress: float,
		window_size: int = 5) -> Dictionary:
	var p := clampf(progress, MIN_PROGRESS, 1.0)
	var n := pool.size()
	var pool_ms := PackedInt32Array()
	pool_ms.resize(n)
	var faster := 0
	var slower := 0
	var equal := 0
	for i in n:
		var t := split_at_ms(pool[i]["splits"] as PackedInt32Array, p)
		pool_ms[i] = t
		if t < current_ms:
			faster += 1
		elif t > current_ms:
			slower += 1
		else:
			equal += 1
	var empty_pool := n == 0
	var out_of_top50 := n >= MAX_POOL and faster >= MAX_POOL
	var entries: Array = []
	for i in n:
		entries.append({
			"key": str(pool[i].get("lap_id", str(i))), "ms": pool_ms[i],
			"current": false, "order": i,
		})
	entries.append({"key": CURRENT_KEY, "ms": current_ms, "current": true, "order": n})
	entries.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a["ms"]) != int(b["ms"]):
			return int(a["ms"]) < int(b["ms"])
		if bool(a["current"]) != bool(b["current"]):
			return bool(a["current"])
		return int(a["order"]) < int(b["order"]))
	var rank_now := 1
	var current_index := 0
	for k in entries.size():
		if k == 0:
			rank_now = 1
		elif int(entries[k]["ms"]) > int(entries[k - 1]["ms"]):
			rank_now = k + 1
		entries[k]["rank"] = rank_now
		if bool(entries[k]["current"]):
			current_index = k

	var total := n + 1
	var rank := faster + 1
	var w := maxi(1, window_size)
	var start := 0
	if total > w:
		start = clampi(current_index - (w >> 1), 0, total - w)
	var end := mini(total, start + w)
	var rows: Array = []
	for i in range(start, end):
		rows.append(entries[i])

	var gap_kind := "empty"
	var gap_ms := 0
	var gap_rank := 0
	if empty_pool:
		gap_kind = "empty"
	elif out_of_top50:
		gap_kind = "out"
		gap_rank = MAX_POOL
		gap_ms = current_ms - int(entries[n - 1]["ms"])
	elif current_index == 0:
		var next: Dictionary = entries[1]
		gap_rank = int(next["rank"])
		gap_ms = int(next["ms"]) - current_ms
		if gap_ms == 0:
			gap_kind = "tie_leader"
		elif gap_ms < SPLIT_TOLERANCE_MS:
			gap_kind = "leader_almost"
		else:
			gap_kind = "leader"
	else:
		var prev: Dictionary = entries[current_index - 1]
		gap_rank = int(prev["rank"])
		gap_ms = current_ms - int(prev["ms"])
		if gap_ms == 0:
			gap_kind = "tie"
		elif gap_ms < SPLIT_TOLERANCE_MS:
			gap_kind = "trailing_almost"
		else:
			gap_kind = "trailing"

	return {
		"progress": p, "current_ms": current_ms, "pool_size": n,
		"rank": rank, "total": total, "faster": faster, "slower": slower, "equal": equal,
		"tied": equal > 0, "empty_pool": empty_pool, "out_of_top50": out_of_top50,
		"entries": entries, "current_index": current_index,
		"window": {
			"rows": rows, "start": start, "hidden_above": start,
			"hidden_below": maxi(0, total - end), "size": w,
		},
		"gap_kind": gap_kind, "gap_ms": maxi(0, gap_ms), "gap_rank": gap_rank,
	}

## Result of checking a candidate lap's chunks without loading the whole pool.
static func _cancelled(token: Variant) -> bool:
	return token is Dictionary and bool((token as Dictionary).get("cancelled", false))
