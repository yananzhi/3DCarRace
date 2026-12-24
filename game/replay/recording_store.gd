class_name ReplayStore
extends RefCounted
## Local replay store backed by SQLite (godot-sqlite v4.8, Godot 4.6.3).
## Database: user://driving/records.sqlite3. WAL + foreign keys + synchronous=FULL.
## Every batch is one transaction; a committed batch is durable before the caller
## gets true. Connections are short-lived so worker-thread shards, crash recovery
## and tests never hold a file lock on the database. Read-only users (segment
## shards) open their own connection with PRAGMA query_only=ON.

const ROOT := "user://driving"
const DB_FILE := "records.sqlite3"
const SCHEMA := 1
const CELL_SIZE_M := 64.0
const SCHEMA_VERSION_KEY := "user_version"

static var root_override := ""

var _root := ROOT
var _db_path := ROOT + "/" + DB_FILE
var _loaded := false
var _read_only := false
var _schema_unsupported := false
var _db_available := true
var _recording_filter: Array = []
var last_error := ""

var _recordings: Dictionary = {}
var _laps: Dictionary = {}
var _chunks: Dictionary = {}
var _events: Dictionary = {}
var _chunks_by_rec: Dictionary = {}
var _laps_by_rec: Dictionary = {}
var _events_by_rec: Dictionary = {}
var _segments: Dictionary = {}
var _bulk_read_db: Variant = null
var _bulk_read_depth := 0

const SCHEMA_STATEMENTS := [
	"CREATE TABLE IF NOT EXISTS recordings (" +
		"recording_id TEXT PRIMARY KEY, mode TEXT NOT NULL DEFAULT '', " +
		"practice_id TEXT NOT NULL DEFAULT '', race_id TEXT NOT NULL DEFAULT '', " +
		"time_base TEXT NOT NULL DEFAULT '', participant_slot INTEGER NOT NULL DEFAULT 0, " +
		"driver_name TEXT NOT NULL DEFAULT '', driver_is_local INTEGER NOT NULL DEFAULT 1, " +
		"origin TEXT NOT NULL DEFAULT '', source_recording_id TEXT NOT NULL DEFAULT '', " +
		"track_id TEXT NOT NULL DEFAULT '', layout_revision INTEGER NOT NULL DEFAULT 1, " +
		"car_id TEXT NOT NULL DEFAULT '', car_perf_revision INTEGER NOT NULL DEFAULT 1, " +
		"sim_revision INTEGER NOT NULL DEFAULT 1, recorded_at_ms INTEGER NOT NULL DEFAULT 0, " +
		"status TEXT NOT NULL DEFAULT 'open', first_tick INTEGER NOT NULL DEFAULT -1, " +
		"last_tick INTEGER NOT NULL DEFAULT -1, first_lap_number INTEGER NOT NULL DEFAULT 0, " +
		"lap_count_planned INTEGER NOT NULL DEFAULT 0, favorite INTEGER NOT NULL DEFAULT 0, " +
		"name_local TEXT NOT NULL DEFAULT '', note_local TEXT NOT NULL DEFAULT '', " +
		"content_rev INTEGER NOT NULL DEFAULT 0, payload TEXT NOT NULL);",
	"CREATE TABLE IF NOT EXISTS laps (" +
		"lap_id TEXT PRIMARY KEY, recording_id TEXT NOT NULL, " +
		"lap_number INTEGER NOT NULL DEFAULT 0, is_start_lap INTEGER NOT NULL DEFAULT 0, " +
		"has_prefix INTEGER NOT NULL DEFAULT 0, lap_start_us INTEGER NOT NULL DEFAULT 0, " +
		"lap_end_us INTEGER NOT NULL DEFAULT 0, raw_us INTEGER NOT NULL DEFAULT 0, " +
		"penalty_us INTEGER NOT NULL DEFAULT 0, official_us INTEGER NOT NULL DEFAULT 0, " +
		"finished_at_us INTEGER NOT NULL DEFAULT 0, status TEXT NOT NULL DEFAULT 'open', " +
		"trace_deleted INTEGER NOT NULL DEFAULT 0, hidden INTEGER NOT NULL DEFAULT 0, " +
		"favorite INTEGER NOT NULL DEFAULT 0, name_local TEXT NOT NULL DEFAULT '', " +
		"note_local TEXT NOT NULL DEFAULT '', payload TEXT NOT NULL, " +
		"FOREIGN KEY(recording_id) REFERENCES recordings(recording_id) ON DELETE CASCADE);",
	"CREATE TABLE IF NOT EXISTS chunks (" +
		"recording_id TEXT NOT NULL, chunk_no INTEGER NOT NULL, " +
		"first_tick INTEGER NOT NULL DEFAULT 0, frame_count INTEGER NOT NULL DEFAULT 0, " +
		"t0_us INTEGER NOT NULL DEFAULT 0, t1_us INTEGER NOT NULL DEFAULT 0, " +
		"lap_id TEXT NOT NULL DEFAULT '', gap_reason TEXT NOT NULL DEFAULT '', " +
		"gap_before INTEGER NOT NULL DEFAULT 0, bbox_min_x REAL NOT NULL DEFAULT 0, " +
		"bbox_min_y REAL NOT NULL DEFAULT 0, bbox_min_z REAL NOT NULL DEFAULT 0, " +
		"bbox_max_x REAL NOT NULL DEFAULT 0, bbox_max_y REAL NOT NULL DEFAULT 0, " +
		"bbox_max_z REAL NOT NULL DEFAULT 0, prog_min_cm INTEGER NOT NULL DEFAULT 0, " +
		"prog_max_cm INTEGER NOT NULL DEFAULT 0, crc INTEGER NOT NULL DEFAULT 0, " +
		"byte_len INTEGER NOT NULL DEFAULT 0, data BLOB NOT NULL, " +
		"PRIMARY KEY(recording_id, chunk_no), " +
		"FOREIGN KEY(recording_id) REFERENCES recordings(recording_id) ON DELETE CASCADE);",
	"CREATE TABLE IF NOT EXISTS events (" +
		"event_id TEXT PRIMARY KEY, recording_id TEXT NOT NULL, " +
		"tick INTEGER NOT NULL DEFAULT 0, t_us INTEGER NOT NULL DEFAULT 0, " +
		"kind TEXT NOT NULL DEFAULT '', payload TEXT NOT NULL, " +
		"FOREIGN KEY(recording_id) REFERENCES recordings(recording_id) ON DELETE CASCADE);",
	"CREATE TABLE IF NOT EXISTS segments (" +
		"segment_id TEXT PRIMARY KEY, name TEXT NOT NULL DEFAULT '', " +
		"track_id TEXT NOT NULL DEFAULT '', layout_revision INTEGER NOT NULL DEFAULT 1, " +
		"revision INTEGER NOT NULL DEFAULT 1, payload TEXT NOT NULL);",
	"CREATE TABLE IF NOT EXISTS layouts (" +
		"layout_id TEXT PRIMARY KEY, track_id TEXT NOT NULL, " +
		"layout_revision INTEGER NOT NULL, track_length_m REAL NOT NULL DEFAULT 0, " +
		"start_position TEXT NOT NULL DEFAULT '[]', " +
		"route_polyline TEXT NOT NULL DEFAULT '[]');",
	"CREATE TABLE IF NOT EXISTS chunk_cells (" +
		"recording_id TEXT NOT NULL, chunk_no INTEGER NOT NULL, " +
		"layout_id TEXT NOT NULL, grid_x INTEGER NOT NULL, grid_z INTEGER NOT NULL, " +
		"PRIMARY KEY(recording_id, chunk_no, grid_x, grid_z));",
	"CREATE INDEX IF NOT EXISTS idx_recordings_track ON recordings(" +
		"track_id, layout_revision, car_id, recorded_at_ms);",
	"CREATE INDEX IF NOT EXISTS idx_recordings_race ON recordings(" +
		"race_id, participant_slot);",
	"CREATE INDEX IF NOT EXISTS idx_recordings_practice ON recordings(" +
		"practice_id, first_lap_number);",
	"CREATE INDEX IF NOT EXISTS idx_laps_recording ON laps(recording_id, lap_number);",
	"CREATE INDEX IF NOT EXISTS idx_laps_start ON laps(lap_start_us);",
	"CREATE INDEX IF NOT EXISTS idx_chunks_tick ON chunks(recording_id, first_tick);",
	"CREATE INDEX IF NOT EXISTS idx_chunks_lap ON chunks(recording_id, lap_id);",
	"CREATE INDEX IF NOT EXISTS idx_events_recording ON events(recording_id, t_us);",
	"CREATE INDEX IF NOT EXISTS idx_cells_grid ON chunk_cells(layout_id, grid_x, grid_z);",
	"CREATE INDEX IF NOT EXISTS idx_segments_track ON segments(track_id, layout_revision);",
]

