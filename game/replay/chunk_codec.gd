class_name ReplayChunkCodec
extends RefCounted
## Track block v1 (see docs/驾驶分析完整规格与实施计划.md §3).
## 30-byte header: DRB1, version:u8, codec:u8, stride:u16, first_tick:u64,
## frame_count:u16, decoded_bytes:u32, payload_bytes:u32, crc32:u32 (little endian).
## Frame v1 is 40 bytes: pos 3xi32 cm, quat 4xi16, vel 3xi16 cm/s, progress i32 cm,
## steer i8 (127 scale), throttle u8, brake u8, status u16, rpm u16, appearance u16, reserved u8.
## codec 0 = raw frames, 1 = first frame raw + per-frame deltas (ZigZag varint for signed
## columns, xor varint for flags), 2 = same delta stream Zstd-compressed. Smallest payload wins.

const MAGIC := "DRB1"
const VERSION := 1
const STRIDE := 40
const HEADER_BYTES := 30
const HEADER_CRC_OFFSET := 26
const MAX_FRAMES := 120
const MAX_PAYLOAD := 4800
const MAX_DELTA_STREAM := 8192
const PROGRESS_UNKNOWN := -2147483648

static var _crc_table: Array[int] = []

static func crc32(data: PackedByteArray) -> int:
	if _crc_table.is_empty():
		for i in 256:
			var c := i
			for _k in 8:
				c = (c >> 1) ^ (0xEDB88320 if c & 1 else 0)
			_crc_table.append(c)
	var crc := 0xFFFFFFFF
	for b in data:
		crc = (crc >> 8) ^ _crc_table[(crc ^ b) & 0xFF]
	return (crc ^ 0xFFFFFFFF) & 0xFFFFFFFF

static func tick_to_us(tick: int) -> int:
	return int(round(float(tick) * 1000000.0 / 60.0))

static func us_to_tick(us: int) -> float:
	return float(us) * 60.0 / 1000000.0

# ---- frame <-> raw 40 bytes -------------------------------------------------

static func frame_to_raw(f: Dictionary) -> PackedByteArray:
	var out := PackedByteArray()
	out.resize(STRIDE)
	var pos: Vector3 = f["pos"]
	out.encode_s32(0, int(round(pos.x * 100.0)))
	out.encode_s32(4, int(round(pos.y * 100.0)))
	out.encode_s32(8, int(round(pos.z * 100.0)))
	var q: Quaternion = f["quat"].normalized()
	out.encode_s16(12, int(round(q.x * 32767.0)))
	out.encode_s16(14, int(round(q.y * 32767.0)))
	out.encode_s16(16, int(round(q.z * 32767.0)))
	out.encode_s16(18, int(round(q.w * 32767.0)))
	var vel: Vector3 = f["vel"]
	out.encode_s16(20, clampi(int(round(vel.x * 100.0)), -32768, 32767))
	out.encode_s16(22, clampi(int(round(vel.y * 100.0)), -32768, 32767))
	out.encode_s16(24, clampi(int(round(vel.z * 100.0)), -32768, 32767))
	out.encode_s32(26, int(f.get("prog_cm", PROGRESS_UNKNOWN)))
	out.encode_s8(30, clampi(int(round(clampf(float(f.get("steer", 0.0)), -1.0, 1.0) * 127.0)), -128, 127))
	out.encode_u8(31, clampi(int(round(clampf(float(f.get("thr", 0.0)), 0.0, 1.0) * 255.0)), 0, 255))
	out.encode_u8(32, clampi(int(round(clampf(float(f.get("brk", 0.0)), 0.0, 1.0) * 255.0)), 0, 255))
	out.encode_u16(33, int(f.get("status", 0)) & 0xFFFF)
	out.encode_u16(35, clampi(int(f.get("rpm", 0)), 0, 65535))
	out.encode_u16(37, int(f.get("appear", 0)) & 0xFFFF)
	out.encode_u8(39, 0)
	return out

