class_name RaceLan
extends Node

signal lobby_changed
signal notice(message: String)
signal race_opened(entries: Dictionary, track_id: String)
signal countdown_started
signal damage_rule_changed(enabled: bool)
signal player_left(id: int)
signal input_received(id: int, sequence: int, command: Array)
signal self_destruct_requested(id: int, expected_wreck_count: int)
signal snapshot_received(state: Dictionary)
signal race_finished(order: Array)
signal back_to_room

enum Mode { IDLE, SCANNING, CONNECTING, HOST, CLIENT }
const RACE_PORT := 28647
const DISCOVERY_PORT := 28648
const VERSION := 19
const DISCOVERY_GROUP := "239.255.64.73"
const MAX_PLAYERS := 6
const DISCOVER := "DUSKRIDGE/%d:" % VERSION
const OFFER := "DUSKRIDGE_ROOM/%d:" % VERSION
# The build before U9 Xtreme had the first seven entries. Cars are append-only.
const LEGACY_CAR_COUNT := 7
const CATALOG_PREFIX := "CARS:"
const VORTEX_SUPPORT := "ford_mustang_boss_429@vortex"
const AERO_SUPPORT := "tesla_roadster_rocket@flight1"
const LanTrace := preload("res://net/lan_trace.gd")
const TRACE_SLOW_SPAN_US := 8_000

var mode := Mode.IDLE
var roster: Dictionary = {}
var locked := false
var selected := "luce_spider"
var selected_paint := CarCatalog.FACTORY_PAINT
var track_id := TrackCatalog.DEFAULT_ID
var race_laps := TrackCatalog.get_track(TrackCatalog.DEFAULT_ID).race_laps
var body_damage := true
var bot_levels := PackedInt32Array()
var default_bot_level: int = RaceAI.Level.STANDARD
var bots: int:
	get:
		return bot_levels.size()
var _game_peer: ENetMultiplayerPeer
var _finder: PacketPeerUDP
var _destinations := PackedStringArray()
var _system_interfaces: Thread
var _search_end := 0.0
var _next_query := 0.0
var _select_at := 0.0
var _attempt_end := 0.0
var _attempt_session := false
var _rejected_car := false
var _local_cars := PackedStringArray()
var _legacy_cars := PackedStringArray()
var _joining_cars := {}
var _candidate_list: Dictionary = {}
var _queried: Dictionary = {}
var _seen_addresses: Dictionary = {}
var _loaded: Dictionary = {}
var _load_deadline := 0.0
var _racing := false
var _aero_room := false
var _departures_pending := false
var _results := false
var _trace_enabled := false
var _trace: LanTrace
var _trace_race_id := ""
var _trace_last_frame_us := 0
var _trace_frame_us := 0
# Replay exchange context for the running race (spec §6). VERSION stays 19:
# the context rides inside the existing entries rows, which older builds
# ignore (they only read slot/name/car/paint/difficulty). Old hosts simply
# never send it, and new clients then record standalone recordings.
var _replay_context: Dictionary = {}

func replay_context() -> Dictionary:
	return _replay_context.duplicate(true)

func _make_replay_context() -> Dictionary:
	return {"v": 1, "race_id": Crypto.new().generate_random_bytes(8).hex_encode(),
		"layout_revision": TrackCatalog.get_track(track_id).layout_revision,
		"time_base": "race_elapsed_60hz_v1",
		"rules": {"laps": race_laps, "damage": body_damage, "track_id": track_id}}

func _ready() -> void:
	_trace_enabled = "--lan-trace" in OS.get_cmdline_user_args()
	# Clients only address the host. Avoid relaying peer-disconnect events to
	# other departing clients when several windows close in the same frame.
	(multiplayer as SceneMultiplayer).server_relay = false
	for car in CarCatalog.CARS:
		_local_cars.append(car.id)
	_legacy_cars = _local_cars.slice(0, LEGACY_CAR_COUNT)
	# A capability alongside the car IDs lets mixed rooms keep the original Boss rules.
	_local_cars.append(VORTEX_SUPPORT)
	_local_cars.append(AERO_SUPPORT)
	(multiplayer as SceneMultiplayer).peer_packet.connect(_receive_catalog)
	multiplayer.peer_connected.connect(_peer_connected)
	multiplayer.peer_disconnected.connect(_peer_disconnected)
	multiplayer.connected_to_server.connect(_connected)
	multiplayer.connection_failed.connect(_failed_connection)
	multiplayer.server_disconnected.connect(_lost_host)

