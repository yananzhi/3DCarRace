extends RefCounted
## Flight facilities follow the same planes, widths and heights as the route checks.
const MeshKit := preload("res://world/tracks/solana_strait/strait_mesh.gd")
const AirRoute := preload("res://world/tracks/cloud_isles/air_route.gd")
const DISPLAY := preload("res://art/fonts/BarlowCondensed-BoldItalic.ttf")
const BODY := preload("res://art/fonts/InterfaceSC.ttf")
const NAVY := Color("#11263f")
const BLACK := Color("#0c1828")
const IVORY := Color("#f4f0d8")
const METAL := Color("#7b96a3")
const CYAN := Color("#32e4ff")
const TEAL := Color("#22f4b7")
const AMBER := Color("#ffbb3f")
const CORAL := Color("#ec5034")
const UP := Vector3.UP

var _mesh: MeshKit
var _detail: bool


func build(track: RaceTrack, quality: int) -> void:
	_mesh = MeshKit.new(track)
	_detail = quality > 0
	for route: AirRoute in track.air_routes:
		_thresholds(route)
		for i in route.gates.size():
			if route.kind == 1 and i == 1:
				_stone_pass(route, i)
			else:
				_air_gate(route, i)
		if route.kind == 2:
			_platform(route)
	_mesh.flush()


func _label(caption: String, at: Vector3, frame: Basis, height: float, ink: Color,
		chinese := false, reach := 420.0) -> void:
	var face := Label3D.new()
	face.text = caption
	face.font = BODY if chinese else DISPLAY
	face.font_size = 64
	face.pixel_size = height / 64.0
	face.modulate = ink
	face.outline_size = 0
	face.double_sided = false
	face.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	face.visibility_range_end = reach
	face.transform = Transform3D(frame, at)
	_mesh.track.add_child(face)


func _board(route: AirRoute) -> void:
	var s := route.entry - 110.0
	var pos := _mesh.point(s, 16.65, 4.44)
	var frame := _mesh.frame(s).rotated(UP, -0.145)
	for side: float in [-1, 1]:
		var foot := pos + frame.x * side * 4.24
		_mesh.box(foot - UP * 3.86, Vector3(0.57, 4.35, 0.53), METAL, frame, "metal")
		_mesh.box(foot - UP * 2.7, Vector3(0.72, 0.21, 0.7), AMBER, frame, "lamp")
	_mesh.box(pos, Vector3(12.4, 5.16, 0.42), IVORY, frame, "metal")
	_mesh.box(pos + frame.z * 0.21, Vector3(12.14, 4.91, 0.13), BLACK, frame, "lamp")
	_mesh.box(pos + frame * Vector3(-4.23, 0, 0.284), Vector3(3.4, 4.61, 0.07), CYAN, frame, "lamp")
	_mesh.box(pos + frame * Vector3(1.8, 0, 0.293), Vector3(7.73, 0.07, 0.05), METAL, frame, "lamp")
	_label("0%d" % (route.kind+1), pos + frame * Vector3(-4.23, 0.35, 0.36), frame, 2.92, NAVY)
	_label("110 m", pos + frame * Vector3(-4.23, -1.55, 0.36), frame, 1.18, NAVY)
	_label(route.title, pos + frame * Vector3(1.8, 1.15, 0.36), frame, 1.49, IVORY, true)
	_label("180 km/h", pos + frame * Vector3(-0.23, -1.19, 0.36), frame, 1.04, CYAN)
	_label("AIR  %d%%" % route.recommended, pos + frame * Vector3(3.87, -1.19, 0.36), frame, 1.10, AMBER)
	for i in 3:
		_mesh.box(pos + frame * Vector3((i-1)*3.9, 2.65, 0), Vector3(1.48, 0.14, 0.33), CYAN, frame, "lamp")


func _chevron(station: float, color: Color) -> void:
	for side: float in [-1, 1]:
		var a := _mesh.point(station, side * 2.87, 0.057)
		var b := _mesh.point(station+2.9, side * 0.15, 0.057)
		var offset := _mesh.track.forward_at(station) * 1.05
		_mesh.quad("lamp", a, b, b+offset, a+offset, color)


