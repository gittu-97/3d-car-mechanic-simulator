class_name SoundBank
extends RefCounted
## Synthesises every sound effect once and caches it. No audio files needed.

const RATE := 22050
static var _cache: Dictionary[String, AudioStreamWAV] = {}


## Four-cylinder loop recorded "at" 1500 rpm (50 firings per second).
static func engine(hardness: float) -> AudioStreamWAV:
	return _cached("engine%.2f" % hardness, 0.64, true, func(samples: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
		var period := RATE / 50
		var low := 0.0
		for firing in 32:
			# Each cylinder is slightly different, which gives the rumble.
			var strength: float = [1.0, 0.82, 0.94, 0.76][firing % 4] * rng.randf_range(0.94, 1.06)
			for i in period * 2:
				var t := float(i) / RATE
				var pulse := exp(-t * 95.0) * sin(TAU * 78.0 * t) + 0.5 * exp(-t * 150.0) * sin(TAU * 165.0 * t)
				low = lerpf(low, rng.randf_range(-1, 1), 0.25)
				pulse += hardness * exp(-t * 170.0) * (0.55 * sin(TAU * 420.0 * t) + 0.9 * low)
				var index := (firing * period + i) % samples.size()
				samples[index] += pulse * strength * 0.6)


static func starter() -> AudioStreamWAV:
	return _cached("starter", 0.36, true, func(samples: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
		for i in samples.size():
			var t := float(i) / RATE
			var labour := 0.55 + 0.45 * sin(TAU * t / 0.12)
			var whine := fposmod(t * 200.0, 1.0) - 0.5
			samples[i] = labour * (whine * 0.5 + sin(TAU * 600.0 * t) * 0.15 + rng.randf_range(-0.12, 0.12)))


static func skid() -> AudioStreamWAV:
	return _cached("skid", 1.0, true, func(samples: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
		var phase := 0.0
		var wobble := 0.0
		for i in samples.size():
			wobble = lerpf(wobble, rng.randf_range(-1, 1), 0.02)
			phase += TAU * (880.0 + wobble * 900.0) / RATE
			samples[i] = (sin(phase) + 0.4 * sin(phase * 2.02)) * 0.4 + rng.randf_range(-0.15, 0.15))


static func rumble() -> AudioStreamWAV:
	return _cached("rumble", 1.5, true, func(samples: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
		var a := 0.0
		var b := 0.0
		for i in samples.size():
			a = lerpf(a, rng.randf_range(-1, 1), 0.12)
			b = lerpf(b, a, 0.12)
			samples[i] = b * 4.0)


static func rain() -> AudioStreamWAV:
	return _cached("rain", 2.5, true, func(samples: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
		var a := 0.0
		for i in samples.size():
			var white := rng.randf_range(-1, 1)
			a = lerpf(a, white, 0.45)
			samples[i] = a * 0.5 + (white * 0.6 if rng.randf() < 0.01 else 0.0))


static func horn() -> AudioStreamWAV:
	return _cached("horn", 0.5, true, func(samples: PackedFloat32Array, _rng: RandomNumberGenerator) -> void:
		for i in samples.size():
			var t := float(i) / RATE
			samples[i] = signf(sin(TAU * 400.0 * t)) * 0.25 + signf(sin(TAU * 500.0 * t)) * 0.25)


static func one_shot(key: StringName) -> AudioStreamWAV:
	# length, tone Hz, tone decay, tone level, noise smoothing, noise decay, noise level
	const RECIPES := {
		&"clunk": [0.3, 95.0, 24.0, 0.8, 0.2, 40.0, 1.0],
		&"crash": [0.9, 60.0, 9.0, 0.7, 0.45, 7.0, 0.9],
		&"tick": [0.04, 1900.0, 160.0, 0.5, 0.8, 200.0, 0.3],
		&"gear": [0.15, 170.0, 45.0, 0.5, 0.35, 60.0, 0.6],
		&"shutdown": [0.7, 42.0, 6.0, 0.7, 0.12, 6.0, 0.9],
		&"coin": [0.35, 1760.0, 14.0, 0.4, 0.8, 150.0, 0.25],
		&"ratchet": [0.07, 1250.0, 90.0, 0.35, 0.7, 110.0, 0.7],
		&"rustle": [0.16, 220.0, 40.0, 0.15, 0.35, 25.0, 0.7],
		&"pour": [0.3, 310.0, 9.0, 0.12, 0.4, 5.0, 0.6],
		&"thunder": [3.2, 38.0, 1.6, 0.35, 0.05, 1.3, 3.2],
		&"step": [0.13, 85.0, 40.0, 0.35, 0.25, 45.0, 0.9],
	}
	var r: Array = RECIPES[key]
	return _cached(key, r[0], false, func(samples: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
		var low := 0.0
		for i in samples.size():
			var t := float(i) / RATE
			low = lerpf(low, rng.randf_range(-1, 1), r[4])
			var fade := minf(1.0, (samples.size() - i) / 200.0)
			samples[i] = (sin(TAU * r[1] * t) * exp(-t * r[2]) * r[3] + low * exp(-t * r[5]) * r[6]) * fade)


static func _cached(key: String, seconds: float, loop: bool, fill: Callable) -> AudioStreamWAV:
	if _cache.has(key):
		return _cache[key]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	# Lambdas receive packed arrays by reference, so fill() writes into this one.
	var samples := PackedFloat32Array()
	samples.resize(int(seconds * RATE))
	fill.call(samples, rng)
	var data := PackedByteArray()
	data.resize(samples.size() * 2)
	for i in samples.size():
		data.encode_s16(i * 2, int(clampf(samples[i], -1.0, 1.0) * 32000.0))
	var wav := AudioStreamWAV.new()
	wav.format = AudioStreamWAV.FORMAT_16_BITS
	wav.mix_rate = RATE
	wav.data = data
	if loop:
		wav.loop_mode = AudioStreamWAV.LOOP_FORWARD
		wav.loop_end = samples.size()
	_cache[key] = wav
	return wav
