class_name RaceSound
extends Node

const SAMPLE_RATE := 22050
const ASPHALT_SKID := preload("res://game/audio/asphalt_skid.wav")
const NITRO_START := preload("res://game/audio/nitro_start.wav")
const NITRO_JET := preload("res://game/audio/nitro_jet.wav")
const NITRO_RELEASE := preload("res://game/audio/nitro_release.wav")
const QUIET_DB := -68.0
const MUSIC_MAX_DB := -10.0
const OVERDRIVE_ENGINE_GAIN_DB := 11.0
const UPSHIFT_SPEEDS: Array[float] = [0.19, 0.33, 0.49, 0.65, 0.81]
const IDLE_REVS := 0.13
var motor: AudioStreamPlayer
var tires: AudioStreamPlayer
var gravel: AudioStreamPlayer
var cue: AudioStreamPlayer
var contact: AudioStreamPlayer
var _wreck: AudioStreamPlayer
var nitro_jet: AudioStreamPlayer
var nitro_cue: AudioStreamPlayer
var engine_revs := IDLE_REVS
var _music: AudioStreamPlayer
var _gear := 0
var _shift_dip := 0.0
var _skid_level := 0.0
var _nitro_active := false
var _nitro_level := 0.0

func setup(music: AudioStreamOggVorbis, music_volume: float, v8 := false) -> void:
	if music:
		var loop := music.duplicate() as AudioStreamOggVorbis
		loop.loop = true
		loop.loop_offset = 0.0
		_music = _voice(loop, MUSIC_MAX_DB)
		set_music_volume(music_volume)
	motor = _voice(_synth(6 if v8 else 0, 1.0, true), -34.0)
	tires = _voice(_looped(ASPHALT_SKID), QUIET_DB)
	gravel = _voice(_synth(1, 1.0, true), QUIET_DB)
	cue = _voice(null, -12.0)
	contact = _voice(_synth(4, 0.27, false), -16.0)
	_wreck = _voice(_synth(5, 0.53, false), -8.0)
	nitro_jet = _voice(_looped(NITRO_JET), QUIET_DB)
	nitro_cue = _voice(null, -14.0)
	motor.play()
	tires.play()
	gravel.play()

static func _looped(sample: AudioStreamWAV) -> AudioStreamWAV:
	var stream := sample.duplicate() as AudioStreamWAV
	stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
	stream.loop_end = roundi(stream.get_length() * stream.mix_rate)
	return stream

func _voice(stream: AudioStream, volume: float) -> AudioStreamPlayer:
	var sound := AudioStreamPlayer.new()
	sound.stream = stream
	sound.volume_db = volume
	add_child(sound)
	return sound

func update_music(racing: bool, enabled: bool) -> void:
	if not _music:
		return
	if not racing:
		_music.stop()
	elif _music.has_stream_playback():
		_music.stream_paused = not enabled
	elif enabled:
		_music.play()

func set_music_volume(value: float) -> void:
	if _music:
		_music.volume_linear = db_to_linear(MUSIC_MAX_DB) * clampf(value, 0.0, 1.0)

func _drive_engine(car: RacerSim.Car, speed: float, delta: float, driving: bool) -> void:
	var speed_ratio := speed / car.rated_speed()
	var last_gear := _gear
	while _gear < UPSHIFT_SPEEDS.size() and speed_ratio >= UPSHIFT_SPEEDS[_gear]:
		_gear += 1
	while _gear > 0 and speed_ratio < UPSHIFT_SPEEDS[_gear - 1] * 0.92:
		_gear -= 1
	if _gear != last_gear and driving:
		_shift_dip = 1.0
	else:
		_shift_dip = move_toward(_shift_dip, 0.0, delta * 7.0)

	# The last gear can cruise at the speed limit without reaching the limiter.
	var revs := minf(speed_ratio * 0.81, 0.87)
	if _gear < UPSHIFT_SPEEDS.size():
		var gear_fraction := speed_ratio / UPSHIFT_SPEEDS[_gear]
		revs = lerpf(IDLE_REVS, 0.94, gear_fraction) if _gear == 0 else 0.94 * gear_fraction
	revs = maxf(revs, IDLE_REVS) if driving else IDLE_REVS
	engine_revs = lerpf(engine_revs, revs, 1.0 - exp(-delta * 12.0))
	motor.pitch_scale = lerpf(0.63, 1.71, engine_revs) * car.spec.engine_pitch
	var level := -34.5 + 11.7 * smoothstep(0.0, 0.78, speed_ratio) - _shift_dip * 3.0 if driving else -39.0
	if driving and car.overdriven():
		level += OVERDRIVE_ENGINE_GAIN_DB
	motor.volume_db = lerpf(motor.volume_db, level, 1.0 - exp(-delta * 9.0))