func local_id() -> int:
	return multiplayer.get_unique_id() if mode == Mode.CLIENT else 1

func open_room(car_id: String, paint_id := CarCatalog.FACTORY_PAINT, damage_enabled := true) -> void:
	close_room(false)
	body_damage = damage_enabled
	selected = car_id
	selected_paint = paint_id if CarCatalog.has_paint(paint_id) else CarCatalog.FACTORY_PAINT
	_finder = PacketPeerUDP.new()
	if _finder.bind(DISCOVERY_PORT, "0.0.0.0") != OK:
		close_room(false)
		notice.emit("找房端口已被占用。关闭已开房的游戏窗口后重试。")
		return
	for iface: Dictionary in IP.get_local_interfaces():
		for address: String in iface.get("addresses", []):
			if _local_ipv4(address):
				_finder.join_multicast_group(DISCOVERY_GROUP, str(iface["name"]))
				break
	_game_peer = ENetMultiplayerPeer.new()
	if _game_peer.create_server(RACE_PORT, MAX_PLAYERS - 1, 3) != OK:
		close_room(false)
		notice.emit("比赛端口已被占用，暂时无法开房。")
		return
	multiplayer.multiplayer_peer = _game_peer
	mode = Mode.HOST
	roster = {1: _driver(0, car_id, true, selected_paint, _local_cars)}
	lobby_changed.emit()

func quick_match(car_id: String, paint_id := CarCatalog.FACTORY_PAINT) -> void:
	close_room(false)
	selected = car_id
	selected_paint = paint_id if CarCatalog.has_paint(paint_id) else CarCatalog.FACTORY_PAINT
	_finder = PacketPeerUDP.new()
	if _finder.bind(0, "0.0.0.0") != OK:
		close_room(false)
		notice.emit("无法启动局域网搜索。")
		return
	_finder.set_broadcast_enabled(true)
	_destinations = PackedStringArray(["255.255.255.255", DISCOVERY_GROUP, "127.0.0.1"])
	for address: String in IP.get_local_addresses():
		if _local_ipv4(address):
			# The usual home LAN; exact interface masks are collected below.
			_add_destination(address.rsplit(".", true, 1)[0] + ".255")
	if not _system_interfaces:
		_system_interfaces = Thread.new()
		_system_interfaces.start(_interface_broadcasts)
	mode = Mode.SCANNING
	_search_end = _now() + 8.0
	_next_query = 0.0
	_select_at = 0.0
	lobby_changed.emit()

func close_room(update_ui := true) -> void:
	if _trace:
		_trace.request_flush()
	mode = Mode.IDLE
	_close_finder()
	_close_peer()
	roster.clear()
	_joining_cars.clear()
	_rejected_car = false
	bot_levels.clear()
	track_id = TrackCatalog.DEFAULT_ID
	race_laps = TrackCatalog.get_track(track_id).race_laps
	default_bot_level = RaceAI.Level.STANDARD
	_candidate_list.clear()
	_queried.clear()
	_seen_addresses.clear()
	_loaded.clear()
	locked = false
	_racing = false
	_results = false
	if update_ui:
		lobby_changed.emit()

func _close_finder() -> void:
	if _finder:
		_finder.close()
		_finder = null

func _close_peer() -> void:
	if _game_peer:
		multiplayer.multiplayer_peer = null
		_game_peer.close()
		_game_peer = null

static func _local_ipv4(address: String) -> bool:
	return address.is_valid_ip_address() and not address.contains(":") and not address.begins_with("127.")

func _add_destination(address: String) -> void:
	if not _destinations.has(address):
		_destinations.append(address)