func _thresholds(route: AirRoute) -> void:
	_board(route)
	# The approach lights tighten towards the launch threshold. Green always
	# identifies the landing end, both on the carrier and on the main road.
	for side: float in [-1, 1]:
		for i in 31:
			var s := route.entry - 270.0 + 10.0 * i
			_mesh.box(_mesh.point(s, 7.47*side, 0.058), Vector3(0.26,0.036,6.6), CYAN, _mesh.frame(s), "lamp")
			_mesh.box(_mesh.point(s, 8.74*side, 0.14), Vector3(0.55,0.28,1.02), NAVY, _mesh.frame(s), "metal")
			_mesh.box(_mesh.point(s, 8.74*side, 0.31), Vector3(0.46,0.13,0.85), CYAN, _mesh.frame(s), "lamp")
		for i in 18:
			var s := route.exit_s - 58.0 + i * 7.5
			_mesh.box(_mesh.point(s, side * 7.4, 0.064), Vector3(0.41,0.033,4.8), TEAL, _mesh.frame(s), "lamp")
		for k in 6:
			for end in [route.entry,route.exit_s]:
				var s: float = end + 4.5
				_mesh.box(_mesh.point(s,side*(1.12+k*1.03),0.062), Vector3(0.53,0.04,9.0),
					CYAN if end == route.entry else TEAL, _mesh.frame(s), "lamp")
	for d in [230, 186, 146, 110, 80, 57, 40, 28, 18, 10]:
		_chevron(route.entry - d, CYAN)
	for d in [-33, -18, 19, 34, 49]:
		_chevron(route.exit_s + d, TEAL)


func _air_gate(route: AirRoute, index: int) -> void:
	var pivot := route.gates[index]
	var half_w := route.gwidth[index] * 0.5
	var half_h := route.gheight[index] * 0.5
	var frame := Basis.looking_at(route.axis)
	var next_land := index == route.gates.size()-1 or (route.kind == 2 and index == 0)
	var color := TEAL if next_land else CYAN
	var code := "0%d   /   0%d" % [route.kind+1,index+1]
	var action := "LAND" if next_land else "AERO"
	if route.kind == 1 and index == 0:
		action = "4.5 m"
		color = AMBER
	for sx: float in [-1,1]:
		for sy: float in [-1,1]:
			# Chamfered outer casings and inset light bars leave the rectangular gate clear.
			var x := frame.x * sx
			var y := UP * sy
			var corner := pivot+x*half_w+y*half_h
			var path := [corner-y*half_h+x*1.3, corner-y*1.4+x*1.3,
				corner+x*1.3-y*0.3, corner+x*0.3+y*1.3,
				corner-x*1.4+y*1.3, corner-x*half_w+y*1.3]
			for k in path.size()-1:
				var a: Vector3 = path[k]
				var b: Vector3 = path[k+1]
				_mesh.beam(a,b,1.31,1.03,NAVY,frame.z)
				_mesh.beam(a+frame.z*.71,b+frame.z*.71,0.13,0.62,color,frame.z,"lamp")
			var wing := corner+x*.99+y*.56
			_mesh.box(wing, Vector3(2.45,2.02,2.55), IVORY, frame, "metal")
			_mesh.box(wing+frame.z*1.32, Vector3(2.14,1.58,.16), NAVY, frame, "metal")
			_mesh.box(wing+frame.z*1.42, Vector3(1.51,.52,.14), color, frame, "lamp")
			for j in 3:
				var tab := corner - y * (2.77+1.62*j) + x*2.37
				_mesh.box(tab,Vector3(1.04,.71,1.39),IVORY,frame,"metal")
				_mesh.box(tab+frame.z*.73,Vector3(1,.38,.12),color,frame,"lamp")
		var vane := pivot + frame.x*sx*(half_w+2.05)
		_mesh.box(vane,Vector3(2.0,6.4,1.8),NAVY,frame,"metal")
		for sign_y: float in [-1,1]:
			_mesh.beam(vane+frame.x*sx*.7+UP*sign_y*2.1+frame.z,
				vane-frame.x*sx*.55+frame.z,.2,.49,color,frame.z,"lamp")
	var panel := pivot + UP*(half_h+2.42) + frame.z*.47
	_mesh.box(panel,Vector3(17.8,4.1,1.34),NAVY,frame,"metal")
	_mesh.box(panel+frame*Vector3(-4.49,0,.79),Vector3(8.34,3.59,.21),color,frame,"lamp")
	_label(code,panel+frame*Vector3(-4.49,0,1.0),frame,2.37,BLACK,false,680)
	_label(action,panel+frame*Vector3(4.16,0,1.0),frame,2.68,IVORY,false,680)