func drive(car: RacerSim.Car, delta: float, active: bool) -> void:
	var speed := car.velocity.length()
	var kph := speed * 3.6
	var driving := active and not car.retired and not car.wrecked() and car.finished_at == 0.0
	_drive_engine(car, absf(car.velocity.dot(RacerSim.forward(car.yaw))), delta, driving)
	_drive_nitro(car.boost and driving, driving, speed, delta)
	var squeal := 0.0
	var gravel_db := QUIET_DB
	if driving:
		if car.dirt:
			gravel_db = lerpf(QUIET_DB, -35.0, smoothstep(1.6, 8.0, speed))
		elif speed > 8.0:
			var right := RacerSim.forward(car.yaw).cross(Vector3.UP)
			var slip := absf(car.velocity.dot(right)) / speed
			var tire_load := smoothstep(0.10, 0.31, slip)
			if car.drifting:
				tire_load = maxf(tire_load, 0.34 * car.slide_amount)
			if car.brake and car.drift_hold > 0.0:
				tire_load = maxf(tire_load, 0.65)
			squeal = tire_load * smoothstep(8.0, 23.0, speed)
	var response := 36.0 if squeal > _skid_level else 12.0
	_skid_level = lerpf(_skid_level, squeal, 1.0 - exp(-delta * response))
	tires.volume_db = linear_to_db(maxf(0.0004, 0.20 * _skid_level))
	var skid_pitch := clampf(0.92 + speed * 0.0038 + 0.08 * _skid_level, 0.92, 1.25)
	tires.pitch_scale = lerpf(tires.pitch_scale, skid_pitch, 1.0 - exp(-delta * 15.0))
	gravel.volume_db = lerpf(gravel.volume_db, gravel_db, 1.0 - exp(-delta * 15.0))
	gravel.pitch_scale = clampf(0.7 + kph / 210.0, 0.7, 1.5)

func _drive_nitro(boosting: bool, driving: bool, speed: float, delta: float) -> void:
	var pitch := lerpf(0.97, 1.035, clampf(speed / 82.0, 0.0, 1.0))
	if boosting != _nitro_active:
		_nitro_active = boosting
		if driving:
			nitro_cue.stream = NITRO_START if boosting else NITRO_RELEASE
			nitro_cue.volume_db = -14.0 if boosting else -18.0
			nitro_cue.pitch_scale = pitch
			nitro_cue.play()
		if boosting and not nitro_jet.playing:
			nitro_jet.volume_db = QUIET_DB
			nitro_jet.pitch_scale = pitch
			nitro_jet.play()
	if not driving and nitro_cue.playing:
		nitro_cue.stop()
	if not nitro_jet.playing:
		return
	var fade_rate := 11.0 if boosting else 8.5
	_nitro_level = move_toward(_nitro_level, 1.0 if boosting else 0.0, delta * fade_rate)
	if _nitro_level <= 0.0 and not boosting:
		nitro_jet.stop()
		return
	nitro_jet.volume_db = -14.5 + linear_to_db(maxf(_nitro_level, 0.001))
	nitro_jet.pitch_scale = lerpf(nitro_jet.pitch_scale, pitch, 1.0 - exp(-delta * 8.0))

func bump(strength: float) -> void:
	if strength < 0.115:
		return
	var level := lerpf(-26.0, -7.0, strength)
	if contact.playing and contact.get_playback_position() < 0.085 and level < contact.volume_db + 5.0:
		return
	contact.volume_db = level
	contact.pitch_scale = lerpf(1.23, 0.83, strength)
	contact.play()