static func raw_to_frame(raw: PackedByteArray, tick: int) -> Dictionary:
	var q := Quaternion(
		float(raw.decode_s16(12)) / 32767.0, float(raw.decode_s16(14)) / 32767.0,
		float(raw.decode_s16(16)) / 32767.0, float(raw.decode_s16(18)) / 32767.0)
	if q.length_squared() < 0.000001:
		q = Quaternion.IDENTITY
	return {
		"tick": tick,
		"pos": Vector3(float(raw.decode_s32(0)) * 0.01, float(raw.decode_s32(4)) * 0.01,
			float(raw.decode_s32(8)) * 0.01),
		"quat": q.normalized(),
		"vel": Vector3(float(raw.decode_s16(20)) * 0.01, float(raw.decode_s16(22)) * 0.01,
			float(raw.decode_s16(24)) * 0.01),
		"prog_cm": raw.decode_s32(26),
		"steer": float(raw.decode_s8(30)) / 127.0,
		"thr": float(raw.decode_u8(31)) / 255.0,
		"brk": float(raw.decode_u8(32)) / 255.0,
		"status": raw.decode_u16(33),
		"rpm": raw.decode_u16(35),
		"appear": raw.decode_u16(37),
	}

# ---- varint helpers ---------------------------------------------------------

static func _put_uvarint(out: PackedByteArray, value: int) -> void:
	var v := value
	while true:
		var byte := v & 0x7F
		v >>= 7
		if v == 0:
			out.append(byte)
			return
		out.append(byte | 0x80)

static func _put_svarint(out: PackedByteArray, value: int) -> void:
	# ZigZag so small signed deltas stay short. Delta magnitudes here are
	# int32-range, so the zigzag result always fits a signed 64-bit int.
	_put_uvarint(out, (value << 1) ^ (value >> 63))

static func _get_uvarint(data: PackedByteArray, pos: int) -> Array:
	var result := 0
	var shift := 0
	var p := pos
	while p < data.size() and shift < 64:
		var byte := data[p]
		p += 1
		result |= (byte & 0x7F) << shift
		if byte & 0x80 == 0:
			return [result, p]
		shift += 7
	return [0, -1]

static func _get_svarint(data: PackedByteArray, pos: int) -> Array:
	var got := _get_uvarint(data, pos)
	if int(got[1]) < 0:
		return got
	var u := int(got[0])
	return [(u >> 1) ^ -(u & 1), got[1]]

# ---- delta stream -----------------------------------------------------------

## Numeric columns in frame field order (reserved byte excluded):
## pos(3) quat(4) vel(3) progress steer throttle brake rpm.
static func _numeric_values(raw: PackedByteArray) -> Array:
	return [
		raw.decode_s32(0), raw.decode_s32(4), raw.decode_s32(8),
		raw.decode_s16(12), raw.decode_s16(14), raw.decode_s16(16), raw.decode_s16(18),
		raw.decode_s16(20), raw.decode_s16(22), raw.decode_s16(24),
		raw.decode_s32(26), raw.decode_s8(30), raw.decode_u8(31), raw.decode_u8(32),
		raw.decode_u16(35),
	]

static func _encode_delta(raws: Array[PackedByteArray]) -> PackedByteArray:
	var out := PackedByteArray()
	out.append_array(raws[0])
	var prev := _numeric_values(raws[0])
	var prev_status := raws[0].decode_u16(33)
	var prev_appear := raws[0].decode_u16(37)
	for i in range(1, raws.size()):
		var cur := _numeric_values(raws[i])
		# Field order: pos xyz, quat xyzw, vel xyz, progress, steer, throttle,
		# brake, status (XOR), rpm, appearance (XOR).
		for k in 11:
			_put_svarint(out, int(cur[k]) - int(prev[k]))
		_put_svarint(out, int(cur[11]) - int(prev[11]))
		_put_svarint(out, int(cur[12]) - int(prev[12]))
		_put_svarint(out, int(cur[13]) - int(prev[13]))
		var status := raws[i].decode_u16(33)
		_put_uvarint(out, (status ^ prev_status) & 0xFFFF)
		_put_svarint(out, int(cur[14]) - int(prev[14]))
		var appear := raws[i].decode_u16(37)
		_put_uvarint(out, (appear ^ prev_appear) & 0xFFFF)
		prev = cur
		prev_status = status
		prev_appear = appear
	return out