const UPSERT_RECORDING_SQL := ("INSERT INTO recordings (" +
	"recording_id, mode, practice_id, race_id, time_base, participant_slot, " +
	"driver_name, driver_is_local, origin, source_recording_id, track_id, " +
	"layout_revision, car_id, car_perf_revision, sim_revision, recorded_at_ms, " +
	"status, first_tick, last_tick, first_lap_number, lap_count_planned, favorite, " +
	"name_local, note_local, content_rev, payload) VALUES (" +
	"?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?) " +
	"ON CONFLICT(recording_id) DO UPDATE SET mode=excluded.mode, " +
	"practice_id=excluded.practice_id, race_id=excluded.race_id, " +
	"time_base=excluded.time_base, participant_slot=excluded.participant_slot, " +
	"driver_name=excluded.driver_name, driver_is_local=excluded.driver_is_local, " +
	"origin=excluded.origin, source_recording_id=excluded.source_recording_id, " +
	"track_id=excluded.track_id, layout_revision=excluded.layout_revision, " +
	"car_id=excluded.car_id, car_perf_revision=excluded.car_perf_revision, " +
	"sim_revision=excluded.sim_revision, recorded_at_ms=excluded.recorded_at_ms, " +
	"status=excluded.status, first_tick=excluded.first_tick, last_tick=excluded.last_tick, " +
	"first_lap_number=excluded.first_lap_number, lap_count_planned=excluded.lap_count_planned, " +
	"favorite=excluded.favorite, name_local=excluded.name_local, note_local=excluded.note_local, " +
	"content_rev=excluded.content_rev, payload=excluded.payload;")

const UPSERT_LAP_SQL := ("INSERT INTO laps (" +
	"lap_id, recording_id, lap_number, is_start_lap, has_prefix, lap_start_us, " +
	"lap_end_us, raw_us, penalty_us, official_us, finished_at_us, status, " +
	"trace_deleted, hidden, favorite, name_local, note_local, payload) VALUES (" +
	"?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?) " +
	"ON CONFLICT(lap_id) DO UPDATE SET recording_id=excluded.recording_id, " +
	"lap_number=excluded.lap_number, is_start_lap=excluded.is_start_lap, " +
	"has_prefix=excluded.has_prefix, lap_start_us=excluded.lap_start_us, " +
	"lap_end_us=excluded.lap_end_us, raw_us=excluded.raw_us, " +
	"penalty_us=excluded.penalty_us, official_us=excluded.official_us, " +
	"finished_at_us=excluded.finished_at_us, status=excluded.status, " +
	"trace_deleted=excluded.trace_deleted, hidden=excluded.hidden, " +
	"favorite=excluded.favorite, name_local=excluded.name_local, " +
	"note_local=excluded.note_local, payload=excluded.payload;")

const UPSERT_CHUNK_SQL := ("INSERT INTO chunks (" +
	"recording_id, chunk_no, first_tick, frame_count, t0_us, t1_us, lap_id, " +
	"gap_reason, gap_before, bbox_min_x, bbox_min_y, bbox_min_z, bbox_max_x, " +
	"bbox_max_y, bbox_max_z, prog_min_cm, prog_max_cm, crc, byte_len, data) VALUES (" +
	"?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?,?) " +
	"ON CONFLICT(recording_id, chunk_no) DO UPDATE SET " +
	"first_tick=excluded.first_tick, frame_count=excluded.frame_count, " +
	"t0_us=excluded.t0_us, t1_us=excluded.t1_us, lap_id=excluded.lap_id, " +
	"gap_reason=excluded.gap_reason, gap_before=excluded.gap_before, " +
	"bbox_min_x=excluded.bbox_min_x, bbox_min_y=excluded.bbox_min_y, " +
	"bbox_min_z=excluded.bbox_min_z, bbox_max_x=excluded.bbox_max_x, " +
	"bbox_max_y=excluded.bbox_max_y, bbox_max_z=excluded.bbox_max_z, " +
	"prog_min_cm=excluded.prog_min_cm, prog_max_cm=excluded.prog_max_cm, " +
	"crc=excluded.crc, byte_len=excluded.byte_len, data=excluded.data;")

const UPSERT_EVENT_SQL := ("INSERT INTO events (" +
	"event_id, recording_id, tick, t_us, kind, payload) VALUES (?,?,?,?,?,?) " +
	"ON CONFLICT(event_id) DO UPDATE SET recording_id=excluded.recording_id, " +
	"tick=excluded.tick, t_us=excluded.t_us, kind=excluded.kind, payload=excluded.payload;")

const UPSERT_SEGMENT_SQL := ("INSERT INTO segments (" +
	"segment_id, name, track_id, layout_revision, revision, payload) VALUES (?,?,?,?,?,?) " +
	"ON CONFLICT(segment_id) DO UPDATE SET name=excluded.name, " +
	"track_id=excluded.track_id, layout_revision=excluded.layout_revision, " +
	"revision=excluded.revision, payload=excluded.payload;")

const INSERT_LAYOUT_SQL := ("INSERT OR IGNORE INTO layouts (" +
	"layout_id, track_id, layout_revision, track_length_m, start_position, " +
	"route_polyline) VALUES (?,?,?,?,?,?);")

func _init() -> void:
	if not root_override.is_empty():
		_root = root_override
		_db_path = _root + "/" + DB_FILE

func set_read_only(on: bool) -> void:
	_read_only = on

## Segment query shards only need their own recordings; this keeps each shard's
## metadata load proportional to its slice instead of the whole library.
func set_recording_filter(ids: Array) -> void:
	_recording_filter = ids.duplicate()
	_reset_load()

func schema_supported() -> bool:
	_ensure()
	return not _schema_unsupported

func schema_error() -> String:
	_ensure()
	return last_error if _schema_unsupported else ""

func set_root_for_test(path: String) -> void:
	set_root(path)

func set_root(path: String) -> void:
	_root = path
	_db_path = path + "/" + DB_FILE
	_reset_load()

func root_path() -> String:
	return _root

static func new_id(prefix: String) -> String:
	var stamp := str(Time.get_unix_time_from_system() * 1000.0)
	var rand := Crypto.new().generate_random_bytes(6).hex_encode()
	return "%s_%s_%s" % [prefix, stamp, rand]

func _reset_load() -> void:
	if _bulk_read_db != null:
		_close_db(_bulk_read_db)
		_bulk_read_db = null
	_bulk_read_depth = 0
	_loaded = false
	_schema_unsupported = false
	last_error = ""
	_recordings.clear()
	_laps.clear()
	_chunks.clear()
	_events.clear()
	_chunks_by_rec.clear()
	_laps_by_rec.clear()
	_events_by_rec.clear()
	_segments.clear()