func _rock_patch(a: Vector3, b: Vector3, c: Vector3, d: Vector3, normal: Vector3, seed: float) -> void:
	var shade := 0.5+0.5*sin(seed*12.371)
	var tint := Color("#594b50").lerp(Color("#bc7955"),shade*.57)
	if normal.y > .52 and a.y > 117.0:
		tint = Color("#547456").lerp(Color("#8e9b5b"), shade)
	elif normal.y < -.5:
		tint = Color("#4a454d")
	elif a.y < 22.0:
		tint = Color("#3c4751").lerp(Color("#5a6263"), shade)
	_mesh.quad("stone",a,b,c,d,tint,normal)


func _cliff(foot: Vector3, radius: float, height: float, seed: float) -> void:
	# Columnar stacks with shelves give the arch a distinct, broken silhouette.
	var prev := PackedVector3Array()
	var count := 9 if _detail else 6
	var drift := Vector3(cos(seed),0,sin(seed))*radius*.32
	for step: Vector2 in [Vector2(0,1.18),Vector2(.44,.92),Vector2(.48,.85),
			Vector2(.74,.75),Vector2(.8,.58),Vector2(.96,.48),Vector2(1.0,.39)]:
		var ring := PackedVector3Array()
		for i in count:
			var a := TAU*i/count+seed
			var radial := Vector3(cos(a),0,sin(a))
			var scale := step.y*(1.0+.15*cos(i*52.3+seed))
			var y := step.x*height + radius*.09*sin(i*3.15+seed+step.x*3.7)
			ring.append(foot + radial*radius*scale + drift*step.x + UP*y)
		if not prev.is_empty():
			for i in count:
				var radial := (ring[i]-foot).slide(UP).normalized()
				_rock_patch(ring[i-1],ring[i],prev[i],prev[i-1],radial,seed+i+step.x*1.23)
		prev = ring
	for i in count:
		var crest := foot + UP*(height+radius*.05) + drift
		_mesh.tri("stone",prev[i-1],prev[i],crest,Color("#728254"),UP)


