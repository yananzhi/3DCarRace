class_name DriftDynamics
extends RefCounted

const GRAVITY := 9.81
const CENTER_OF_MASS_HEIGHT := 0.50
const TIRE_SHAPE := 1.40

static func front_travel_angle(axle_distance: float, longitudinal: float, lateral: float, yaw_rate: float) -> float:
	return atan2(lateral + axle_distance * yaw_rate, maxf(longitudinal, 2.0))

# Returns longitudinal and lateral acceleration in the car's frame.
static func acceleration(spec: CarSpec, longitudinal: float, lateral: float, yaw_rate: float,
		steering: float, drive_acceleration: float, rear_grip: float) -> Vector2:
	var mass := spec.mass_kg
	var axle_distance := spec.wheelbase * 0.5
	var weight := mass * GRAVITY
	var load_transfer := clampf(mass * CENTER_OF_MASS_HEIGHT * drive_acceleration / spec.wheelbase,
		-weight * 0.32, weight * 0.32)
	var front_load := weight * 0.5 - load_transfer
	var rear_load := weight * 0.5 + load_transfer
	var forward_speed := maxf(longitudinal, 2.0)
	var front_slip := steering - front_travel_angle(axle_distance, longitudinal, lateral, yaw_rate)
	var rear_slip := -atan2(lateral - axle_distance * yaw_rate, forward_speed)
	var friction := clampf(spec.grip * 0.10, 0.80, 1.42)
	var drive_force := mass * drive_acceleration
	var front_share := 0.68 if drive_acceleration < 0.0 else 0.42
	var front := _tire_force(front_load, friction, drive_force * front_share, front_slip)
	var rear := _tire_force(rear_load, friction * rear_grip, drive_force * (1.0 - front_share), rear_slip)
	var forward_force := front.x * cos(steering) - front.y * sin(steering) + rear.x
	var front_lateral := front.y * cos(steering) + front.x * sin(steering)
	return Vector2(forward_force / mass, (front_lateral + rear.y) / mass)

static func _tire_force(normal_load: float, friction: float, requested_drive: float, slip: float) -> Vector2:
	var capacity := normal_load * friction
	var drive := clampf(requested_drive, -capacity, capacity)
	var side_capacity := sqrt(maxf(0.0, capacity * capacity - drive * drive))
	var inner_slip := 10.8 * normal_load * slip / (capacity * TIRE_SHAPE)
	var lateral := side_capacity * sin(TIRE_SHAPE * atan(inner_slip))
	return Vector2(drive, lateral)