func wreck() -> void:
	contact.stop()
	_wreck.play()

func warm_collision_sounds() -> void:
	var hit_db := contact.volume_db
	var wreck_db := _wreck.volume_db
	for voice: AudioStreamPlayer in [contact, _wreck]:
		voice.volume_linear = 0.0
		voice.play()
	# Let the audio driver mix the silent voices before releasing them.
	await get_tree().create_timer(maxf(AudioServer.get_time_to_next_mix(), 0.01), true, false, true).timeout
	contact.stop()
	_wreck.stop()
	contact.volume_db = hit_db
	_wreck.volume_db = wreck_db

func countdown(go: bool) -> void:
	cue.stream = _synth(3 if go else 2, 0.22 if go else 0.11, false)
	cue.play()

static func _synth(style: int, seconds: float, loop: bool) -> AudioStreamWAV:
	var buffer := PackedByteArray()
	var frames := roundi(SAMPLE_RATE * seconds)
	buffer.resize(frames * 2)
	var rng := RandomNumberGenerator.new()
	rng.seed = 3017
	var noise := 0.0
	var sample := 0.0
	for i in range(frames):
		var time := float(i) / SAMPLE_RATE
		match style:
			0:
				var phase := TAU * time
				var wobble := sin(phase * 3.0) * 0.035
				sample = sin(phase * 61.0 + wobble) * 0.58 + sin(phase * 122.0) * 0.18 \
					+ sin(phase * 183.0) * 0.08 + sin(phase * 31.0) * 0.12
			1:
				noise = lerpf(noise, rng.randf_range(-1.0, 1.0), 0.38)
				sample = noise * 0.76 + sin(TAU * time * 210.0) * 0.10 * (1.0 + noise)
			6:
				# Two unequal exhaust banks over an eight-pulse four-stroke cycle.
				# Whole cycles per second keep the loop seam phase-aligned.
				var cycle := TAU * time * 12.0
				var pulse := cycle * 8.0 + 0.12 * sin(cycle * 3.0)
				var banks := sin(cycle * 3.0) * 0.19 + sin(cycle * 5.0) * 0.17
				noise = lerpf(noise, rng.randf_range(-1.0, 1.0), 0.24)
				sample = banks + 0.41 * sin(pulse) + 0.16 * sin(pulse * 2.0) \
					+ (0.10 + noise * 0.08) * sin(pulse * 3.0) + 0.06 * sin(pulse * 5.0)
			4:
				noise = lerpf(noise, rng.randf_range(-1.0, 1.0), 0.45)
				var thud := sin(TAU * (78.0 * time - 54.0 * time * time)) * exp(-time * 20.0)
				var crunch := noise * 0.57 * exp(-time * 35.0)
				var metal := (sin(TAU * time * 433.0) * 0.14 + sin(TAU * time * 617.0) * 0.09) * exp(-time * 26.0)
				sample = (thud * 0.79 + crunch + metal) * minf(time * 540.0, 1.0)
			5:
				noise = lerpf(noise, rng.randf_range(-1.0, 1.0), 0.61)
				var boom := sin(TAU * (74.0 * time - 51.0 * time * time)) * exp(-time * 11.0)
				sample = (0.62 * boom + 0.67 * noise * exp(-time * 21.0)) * minf(time * 620.0, 1.0)
			_:
				var frequency := 870.0 if style == 3 else 540.0
				var envelope := minf(time * 150.0, 1.0) * pow(maxf(0.0, 1.0 - time / seconds), 1.6)
				sample = sin(TAU * time * frequency) * envelope * 0.8
		buffer.encode_s16(i * 2, int(clampf(sample, -1, 1) * 25500.0))
	var stream := AudioStreamWAV.new()
	stream.format = AudioStreamWAV.FORMAT_16_BITS
	stream.mix_rate = SAMPLE_RATE
	stream.data = buffer
	if loop:
		stream.loop_mode = AudioStreamWAV.LOOP_FORWARD
		stream.loop_end = frames
	return stream
