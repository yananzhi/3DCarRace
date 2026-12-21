class_name TrackSpec
extends Resource

const MIN_RACE_LAPS := 1
const MAX_RACE_LAPS := 12

@export var id: String
@export_range(1, 100) var layout_revision := 1
@export var display_name: String
@export var description: String
@export var course: PackedScene
@export var preview: Texture2D
@export var music: AudioStreamOggVorbis
@export var night_lighting := false
@export var free_flight := false
@export_range(MIN_RACE_LAPS, MAX_RACE_LAPS) var race_laps := 3
## Each entry gives the distance along the track and lateral offset, in meters.
@export var nitro_pickups := PackedVector2Array()
## Extra places to draw during graphics warmup, measured in meters from the starting line.
@export var graphics_warmup_stations := PackedFloat32Array()

func record_id() -> String:
	return id if layout_revision == 1 else "%s@%d" % [id, layout_revision]
