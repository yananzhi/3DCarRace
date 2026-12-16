class_name PromoRoster
extends RefCounted
## Fixed grids used by the promotional simulation and replay.
## Peer 1 is the locally driven hero car; negative peers are AI.

const SUNSET := {
	1: {"slot": 0, "name": "LUCE", "car": "luce_spider", "paint": "factory", "difficulty": 3},
	-1: {"slot": 1, "name": "COUNTACH", "car": "lamborghini_countach", "paint": "sunburst_orange", "difficulty": 3},
	-2: {"slot": 2, "name": "911", "car": "porsche_911", "paint": "pearl_white", "difficulty": 3},
	-3: {"slot": 3, "name": "GT-R", "car": "nissan_gtr_nismo", "paint": "factory", "difficulty": 3},
	-4: {"slot": 4, "name": "BOSS 429", "car": "ford_mustang_boss_429", "paint": "factory", "difficulty": 3},
	-5: {"slot": 5, "name": "U9X", "car": "yangwang_u9x", "paint": "factory", "difficulty": 3},
}

const COAST := {
	1: {"slot": 0, "name": "911", "car": "porsche_911", "paint": "pearl_white", "difficulty": 3},
	-1: {"slot": 1, "name": "COUNTACH", "car": "lamborghini_countach", "paint": "sunburst_orange", "difficulty": 3},
	-2: {"slot": 2, "name": "LUCE", "car": "luce_spider", "paint": "factory", "difficulty": 3},
	-3: {"slot": 3, "name": "GT-R", "car": "nissan_gtr_nismo", "paint": "factory", "difficulty": 3},
	-4: {"slot": 4, "name": "BOSS 429", "car": "ford_mustang_boss_429", "paint": "factory", "difficulty": 3},
	-5: {"slot": 5, "name": "U9X", "car": "yangwang_u9x", "paint": "factory", "difficulty": 3},
}

const SHOWCASE := [
	["luce_spider", "factory", 172.0, "LUCE SPIDER", "V8 · 300 KM/H"],
	["lamborghini_countach", "factory", 170.0, "COUNTACH", "V12 · 310 KM/H"],
	["porsche_911", "pearl_white", 172.0, "911", "FLAT-SIX · 306 KM/H"],
	["nissan_gtr_nismo", "factory", 172.0, "GT-R NISMO", "TWIN-TURBO V6 · 300 KM/H"],
	["toyota_ae86", "factory", 170.0, "AE86 TRUENO", "4A-GE · 204 KM/H"],
]


static func grid(key: String) -> Dictionary:
	if key == "coast":
		return COAST.duplicate(true)
	return SUNSET.duplicate(true)


static func peers(entries: Dictionary) -> Array:
	var ordered := entries.keys()
	ordered.sort_custom(func(a: int, b: int) -> bool:
		return int(entries[a]["slot"]) < int(entries[b]["slot"]))
	return ordered