func _chunk_key(recording_id: String, chunk_no: int) -> String:
	return "%s|%d" % [recording_id, chunk_no]

func _file_size(path: String) -> int:
	var file := FileAccess.open(path, FileAccess.READ)
	if not file:
		return 0
	var length := int(file.get_length())
	file.close()
	return length

func _open_db(writable: bool) -> Variant:
	if not ClassDB.class_exists("SQLite"):
		_db_available = false
		last_error = "godot-sqlite GDExtension 未加载"
		return null
	if not writable and not FileAccess.file_exists(_db_path):
		return null
	if writable:
		DirAccess.make_dir_recursive_absolute(_root)
	var db: Variant = ClassDB.instantiate("SQLite")
	if db == null:
		_db_available = false
		last_error = "无法创建 SQLite 连接"
		return null
	db.path = _db_path
	db.verbosity_level = 0
	db.foreign_keys = true
	if not db.open_db():
		last_error = "无法打开记录库：" + str(db.error_message)
		push_warning("ReplayStore: " + last_error)
		return null
	db.query("PRAGMA busy_timeout=5000;")
	db.query("PRAGMA foreign_keys=ON;")
	if writable:
		db.query("PRAGMA journal_mode=WAL;")
		db.query("PRAGMA synchronous=FULL;")
	else:
		db.query("PRAGMA query_only=ON;")
	_db_available = true
	return db

func _close_db(db: Variant) -> void:
	if db != null:
		db.close_db()

func _run(db: Variant, sql: String, params: Array = []) -> bool:
	var ok: bool
	if params.is_empty():
		ok = db.query(sql)
	else:
		ok = db.query_with_bindings(sql, params)
	if not ok:
		last_error = str(db.error_message)
		push_warning("ReplayStore SQL failed: %s" % last_error)
	return ok

func _select(db: Variant, sql: String, params: Array = []) -> Array:
	var ok: bool
	if params.is_empty():
		ok = db.query(sql)
	else:
		ok = db.query_with_bindings(sql, params)
	if not ok:
		last_error = str(db.error_message)
		push_warning("ReplayStore SQL query failed: %s" % last_error)
		return []
	return db.query_result.duplicate(true)

## Internal read view: consumed before the next query, so no deep copy is made.
func _select_ref(db: Variant, sql: String, params: Array = []) -> Array:
	var ok: bool
	if params.is_empty():
		ok = db.query(sql)
	else:
		ok = db.query_with_bindings(sql, params)
	if not ok:
		last_error = str(db.error_message)
		push_warning("ReplayStore SQL query failed: %s" % last_error)
		return []
	return db.query_result

func _schema_version(db: Variant) -> int:
	var rows := _select(db, "PRAGMA user_version;")
	if rows.is_empty():
		return 0
	return int((rows[0] as Dictionary).get("user_version", 0))

func _has_any_table(db: Variant) -> bool:
	var rows := _select(db, "SELECT name FROM sqlite_master WHERE type='table' " +
		"AND name NOT LIKE 'sqlite_%' LIMIT 1;")
	return not rows.is_empty()

func _create_schema(db: Variant) -> bool:
	if not _run(db, "BEGIN IMMEDIATE;"):
		return false
	for statement in SCHEMA_STATEMENTS:
		if not _run(db, str(statement)):
			_run(db, "ROLLBACK;")
			return false
	if not _run(db, "PRAGMA user_version = %d;" % SCHEMA):
		_run(db, "ROLLBACK;")
		return false
	if not _run(db, "COMMIT;"):
		_run(db, "ROLLBACK;")
		return false
	return true

func _backup(db: Variant, version: int) -> bool:
	var path := _db_path + ".v%d.bak" % version
	if not db.backup_to(path):
		last_error = "记录库迁移前备份失败：" + str(db.error_message)
		push_warning("ReplayStore: " + last_error)
		return false
	return true

func _migrate(db: Variant, from_version: int) -> bool:
	var version := from_version
	while version < SCHEMA:
		if version == 0:
			if not _create_schema(db):
				return false
			version = SCHEMA
		else:
			last_error = "不支持的记录库 schema 版本 %d" % version
			return false
	return true

func _ensure() -> void:
	if _loaded:
		return
	_loaded = true
	_recordings.clear()
	_laps.clear()
	_chunks.clear()
	_events.clear()
	_chunks_by_rec.clear()
	_laps_by_rec.clear()
	_events_by_rec.clear()
	_segments.clear()
	if not ClassDB.class_exists("SQLite"):
		_db_available = false
		last_error = "godot-sqlite GDExtension 未加载"
		push_warning("ReplayStore: " + last_error)
		return
	var exists := FileAccess.file_exists(_db_path)
	if exists:
		# Probe the schema with a query-only connection before any write-capable
		# open, so an unsupported future database is left completely untouched.
		var probe: Variant = _open_db(false)
		if probe == null:
			return
		var probe_version := _schema_version(probe)
		if probe_version > SCHEMA:
			_schema_unsupported = true
			last_error = "记录库版本过新（%d > %d），已保留原库" % [probe_version, SCHEMA]
			push_warning("ReplayStore: " + last_error)
			_close_db(probe)
			return
		if _read_only:
			if probe_version >= 1:
				_load_metadata(probe)
			_close_db(probe)
			return
		_close_db(probe)
	if not exists:
		if _read_only:
			return
		var create_db: Variant = _open_db(true)
		if create_db == null:
			return
		if not _create_schema(create_db):
			_close_db(create_db)
			return
		_close_db(create_db)
	var db: Variant = _open_db(true)
	if db == null:
		return
	var version := _schema_version(db)
	if version > SCHEMA:
		_schema_unsupported = true
		last_error = "记录库版本过新（%d > %d），已保留原库" % [version, SCHEMA]
		push_warning("ReplayStore: " + last_error)
		_close_db(db)
		return
	if version == 0:
		if _has_any_table(db):
			if not _backup(db, version):
				_close_db(db)
				return
		if not _create_schema(db):
			_close_db(db)
			return
	elif version < SCHEMA:
		if not _backup(db, version):
			_close_db(db)
			return
		if not _migrate(db, version):
			_close_db(db)
			return
	_recover_open_recordings(db)
	_load_metadata(db)
	_close_db(db)

func _recover_open_recordings(db: Variant) -> void:
	var rows := _select(db, "SELECT recording_id, last_tick, payload FROM recordings " +
		"WHERE status='open';")
	if rows.is_empty():
		return
	if not _run(db, "BEGIN IMMEDIATE;"):
		return
	var ok := true
	for row in rows:
		var rec: Dictionary = _parse_payload(str((row as Dictionary).get("payload", "")), {})
		if rec.is_empty():
			rec = _row_to_recording(row)
		var rec_id := str(rec.get("recording_id", (row as Dictionary).get("recording_id", "")))
		rec["status"] = "interrupted"
		var tick := int(rec.get("last_tick", (row as Dictionary).get("last_tick", -1)))
		if not _upsert_recording(db, rec):
			ok = false
			break
		var event := {"event_id": new_id("evt"), "recording_id": rec_id,
			"tick": tick, "t_us": ReplayChunkCodec.tick_to_us(tick),
			"type": "interrupted", "data": {}}
		if not _upsert_event(db, event):
			ok = false
			break
	if not ok:
		_run(db, "ROLLBACK;")
		return
	if not _run(db, "COMMIT;"):
		_run(db, "ROLLBACK;")

