class_name CarCatalog
extends RefCounted

const CARS: Array[CarSpec] = [preload("res://art/cars/luce_spider.tres")]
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

static func paint(slot: int) -> Color:
	return PAINTS[posmod(slot, PAINTS.size())]
