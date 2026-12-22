extends SceneTree
## Stage 0 verification for the SQLite store.
## Run with: Godot --headless --path . --script res://tools/verify_sqlite.gd
## Checks WAL, foreign keys, synchronous=FULL, one-transaction batches, random
## block reads, a separate writer thread with concurrent reads, restart,
## unsupported-schema preservation and pre-migration backup.

var _failures := 0
var _root := "user://verify_sqlite_scratch"
var _worker_result := false
var _reader_result := true

func _expect(ok: bool, reason: String) -> void:
	if not ok:
		_failures += 1
		push_error("SQLITE CHECK FAILED: " + reason)

func _initialize() -> void:
	_expect(ClassDB.class_exists("SQLite"), "godot-sqlite GDExtension loads")
	if not ClassDB.class_exists("SQLite"):
		_finish()
		return
	_wipe_dir(_root)
	_schema_and_roundtrip()
	_transaction_rollback()
	_threads_and_restart()
	_unsupported_schema()
	_migration_backup()
	_finish()

func _finish() -> void:
	print("SQLITE checks: %d failure(s)" % _failures)
	quit(1 if _failures else 0)

func _wipe_dir(path: String) -> void:
	DirAccess.make_dir_recursive_absolute(path)
	var dir := DirAccess.open(path)
	if dir:
		dir.list_dir_begin()
		var name := dir.get_next()
		while name != "":
			var full := path + "/" + name
			if dir.current_is_dir():
				_wipe_dir(full)
				DirAccess.remove_absolute(ProjectSettings.globalize_path(full))
			else:
				DirAccess.remove_absolute(ProjectSettings.globalize_path(full))
			name = dir.get_next()
		dir.list_dir_end()

func _new_store(path: String) -> ReplayStore:
	var store := ReplayStore.new()
	store.set_root_for_test(path)
	return store

func _frame(tick: int, pos: Vector3) -> Dictionary:
	return {"tick": tick, "pos": pos, "quat": Quaternion.IDENTITY,
		"vel": Vector3(20, 0, 0), "prog_cm": tick * 100, "steer": 0.0,
		"thr": 1.0, "brk": 0.0, "status": 0, "rpm": 3000, "appear": 1}

func _batch(rec_id: String, first_tick := 0, chunk_count := 1) -> Dictionary:
	var frames: Array = []
	for i in 120:
		frames.append(_frame(first_tick + i, Vector3(float(i) * 0.3, 0, 0)))
	var bytes := ReplayChunkCodec.encode(frames)
	var meta := {"recording_id": rec_id, "chunk_no": 0, "first_tick": first_tick,
		"frame_count": 120, "t0_us": ReplayChunkCodec.tick_to_us(first_tick),
		"t1_us": ReplayChunkCodec.tick_to_us(first_tick + 119),
		"lap_id": "", "gap_reason": "", "gap_before": false,
		"bbox_min": [0, 0, 0], "bbox_max": [36, 0, 0],
		"prog_min_cm": 0, "prog_max_cm": 11900, "crc": 0}
	var rec := {"recording_id": rec_id, "mode": "practice_lap",
		"practice_id": "practice_sqlite", "race_id": "", "time_base": "local",
		"participant_slot": 0, "driver_name": "我", "driver_is_local": true,
		"origin": "local", "source_recording_id": "", "track_id": "harbor_city",
		"layout_revision": 1, "track_length_m": 1620.0,
		"start_position": [0, 0, 0], "route_polyline": [[0, 0], [10, 0]],
		"car_id": "luce_spider", "car_perf_revision": 1, "sim_revision": 1,
		"rules": {"laps": 1}, "paint_id": "factory", "recorded_at_ms": 1000,
		"status": "open", "first_tick": first_tick, "last_tick": first_tick + 119,
		"first_lap_number": 0, "lap_count_planned": 1, "favorite": false,
		"name_local": "", "note_local": "", "content_rev": 0}
	var chunks: Array = []
	if chunk_count > 0:
		chunks.append({"meta": meta, "bytes": bytes})
	return {"recording": rec, "laps": [], "chunks": chunks, "events": []}

func _raw(path: String, read_only := false) -> Variant:
	var db: Variant = ClassDB.instantiate("SQLite")
	db.path = path
	db.verbosity_level = 0
	db.foreign_keys = true
	if not db.open_db():
		return null
	if read_only:
		db.query("PRAGMA query_only=ON;")
	return db