static func _interface_broadcasts() -> PackedStringArray:
	var output: Array = []
	var result := PackedStringArray()
	if OS.get_name() == "Windows":
		var query := "[Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces() | Where-Object {$_.OperationalStatus -eq 'Up'} | ForEach-Object {$_.GetIPProperties().UnicastAddresses} | Where-Object {$_.Address.AddressFamily -eq 'InterNetwork'} | ForEach-Object { '{0} {1}' -f $_.Address,$_.IPv4Mask }"
		if OS.execute("powershell.exe", ["-NoProfile", "-NonInteractive", "-Command", query], output) != 0:
			return result
		for line: String in str(output[0]).strip_edges().split("\n"):
			var pair := line.strip_edges().split(" ", false)
			if pair.size() != 2 or not _local_ipv4(pair[0]) or not pair[1].is_valid_ip_address():
				continue
			var source := pair[0].split(".")
			var mask := pair[1].split(".")
			if source.size() != 4 or mask.size() != 4:
				continue
			var octets := PackedStringArray()
			for i in range(4):
				octets.append(str(int(source[i]) | (255 ^ int(mask[i]))))
			result.append(".".join(octets))
	elif OS.get_name() == "macOS":
		if OS.execute("/sbin/ifconfig", ["-a"], output) != 0:
			return result
		for line: String in str(output[0]).split("\n"):
			if line.contains(" broadcast "):
				var broadcast := line.get_slice(" broadcast ", 1).get_slice(" ", 0).strip_edges()
				if broadcast.is_valid_ip_address():
					result.append(broadcast)
	elif OS.get_name() == "Linux":
		var addressed := false
		for command: String in ["ip", "/usr/sbin/ip", "/sbin/ip"]:
			if OS.execute(command, ["-4", "-o", "addr", "show", "scope", "global"], output) != 0:
				continue
			addressed = true
			if output.is_empty():
				break
			for line: String in str(output[0]).split("\n"):
				if not line.contains(" brd "):
					continue
				var broadcast := line.get_slice(" brd ", 1).get_slice(" ", 0).strip_edges()
				if broadcast.is_valid_ip_address() and not broadcast.contains(":"):
					result.append(broadcast)
			break
		if not addressed and OS.execute("/sbin/ifconfig", ["-a"], output) == 0 and not output.is_empty():
			for line: String in str(output[0]).split("\n"):
				if line.contains(" broadcast "):
					var broadcast := line.get_slice(" broadcast ", 1).get_slice(" ", 0).strip_edges()
					if broadcast.is_valid_ip_address():
						result.append(broadcast)
	return result

func _exit_tree() -> void:
	if _trace:
		_trace.stop()
	if _system_interfaces and _system_interfaces.is_started():
		_system_interfaces.wait_to_finish()

func _now() -> float:
	return Time.get_ticks_msec() * 0.001

func _process(_delta: float) -> void:
	if _trace:
		var now_us := Time.get_ticks_usec()
		if _trace_last_frame_us > 0:
			_trace_frame_us = now_us - _trace_last_frame_us
		_trace_last_frame_us = now_us
		_trace.flush_periodically(now_us)
	if _system_interfaces and not _system_interfaces.is_alive():
		for address: String in _system_interfaces.wait_to_finish():
			_add_destination(address)
		_system_interfaces = null
	match mode:
		Mode.HOST:
			_answer_queries()
			if locked and not _racing and _loaded.has(1) and (_all_loaded() or _now() > _load_deadline):
				_racing = true
				_countdown.rpc()
				countdown_started.emit()
		Mode.SCANNING, Mode.CONNECTING:
			_find_room(mode == Mode.SCANNING)
			if mode == Mode.CONNECTING and _now() > _attempt_end:
				_failed_connection()

func _answer_queries() -> void:
	for i in range(mini(_finder.get_available_packet_count(), 48)):
		var data := _finder.get_packet()
		if locked or roster.size() >= MAX_PLAYERS or data.size() > 64:
			continue
		var query := data.get_string_from_ascii()
		if not query.begins_with(DISCOVER):
			continue
		var token := query.trim_prefix(DISCOVER)
		if not token.is_valid_int():
			continue
		_finder.set_dest_address(_finder.get_packet_ip(), _finder.get_packet_port())
		_finder.put_packet((OFFER + "%s:%d" % [token, roster.size()]).to_ascii_buffer())

