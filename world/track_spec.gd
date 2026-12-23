class_name TrackSpec
extends Resource

const MIN_RACE_LAPS := 1
const MAX_RACE_LAPS := 12

@export var id: String
@export_range(1, 100) var layout_revision := 1
## Opt in when older builds must reject an incompatible layout.
@export var lan_requires_layout_revision := false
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
## A positive reference time in seconds enables the single-player challenge once the targets are present.
@export var challenge_reference_seconds := 0.0
## Each entry is (station, offset to the right) in meters.
@export var challenge_rings := PackedVector2Array()
## Each entry is (station, offset to the right, medal points), in track order.
@export var challenge_medals := PackedVector3Array()

func record_id() -> String:
	return id if layout_revision == 1 else "%s@%d" % [id, layout_revision]


func lan_id() -> String:
	return record_id() if lan_requires_layout_revision else id


func has_challenge() -> bool:
	if course == null or not is_finite(challenge_reference_seconds) or challenge_reference_seconds <= 0.0:
		return false
	if challenge_rings.size() != 4 or challenge_medals.size() != 8:
		return false
	var copper := 0
	var silver := 0
	var gold := 0
	for medal in challenge_medals:
		match medal.z:
			10.0: copper += 1
			20.0: silver += 1
			45.0: gold += 1
	return copper == 3 and silver == 3 and gold == 2