func _stone_pass(route: AirRoute, index: int) -> void:
	# The two halves of the arch join at the crown. The only narrow cross
	# section is the five-metre throat. All wall lighting is outside it.
	var center := route.gates[index]
	var axis := route.axis
	var half_w := route.gwidth[index]*.5
	var half_h := route.gheight[index]*.5
	var frame := Basis.looking_at(axis)
	var stations := [-62.5,-56.0,-48.0,-39.0,-28.0,-18.0,-9.0,-2.5,2.5,9.0,18.0,28.0,39.0,48.0,56.0,62.5]
	for side: float in [-1,1]:
		var right := route.right*side
		for k in (15 if _detail else 8):
			var angle := side*137.82*k + 4.8
			var foot := center+right*(66+18*sin(angle))+axis*(64*cos(angle))
			foot.y = -4.0
			_cliff(foot, 8.0+7.6*absf(sin(angle)), 73.0+47.0*cos(angle*2.2), angle)
		for k in 5:
			var foot := center+right*(34.0+6.0*cos(k*3.0+side))+axis*(k*20.5-46)
			foot.y = 98.0
			_cliff(foot, 7.0+3.6*sin(k*3.0), 39.0+18*cos(k*3.5+side), k*2.8+side)
		var prev_inside := PackedVector3Array()
		var prev_outside := PackedVector3Array()
		for i in stations.size():
			var s: float = stations[i]
			var t := (absf(s)-2.5)/60.0
			var mid := center + axis*s
			var clearance := half_w + t * 15.7
			var ceiling := half_h + 8.0*t
			var inside := PackedVector3Array()
			var outside := PackedVector3Array()
			# Inner lintel and side wall are cut to the flight envelope. Beyond
			# the cut, the rim extends down to the sea and rises into two peaks.
			var outer_height := 58.0+side*11.0-22.0*t+8.5*sin(.095*s+side)
			var contour := [
				Vector4(1.0,-1.0,92,-center.y-4), Vector4(1.0,-.75,81,-59),
				Vector4(1.0,-.36,77,-48), Vector4(1.0,-.12,61,-15),
				Vector4(1.0,.24,63,-2), Vector4(1.0,.63,51,17),
				Vector4(1.0,1.0,50,outer_height*.73), Vector4(.81,1.0,39,outer_height),
				Vector4(.55,1.0,28,outer_height*.95), Vector4(.22,1.0,13,outer_height*.69),
				Vector4(0,1.0,0,28.0-4.0*t+sin(.21*s)*2.1)]
			for j in contour.size():
				var c: Vector4 = contour[j]
				var noise := sin(i*5.87+j*2.51+side)
				var x := c.x*clearance
				var y := c.y*ceiling
				if c.x != 0 and t > 0:
					x += t*(2.4 + noise*2.34)
				if j >= 6 and c.x != 0:
					y += t*(2.25 + 2.15*noise)
				inside.append(mid+right*x+UP*y)
				var rim := mid+right*(c.z + (noise*4.1 if c.z != 0 else 0.0))
				rim.y += c.w + (sin(i*2.7+j*9.51+side)*4.4 if c.z != 0 else 0.0)
				outside.append(rim)
				if i == 0 or i == stations.size()-1:
					var inner := inside[j]
					var outer := outside[j]
					if j == 0:
						var bottom := mid+UP*(-center.y-4)
						var sill := mid-UP*ceiling
						_rock_patch(sill,inner,outer,bottom,axis*signf(s),i+9)
					# Knees in the entrance rock interrupt the flat saw cut.
					var collar := inner.lerp(outer,.22) + axis*signf(s)*(5.2+noise*2.4 if c.z != 0 else 6.0)
					if j > 0:
						var a := inside[j-1]
						var b := outside[j-1]
						var rim_a := a.lerp(b,.22)+axis*signf(s)*(5.2+sin(i*5.87+(j-1)*2.51+side)*2.4)
						_rock_patch(a,inner,collar,rim_a,axis*signf(s),i+25*j+.57)
						_rock_patch(b,outer,collar,rim_a,axis*signf(s),i+25*j)
			if i > 0:
				for j in range(1,inside.size()):
					var outward := right if j<=6 else UP
					_rock_patch(inside[j],prev_inside[j],prev_inside[j-1],inside[j-1],-outward,i+j*3.5)
					_rock_patch(outside[j],prev_outside[j],prev_outside[j-1],outside[j-1],outward,i+j*7.3)
				_rock_patch(inside[0],prev_inside[0],prev_outside[0],outside[0],-UP,i)
				# The floor across both halves joins underneath the gate.
				_rock_patch(inside[0],prev_inside[0],prev_inside[0]-right*(prev_inside[0]-center).dot(right),
					inside[0]-right*(inside[0]-center).dot(right),UP,i)
			prev_inside = inside
			prev_outside = outside
			var light := AMBER if s < 0 else CYAN
			if absf(s) > 3.0:
				for y: float in [-10, 0, 10]:
					var marker := mid+right*(clearance-0.05)+UP*y
					_mesh.box(marker,Vector3(.47,1.34,.87),NAVY,frame,"metal")
					_mesh.box(marker-right*.22,Vector3(.25,.86,1.04),light,frame,"lamp")
		var post := center+right*(half_w+.47)
		_mesh.box(post,Vector3(.91,half_h*2.1,5.0),NAVY,frame,"metal")
		for y in range(-12,14,3):
			_mesh.box(post+UP*y-axis*2.55,Vector3(.92,2.54,.24),AMBER,frame,"lamp")
			_mesh.box(post+UP*y+axis*2.55,Vector3(.92,2.54,.24),CYAN,frame,"lamp")
	for sign_y: float in [-1,1]:
		_mesh.box(center+UP*sign_y*(half_h+.34),Vector3(half_w*2+.12,.66,5.1),AMBER,frame,"lamp")
	# Fold before approaching the aperture. Put the cue at the portal so
	# even a pilot on the lowest legal line can still see the opening.
	var sign_pos := center-axis*70+UP*22.0
	_mesh.box(sign_pos,Vector3(30,6.2,1.2),NAVY,frame,"metal")
	_mesh.box(sign_pos-UP*2.98-axis*.68,Vector3(30,.34,.26),AMBER,frame,"lamp")
	_label("收翼    /    4.5 m",sign_pos-axis*.7,frame,3.65,AMBER,true,560)
	for side: float in [-1,1]:
		for i in range(3):
			var base := center-axis*73+route.right*side*(23.5+i*3.4)
			for y: float in [-1,1]:
				_mesh.beam(base,base+route.right*side*2.4+UP*y*3.54,1.02,.88,AMBER,axis,"lamp")
	# A right-turn guide is visible through the throat as the wing reopens.
	for i in range(3):
		var at := center+axis*(68.0+i*16.0)+route.right*(6.0+i*4.0)-UP*6.0
		for y: float in [-1,1]:
			_mesh.beam(at,at-route.right*2.0+UP*y*2.0,.58,.44,CYAN,axis,"lamp")