static func _decode_delta(stream: PackedByteArray, frame_count: int) -> Array:
	if stream.size() < STRIDE or frame_count < 1:
		return []
	var raws: Array[PackedByteArray] = []
	var first := stream.slice(0, STRIDE)
	raws.append(first)
	var p0 := first.decode_s32(0)
	var p1 := first.decode_s32(4)
	var p2 := first.decode_s32(8)
	var q0 := first.decode_s16(12)
	var q1 := first.decode_s16(14)
	var q2 := first.decode_s16(16)
	var q3 := first.decode_s16(18)
	var v0 := first.decode_s16(20)
	var v1 := first.decode_s16(22)
	var v2 := first.decode_s16(24)
	var pg := first.decode_s32(26)
	var steer := first.decode_s8(30)
	var thr := first.decode_u8(31)
	var brk := first.decode_u8(32)
	var status := first.decode_u16(33)
	var rpm := first.decode_u16(35)
	var appear := first.decode_u16(37)
	var pos := STRIDE
	var ssize := stream.size()
	var nums := PackedInt64Array()
	nums.resize(15)
	for _i in range(1, frame_count):
		# Hot path: varint reads are inlined (no per-value call/allocation).
		for k in 14:
			var u := 0
			var shift := 0
			var terminated := false
			while pos < ssize:
				var byte := stream[pos]
				pos += 1
				u |= (byte & 0x7F) << shift
				if byte & 0x80 == 0:
					terminated = true
					break
				shift += 7
				if shift > 63:
					return []
			if not terminated:
				return []
			nums[k] = (u >> 1) ^ -(u & 1)
		var su := 0
		var sshift := 0
		var sterminated := false
		while pos < ssize:
			var sbyte := stream[pos]
			pos += 1
			su |= (sbyte & 0x7F) << sshift
			if sbyte & 0x80 == 0:
				sterminated = true
				break
			sshift += 7
			if sshift > 63:
				return []
		if not sterminated:
			return []
		status = (status ^ su) & 0xFFFF
		var ru := 0
		var rshift := 0
		var rterminated := false
		while pos < ssize:
			var rbyte := stream[pos]
			pos += 1
			ru |= (rbyte & 0x7F) << rshift
			if rbyte & 0x80 == 0:
				rterminated = true
				break
			rshift += 7
			if rshift > 63:
				return []
		if not rterminated:
			return []
		nums[14] = (ru >> 1) ^ -(ru & 1)
		var au := 0
		var ashift := 0
		var aterminated := false
		while pos < ssize:
			var abyte := stream[pos]
			pos += 1
			au |= (abyte & 0x7F) << ashift
			if abyte & 0x80 == 0:
				aterminated = true
				break
			ashift += 7
			if ashift > 63:
				return []
		if not aterminated:
			return []
		appear = (appear ^ au) & 0xFFFF
		var raw := PackedByteArray()
		raw.resize(STRIDE)
		p0 = clampi(p0 + nums[0], -2147483648, 2147483647)
		p1 = clampi(p1 + nums[1], -2147483648, 2147483647)
		p2 = clampi(p2 + nums[2], -2147483648, 2147483647)
		q0 = clampi(q0 + nums[3], -32768, 32767)
		q1 = clampi(q1 + nums[4], -32768, 32767)
		q2 = clampi(q2 + nums[5], -32768, 32767)
		q3 = clampi(q3 + nums[6], -32768, 32767)
		v0 = clampi(v0 + nums[7], -32768, 32767)
		v1 = clampi(v1 + nums[8], -32768, 32767)
		v2 = clampi(v2 + nums[9], -32768, 32767)
		pg = clampi(pg + nums[10], -2147483648, 2147483647)
		steer = clampi(steer + nums[11], -128, 127)
		thr = clampi(thr + nums[12], 0, 255)
		brk = clampi(brk + nums[13], 0, 255)
		rpm = clampi(rpm + nums[14], 0, 65535)
		raw.encode_s32(0, p0)
		raw.encode_s32(4, p1)
		raw.encode_s32(8, p2)
		raw.encode_s16(12, q0)
		raw.encode_s16(14, q1)
		raw.encode_s16(16, q2)
		raw.encode_s16(18, q3)
		raw.encode_s16(20, v0)
		raw.encode_s16(22, v1)
		raw.encode_s16(24, v2)
		raw.encode_s32(26, pg)
		raw.encode_s8(30, steer)
		raw.encode_u8(31, thr)
		raw.encode_u8(32, brk)
		raw.encode_u16(33, status)
		raw.encode_u16(35, rpm)
		raw.encode_u16(37, appear)
		raws.append(raw)
	if pos != ssize:
		return []
	return raws

# ---- block encode / decode --------------------------------------------------

