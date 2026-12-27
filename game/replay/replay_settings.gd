class_name ReplaySettings
extends RefCounted
## Driving-analysis preferences persisted beside the store (spec §2): batch
## commit interval (2-30 s, applies from the next recording) and pending
## buffer cap. The shadow selection lives here too, independent of recording.

const PATH := "user://driving/settings.json"

var commit_interval_s := 10.0
var buffer_cap_bytes := 1024 * 1024
var shadow_lap_id := ""
var replay_music_enabled := true
var practice_countdown_s := 3.0

func load_local() -> void:
	var file := FileAccess.open(PATH, FileAccess.READ)
	if not file:
		return
	var parsed: Variant = JSON.parse_string(file.get_as_text())
	file.close()
	if parsed is Dictionary:
		commit_interval_s = clampf(float(parsed.get("commit_interval_s", commit_interval_s)), 2.0, 30.0)
		buffer_cap_bytes = clampi(int(parsed.get("buffer_cap_bytes", buffer_cap_bytes)), 65536, 16 * 1024 * 1024)
		shadow_lap_id = str(parsed.get("shadow_lap_id", ""))
		replay_music_enabled = bool(parsed.get("replay_music_enabled", replay_music_enabled))
		practice_countdown_s = clampf(roundf(float(parsed.get("practice_countdown_s", practice_countdown_s))), 0.0, 30.0)

func save_local() -> void:
	DirAccess.make_dir_recursive_absolute("user://driving")
	var file := FileAccess.open(PATH, FileAccess.WRITE)
	if not file:
		return
	file.store_string(JSON.stringify({
		"commit_interval_s": commit_interval_s,
		"buffer_cap_bytes": buffer_cap_bytes,
		"shadow_lap_id": shadow_lap_id,
		"replay_music_enabled": replay_music_enabled,
		"practice_countdown_s": practice_countdown_s,
	}))
	file.close()