func _find_room(can_connect: bool) -> void:
	var now := _now()
	if now >= _next_query:
		_next_query = now + 0.33
		var token := str(Time.get_ticks_usec())
		_queried[token] = now
		var query := (DISCOVER + token).to_ascii_buffer()
		for address: String in _destinations:
			_finder.set_dest_address(address, DISCOVERY_PORT)
			_finder.put_packet(query)
	for i in range(mini(_finder.get_available_packet_count(), 48)):
		var packet := _finder.get_packet()
		if packet.size() > 96:
			continue
		var data := packet.get_string_from_ascii()
		if not data.begins_with(OFFER):
			continue
		var fields := data.trim_prefix(OFFER).split(":")
		if fields.size() != 2 or not _queried.has(fields[0]) or not fields[1].is_valid_int():
			continue
		var address := _finder.get_packet_ip()
		var count := int(fields[1])
		if _seen_addresses.has(address) or count < 1 or count >= MAX_PLAYERS:
			continue
		_candidate_list[address] = [count, maxf(0.0, now - float(_queried[fields[0]]))]
		if _select_at == 0.0:
			_select_at = now + 0.36
	if can_connect and _select_at > 0.0 and now >= _select_at and not _candidate_list.is_empty():
		_try_next_room()
	elif can_connect and now >= _search_end:
		var rejected := _rejected_car
		close_room()
		if rejected:
			notice.emit("房间可能不支持所选车辆。请换车或和朋友使用同一版本。")
		else:
			notice.emit("没找到可加入的房间。请让一位朋友开房，并确认大家连到同一个局域网。")

func _try_next_room() -> void:
	var best := ""
	for address: String in _candidate_list:
		if best.is_empty() or _prefer(address, best):
			best = address
	_seen_addresses[best] = true
	_candidate_list.erase(best)
	_game_peer = ENetMultiplayerPeer.new()
	var status := _game_peer.create_client(best, RACE_PORT, 3)
	if status != OK:
		_close_peer()
		return
	_attempt_session = false
	_attempt_end = _now() + 2.2
	mode = Mode.CONNECTING
	multiplayer.multiplayer_peer = _game_peer

func _prefer(a: String, b: String) -> bool:
	var x: Array = _candidate_list[a]
	var y: Array = _candidate_list[b]
	if x[0] != y[0]:
		return x[0] > y[0]
	if not is_equal_approx(x[1], y[1]):
		return x[1] < y[1]
	return a < b

func _connected() -> void:
	if mode == Mode.CONNECTING:
		_attempt_session = true
		# Same reliable channel as _hello. Older hosts ignore raw packets.
		var catalog := (CATALOG_PREFIX + ",".join(_local_cars)).to_ascii_buffer()
		(multiplayer as SceneMultiplayer).send_bytes(catalog, 1)
		_hello.rpc_id(1, VERSION, selected, selected_paint)

func _receive_catalog(id: int, packet: PackedByteArray) -> void:
	if mode != Mode.HOST or roster.has(id) or packet.size() > 1024:
		return
	var data := packet.get_string_from_ascii()
	if data.begins_with(CATALOG_PREFIX):
		_joining_cars[id] = data.trim_prefix(CATALOG_PREFIX).split(",", false)

func _failed_connection() -> void:
	if mode != Mode.CONNECTING:
		return
	if _attempt_session and selected not in _legacy_cars:
		_rejected_car = true
	mode = Mode.SCANNING
	_close_peer()
	_attempt_session = false
	_select_at = _now()

func _lost_host() -> void:
	if mode == Mode.CONNECTING:
		_failed_connection()
	elif mode == Mode.CLIENT:
		close_room()
		notice.emit("房主的连接已断开，已返回首页。")

func _peer_connected(id: int) -> void:
	if mode == Mode.HOST and locked:
		_game_peer.disconnect_peer(id)