static func encode(frames: Array) -> PackedByteArray:
	var count := mini(frames.size(), MAX_FRAMES)
	if count == 0:
		return PackedByteArray()
	var raws: Array[PackedByteArray] = []
	var decoded := PackedByteArray()
	for i in count:
		var raw := frame_to_raw(frames[i])
		raws.append(raw)
		decoded.append_array(raw)
	var candidates: Array = [[0, decoded]]
	if count > 1:
		var delta := _encode_delta(raws)
		candidates.append([1, delta])
		if delta.size() <= MAX_DELTA_STREAM:
			var compressed := delta.compress(FileAccess.COMPRESSION_ZSTD)
			# Godot 4.6 has no ZSTD decompress_dynamic; the reader uses the
			# 8 KiB delta-stream bound from the spec as the output buffer.
			var check := compressed.decompress(MAX_DELTA_STREAM, FileAccess.COMPRESSION_ZSTD)
			if check == delta:
				candidates.append([2, compressed])
	var best_codec := 0
	var best_payload: PackedByteArray = candidates[0][1]
	for cand in candidates:
		var payload: PackedByteArray = cand[1]
		if payload.size() < best_payload.size() and payload.size() <= MAX_PAYLOAD:
			best_codec = int(cand[0])
			best_payload = payload
	if best_payload.size() > MAX_PAYLOAD:
		# Delta/raw of a 120-frame block exceeding the cap: keep 2s blocks decodable
		# by truncating to the largest prefix that fits the payload bound.
		while count > 1 and best_payload.size() > MAX_PAYLOAD:
			count -= 1
			raws.resize(count)
			decoded = PackedByteArray()
			for raw in raws:
				decoded.append_array(raw)
			best_codec = 0
			best_payload = decoded
	var out := PackedByteArray()
	out.resize(HEADER_BYTES)
	out[0] = 0x44  # D
	out[1] = 0x52  # R
	out[2] = 0x42  # B
	out[3] = 0x31  # 1
	out.encode_u8(4, VERSION)
	out.encode_u8(5, best_codec)
	out.encode_u16(6, STRIDE)
	out.encode_u64(8, int(frames[0]["tick"]))
	out.encode_u16(16, count)
	out.encode_u32(18, count * STRIDE)
	out.encode_u32(22, best_payload.size())
	out.encode_u32(HEADER_CRC_OFFSET, crc32(decoded))
	out.append_array(best_payload)
	return out

static func decode(block: PackedByteArray) -> Dictionary:
	var bad := {"ok": false, "frames": [], "first_tick": 0, "frame_count": 0}
	if block.size() < HEADER_BYTES:
		return bad
	if block[0] != 0x44 or block[1] != 0x52 or block[2] != 0x42 or block[3] != 0x31:
		return bad
	if block.decode_u8(4) != VERSION or block.decode_u16(6) != STRIDE:
		return bad
	var codec := block.decode_u8(5)
	var first_tick := int(block.decode_u64(8))
	var frame_count := block.decode_u16(16)
	var decoded_bytes := block.decode_u32(18)
	var payload_bytes := block.decode_u32(22)
	var expected_crc := block.decode_u32(HEADER_CRC_OFFSET)
	if frame_count < 1 or frame_count > MAX_FRAMES or decoded_bytes != frame_count * STRIDE:
		return bad
	if payload_bytes > MAX_PAYLOAD or HEADER_BYTES + payload_bytes > block.size():
		return bad
	var payload := block.slice(HEADER_BYTES, HEADER_BYTES + payload_bytes)
	var raws: Array = []
	if codec == 0:
		if payload.size() != decoded_bytes:
			return bad
		for i in frame_count:
			raws.append(payload.slice(i * STRIDE, (i + 1) * STRIDE))
	elif codec == 1:
		raws = _decode_delta(payload, frame_count)
	elif codec == 2:
		var delta := payload.decompress(MAX_DELTA_STREAM, FileAccess.COMPRESSION_ZSTD)
		if delta.is_empty() or delta.size() > MAX_DELTA_STREAM:
			return bad
		raws = _decode_delta(delta, frame_count)
	else:
		return bad
	if raws.size() != frame_count:
		return bad
	var decoded := PackedByteArray()
	for raw in raws:
		decoded.append_array(raw)
	if crc32(decoded) != expected_crc:
		return bad
	var frames: Array = []
	for i in frame_count:
		frames.append(raw_to_frame(raws[i], first_tick + i))
	return {"ok": true, "frames": frames, "first_tick": first_tick, "frame_count": frame_count}