func _in_clause(ids: Array) -> Array:
	var placeholders: Array = []
	for _id in ids:
		placeholders.append("?")
	return ["(" + ",".join(placeholders) + ")", ids.duplicate()]

func _load_metadata(db: Variant) -> void:
	var where := ""
	var params: Array = []
	if not _recording_filter.is_empty():
		var clause := _in_clause(_recording_filter)
		where = " WHERE recording_id IN " + str(clause[0])
		params = clause[1]
	for row in _select_ref(db, "SELECT * FROM recordings" + where + ";", params):
		_put_recording(_row_to_recording(row))
	for row in _select_ref(db, "SELECT * FROM laps" + where + ";", params):
		_put_lap(_row_to_lap(row))
	for row in _select_ref(db, "SELECT recording_id, chunk_no, first_tick, frame_count, " +
			"t0_us, t1_us, lap_id, gap_reason, gap_before, bbox_min_x, bbox_min_y, " +
			"bbox_min_z, bbox_max_x, bbox_max_y, bbox_max_z, prog_min_cm, prog_max_cm, " +
			"crc, byte_len FROM chunks" + where + ";", params):
		_put_chunk_meta(_row_to_chunk_meta(row))
	for row in _select_ref(db, "SELECT * FROM events" + where + ";", params):
		_put_event(_row_to_event(row))
	for row in _select_ref(db, "SELECT * FROM segments;"):
		_put_segment(_row_to_segment(row))

# ---- row <-> dictionary ------------------------------------------------------

func _parse_payload(text: String, fallback: Dictionary) -> Dictionary:
	if text.is_empty():
		return fallback
	var parsed: Variant = JSON.parse_string(text)
	if parsed is Dictionary:
		return parsed
	return fallback

func _apply_recording_columns(rec: Dictionary, row: Dictionary) -> void:
	for key in ["recording_id", "mode", "practice_id", "race_id", "time_base",
			"driver_name", "origin", "source_recording_id", "track_id", "car_id",
			"status", "name_local", "note_local"]:
		if row.has(key):
			rec[key] = str(row[key])
	for key in ["participant_slot", "layout_revision", "car_perf_revision",
			"sim_revision", "recorded_at_ms", "first_tick", "last_tick",
			"first_lap_number", "lap_count_planned", "content_rev"]:
		if row.has(key):
			rec[key] = int(row[key])
	for key in ["driver_is_local", "favorite"]:
		if row.has(key):
			rec[key] = bool(int(row[key]))

func _row_to_recording(row: Dictionary) -> Dictionary:
	var rec := _parse_payload(str(row.get("payload", "")), {})
	_apply_recording_columns(rec, row)
	rec["recording_id"] = str(rec.get("recording_id", row.get("recording_id", "")))
	return rec

func _apply_lap_columns(lap: Dictionary, row: Dictionary) -> void:
	for key in ["lap_id", "recording_id", "status", "name_local", "note_local"]:
		if row.has(key):
			lap[key] = str(row[key])
	for key in ["lap_number", "lap_start_us", "lap_end_us", "raw_us", "penalty_us",
			"official_us", "finished_at_us"]:
		if row.has(key):
			lap[key] = int(row[key])
	for key in ["is_start_lap", "has_prefix", "trace_deleted", "hidden", "favorite"]:
		if row.has(key):
			lap[key] = bool(int(row[key]))

func _row_to_lap(row: Dictionary) -> Dictionary:
	var lap := _parse_payload(str(row.get("payload", "")), {})
	_apply_lap_columns(lap, row)
	lap["lap_id"] = str(lap.get("lap_id", row.get("lap_id", "")))
	return lap

func _row_to_chunk_meta(row: Dictionary) -> Dictionary:
	var lo := [float(row.get("bbox_min_x", 0.0)), float(row.get("bbox_min_y", 0.0)),
		float(row.get("bbox_min_z", 0.0))]
	var hi := [float(row.get("bbox_max_x", 0.0)), float(row.get("bbox_max_y", 0.0)),
		float(row.get("bbox_max_z", 0.0))]
	return {
		"recording_id": str(row.get("recording_id", "")),
		"chunk_no": int(row.get("chunk_no", 0)),
		"first_tick": int(row.get("first_tick", 0)),
		"frame_count": int(row.get("frame_count", 0)),
		"t0_us": int(row.get("t0_us", 0)),
		"t1_us": int(row.get("t1_us", 0)),
		"lap_id": str(row.get("lap_id", "")),
		"gap_reason": str(row.get("gap_reason", "")),
		"gap_before": bool(int(row.get("gap_before", 0))),
		"bbox_min": lo,
		"bbox_max": hi,
		"prog_min_cm": int(row.get("prog_min_cm", 0)),
		"prog_max_cm": int(row.get("prog_max_cm", 0)),
		"crc": int(row.get("crc", 0)),
		"byte_len": int(row.get("byte_len", 0)),
	}

func _row_to_event(row: Dictionary) -> Dictionary:
	var event := _parse_payload(str(row.get("payload", "")), {})
	event["event_id"] = str(row.get("event_id", event.get("event_id", "")))
	event["recording_id"] = str(row.get("recording_id", event.get("recording_id", "")))
	event["tick"] = int(row.get("tick", event.get("tick", 0)))
	event["t_us"] = int(row.get("t_us", event.get("t_us", 0)))
	event["type"] = str(row.get("kind", event.get("type", "")))
	if not event.get("data") is Dictionary:
		event["data"] = {}
	return event

func _row_to_segment(row: Dictionary) -> Dictionary:
	var seg := _parse_payload(str(row.get("payload", "")), {})
	seg["segment_id"] = str(row.get("segment_id", seg.get("segment_id", "")))
	seg["name"] = str(row.get("name", seg.get("name", "")))
	seg["track_id"] = str(row.get("track_id", seg.get("track_id", "")))
	seg["layout_revision"] = int(row.get("layout_revision", seg.get("layout_revision", 1)))
	seg["revision"] = int(row.get("revision", seg.get("revision", 1)))
	return seg

func _recording_values(rec: Dictionary) -> Array:
	return [
		str(rec.get("recording_id", "")),
		str(rec.get("mode", "")),
		str(rec.get("practice_id", "")),
		str(rec.get("race_id", "")),
		str(rec.get("time_base", "")),
		int(rec.get("participant_slot", 0)),
		str(rec.get("driver_name", "")),
		1 if bool(rec.get("driver_is_local", true)) else 0,
		str(rec.get("origin", "")),
		str(rec.get("source_recording_id", "")),
		str(rec.get("track_id", "")),
		int(rec.get("layout_revision", 1)),
		str(rec.get("car_id", "")),
		int(rec.get("car_perf_revision", 1)),
		int(rec.get("sim_revision", 1)),
		int(rec.get("recorded_at_ms", 0)),
		str(rec.get("status", "open")),
		int(rec.get("first_tick", -1)),
		int(rec.get("last_tick", -1)),
		int(rec.get("first_lap_number", 0)),
		int(rec.get("lap_count_planned", 0)),
		1 if bool(rec.get("favorite", false)) else 0,
		str(rec.get("name_local", "")),
		str(rec.get("note_local", "")),
		int(rec.get("content_rev", 0)),
		JSON.stringify(rec),
	]

func _lap_values(lap: Dictionary) -> Array:
	return [
		str(lap.get("lap_id", "")),
		str(lap.get("recording_id", "")),
		int(lap.get("lap_number", 0)),
		1 if bool(lap.get("is_start_lap", false)) else 0,
		1 if bool(lap.get("has_prefix", false)) else 0,
		int(lap.get("lap_start_us", 0)),
		int(lap.get("lap_end_us", 0)),
		int(lap.get("raw_us", 0)),
		int(lap.get("penalty_us", 0)),
		int(lap.get("official_us", 0)),
		int(lap.get("finished_at_us", 0)),
		str(lap.get("status", "open")),
		1 if bool(lap.get("trace_deleted", false)) else 0,
		1 if bool(lap.get("hidden", false)) else 0,
		1 if bool(lap.get("favorite", false)) else 0,
		str(lap.get("name_local", "")),
		str(lap.get("note_local", "")),
		JSON.stringify(lap),
	]