func _peer_disconnected(id: int) -> void:
	_joining_cars.erase(id)
	if mode == Mode.HOST and roster.has(id):
		roster.erase(id)
		_loaded.erase(id)
		if locked:
			player_left.emit(id)
		# ENet reports all departed peers before it is safe to broadcast again.
		if not _departures_pending:
			_departures_pending = true
			_after_departures.call_deferred()

func _after_departures() -> void:
	_departures_pending = false
	if mode == Mode.HOST and _game_peer and not roster.is_empty():
		_publish_lobby()

func _driver(slot: int, car: String, is_ready: bool, paint: String, cars: PackedStringArray) -> Dictionary:
	return {"slot": slot, "name": "车手 %02d" % (slot + 1), "car": car, "ready": is_ready, "paint": paint, "cars": cars}

func can_select_car(car_id: String) -> bool:
	for row: Dictionary in roster.values():
		if not _supports_car(car_id, row.get("cars", _legacy_cars)):
			return false
	return CarCatalog.has_car(car_id)

static func _supports_car(car_id: String, catalog: PackedStringArray) -> bool:
	return car_id in catalog and (not CarCatalog.get_car(car_id).aero or AERO_SUPPORT in catalog)

static func supports_vortex(entries: Dictionary) -> bool:
	for peer: int in entries:
		if peer > 0 and VORTEX_SUPPORT not in entries[peer].get("cars", PackedStringArray()):
			return false
	return true

@rpc("any_peer", "call_remote", "reliable")
func _hello(version: int, car_id: String, paint_id: String) -> void:
	if mode != Mode.HOST:
		return
	var id := multiplayer.get_remote_sender_id()
	if roster.has(id):
		return
	var cars: PackedStringArray = _joining_cars.get(id, _legacy_cars)
	_joining_cars.erase(id)
	if version != VERSION or locked or roster.size() >= MAX_PLAYERS \
			or not _supports_car(car_id, cars) or not can_select_car(car_id) or not CarCatalog.has_paint(paint_id):
		_game_peer.disconnect_peer(id)
		return
	var open_slots := range(MAX_PLAYERS)
	for row: Dictionary in roster.values():
		if not _supports_car(row["car"], cars):
			_game_peer.disconnect_peer(id)
			notice.emit("有车手缺少房间中已选的车辆，无法加入。请换车或使用同一版本。")
			return
		open_slots.erase(row["slot"])
	roster[id] = _driver(open_slots[0], car_id, false, paint_id, cars)
	bot_levels.resize(mini(bots, MAX_PLAYERS - roster.size()))
	_publish_lobby()

func select_car(car_id: String, paint_id := CarCatalog.FACTORY_PAINT) -> void:
	if locked or not can_select_car(car_id) or not CarCatalog.has_paint(paint_id):
		return
	selected = car_id
	selected_paint = paint_id
	if mode == Mode.HOST:
		_set_driver_car(1, car_id, paint_id)
	elif mode == Mode.CLIENT:
		_choose.rpc_id(1, car_id, paint_id)

func select_track(course_id: String) -> void:
	if mode != Mode.HOST or locked or course_id == track_id:
		return
	var course := TrackCatalog.find_track(course_id)
	if not course:
		return
	track_id = course_id
	race_laps = course.race_laps
	_race_format_changed()

func set_race_laps(laps: int) -> void:
	if mode != Mode.HOST or locked or laps == race_laps:
		return
	if laps < TrackSpec.MIN_RACE_LAPS or laps > TrackSpec.MAX_RACE_LAPS:
		return
	race_laps = laps
	_race_format_changed()

func _race_format_changed() -> void:
	for id: int in roster:
		if id != 1:
			roster[id]["ready"] = false
	_publish_lobby()

func toggle_ready() -> void:
	if locked:
		return
	if mode == Mode.HOST:
		_toggle_driver(1)
	elif mode == Mode.CLIENT:
		_ready_up.rpc_id(1)

func set_body_damage(enabled: bool) -> void:
	if mode != Mode.HOST or body_damage == enabled:
		return
	body_damage = enabled
	damage_rule_changed.emit(enabled)
	if locked:
		_damage_rule.rpc(enabled)
	else:
		_publish_lobby()

