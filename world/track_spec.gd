class_name TrackSpec
extends Resource

@export var id: String
@export var display_name: String
@export var description: String
@export var course: PackedScene
@export var preview: Texture2D
@export var music: AudioStreamOggVorbis
@export var night_lighting := false
@export_range(1, 12) var race_laps := 3
## Each entry gives the distance along the track and lateral offset, in meters.
@export var nitro_pickups := PackedVector2Array()
## Extra places to draw during graphics warmup, measured in meters from the starting line.
@export var graphics_warmup_stations := PackedFloat32Array()
