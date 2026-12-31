class_name Air
extends RefCounted
## Sunlight scattered by the air, worked out like in sky.gdshader: small molecules (Rayleigh) make the sky blue,
## haze (Mie) makes the bright ring around the sun, ozone keeps the zenith blue at dusk. Lengths in km.
## Here only what the lamps and the fog need: the colour of the sun and of the horizon.

const EARTH := 6371.0
const TOP := 60.0
const RAYLEIGH := Vector3(0.0058, 0.0135, 0.0331)
const OZONE := Vector3(0.00065, 0.00188, 0.000085)
const STEPS := 8


## How many times the air straight above lies in the way; `mu` is the sine of the height above the horizon.
static func mass(mu: float) -> float:
	if mu < 0.0:
		return 38.0 * exp(-mu * 45.0)
	return 1.0 / (mu + 0.50572 * pow(rad_to_deg(asin(clampf(mu, 0.0, 1.0))) + 6.07995, -1.6364))


## What is left of light that comes in at this angle, at a height above the ground.
static func passing(mu: float, height: float, haze: float) -> Vector3:
	var far := mass(mu + sqrt(2.0 * height / EARTH))
	var away := RAYLEIGH * 8.0 * exp(-height / 8.0) + Vector3.ONE * haze * 1.1 * 1.2 * exp(-height / 1.2) + OZONE * 15.0 * smoothstep(35.0, 15.0, height)
	return Vector3(exp(-away.x * far), exp(-away.y * far), exp(-away.z * far))


## Light of the sky in one direction for a sun of brightness 1.
static func sky(look: Vector3, sun: Vector3, haze: float) -> Vector3:
	var mu := maxf(look.y, 0.0)
	var far := minf(TOP, sqrt(EARTH * EARTH * mu * mu + 2.0 * EARTH * TOP) - EARTH * mu)
	var cosine := look.dot(sun)
	var molecules := 0.0597 * (1.0 + cosine * cosine)
	var drops := phase(cosine)
	var sum := Vector3.ZERO
	var before := 0.0
	var depth := Vector3.ZERO
	for i in STEPS:
		var end := far * pow((i + 1.0) / STEPS, 2.0)
		var at := (before + end) * 0.5
		var length := end - before
		before = end
		var height := at * mu + at * at / (2.0 * EARTH)
		var r := RAYLEIGH * exp(-height / 8.0)
		var m := haze * exp(-height / 1.2)
		var step := (r + Vector3.ONE * m * 1.1) * length
		depth += step * 0.5
		var left := Vector3(exp(-depth.x), exp(-depth.y), exp(-depth.z))
		depth += step * 0.5
		var lit := passing(sun.y, height, haze)
		# The last part stands for light that was scattered more than once
		sum += lit * left * (r * molecules + Vector3.ONE * m * drops + (r + Vector3.ONE * m) * 0.035) * length
	return sum


static func phase(cosine: float) -> float:
	const G := 0.76
	return 0.1194 * (1.0 - G * G) / (2.0 + G * G) * (1.0 + cosine * cosine) / pow(1.0 + G * G - 2.0 * G * cosine, 1.5)