func _event_values(event: Dictionary) -> Array:
	return [
		str(event.get("event_id", "")),
		str(event.get("recording_id", "")),
		int(event.get("tick", 0)),
		int(event.get("t_us", 0)),
		str(event.get("type", "")),
		JSON.stringify(event),
	]

func _segment_values(seg: Dictionary) -> Array:
	return [
		str(seg.get("segment_id", "")),
		str(seg.get("name", "")),
		str(seg.get("track_id", "")),
		int(seg.get("layout_revision", 1)),
		int(seg.get("revision", 1)),
		JSON.stringify(seg),
	]

func _bbox_values(meta: Dictionary) -> Array:
	var lo: Array = meta.get("bbox_min", [0.0, 0.0, 0.0])
	var hi: Array = meta.get("bbox_max", [0.0, 0.0, 0.0])
	var lo3 := [0.0, 0.0, 0.0]
	var hi3 := [0.0, 0.0, 0.0]
	for i in 3:
		if i < lo.size():
			lo3[i] = float(lo[i])
		if i < hi.size():
			hi3[i] = float(hi[i])
	return [lo3[0], lo3[1], lo3[2], hi3[0], hi3[1], hi3[2]]

func _chunk_values(meta: Dictionary, bytes: PackedByteArray) -> Array:
	var b := _bbox_values(meta)
	return [
		str(meta.get("recording_id", "")),
		int(meta.get("chunk_no", 0)),
		int(meta.get("first_tick", 0)),
		int(meta.get("frame_count", 0)),
		int(meta.get("t0_us", 0)),
		int(meta.get("t1_us", 0)),
		str(meta.get("lap_id", "")),
		str(meta.get("gap_reason", "")),
		1 if bool(meta.get("gap_before", false)) else 0,
		float(b[0]), float(b[1]), float(b[2]),
		float(b[3]), float(b[4]), float(b[5]),
		int(meta.get("prog_min_cm", 0)),
		int(meta.get("prog_max_cm", 0)),
		int(meta.get("crc", 0)),
		bytes.size(),
		bytes,
	]

func _upsert_recording(db: Variant, rec: Dictionary) -> bool:
	return _run(db, UPSERT_RECORDING_SQL, _recording_values(rec))

func _upsert_lap(db: Variant, lap: Dictionary) -> bool:
	return _run(db, UPSERT_LAP_SQL, _lap_values(lap))

func _upsert_chunk(db: Variant, meta: Dictionary, bytes: PackedByteArray) -> bool:
	return _run(db, UPSERT_CHUNK_SQL, _chunk_values(meta, bytes))

func _upsert_event(db: Variant, event: Dictionary) -> bool:
	return _run(db, UPSERT_EVENT_SQL, _event_values(event))

func _upsert_segment(db: Variant, seg: Dictionary) -> bool:
	return _run(db, UPSERT_SEGMENT_SQL, _segment_values(seg))

func _layout_id(rec: Dictionary) -> String:
	return "%s@%d" % [str(rec.get("track_id", "")), int(rec.get("layout_revision", 1))]

func _upsert_layout(db: Variant, rec: Dictionary) -> bool:
	var track_id := str(rec.get("track_id", ""))
	if track_id.is_empty():
		return true
	var start_position: Variant = rec.get("start_position", [])
	var route: Variant = rec.get("route_polyline", [])
	return _run(db, INSERT_LAYOUT_SQL, [
		_layout_id(rec), track_id, int(rec.get("layout_revision", 1)),
		float(rec.get("track_length_m", 0.0)),
		JSON.stringify(start_position), JSON.stringify(route),
	])

func _index_chunk_cells(db: Variant, layout_id: String, meta: Dictionary) -> bool:
	var rec_id := str(meta.get("recording_id", ""))
	var chunk_no := int(meta.get("chunk_no", 0))
	if not _run(db, "DELETE FROM chunk_cells WHERE recording_id=? AND chunk_no=?;",
			[rec_id, chunk_no]):
		return false
	if layout_id.is_empty():
		return true
	var b := _bbox_values(meta)
	var min_x := int(floor(minf(float(b[0]), float(b[3])) / CELL_SIZE_M))
	var max_x := int(floor(maxf(float(b[0]), float(b[3])) / CELL_SIZE_M))
	var min_z := int(floor(minf(float(b[2]), float(b[5])) / CELL_SIZE_M))
	var max_z := int(floor(maxf(float(b[2]), float(b[5])) / CELL_SIZE_M))
	for gx in range(min_x, max_x + 1):
		for gz in range(min_z, max_z + 1):
			if not _run(db, "INSERT OR IGNORE INTO chunk_cells " +
					"(recording_id, chunk_no, layout_id, grid_x, grid_z) VALUES (?,?,?,?,?);",
					[rec_id, chunk_no, layout_id, gx, gz]):
				return false
	return true

func _put_recording(rec: Dictionary) -> void:
	_recordings[str(rec.get("recording_id", ""))] = rec

func _put_lap(lap: Dictionary) -> void:
	var lap_id := str(lap.get("lap_id", ""))
	var rec_id := str(lap.get("recording_id", ""))
	_laps[lap_id] = lap
	var rows: Array = _laps_by_rec.get(rec_id, [])
	for i in rows.size():
		if str((rows[i] as Dictionary).get("lap_id", "")) == lap_id:
			rows[i] = lap
			_laps_by_rec[rec_id] = rows
			return
	rows.append(lap)
	if rows.size() > 1 and int((rows[rows.size() - 2] as Dictionary).get("lap_number", 0)) \
			<= int(lap.get("lap_number", 0)):
		_laps_by_rec[rec_id] = rows
		return
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.get("lap_number", 0)) != int(b.get("lap_number", 0)):
			return int(a.get("lap_number", 0)) < int(b.get("lap_number", 0))
		return str(a.get("lap_id", "")) < str(b.get("lap_id", "")))
	_laps_by_rec[rec_id] = rows

func _put_chunk_meta(meta: Dictionary) -> void:
	var rec_id := str(meta.get("recording_id", ""))
	var chunk_no := int(meta.get("chunk_no", 0))
	_chunks[_chunk_key(rec_id, chunk_no)] = meta
	var rows: Array = _chunks_by_rec.get(rec_id, [])
	for i in rows.size():
		if int((rows[i] as Dictionary).get("chunk_no", 0)) == chunk_no:
			rows[i] = meta
			_chunks_by_rec[rec_id] = rows
			return
	rows.append(meta)
	if rows.size() > 1 and int((rows[rows.size() - 2] as Dictionary).get("chunk_no", 0)) \
			< chunk_no:
		_chunks_by_rec[rec_id] = rows
		return
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("chunk_no", 0)) < int(b.get("chunk_no", 0)))
	_chunks_by_rec[rec_id] = rows

func _put_event(event: Dictionary) -> void:
	var event_id := str(event.get("event_id", ""))
	var rec_id := str(event.get("recording_id", ""))
	_events[event_id] = event
	var rows: Array = _events_by_rec.get(rec_id, [])
	for i in rows.size():
		if str((rows[i] as Dictionary).get("event_id", "")) == event_id:
			rows[i] = event
			_events_by_rec[rec_id] = rows
			return
	rows.append(event)
	if rows.size() > 1 and int((rows[rows.size() - 2] as Dictionary).get("t_us", 0)) \
			<= int(event.get("t_us", 0)):
		_events_by_rec[rec_id] = rows
		return
	rows.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.get("t_us", 0)) != int(b.get("t_us", 0)):
			return int(a.get("t_us", 0)) < int(b.get("t_us", 0))
		return str(a.get("event_id", "")) < str(b.get("event_id", "")))
	_events_by_rec[rec_id] = rows

