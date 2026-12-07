class_name CarCatalog
extends RefCounted

const CARS: Array[CarSpec] = [
	preload("res://art/cars/luce_spider.tres"),
	preload("res://art/cars/nissan_gtr_nismo/car.tres"),
]
const PAINTS := [
	Color("#c93736"), Color("#3d82dc"), Color("#d49d45"),
	Color("#47ab93"), Color("#a381cb"), Color("#e7e0d6")
]

static func get_car(id: String) -> CarSpec:
	for car in CARS:
		if car.id == id:
			return car
	return CARS[0]

static func has_car(id: String) -> bool:
	for car in CARS:
		if car.id == id:
			return true
	return false

static func race_paints(entries: Dictionary) -> Dictionary:
	var ordered := entries.keys()
	ordered.sort_custom(func(a: int, b: int) -> bool: return entries[a]["slot"] < entries[b]["slot"])
	var result := {}
	var assigned_models := {}
	var used: Array[Color] = []
	for peer: int in ordered:
		var spec := get_car(entries[peer]["car"])
		if not assigned_models.has(spec.id):
			result[peer] = spec.default_paint
			assigned_models[spec.id] = true
			used.append(spec.default_paint)
	var palette_index := 0
	for peer: int in ordered:
		if result.has(peer):
			continue
		while palette_index < PAINTS.size() and used.has(PAINTS[palette_index]):
			palette_index += 1
		result[peer] = PAINTS[palette_index % PAINTS.size()]
		palette_index += 1
	return result
