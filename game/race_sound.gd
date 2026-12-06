class_name RaceSound
extends Node

const SAMPLE_RATE := 22050
var motor: AudioStreamPlayer
var tires: AudioStreamPlayer
var cue: AudioStreamPlayer

func setup() -> void:
	motor = _voice(_synth(0, 1.0, true), -34.0)
	tires = _voice(_synth(1, 1.0, true), -60.0)
	cue = _voice(null, -12.0)
	motor.play()
	tires.play()

func _voice(stream: AudioStream, volume: float) -> AudioStreamPlayer:
	var sound := AudioStreamPlayer.new()
	sound.stream = stream
	sound.volume_db = volume
	add_child(sound)
	return sound

func drive(car: RacerSim.Car, delta: float, active: bool) -> void:
	var kph := car.velocity.length() * 3.6
	var band := fposmod(maxf(0.0, kph - 15.0), 43.0) / 43.0
	var power := 0.72 + minf(kph / 380.0, 0.58) + band * minf(kph / 82.0, 1.0) * 0.64
	if car.boost:
		power += 0.15
	motor.pitch_scale = lerpf(motor.pitch_scale, power, minf(1.0, delta * 15.0))
	motor.volume_db = lerpf(motor.volume_db, -35.0 + minf(kph / 13.0, 14.0) if active else -39.0, minf(1.0, delta * 6.0))
	var target := -23.0 if car.drifting else (-35.0 if car.dirt else -64.0)
	tires.volume_db = lerpf(tires.volume_db, target if active else -64.0, minf(1.0, delta * 15.0))
	tires.pitch_scale = clampf(0.7 + kph / 210.0, 0.7, 1.5)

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