@rpc("authority", "call_remote", "reliable")
func _damage_rule(enabled: bool) -> void:
	if mode == Mode.CLIENT:
		body_damage = enabled
		damage_rule_changed.emit(enabled)

@rpc("any_peer", "call_remote", "reliable")
func _choose(car_id: String, paint_id: String) -> void:
	if mode == Mode.HOST:
		_set_driver_car(multiplayer.get_remote_sender_id(), car_id, paint_id)

@rpc("any_peer", "call_remote", "reliable")
func _ready_up() -> void:
	if mode == Mode.HOST:
		_toggle_driver(multiplayer.get_remote_sender_id())

func _set_driver_car(id: int, car_id: String, paint_id: String) -> void:
	if locked or not roster.has(id) or not can_select_car(car_id) or not CarCatalog.has_paint(paint_id):
		return
	var row: Dictionary = roster[id]
	if row["car"] == car_id and row["paint"] == paint_id:
		return
	row["car"] = car_id
	row["paint"] = paint_id
	row["ready"] = false
	_publish_lobby()

func _toggle_driver(id: int) -> void:
	if not locked and roster.has(id):
		roster[id]["ready"] = not roster[id]["ready"]
		_publish_lobby()

func _publish_lobby() -> void:
	var course := TrackCatalog.get_track(track_id)
	_receive_lobby.rpc(roster, bot_levels, default_bot_level, course.lan_id(), race_laps, body_damage)
	lobby_changed.emit()

@rpc("authority", "call_remote", "reliable")
func _receive_lobby(entries: Dictionary, levels: PackedInt32Array, default_level: int,
		course_id: String, laps: int, damage_enabled: bool) -> void:
	var course := TrackCatalog.find_lan_track(course_id)
	if not course:
		_incompatible_track.call_deferred()
		return
	if mode == Mode.CONNECTING and _attempt_session and entries.has(multiplayer.get_unique_id()):
		mode = Mode.CLIENT
		_close_finder()
		_candidate_list.clear()
		_queried.clear()
	if mode == Mode.CLIENT:
		roster = entries
		track_id = course.id
		race_laps = clampi(laps, TrackSpec.MIN_RACE_LAPS, TrackSpec.MAX_RACE_LAPS)
		body_damage = damage_enabled
		bot_levels = levels
		bot_levels.resize(mini(bots, maxi(0, MAX_PLAYERS - roster.size())))
		for i in bots:
			bot_levels[i] = RaceAI.clamp_level(bot_levels[i])
		default_bot_level = RaceAI.clamp_level(default_level)
		lobby_changed.emit()

func adjust_bots(change: int) -> void:
	if mode == Mode.HOST and not locked:
		var previous := bots
		var count := clampi(previous + change, 0, MAX_PLAYERS - roster.size())
		if count == previous:
			return
		bot_levels.resize(count)
		for i in range(previous, count):
			bot_levels[i] = default_bot_level
		_publish_lobby()

func set_difficulty(value: int) -> void:
	if mode == Mode.HOST and not locked:
		default_bot_level = RaceAI.clamp_level(value)
		bot_levels.fill(default_bot_level)
		_publish_lobby()

func set_bot_difficulty(index: int, value: int) -> void:
	if mode == Mode.HOST and not locked and index >= 0 and index < bots:
		bot_levels[index] = RaceAI.clamp_level(value)
		_publish_lobby()

func can_start() -> bool:
	if mode != Mode.HOST or locked or roster.size() + bots < 2:
		return false
	for row: Dictionary in roster.values():
		if not row["ready"]:
			return false
	return true