func _platform(route: AirRoute) -> void:
	var frame := Basis.looking_at(route.axis)
	var start := route.pad_start
	var end := route.pad_end
	var center := (start+end)*.5
	var reach := end-start
	# Hydrofoil carrier, 32 m across. The top of the deck is exactly the
	# runway contact plane. All equipment is mounted on outboard catwalks.
	_mesh.box(route.point(center,0,-.57),Vector3(32,1.14,reach),Color("#273644"),frame,"metal")
	_mesh.box(route.point(center,0,-2.12),Vector3(29,2.55,reach-.7),IVORY,frame,"metal")
	_mesh.box(route.point(center,0,-4.22),Vector3(25,2.4,reach-1.55),NAVY,frame,"metal")
	_mesh.box(route.point(center,0,-3.19),Vector3(29.2,.51,reach),CORAL,frame,"metal")
	for side: float in [-1,1]:
		_mesh.box(route.point(center,side*15.07,.03),Vector3(.34,.048,reach),IVORY,frame,"lamp")
		_mesh.box(route.point(center,side*13.6,.026),Vector3(1.62,.035,reach-.15),NAVY,frame,"metal")
		for t: float in [0.18,.5,.82]:
			var along := start+t*reach
			_mesh.box(route.point(along,side*9,-11.5),Vector3(6,15,9),METAL,frame,"metal")
			_mesh.box(route.point(along,side*9,-17.76),Vector3(11,5,reach*.30),CORAL,frame,"metal")
			_mesh.box(route.point(along,side*9,-15.42),Vector3(11.1,.4,reach*.30),IVORY,frame,"metal")
			for d: float in [-1,1]:
				_mesh.beam(route.point(along,side*9,-13),route.point(along+d*24,side*11,-3.3),1.35,1.51,IVORY,route.right)
		for i in range(8):
			_mesh.box(route.point(start+11,side*(1.75+i*1.42),.032),Vector3(.71,.05,19),TEAL,frame,"lamp")
			_mesh.box(route.point(end-11,side*(1.75+i*1.42),.032),Vector3(.71,.05,19),CYAN,frame,"lamp")
		for along in range(roundi(start)+3,roundi(end),9):
			var color := TEAL if along < center else CYAN
			_mesh.box(route.point(along,side*15.87,.11),Vector3(.32,.22,3.7),color,frame,"lamp")
			_mesh.box(route.point(along,side*13.57,.053),Vector3(.64,.035,1.75),color,frame,"lamp")
			if _detail:
				_mesh.box(route.point(along,side*14.76,-1.83),Vector3(.72,1.14,3.3),BLACK,frame,"metal")
		for x in [start+61,start+78,end-61,end-78]:
			_mesh.box(route.point(x,side*9.92,.04),Vector3(3.04,.052,11.5),IVORY,frame,"lamp")
		for s in [start+2.4,end-2.4]:
			var color := TEAL if s < center else CYAN
			var pivot := route.point(s,side*18.5)
			_mesh.box(pivot-UP*1.5,Vector3(8,2.65,12),IVORY,frame,"metal")
			_mesh.box(pivot+UP*3.55,Vector3(1.06,7.3,1.35),NAVY,frame,"metal")
			_mesh.box(pivot+UP*7.7,Vector3(1.66,1.45,1.66),color,frame,"lamp")
			for h in [1.4,3.5,5.6]:
				_mesh.box(pivot+UP*h,Vector3(1.25,.55,1.65),color,frame,"lamp")
		for t in [.26,.73]:
			_service_pod(route,frame,start+reach*t,side)
	for s in range(roundi(start)+33,roundi(end)-25,20):
		_mesh.box(route.point(s,0,.026),Vector3(.46,.048,11),IVORY,frame,"lamp")
	for n in 5:
		var s := end-106.0+15*n
		for side: float in [-1,1]:
			_mesh.quad("lamp",route.point(s,side*5.5,.072),route.point(s+2.4,side*5.5,.072),
				route.point(s+8.6,side*.27,.072),route.point(s+6.2,side*.27,.072),CYAN)