func _put_segment(seg: Dictionary) -> void:
	_segments[str(seg.get("segment_id", ""))] = seg

# ---- commit protocol ---------------------------------------------------------

## batch: {recording:Dictionary, laps:Array, chunks:[{meta,bytes}], events:Array}
## One transaction for every batch in the list; returns false without publishing
## when any statement fails. .drr import uses the list form to stay all-or-nothing.
func commit_batches(batches: Array) -> bool:
	if _read_only:
		return false
	_ensure()
	if _schema_unsupported or not _db_available:
		return false
	if batches.is_empty():
		return true
	var prepared: Array = []
	for raw_batch in batches:
		var batch: Dictionary = raw_batch
		var rec: Dictionary = (batch.get("recording", {}) as Dictionary).duplicate(true)
		var chunks_in: Array = batch.get("chunks", [])
		var rec_id := str(rec.get("recording_id", ""))
		if rec_id.is_empty() and not chunks_in.is_empty():
			rec_id = str((chunks_in[0]["meta"] as Dictionary).get("recording_id", ""))
		if rec_id.is_empty():
			return false
		if not rec.is_empty():
			rec["recording_id"] = rec_id
		var layout_id := ""
		if not rec.is_empty():
			layout_id = _layout_id(rec)
		elif _recordings.has(rec_id):
			layout_id = _layout_id(_recordings[rec_id])
		prepared.append({"rec": rec, "rec_id": rec_id, "chunks": chunks_in,
			"laps": batch.get("laps", []), "events": batch.get("events", []),
			"layout_id": layout_id})
	var db: Variant = _open_db(true)
	if db == null:
		return false
	if not _run(db, "BEGIN IMMEDIATE;"):
		_close_db(db)
		return false
	var ok := true
	for item in prepared:
		var rec: Dictionary = item["rec"]
		var rec_id := str(item["rec_id"])
		if not rec.is_empty():
			if not _upsert_recording(db, rec) or not _upsert_layout(db, rec):
				ok = false
				break
		for entry in item["chunks"]:
			var meta: Dictionary = ((entry as Dictionary)["meta"] as Dictionary).duplicate(true)
			meta["recording_id"] = rec_id
			var bytes: PackedByteArray = (entry as Dictionary)["bytes"]
			meta["byte_len"] = bytes.size()
			if not _upsert_chunk(db, meta, bytes) \
					or not _index_chunk_cells(db, str(item["layout_id"]), meta):
				ok = false
				break
		if not ok:
			break
		for lap in item["laps"]:
			if not _upsert_lap(db, (lap as Dictionary).duplicate(true)):
				ok = false
				break
		if not ok:
			break
		for ev in item["events"]:
			if not _upsert_event(db, (ev as Dictionary).duplicate(true)):
				ok = false
				break
		if not ok:
			break
	if not ok:
		_run(db, "ROLLBACK;")
		_close_db(db)
		return false
	if not _run(db, "COMMIT;"):
		_run(db, "ROLLBACK;")
		_close_db(db)
		return false
	_close_db(db)
	# Publish in-memory only after the transaction committed.
	for item in prepared:
		var rec: Dictionary = item["rec"]
		var rec_id := str(item["rec_id"])
		if not rec.is_empty():
			_put_recording(rec)
		for entry in item["chunks"]:
			var meta: Dictionary = ((entry as Dictionary)["meta"] as Dictionary).duplicate(true)
			meta["recording_id"] = rec_id
			meta["byte_len"] = int(((entry as Dictionary)["bytes"] as PackedByteArray).size())
			_put_chunk_meta(meta)
		for lap in item["laps"]:
			_put_lap((lap as Dictionary).duplicate(true))
		for ev in item["events"]:
			_put_event((ev as Dictionary).duplicate(true))
	return true

func commit_batch(batch: Dictionary) -> bool:
	return commit_batches([batch])

# ---- queries -----------------------------------------------------------------

func recordings() -> Array:
	_ensure()
	var out: Array = []
	for rec in _recordings.values():
		out.append((rec as Dictionary).duplicate(true))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.get("recorded_at_ms", 0)) != int(b.get("recorded_at_ms", 0)):
			return int(a.get("recorded_at_ms", 0)) > int(b.get("recorded_at_ms", 0))
		return str(a.get("recording_id", "")) < str(b.get("recording_id", "")))
	return out

func recording(id: String) -> Dictionary:
	_ensure()
	if _recordings.has(id):
		return (_recordings[id] as Dictionary).duplicate(true)
	# A worker shard may be filtered; allow explicit lookup without disturbing caches.
	var db: Variant = _open_db(false)
	if db == null:
		return {}
	var rows := _select(db, "SELECT * FROM recordings WHERE recording_id=?;", [id])
	_close_db(db)
	if rows.is_empty():
		return {}
	return _row_to_recording(rows[0])

## Read-only internal views used by playback/query hot paths. Callers must not
## mutate the returned dictionaries.
func recording_view(id: String) -> Dictionary:
	_ensure()
	return _recordings.get(id, {}) as Dictionary

func recordings_view() -> Array:
	_ensure()
	return _recordings.values()

func lap_view(id: String) -> Dictionary:
	_ensure()
	return _laps.get(id, {}) as Dictionary

func laps_of_recording_view(recording_id: String) -> Array:
	_ensure()
	return _laps_by_rec.get(recording_id, []) as Array

func chunks_of_recording_view(recording_id: String) -> Array:
	_ensure()
	var chunks: Array = _chunks_by_rec.get(recording_id, [])
	for lap_row: Dictionary in _laps_by_rec.get(recording_id, []):
		if bool(lap_row.get("trace_deleted", false)):
			# Older imports could reinsert chunks for a locally deleted lap.
			return chunks.filter(func(meta: Dictionary) -> bool:
				var lap: Dictionary = _laps.get(str(meta.get("lap_id", "")), {})
				return not bool(lap.get("trace_deleted", false)))
	return chunks

func events_of_recording_view(recording_id: String) -> Array:
	_ensure()
	return _events_by_rec.get(recording_id, []) as Array

func laps() -> Array:
	_ensure()
	var out: Array = []
	for row in _laps.values():
		out.append((row as Dictionary).duplicate(true))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if int(a.get("lap_start_us", 0)) != int(b.get("lap_start_us", 0)):
			return int(a.get("lap_start_us", 0)) < int(b.get("lap_start_us", 0))
		return str(a.get("lap_id", "")) < str(b.get("lap_id", "")))
	return out

func lap(id: String) -> Dictionary:
	_ensure()
	if _laps.has(id):
		return (_laps[id] as Dictionary).duplicate(true)
	var db: Variant = _open_db(false)
	if db == null:
		return {}
	var rows := _select(db, "SELECT * FROM laps WHERE lap_id=?;", [id])
	_close_db(db)
	if rows.is_empty():
		return {}
	return _row_to_lap(rows[0])

func laps_of_recording(recording_id: String) -> Array:
	_ensure()
	var out: Array = []
	for row in _laps_by_rec.get(recording_id, []):
		out.append((row as Dictionary).duplicate(true))
	return out

func chunks_of_recording(recording_id: String) -> Array:
	_ensure()
	var out: Array = []
	for row in _chunks_by_rec.get(recording_id, []):
		out.append((row as Dictionary).duplicate(true))
	return out