func start_race() -> void:
	if not can_start():
		return
	locked = true
	_racing = false
	_results = false
	_loaded = {}
	_load_deadline = 0.0
	var entries := roster.duplicate(true)
	_replay_context = _make_replay_context()
	for row: Dictionary in entries.values():
		row["replay_context"] = _replay_context.duplicate(true)
	_aero_room = false
	for row: Dictionary in roster.values():
		if CarCatalog.get_car(row["car"]).aero:
			_aero_room = true
	var free_slots := range(MAX_PLAYERS)
	for row: Dictionary in roster.values():
		free_slots.erase(row["slot"])
	for index in range(bots):
		entries[-1 - index] = {"slot": free_slots[index], "name": "AI 车手 %02d" % (index + 1),
			"car": CarCatalog.CARS[(index + 1) % CarCatalog.CARS.size()].id, "ready": true, "difficulty": bot_levels[index]}
	_prepare_trace()
	_begin.rpc(entries, TrackCatalog.get_track(track_id).lan_id(), race_laps, body_damage)
	race_opened.emit(entries, track_id)

@rpc("authority", "call_remote", "reliable")
func _begin(entries: Dictionary, course_id: String, laps: int, damage_enabled: bool) -> void:
	if mode != Mode.CLIENT:
		return
	var course := TrackCatalog.find_lan_track(course_id)
	if not course:
		_incompatible_track.call_deferred()
		return
	track_id = course.id
	race_laps = clampi(laps, TrackSpec.MIN_RACE_LAPS, TrackSpec.MAX_RACE_LAPS)
	body_damage = damage_enabled
	locked = true
	_capture_replay_context(entries)
	_prepare_trace()
	race_opened.emit(entries, track_id)

func _capture_replay_context(entries: Dictionary) -> void:
	_replay_context = {}
	for row in entries.values():
		if row is Dictionary and (row as Dictionary).get("replay_context") is Dictionary:
			_replay_context = (row["replay_context"] as Dictionary).duplicate(true)
			return

func _prepare_trace() -> void:
	if not _trace_enabled:
		return
	if not _trace:
		var writer := LanTrace.new()
		if not writer.start():
			return
		_trace = writer
	_trace_race_id = Crypto.new().generate_random_bytes(8).hex_encode()

func _incompatible_track() -> void:
	if mode == Mode.CONNECTING or mode == Mode.CLIENT:
		close_room(false)
		notice.emit("当前版本没有房主选择的赛道布局，请和房主使用同一版本。")

func loaded_track() -> void:
	if mode == Mode.HOST and locked:
		_load_deadline = _now() + 15.0
		_loaded[1] = true
	elif mode == Mode.CLIENT and locked:
		_loaded_track.rpc_id(1)

func is_tracing() -> bool:
	return _trace != null

func trace_timing(event: String, tick: int, sim_s: float, phase: int, start_us: int, end_us: int,
		station: Variant = "", detail := "") -> void:
	if _trace:
		_trace.record_timing(event, _trace_race_id, local_id(), tick, sim_s, phase,
			start_us, end_us - start_us, station, detail)

@rpc("any_peer", "call_remote", "reliable")
func _loaded_track() -> void:
	var id := multiplayer.get_remote_sender_id()
	if mode == Mode.HOST and locked and roster.has(id):
		_loaded[id] = true

func _all_loaded() -> bool:
	for id: int in roster:
		if not _loaded.has(id):
			return false
	return true

@rpc("authority", "call_remote", "reliable")
func _countdown() -> void:
	_racing = true
	countdown_started.emit()

func report_input(sequence: int, command: Array) -> void:
	if mode == Mode.CLIENT and locked and _racing:
		_input_frame.rpc_id(1, sequence, command)

func request_self_destruct(expected_wreck_count: int) -> void:
	if mode == Mode.CLIENT and locked and _racing and not _results:
		_self_destruct.rpc_id(1, expected_wreck_count)

@rpc("any_peer", "call_remote", "reliable")
func _self_destruct(expected_wreck_count: int) -> void:
	var id := multiplayer.get_remote_sender_id()
	if mode == Mode.HOST and _racing and not _results and roster.has(id):
		self_destruct_requested.emit(id, expected_wreck_count)