func _schema_and_roundtrip() -> void:
	var store := _new_store(_root)
	_expect(store.commit_batch(_batch("rec_sqlite_1")), "first batch commits")
	var db: Variant = _raw(_root + "/records.sqlite3", true)
	_expect(db != null, "raw SQLite connection opens the store")
	if db != null:
		db.query("PRAGMA journal_mode;")
		_expect(str(db.query_result[0]["journal_mode"]).to_lower() == "wal", "journal_mode is WAL")
		db.query("PRAGMA foreign_keys;")
		_expect(int(db.query_result[0]["foreign_keys"]) == 1, "foreign_keys is ON")
		db.query("PRAGMA synchronous;")
		_expect(int(db.query_result[0]["synchronous"]) == 2, "synchronous is FULL")
		db.query("PRAGMA user_version;")
		_expect(int(db.query_result[0]["user_version"]) == ReplayStore.SCHEMA, "schema version stored")
		db.query("SELECT name FROM sqlite_master WHERE type='table';")
		var tables := {}
		for row in db.query_result:
			tables[str(row["name"])] = true
		for required in ["recordings", "laps", "chunks", "events", "segments", "layouts", "chunk_cells"]:
			_expect(tables.has(required), "table exists: " + required)
		db.query("SELECT count(*) AS n FROM layouts;")
		_expect(int(db.query_result[0]["n"]) == 1, "layout summary stored")
		db.query("SELECT count(*) AS n FROM chunk_cells;")
		_expect(int(db.query_result[0]["n"]) >= 1, "spatial grid cells indexed")
		db.close_db()
	_expect(store.recordings().size() == 1, "recording listed after commit")
	var meta := store.chunks_of_recording("rec_sqlite_1")
	_expect(meta.size() == 1, "chunk listed after commit")
	if meta.size() == 1:
		var bytes := store.chunk_bytes("rec_sqlite_1", 0)
		_expect(not bytes.is_empty(), "random read returns the BLOB")
		_expect(ReplayChunkCodec.decode(bytes).get("ok", false), "stored BLOB decodes")
	_expect(store.chunk_bytes("rec_sqlite_1", 99).is_empty(), "missing chunk reads empty")
	# Compact (VACUUM) keeps data readable.
	var before: int = int(store.storage_stats()["bytes"])
	store.compact()
	_expect(store.recordings().size() == 1 and not store.chunk_bytes("rec_sqlite_1", 0).is_empty(),
		"data survives compact/VACUUM")
	_expect(int(store.storage_stats()["bytes"]) >= 0, "storage stats available")
	_expect(int(before) >= 0, "storage bytes available")

func _transaction_rollback() -> void:
	var store := _new_store(_root)
	# Unknown recording makes the chunk FK fail; the whole batch must roll back.
	var bad := _batch("rec_missing_parent", 0, 1)
	bad["recording"] = {}
	_expect(not store.commit_batch(bad), "bad batch is rejected")
	var raw: Variant = _raw(_root + "/records.sqlite3", true)
	if raw != null:
		raw.query_with_bindings("SELECT count(*) AS n FROM chunks WHERE recording_id=?;", ["rec_missing_parent"])
		_expect(int(raw.query_result[0]["n"]) == 0, "rejected batch left no chunk rows")
		raw.close_db()

func _worker_write() -> bool:
	var store := _new_store(_root)
	for i in 8:
		if not store.commit_batch(_batch("rec_thread_%d" % i, i * 1000)):
			return false
		OS.delay_msec(5)
	return true

func _threads_and_restart() -> void:
	# A separate writer thread commits while this thread reads with its own
	# query-only connection (the WAL contract used by segment query shards).
	var reader: Variant = _raw(_root + "/records.sqlite3", true)
	var thread := Thread.new()
	thread.start(_worker_write)
	var reads := 0
	var max_seen := 0
	if reader != null:
		for _i in 60:
			if reader.query("SELECT count(*) AS n FROM recordings;"):
				max_seen = maxi(max_seen, int(reader.query_result[0]["n"]))
				reads += 1
			OS.delay_msec(2)
		reader.close_db()
	_worker_result = bool(thread.wait_to_finish())
	_expect(_worker_result, "writer thread committed its batches")
	_expect(reads > 0, "concurrent reader completed queries")
	_expect(max_seen >= 1, "concurrent reader saw committed rows")
	var fresh := _new_store(_root)
	_expect(fresh.recordings().size() >= 9, "restart sees thread-committed recordings")
	var got := 0
	for i in 8:
		if not fresh.chunk_bytes("rec_thread_%d" % i, 0).is_empty():
			got += 1
	_expect(got == 8, "restart reads all thread-written blocks")

func _unsupported_schema() -> void:
	var path := "user://verify_sqlite_unsupported"
	_wipe_dir(path)
	var db: Variant = _raw(path + "/records.sqlite3", false)
	if db == null:
		_expect(false, "could create unsupported-schema fixture")
		return
	db.query("PRAGMA user_version=99;")
	db.query("CREATE TABLE future_only (id INTEGER);")
	db.close_db()
	var store := _new_store(path)
	_expect(not store.schema_supported(), "future schema is rejected")
	_expect(not store.schema_error().is_empty(), "future schema explains itself")
	_expect(store.recordings().is_empty(), "future schema is not read as empty records")
	_expect(FileAccess.file_exists(path + "/records.sqlite3"), "future schema file is preserved")
	var raw: Variant = _raw(path + "/records.sqlite3", true)
	if raw != null:
		raw.query("PRAGMA user_version;")
		_expect(int(raw.query_result[0]["user_version"]) == 99, "future schema version untouched")
		raw.close_db()

func _migration_backup() -> void:
	var path := "user://verify_sqlite_migration"
	_wipe_dir(path)
	var db: Variant = _raw(path + "/records.sqlite3", false)
	if db == null:
		_expect(false, "could create migration fixture")
		return
	db.query("CREATE TABLE legacy_note (id INTEGER);")
	db.query("INSERT INTO legacy_note VALUES (7);")
	db.query("PRAGMA user_version=0;")
	db.close_db()
	var store := _new_store(path)
	_expect(store.schema_supported(), "legacy v0 database migrates")
	_expect(FileAccess.file_exists(path + "/records.sqlite3.v0.bak"), "pre-migration backup exists")
	var raw: Variant = _raw(path + "/records.sqlite3", true)
	if raw != null:
		raw.query("PRAGMA user_version;")
		_expect(int(raw.query_result[0]["user_version"]) == ReplayStore.SCHEMA, "migrated schema version")
		raw.query("SELECT count(*) AS n FROM legacy_note;")
		_expect(int(raw.query_result[0]["n"]) == 1, "legacy table preserved")
		raw.close_db()
