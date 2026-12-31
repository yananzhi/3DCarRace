class_name CarCatalog
extends RefCounted

const CARS: Array[CarSpec] = [
	preload("res://art/cars/luce_spider/car.tres"),
	preload("res://art/cars/nissan_gtr_nismo/car.tres"),
	preload("res://art/cars/toyota_reiz/car.tres"),
	preload("res://art/cars/toyota_ae86/car.tres"),
	preload("res://art/cars/bastion_apc/car.tres"),
	preload("res://art/cars/lamborghini_countach/car.tres"),
	preload("res://art/cars/porsche_911/car.tres"),
	preload("res://art/cars/yangwang_u9x/car.tres"),
	preload("res://art/cars/ford_mustang_boss_429/car.tres"),
	preload("res://art/cars/tesla_roadster_rocket/car.tres"),
	preload("res://art/cars/lamborghini_huracan/car.tres"),
]
const PAINTS := [
	Color("#c93736"), Color("#3d82dc"), Color("#d49d45"),
	Color("#47ab93"), Color("#a381cb"), Color("#e7e0d6")
]
const FACTORY_PAINT := "factory"
const GARAGE_PAINTS := {
	"factory": {"name": "原厂车漆"},
	"pearl_white": {"name": "珍珠白", "color": Color("#f3f4f0"), "roughness": 0.29, "metallic": 0.24},
	"shock_purple": {"name": "电光紫", "color": Color("#bc3cff"), "roughness": 0.26, "metallic": 0.29},
	"electric_cyan": {"name": "荧光青", "color": Color("#20dfd7"), "roughness": 0.24, "metallic": 0.28},
	"sunburst_orange": {"name": "烈焰橙", "color": Color("#ff7439"), "roughness": 0.27, "metallic": 0.28},
	"coral_red": {"name": "珊瑚红", "color": Color("#ef365c"), "roughness": 0.28, "metallic": 0.26},
	"matte_black": {"name": "哑光黑", "color": Color("#24272e"), "roughness": 0.91, "metallic": 0.04},
	"matte_silver": {"name": "哑光雾银", "color": Color("#9faebc"), "roughness": 0.85, "metallic": 0.08},
}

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

static func has_paint(id: String) -> bool:
	return GARAGE_PAINTS.has(id)

static func paint_color(car: CarSpec, id: String) -> Color:
	var finish: Dictionary = GARAGE_PAINTS.get(id, {})
	return finish.get("color", car.default_paint)

static func apply_paint_finish(paint: StandardMaterial3D, source: StandardMaterial3D,
		color: Color, finish: Dictionary) -> void:
	paint.albedo_color = color
	paint.roughness = finish.get("roughness", source.roughness)
	paint.metallic = finish.get("metallic", source.metallic)
	paint.metallic_specular = source.metallic_specular
	paint.clearcoat_enabled = source.clearcoat_enabled
	paint.clearcoat = source.clearcoat
	paint.clearcoat_roughness = source.clearcoat_roughness
	if finish.has("roughness"):
		var matte := paint.roughness > 0.7
		paint.metallic_specular = 0.22 if matte else 0.5
		paint.clearcoat_enabled = not matte
		paint.clearcoat = 0.0 if matte else 0.36
		paint.clearcoat_roughness = 0.22

static func race_paints(entries: Dictionary) -> Dictionary:
	var ordered := entries.keys()
	ordered.sort_custom(func(a: int, b: int) -> bool: return entries[a]["slot"] < entries[b]["slot"])
	var result := {}
	var assigned_models := {}
	var used: Array[Color] = []
	for peer: int in ordered:
		if peer < 0:
			continue
		var spec := get_car(entries[peer]["car"])
		var color := paint_color(spec, entries[peer].get("paint", FACTORY_PAINT))
		result[peer] = color
		assigned_models[spec.id] = true
		used.append(color)
	for peer: int in ordered:
		if result.has(peer):
			continue
		var spec := get_car(entries[peer]["car"])
		if not assigned_models.has(spec.id) and not used.has(spec.default_paint):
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