@rpc("any_peer", "call_remote", "unreliable_ordered", 1)
func _input_frame(sequence: int, command: Array) -> void:
	var id := multiplayer.get_remote_sender_id()
	if mode != Mode.HOST or not roster.has(id) or not _racing or _results:
		return
	if CarCatalog.get_car(roster[id]["car"]).aero:
		if command.size() != RacerSim.AeroState.INPUT_SIZE or typeof(command[8]) != TYPE_INT \
				or typeof(command[9]) != TYPE_BOOL or typeof(command[10]) != TYPE_INT \
				or command[8] < 0 or command[8] > 2147483647 or absf(command[10]) > 2147483647:
			return
	elif command.size() != RacerSim.INPUT_SIZE:
		return
	if typeof(command[0]) != TYPE_FLOAT or not is_finite(command[0]) or typeof(command[6]) != TYPE_INT:
		return
	for i in range(1, 6):
		if typeof(command[i]) != TYPE_BOOL:
			return
	if command[6] < 0 or typeof(command[7]) != TYPE_BOOL:
		return
	input_received.emit(id, sequence, command)

func _wire_snapshot(state: Dictionary) -> Dictionary:
	# Only flight-capable peers may start a race with AERO. Compress the
	# repeated car state together, so six flyers fit in one ENet datagram.
	if not _aero_room:
		return state
	var bytes := var_to_bytes(state)
	if bytes.size() <= 1200:
		return state
	return {"flight": bytes.compress(FileAccess.COMPRESSION_ZSTD), "length": bytes.size()}

func broadcast_snapshot(state: Dictionary) -> void:
	if mode == Mode.HOST and _racing and not _results:
		if _trace:
			state["trace_race_id"] = _trace_race_id
			var send_us := Time.get_ticks_usec()
			state["trace_send_us"] = send_us
			var error := rpc(&"_snapshot", _wire_snapshot(state))
			var sent_us := Time.get_ticks_usec()
			_trace.record_snapshot("tx", _trace_race_id, 1, state, 0, _trace_frame_us, error)
			if sent_us - send_us >= TRACE_SLOW_SPAN_US:
				trace_timing("snapshot_rpc", state["tick"], state["time"], state["phase"], send_us, sent_us)
		else:
			_snapshot.rpc(_wire_snapshot(state))

@rpc("authority", "call_remote", "unreliable_ordered", 2)
func _snapshot(state: Dictionary) -> void:
	if locked and not _results:
		if state.has("flight"):
			var length: int = state.get("length", 0)
			if length <= 0 or length > 65536 or not state["flight"] is PackedByteArray:
				return
			var bytes: PackedByteArray = state["flight"].decompress(length, FileAccess.COMPRESSION_ZSTD)
			var frame: Variant = bytes_to_var(bytes)
			if not frame is Dictionary:
				return
			state = frame
		if _trace:
			var recv_us := Time.get_ticks_usec()
			_trace_race_id = state.get("trace_race_id", _trace_race_id)
			_trace.record_snapshot("rx", _trace_race_id, local_id(), state, recv_us, _trace_frame_us)
			var apply_us := Time.get_ticks_usec()
			snapshot_received.emit(state)
			var applied_us := Time.get_ticks_usec()
			if applied_us - apply_us >= TRACE_SLOW_SPAN_US:
				trace_timing("snapshot_apply", state["tick"], state["time"], state["phase"], apply_us, applied_us)
			return
		snapshot_received.emit(state)

func finish_race(order: Array) -> void:
	if mode == Mode.HOST and not _results:
		_results = true
		_finish.rpc(order)
		race_finished.emit(order)

@rpc("authority", "call_remote", "reliable")
func _finish(order: Array) -> void:
	_results = true
	race_finished.emit(order)

func reopen_room() -> void:
	if mode != Mode.HOST or not _results:
		return
	_locked_back(false)
	_back.rpc(roster)
	back_to_room.emit()

func _locked_back(client: bool) -> void:
	_replay_context = {}
	if _trace:
		_trace.request_flush()
	locked = false
	_racing = false
	_results = false
	_loaded.clear()
	if not client:
		for id: int in roster:
			roster[id]["ready"] = id == 1

@rpc("authority", "call_remote", "reliable")
func _back(entries: Dictionary) -> void:
	_locked_back(true)
	roster = entries
	back_to_room.emit()