## Query-only decode: validates the block header and payload bounds, then emits
## only tick/position/velocity. Segment crossings never need the other frame
## fields, and skipping full frame dictionaries roughly halves cold query time.
## CRC is verified by the normal decode path (playback/import); the query path
## trusts the locally committed block after header/bounds validation.
static func decode_query(block: PackedByteArray) -> Dictionary:
	var bad := {"ok": false, "frames": [], "first_tick": 0, "frame_count": 0}
	if block.size() < HEADER_BYTES:
		return bad
	if block[0] != 0x44 or block[1] != 0x52 or block[2] != 0x42 or block[3] != 0x31:
		return bad
	if block.decode_u8(4) != VERSION or block.decode_u16(6) != STRIDE:
		return bad
	var codec := block.decode_u8(5)
	var first_tick := int(block.decode_u64(8))
	var frame_count := block.decode_u16(16)
	var decoded_bytes := block.decode_u32(18)
	var payload_bytes := block.decode_u32(22)
	if frame_count < 1 or frame_count > MAX_FRAMES or decoded_bytes != frame_count * STRIDE:
		return bad
	if payload_bytes > MAX_PAYLOAD or HEADER_BYTES + payload_bytes > block.size():
		return bad
	var payload := block.slice(HEADER_BYTES, HEADER_BYTES + payload_bytes)
	var frames: Array = []
	if codec == 0:
		if payload.size() != decoded_bytes:
			return bad
		for i in frame_count:
			var base := i * STRIDE
			frames.append({"tick": first_tick + i,
				"pos": Vector3(float(payload.decode_s32(base)) * 0.01,
					float(payload.decode_s32(base + 4)) * 0.01,
					float(payload.decode_s32(base + 8)) * 0.01),
				"vel": Vector3(float(payload.decode_s16(base + 20)) * 0.01,
					float(payload.decode_s16(base + 22)) * 0.01,
					float(payload.decode_s16(base + 24)) * 0.01)})
	elif codec == 1:
		frames = _decode_query_delta(payload, first_tick, frame_count)
	elif codec == 2:
		var delta := payload.decompress(MAX_DELTA_STREAM, FileAccess.COMPRESSION_ZSTD)
		if delta.is_empty() or delta.size() > MAX_DELTA_STREAM:
			return bad
		frames = _decode_query_delta(delta, first_tick, frame_count)
	else:
		return bad
	if frames.size() != frame_count:
		return bad
	return {"ok": true, "frames": frames, "first_tick": first_tick, "frame_count": frame_count}

## Query-only progress decode for the live lap-rank reel. Validates the header
## and payload bounds, then walks the delta stream for the progress column only.
## CRC stays checked by the normal decode path; this workers-thread fast path
## trusts locally committed blocks, like decode_query().
static func decode_progress(block: PackedByteArray) -> Dictionary:
	var bad := {"ok": false, "first_tick": 0, "frame_count": 0, "progress": PackedInt32Array()}
	if block.size() < HEADER_BYTES:
		return bad
	if block[0] != 0x44 or block[1] != 0x52 or block[2] != 0x42 or block[3] != 0x31:
		return bad
	if block.decode_u8(4) != VERSION or block.decode_u16(6) != STRIDE:
		return bad
	var codec := block.decode_u8(5)
	var first_tick := int(block.decode_u64(8))
	var frame_count := block.decode_u16(16)
	var decoded_bytes := block.decode_u32(18)
	var payload_bytes := block.decode_u32(22)
	if frame_count < 1 or frame_count > MAX_FRAMES or decoded_bytes != frame_count * STRIDE:
		return bad
	if payload_bytes > MAX_PAYLOAD or HEADER_BYTES + payload_bytes > block.size():
		return bad
	var payload := block.slice(HEADER_BYTES, HEADER_BYTES + payload_bytes)
	var progress := PackedInt32Array()
	if codec == 0:
		if payload_bytes != decoded_bytes:
			return bad
		progress.resize(frame_count)
		for i in frame_count:
			progress[i] = payload.decode_s32(i * STRIDE + 26)
	elif codec == 1:
		progress = _decode_progress_delta(payload, frame_count)
	elif codec == 2:
		var delta := payload.decompress(MAX_DELTA_STREAM, FileAccess.COMPRESSION_ZSTD)
		if delta.is_empty() or delta.size() > MAX_DELTA_STREAM:
			return bad
		progress = _decode_progress_delta(delta, frame_count)
	else:
		return bad
	if progress.size() != frame_count:
		return bad
	return {"ok": true, "first_tick": first_tick, "frame_count": frame_count, "progress": progress}

