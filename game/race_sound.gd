class_name RaceSound
extends Node

const SAMPLE_RATE := 22050
const ASPHALT_SKID := preload("res://game/audio/asphalt_skid.wav")
const QUIET_DB := -68.0
var motor: AudioStreamPlayer
var tires: AudioStreamPlayer
var gravel: AudioStreamPlayer
var cue: AudioStreamPlayer
var contact: AudioStreamPlayer
var _skid_level := 0.0

func setup() -> void:
	motor = _voice(_synth(0, 1.0, true), -34.0)
	var skid_loop := ASPHALT_SKID.duplicate() as AudioStreamWAV
	skid_loop.loop_mode = AudioStreamWAV.LOOP_FORWARD
	skid_loop.loop_end = roundi(skid_loop.get_length() * skid_loop.mix_rate)
	tires = _voice(skid_loop, QUIET_DB)
	gravel = _voice(_synth(1, 1.0, true), QUIET_DB)
	cue = _voice(null, -12.0)
	contact = _voice(_synth(4, 0.23, false), -16.0)
	motor.play()
	tires.play()
	gravel.play()

func _voice(stream: AudioStream, volume: float) -> AudioStreamPlayer:
	var sound := AudioStreamPlayer.new()
	sound.stream = stream
	sound.volume_db = volume
	add_child(sound)
	return sound

func drive(car: RacerSim.Car, delta: float, active: bool) -> void:
	var speed := car.velocity.length()
	var kph := speed * 3.6
	var band := fposmod(maxf(0.0, kph - 15.0), 43.0) / 43.0
	var power := 0.72 + minf(kph / 380.0, 0.58) + band * minf(kph / 82.0, 1.0) * 0.64
	if car.boost:
		power += 0.15
	motor.pitch_scale = lerpf(motor.pitch_scale, power * car.spec.engine_pitch, minf(1.0, delta * 15.0))
	motor.volume_db = lerpf(motor.volume_db, -35.0 + minf(kph / 13.0, 14.0) if active else -39.0, minf(1.0, delta * 6.0))

	var squeal := 0.0
	var gravel_db := QUIET_DB
	if active and not car.retired and car.finished_at == 0.0:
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

func bump(strength: float) -> void:
	if strength < 0.115 or (contact.playing and contact.get_playback_position() < 0.1):
		return
	contact.volume_db = lerpf(-27.0, -12.0, strength)
	contact.pitch_scale = lerpf(1.22, 0.90, strength)
	contact.play()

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
				var wobble := sin(phase * 7.0) * 0.16
				sample = sin(phase * 61.0 + wobble) * 0.56 + sin(phase * 122.0) * 0.18 \
					+ sin(phase * 183.0 + wobble) * 0.14 + sin(phase * 37.0) * 0.10
			1:
				noise = lerpf(noise, rng.randf_range(-1.0, 1.0), 0.38)
				sample = noise * 0.76 + sin(TAU * time * 210.0) * 0.10 * (1.0 + noise)
			4:
				noise = lerpf(noise, rng.randf_range(-1.0, 1.0), 0.45)
				var thud := sin(TAU * (81.0 * time - 92.0 * time * time)) * exp(-time * 26.0)
				var rattle := (noise * 0.48 + sin(TAU * time * 156.0) * 0.14) * exp(-time * 37.0)
				sample = (thud * 0.67 + rattle) * minf(time * 480.0, 1.0)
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