func chunk_bytes(recording_id: String, chunk_no: int) -> PackedByteArray:
	_ensure()
	var db: Variant = _bulk_read_db
	var owned := false
	if db == null:
		db = _open_db(false)
		owned = true
	if db == null:
		return PackedByteArray()
	var ok: bool = db.query_with_bindings(
		"SELECT data FROM chunks WHERE recording_id=? AND chunk_no=?;",
		[recording_id, chunk_no])
	var out := PackedByteArray()
	if ok and not db.query_result.is_empty():
		var data: Variant = db.query_result[0]["data"]
		if data is PackedByteArray:
			out = data
	elif not ok:
		last_error = str(db.error_message)
	if owned:
		_close_db(db)
	return out

## All chunk blobs of one recording in chunk_no order, keyed by chunk_no.
## Uses the shared bulk-read connection when active, so lap-rank workers can
## fetch a whole lap's blocks with one query instead of one query per block.
func chunk_blobs_map(recording_id: String) -> Dictionary:
	_ensure()
	var db: Variant = _bulk_read_db
	var owned := false
	if db == null:
		db = _open_db(false)
		owned = true
	if db == null:
		return {}
	var ok: bool = db.query_with_bindings(
		"SELECT chunk_no, data FROM chunks WHERE recording_id=? ORDER BY chunk_no;",
		[recording_id])
	var out := {}
	if ok:
		for row: Dictionary in db.query_result:
			var data: Variant = row["data"]
			if data is PackedByteArray:
				out[int(row["chunk_no"])] = data
	elif str(last_error).is_empty():
		last_error = str(db.error_message)
	if owned:
		_close_db(db)
	return out

## Query/playback batches may read many blocks. Hold one query-only connection
## for the duration instead of opening SQLite once per block.
func begin_bulk_read() -> void:
	_ensure()
	_bulk_read_depth += 1
	if _bulk_read_depth == 1 and _bulk_read_db == null:
		_bulk_read_db = _open_db(false)

func end_bulk_read() -> void:
	if _bulk_read_depth <= 0:
		return
	_bulk_read_depth -= 1
	if _bulk_read_depth == 0 and _bulk_read_db != null:
		_close_db(_bulk_read_db)
		_bulk_read_db = null

func chunk_bytes_by_meta(meta: Dictionary) -> PackedByteArray:
	return chunk_bytes(str(meta.get("recording_id", "")), int(meta.get("chunk_no", 0)))

## Kept for API compatibility. SQLite stores whole blocks, not file offsets.
func slice_bytes(_recording_id: String, _offset: int, _length: int) -> PackedByteArray:
	return PackedByteArray()

func events_of_recording(recording_id: String) -> Array:
	_ensure()
	var out: Array = []
	for row in _events_by_rec.get(recording_id, []):
		out.append((row as Dictionary).duplicate(true))
	return out

func recordings_for_race(race_id: String) -> Array:
	var out: Array = []
	if race_id.is_empty():
		return out
	for rec in recordings():
		if str(rec.get("race_id", "")) == race_id:
			out.append(rec)
	return out

func practice_group(practice_id: String) -> Array:
	var out: Array = []
	if practice_id.is_empty():
		return out
	for rec in recordings():
		if str(rec.get("practice_id", "")) == practice_id:
			out.append(rec)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		return int(a.get("first_lap_number", 0)) < int(b.get("first_lap_number", 0)))
	return out

# ---- display names -----------------------------------------------------------

## Player-saved name for a lap/recording result. A lap's own name wins; then
## its parent recording's name; empty means callers use lap position fallback.
func saved_lap_name(lap: Dictionary) -> String:
	if lap.is_empty():
		return ""
	var own := str(lap.get("name_local", "")).strip_edges()
	if not own.is_empty():
		return own
	var rec_id := str(lap.get("recording_id", ""))
	if rec_id.is_empty():
		return ""
	return str(recording(rec_id).get("name_local", "")).strip_edges()

## Display title for a lap row / preview option. The lap name wins, then a
## named parent recording (with lap position kept), then "第 N 圈".
func lap_title(lap: Dictionary) -> String:
	if lap.is_empty():
		return ""
	var lap_no := int(lap.get("lap_number", 0)) + 1
	var own := str(lap.get("name_local", "")).strip_edges()
	if not own.is_empty():
		return own
	var rec_name := saved_lap_name(lap)
	if not rec_name.is_empty():
		return "%s · 第 %d 圈" % [rec_name, lap_no]
	return "第 %d 圈" % lap_no

## Saved display name for a segment passage (empty when nothing was named).
## Cross-lap passages join the named side and the fallback side with "→".
func passage_display_name(passage: Dictionary) -> String:
	var lap_ids: Array = passage.get("lap_ids", [])
	var lap_numbers: Array = passage.get("lap_numbers", [])
	var pieces: Array = []
	var has_saved := false
	for i in lap_ids.size():
		var lap := lap(str(lap_ids[i]))
		var custom := saved_lap_name(lap) if not lap.is_empty() else ""
		var lap_no := 0
		if i < lap_numbers.size():
			lap_no = int(lap_numbers[i]) + 1
		elif not lap.is_empty():
			lap_no = int(lap.get("lap_number", 0)) + 1
		var piece := custom
		if piece.is_empty():
			piece = "第%d圈" % lap_no if lap_no > 0 else "通过"
		else:
			has_saved = true
		if pieces.is_empty() or str(pieces.back()) != piece:
			pieces.append(piece)
	if has_saved:
		return " → ".join(pieces)
	if lap_ids.is_empty():
		var rec_ids: Array = passage.get("recording_ids", [])
		if not rec_ids.is_empty():
			return str(recording(str(rec_ids[0])).get("name_local", "")).strip_edges()
	return ""

## Recording title with fallback for callers that already have a default.
func recording_title(rec: Dictionary, fallback: String) -> String:
	var saved := str(rec.get("name_local", "")).strip_edges()
	return saved if not saved.is_empty() else fallback

func segments() -> Array:
	_ensure()
	var out: Array = []
	for seg in _segments.values():
		out.append((seg as Dictionary).duplicate(true))
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool:
		if str(a.get("name", "")) != str(b.get("name", "")):
			return str(a.get("name", "")) < str(b.get("name", ""))
		return str(a.get("segment_id", "")) < str(b.get("segment_id", "")))
	return out

func upsert_segment(seg: Dictionary) -> bool:
	_ensure()
	if _read_only:
		return false
	var db: Variant = _open_db(true)
	if db == null:
		return false
	var ok := _upsert_segment(db, seg.duplicate(true))
	_close_db(db)
	if ok:
		_put_segment(seg.duplicate(true))
	return ok

func delete_segment(segment_id: String) -> bool:
	_ensure()
	if _read_only:
		return false
	var db: Variant = _open_db(true)
	if db == null:
		return false
	var ok := _run(db, "DELETE FROM segments WHERE segment_id=?;", [segment_id])
	_close_db(db)
	if ok:
		_segments.erase(segment_id)
	return ok

# ---- annotations -------------------------------------------------------------

func update_recording_fields(recording_id: String, fields: Dictionary) -> bool:
	_ensure()
	if _read_only:
		return false
	var rec := recording(recording_id)
	if rec.is_empty():
		return false
	rec.merge(fields.duplicate(true), true)
	var db: Variant = _open_db(true)
	if db == null:
		return false
	var ok := _upsert_recording(db, rec)
	_close_db(db)
	if ok:
		_put_recording(rec)
	return ok