static func _decode_progress_delta(stream: PackedByteArray, frame_count: int) -> PackedInt32Array:
	var out := PackedInt32Array()
	if stream.size() < STRIDE or frame_count < 1:
		return out
	out.resize(frame_count)
	var pg := stream.decode_s32(26)
	out[0] = pg
	var pos := STRIDE
	var ssize := stream.size()
	for i in range(1, frame_count):
		for k in 11:
			var u := 0
			var shift := 0
			var terminated := false
			while pos < ssize:
				var byte := stream[pos]
				pos += 1
				u |= (byte & 0x7F) << shift
				if byte & 0x80 == 0:
					terminated = true
					break
				shift += 7
				if shift > 63:
					out.resize(0)
					return out
			if not terminated:
				out.resize(0)
				return out
			if k == 10:
				pg = clampi(pg + ((u >> 1) ^ -(u & 1)), -2147483648, 2147483647)
		# steer, throttle, brake, status, rpm, appearance
		for _skip in 6:
			var su := 0
			var sshift := 0
			var done := false
			while pos < ssize:
				var skip_byte := stream[pos]
				pos += 1
				su |= (skip_byte & 0x7F) << sshift
				if skip_byte & 0x80 == 0:
					done = true
					break
				sshift += 7
				if sshift > 63:
					out.resize(0)
					return out
			if not done:
				out.resize(0)
				return out
		out[i] = pg
	if pos != ssize:
		out.resize(0)
	return out

static func _decode_query_delta(stream: PackedByteArray, first_tick: int,
		frame_count: int) -> Array:
	if stream.size() < STRIDE or frame_count < 1:
		return []
	var p0 := stream.decode_s32(0)
	var p1 := stream.decode_s32(4)
	var p2 := stream.decode_s32(8)
	var v0 := stream.decode_s16(20)
	var v1 := stream.decode_s16(22)
	var v2 := stream.decode_s16(24)
	var frames: Array = [{"tick": first_tick,
		"pos": Vector3(float(p0) * 0.01, float(p1) * 0.01, float(p2) * 0.01),
		"vel": Vector3(float(v0) * 0.01, float(v1) * 0.01, float(v2) * 0.01)}]
	var pos := STRIDE
	var ssize := stream.size()
	for i in range(1, frame_count):
		for k in 14:
			var u := 0
			var shift := 0
			var terminated := false
			while pos < ssize:
				var byte := stream[pos]
				pos += 1
				u |= (byte & 0x7F) << shift
				if byte & 0x80 == 0:
					terminated = true
					break
				shift += 7
				if shift > 63:
					return []
			if not terminated:
				return []
			var delta := (u >> 1) ^ -(u & 1)
			match k:
				0:
					p0 = clampi(p0 + delta, -2147483648, 2147483647)
				1:
					p1 = clampi(p1 + delta, -2147483648, 2147483647)
				2:
					p2 = clampi(p2 + delta, -2147483648, 2147483647)
				7:
					v0 = clampi(v0 + delta, -32768, 32767)
				8:
					v1 = clampi(v1 + delta, -32768, 32767)
				9:
					v2 = clampi(v2 + delta, -32768, 32767)
		# status XOR (uvarint), rpm delta (svarint), appearance XOR (uvarint)
		for _skip in 3:
			var skip_u := 0
			var skip_shift := 0
			var skip_done := false
			while pos < ssize:
				var skip_byte := stream[pos]
				pos += 1
				skip_u |= (skip_byte & 0x7F) << skip_shift
				if skip_byte & 0x80 == 0:
					skip_done = true
					break
				skip_shift += 7
				if skip_shift > 63:
					return []
			if not skip_done:
				return []
		frames.append({"tick": first_tick + i,
			"pos": Vector3(float(p0) * 0.01, float(p1) * 0.01, float(p2) * 0.01),
			"vel": Vector3(float(v0) * 0.01, float(v1) * 0.01, float(v2) * 0.01)})
	if pos != ssize:
		return []
	return frames
