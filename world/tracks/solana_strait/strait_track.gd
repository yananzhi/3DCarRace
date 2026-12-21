extends RaceTrack

const Scenery := preload("res://world/tracks/solana_strait/strait_scenery.gd")
const Layout := preload("res://world/tracks/solana_strait/strait_layout.gd")

var portals: Vector2
var outbound: Vector2
var inbound: Vector2
var island: Vector2


func _init() -> void:
	_bake_centerline(Layout.knots())
	portals = Vector2(project(Layout.TUNNEL_ENTRY).x, project(Layout.TUNNEL_EXIT).x)
	outbound = Vector2(project(Layout.on_bridge(0, Layout.LANE_OFFSET)).x,
		project(Layout.on_bridge(Layout.SPAN, Layout.LANE_OFFSET)).x)
	inbound = Vector2(project(Layout.on_bridge(Layout.SPAN, -Layout.LANE_OFFSET)).x,
		project(Layout.on_bridge(0, -Layout.LANE_OFFSET)).x)
	island = Vector2(outbound.y, inbound.x)
	# The tunnel begins only 88 m beyond the starting gantry.
	flight_zones = [Vector2(portals.y + 15, length - 20)]
	flight_ceiling = 8.0
	flight_seconds = 10.0
	for leg: Vector2 in [Vector2(0, outbound.x), outbound, island, inbound, Vector2(inbound.y, length)]:
		var divisions := ceili((leg.y - leg.x) / 300.0)
		for i in range(1, divisions + 1):
			var gate := lerpf(leg.x, leg.y, float(i) / divisions)
			if gate < length - 1.0:
				checkpoints.append(gate)


func half_width_at(distance: float) -> float:
	return lerpf(Layout.ROAD_HALF, Layout.ISLAND_HALF, Layout.rim_weight(fposmod(distance, length), island))


func shoulder_width_at(distance: float) -> float:
	return lerpf(Layout.SHOULDER, Layout.ISLAND_SHOULDER, Layout.rim_weight(fposmod(distance, length), island))


func _build_visuals(quality: int) -> void:
	Scenery.new().build(self, quality, portals, outbound, inbound)