func update_lap_fields(lap_id: String, fields: Dictionary) -> bool:
	_ensure()
	if _read_only:
		return false
	var lap := lap(lap_id)
	if lap.is_empty():
		return false
	lap.merge(fields.duplicate(true), true)
	var db: Variant = _open_db(true)
	if db == null:
		return false
	var ok := _upsert_lap(db, lap)
	_close_db(db)
	if ok:
		_put_lap(lap)
	return ok

func set_recording_favorite(recording_id: String, on: bool) -> void:
	update_recording_fields(recording_id, {"favorite": on})

func set_lap_favorite(lap_id: String, on: bool) -> void:
	update_lap_fields(lap_id, {"favorite": on})

# ---- deletion / compaction ---------------------------------------------------

## Plan what a deletion would do. Favorites are skipped unless included.
## Returns {laps:[ids], recordings:[ids], skipped_favorite_laps:[], races:{race_id:true}, bytes:int, blocked_favorite_inside:bool}
func delete_plan(lap_ids: Array, recording_ids: Array, include_favorites: bool) -> Dictionary:
	_ensure()
	var plan := {"laps": [], "recordings": [], "skipped_favorite_laps": [],
		"skipped_favorite_recordings": [], "races": {}, "bytes": 0,
		"blocked_favorite_inside": false}
	var seen_laps := {}
	for lap_id in lap_ids:
		var row := _laps.get(str(lap_id), {}) as Dictionary
		if row.is_empty() or seen_laps.has(lap_id):
			continue
		seen_laps[lap_id] = true
		var rec := _recordings.get(str(row.get("recording_id", "")), {}) as Dictionary
		if not include_favorites and (bool(row.get("favorite", false)) or bool(rec.get("favorite", false))):
			(plan["skipped_favorite_laps"] as Array).append(str(lap_id))
			continue
		(plan["laps"] as Array).append(str(lap_id))
	var seen_recs := {}
	for rec_id in recording_ids:
		var rec := _recordings.get(str(rec_id), {}) as Dictionary
		if rec.is_empty() or seen_recs.has(rec_id):
			continue
		seen_recs[rec_id] = true
		if not include_favorites and bool(rec.get("favorite", false)):
			(plan["skipped_favorite_recordings"] as Array).append(str(rec_id))
			continue
		var favorite_inside := false
		if not include_favorites:
			for row in _laps_by_rec.get(str(rec_id), []):
				if bool((row as Dictionary).get("favorite", false)):
					favorite_inside = true
					break
		if favorite_inside:
			plan["blocked_favorite_inside"] = true
			(plan["skipped_favorite_recordings"] as Array).append(str(rec_id))
			continue
		(plan["recordings"] as Array).append(str(rec_id))
	plan["bytes"] = _plan_bytes(plan)
	var races: Dictionary = plan["races"]
	for lap_id in plan["laps"]:
		var row := _laps.get(str(lap_id), {}) as Dictionary
		var rec := _recordings.get(str(row.get("recording_id", "")), {}) as Dictionary
		var race_id := str(rec.get("race_id", ""))
		if not race_id.is_empty():
			races[race_id] = true
	for rec_id in plan["recordings"]:
		var race_id := str((_recordings.get(str(rec_id), {}) as Dictionary).get("race_id", ""))
		if not race_id.is_empty():
			races[race_id] = true
	return plan

func _plan_bytes(plan: Dictionary) -> int:
	var total := 0
	var counted_recs := {}
	var whole_recs := {}
	for rec_id in plan.get("recordings", []):
		whole_recs[str(rec_id)] = true
	for lap_id in plan.get("laps", []):
		var row := _laps.get(str(lap_id), {}) as Dictionary
		var rec_id := str(row.get("recording_id", ""))
		if whole_recs.has(rec_id):
			continue
		var rec := _recordings.get(rec_id, {}) as Dictionary
		if counted_recs.has(rec_id):
			continue
		if str(rec.get("mode", "")) == "practice_lap":
			counted_recs[rec_id] = true
			for meta in _chunks_by_rec.get(rec_id, []):
				total += int((meta as Dictionary).get("byte_len", 0))
			continue
		for meta in _chunks_by_rec.get(rec_id, []):
			if str((meta as Dictionary).get("lap_id", "")) == str(lap_id):
				total += int((meta as Dictionary).get("byte_len", 0))
	for rec_id in plan.get("recordings", []):
		if counted_recs.has(str(rec_id)):
			continue
		for meta in _chunks_by_rec.get(str(rec_id), []):
			total += int((meta as Dictionary).get("byte_len", 0))
	return total

## Executes a plan from delete_plan. Practice lap delete removes its recording;
## race lap delete removes only that lap's chunks and keeps the official result.
func execute_delete(plan: Dictionary) -> bool:
	_ensure()
	if _read_only:
		return false
	var db: Variant = _open_db(true)
	if db == null:
		return false
	if not _run(db, "BEGIN IMMEDIATE;"):
		_close_db(db)
		return false
	var ok := true
	var gone_recs := {}
	for rec_id in plan.get("recordings", []):
		gone_recs[str(rec_id)] = true
	for lap_id in plan.get("laps", []):
		if not ok:
			break
		var lap_row := lap(str(lap_id))
		if lap_row.is_empty():
			continue
		var rec_id := str(lap_row.get("recording_id", ""))
		if gone_recs.has(rec_id):
			continue
		var rec := _recordings.get(rec_id, {}) as Dictionary
		if str(rec.get("mode", "")) == "practice_lap":
			gone_recs[rec_id] = true
			continue
		lap_row["trace_deleted"] = true
		if not _upsert_lap(db, lap_row) \
				or not _run(db, "DELETE FROM chunk_cells WHERE recording_id=? AND chunk_no IN " +
					"(SELECT chunk_no FROM chunks WHERE recording_id=? AND lap_id=?);",
					[rec_id, rec_id, str(lap_id)]) \
				or not _run(db, "DELETE FROM chunks WHERE recording_id=? AND lap_id=?;",
					[rec_id, str(lap_id)]):
			ok = false
			break
	for rec_id in gone_recs:
		if not ok:
			break
		if not _run(db, "DELETE FROM chunk_cells WHERE recording_id=?;", [rec_id]) \
				or not _run(db, "DELETE FROM recordings WHERE recording_id=?;", [rec_id]):
			ok = false
			break
	if not ok:
		_run(db, "ROLLBACK;")
		_close_db(db)
		return false
	if not _run(db, "COMMIT;"):
		_run(db, "ROLLBACK;")
		_close_db(db)
		return false
	_close_db(db)
	_reset_load()
	_ensure()
	return true

## VACUUM reclaims SQLite file pages; returns bytes removed from the main file.
func compact() -> int:
	_ensure()
	if _read_only:
		return 0
	var before := _file_size(_db_path) + _file_size(_db_path + "-wal")
	var db: Variant = _open_db(true)
	if db == null:
		return 0
	_run(db, "PRAGMA wal_checkpoint(TRUNCATE);")
	_run(db, "VACUUM;")
	_close_db(db)
	var after := _file_size(_db_path) + _file_size(_db_path + "-wal")
	return maxi(0, before - after)

func storage_stats() -> Dictionary:
	_ensure()
	var bytes := _file_size(_db_path) + _file_size(_db_path + "-wal")
	var trajectory := 0
	for meta in _chunks.values():
		trajectory += int((meta as Dictionary).get("byte_len", 0))
	var complete := 0
	for row in _laps.values():
		if str((row as Dictionary).get("status", "")) == "complete" \
				and not bool((row as Dictionary).get("trace_deleted", false)):
			complete += 1
	return {"bytes": bytes, "recordings": _recordings.size(),
		"laps": _laps.size(), "complete_laps": complete,
		"chunks": _chunks.size(), "trajectory_bytes": trajectory,
		"index_bytes": maxi(0, bytes - trajectory)}
