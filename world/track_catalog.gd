class_name TrackCatalog
extends RefCounted

const DEFAULT_ID := "twilight_ridge"
const TRACKS: Array[TrackSpec] = [
	preload("res://world/tracks/twilight_ridge/track.tres"),
	preload("res://world/tracks/harbor_city/track.tres"),
	preload("res://world/tracks/moonlit_pass/track.tres"),
	preload("res://world/tracks/solana_strait/track.tres"),
	preload("res://world/tracks/dawn_coast/track.tres"),
	preload("res://world/tracks/cloud_isles/track.tres"),
	preload("res://world/tracks/red_salt_basin/track.tres"),
	preload("res://world/tracks/stonegate_canyon/track.tres"),
	preload("res://world/tracks/ochre_wind_ridge/track.tres"),
	preload("res://world/tracks/iron_sand_quarry/track.tres"),
	preload("res://world/tracks/mara_savanna/track.tres"),
	preload("res://world/tracks/alpine_serpent/track.tres"),
	preload("res://world/tracks/karst_viaduct/track.tres"),
]

static func find_track(id: String) -> TrackSpec:
	for track in TRACKS:
		if track.id == id:
			return track
	return null

static func find_lan_track(id: String) -> TrackSpec:
	for track in TRACKS:
		if track.lan_id() == id:
			return track
	return null

static func get_track(id: String) -> TrackSpec:
	var track := find_track(id)
	return track if track else TRACKS[0]
