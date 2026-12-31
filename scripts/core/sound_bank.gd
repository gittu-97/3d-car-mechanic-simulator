class_name SoundBank
extends RefCounted
## Synthesises every sound effect once and caches it. No audio files needed.

const RATE := 22050
const BIRDS := 6  ## different songs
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


## Many cars far away: low noise that swells and fades.
static func city_hum() -> AudioStreamWAV:
	return _cached("hum", 6.0, true, func(samples: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
		var a := 0.0
		var b := 0.0
		var c := 0.0
		for i in samples.size():
			var round := TAU * i / samples.size()
			a = lerpf(a, rng.randf_range(-1, 1), 0.05)
			b = lerpf(b, a, 0.03)
			c = lerpf(c, a, 0.2)
			samples[i] = (b * 14.0 * (0.8 + 0.2 * sin(round * 2.0)) + c * 0.8 * (0.5 + 0.5 * sin(round * 3.0 + 1.0))) * _seam(i, samples.size()))


static func wind() -> AudioStreamWAV:
	return _cached("wind", 5.0, true, func(samples: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
		var low := 0.0
		var band := 0.0
		for i in samples.size():
			var round := TAU * i / samples.size()
			var gust := 0.55 + 0.3 * sin(round) + 0.15 * sin(round * 3.0 + 2.0)
			var pull := 0.06 + 0.05 * gust
			band += pull * low
			low += pull * (rng.randf_range(-1, 1) - band - 0.35 * low)
			samples[i] = band * 0.9 * gust * _seam(i, samples.size()))


static func crickets() -> AudioStreamWAV:
	return _cached("crickets", 3.0, true, func(samples: PackedFloat32Array, _rng: RandomNumberGenerator) -> void:
		for one: Vector3 in [Vector3(4300, 0.5, 1.0), Vector3(4650, 0.6, 0.6), Vector3(3900, 0.75, 0.45)]:  # tone, seconds between calls, loudness
			for i in samples.size():
				var t := float(i) / RATE
				var call := fposmod(t + one.z, one.y)
				if call < 0.16:
					var pulse := absf(sin(call * PI / 0.032))
					samples[i] += sin(TAU * one.x * t) * pulse * pulse * sin(call / 0.16 * PI) * one.z * 0.4)


## Water thrown up by tires.
static func hiss() -> AudioStreamWAV:
	return _cached("hiss", 1.2, true, func(samples: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
		var low := 0.0
		for i in samples.size():
			var white := rng.randf_range(-1, 1)
			low = lerpf(low, white, 0.3)
			samples[i] = (white - low) * 0.5 + low * 0.25)


## The unearthly hum of a flying saucer.
static func saucer() -> AudioStreamWAV:
	return _cached("saucer", 2.0, true, func(samples: PackedFloat32Array, _rng: RandomNumberGenerator) -> void:
		for i in samples.size():
			var t := float(i) / RATE
			var throb := 0.6 + 0.4 * sin(TAU * 3.0 * t)
			samples[i] = throb * (0.35 * sin(TAU * 92.0 * t) + 0.25 * sin(TAU * 138.5 * t + 2.0 * sin(TAU * 1.5 * t)) + 0.12 * sin(TAU * 553.0 * t)))


## A few short whistles that glide up and down.
static func bird(index: int) -> AudioStreamWAV:
	return _cached("bird%d" % index, 0.9, false, func(samples: PackedFloat32Array, rng: RandomNumberGenerator) -> void:
		var notes := rng.randi_range(2, 5)
		var base := rng.randf_range(2300.0, 4200.0)
		var bend := rng.randf_range(-900.0, 900.0)
		var trill := rng.randf_range(0.0, 260.0)
		var length := 0.8 / notes
		for note in notes:
			var phase := 0.0
			var high := base * rng.randf_range(0.92, 1.08)
			for i in int(length * 0.75 * RATE):
				var u := i / (length * 0.75 * RATE)
				phase += TAU * (high + bend * u + trill * sin(u * 40.0)) / RATE
				samples[int(note * length * RATE) + i] = sin(phase) * sin(u * PI) * 0.6)


## Fades both ends of a loop of noise a little, so that it does not click.
static func _seam(i: int, count: int) -> float:
	return minf(1.0, minf(i, count - 1 - i) / 300.0)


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
		&"thump": [0.28, 58.0, 18.0, 0.9, 0.12, 30.0, 1.6],  # suspension over a speed bump
		&"bang": [0.3, 92.0, 30.0, 0.7, 0.4, 34.0, 1.1],  # wheel in a pothole
		&"shot": [0.5, 110.0, 30.0, 0.8, 0.7, 12.0, 1.6],
		&"blast": [2.4, 44.0, 3.0, 0.9, 0.12, 2.2, 2.6],
		&"groan": [0.9, 105.0, 3.5, 0.45, 0.1, 4.0, 0.7],
		&"swing": [0.22, 260.0, 30.0, 0.05, 0.3, 14.0, 0.7],
		&"gulp": [0.24, 190.0, 16.0, 0.6, 0.15, 24.0, 0.5],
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