func _service_pod(route: AirRoute, frame: Basis, s: float, side: float) -> void:
	var p := route.point(s,side*21.58)
	_mesh.box(p-UP*1.58,Vector3(13,2.0,34),METAL,frame,"metal")
	_mesh.box(p-UP*.49,Vector3(12.3,.42,33.05),IVORY,frame,"metal")
	for i in range(3):
		var pos := p+route.axis*(5.5+3.36*i)
		_mesh.beam(pos,pos+UP*5.21,3.05,3.05,IVORY,route.right,"metal",true)
		for h in [1.08,3.56]:
			_mesh.beam(pos+UP*h,pos+UP*(h+.47),3.14,3.14,TEAL,route.right,"lamp",true)
		_mesh.beam(pos+UP*5.14,pos+UP*5.62,2.82,2.82,NAVY,route.right,"metal",true)
	var cabinet := p-route.axis*4.8
	_mesh.box(cabinet+UP*1.7,Vector3(8.6,3.72,13.0),NAVY,frame,"metal")
	_mesh.box(cabinet+UP*3.5,Vector3(9.1,.36,13.3),IVORY,frame,"metal")
	_mesh.box(cabinet+UP*4.96,Vector3(7.2,2.5,6),BLACK,frame,"metal")
	_mesh.box(cabinet+UP*6.28,Vector3(8.0,.36,6.7),CORAL,frame,"metal")
	for i in range(6):
		_mesh.box(cabinet+frame*Vector3(3.5*side,4.99,2.4-.97*i),Vector3(.22,.93,.83),TEAL,frame,"lamp")
	var board := cabinet+UP*5.44-route.axis*6
	_mesh.box(board,Vector3(10.95,3.73,.72),NAVY,frame,"metal")
	_mesh.box(board+UP*1.69,Vector3(11.05,.35,.87),TEAL,frame,"lamp")
	_label("AIR   +20",board-route.axis*.5,frame,2.43,TEAL)
	var mast := cabinet+UP*6.36
	_mesh.beam(mast,mast+UP*7.78,.27,.27,METAL,route.right)
	_mesh.box(mast+UP*7.44,Vector3(.86,.86,.86),AMBER,frame,"lamp")
	_mesh.box(mast+UP*5.72,Vector3(3.42,.32,.65),IVORY,frame,"metal")
