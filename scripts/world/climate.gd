class_name Climate
extends Node3D
## Clock, sun and moon, sky, weather and what they do to the ground.
## One light is the sun by day and the moon by night, so only one casts shadows.

signal weather_changed(kind: Weather)
signal lamps_changed(on: bool)
signal lightning

enum Weather { CLEAR, CLOUDY, RAIN, STORM, FOG }

const DAY_SECONDS := 2880.0  ## real seconds per day
const NAMES := ["Clear", "Cloudy", "Rain", "Thunderstorm", "Fog"]
## cloud cover, rain, fog
const LOOKS := [Vector3(0.36, 0, 0), Vector3(0.72, 0, 0), Vector3(0.94, 0.55, 0.12), Vector3(1.0, 1.0, 0.2), Vector3(0.62, 0, 1.0)]
const CHANCES := [0.44, 0.27, 0.15, 0.05, 0.09]
const CHANGE_SECONDS := 40.0
const SOAK_SECONDS := 60.0
const DRY_SECONDS := 220.0
const REFRESH := 0.5  ## seconds between updates of sky and light

static var rain := 0.0  ## 0..1, what falls right now anywhere outside

var hours := 9.0
var day := 1
var weather := Weather.CLEAR
var automatic := true  ## weather changes by itself
var clock_running := true
var clouds := 0.36
var fog := 0.0
var darkness := 0.0  ## 0 day .. 1 night
var lamps_on := false
var wet_materials: Array[StandardMaterial3D] = []
var wet_ground: ShaderMaterial
var rng := RandomNumberGenerator.new()

var mirror_environment: Environment  ## the same air without the film look, for mirrors

var _next_change := 300.0
var _since_refresh := 0.0
var _flash := 0.0
var _next_bolt := 8.0
var _thunder_in := -1.0
var _light: DirectionalLight3D
var _env: Environment
var _sky: ShaderMaterial
var _drops: GPUParticles3D
var _drop_material: StandardMaterial3D
var _rain_sound: AudioStreamPlayer
var _thunder: AudioStreamPlayer
var _sheltered := false
var _camera_was := Vector3.ZERO


func _ready() -> void:
	rng.randomize()
	_next_change = rng.randf_range(240, 540)
	rain = 0.0
	SurfaceMap.wetness = 0.0
	_build_sky()
	_build_rain()
	_refresh()


func _build_sky() -> void:
	_sky = ShaderMaterial.new()
	_sky.shader = preload("res://scripts/world/sky.gdshader")
	var noise := FastNoiseLite.new()
	noise.frequency = 0.012
	noise.fractal_octaves = 5
	var texture := NoiseTexture2D.new()
	texture.width = 512
	texture.height = 512
	texture.seamless = true
	texture.generate_mipmaps = true
	texture.noise = noise
	_sky.set_shader_parameter("noise", texture)
	var sky := Sky.new()
	sky.sky_material = _sky
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	sky.process_mode = Sky.PROCESS_MODE_INCREMENTAL
	_env = Environment.new()
	_env.background_mode = Environment.BG_SKY
	_env.sky = sky
	# Mostly neutral fill light: pure sky light turns every shadow blue.
	_env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	_env.ambient_light_sky_contribution = 0.3
	_env.tonemap_mode = Environment.TONE_MAPPER_ACES
	_env.tonemap_white = 6.0
	_env.glow_enabled = true
	_env.glow_intensity = 0.35
	_env.ssao_radius = 1.1
	_env.ssao_intensity = 2.2
	_env.ssao_power = 1.5
	_env.ssao_light_affect = 0.15
	_env.fog_enabled = true
	_env.fog_sky_affect = 0.0
	mirror_environment = _env.duplicate()
	mirror_environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	mirror_environment.glow_enabled = false
	mirror_environment.ssao_enabled = false
	var holder := WorldEnvironment.new()
	holder.environment = _env
	add_child(holder)
	_light = DirectionalLight3D.new()
	_light.shadow_enabled = true
	_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_light.directional_shadow_max_distance = 110.0
	_light.directional_shadow_split_1 = 0.15
	_light.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_light)


func _apply_graphics() -> void:
	var drops: int = [900, 1700, 2600][Settings.graphics]
	if _drops.amount != drops:  # setting it starts the rain anew
		_drops.amount = drops
	_env.ssao_enabled = Settings.graphics == Settings.Graphics.HIGH  # soft shade in corners and under things
	_light.directional_shadow_max_distance = [60.0, 90.0, 110.0][Settings.graphics]


func _build_rain() -> void:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(15, 1.5, 15)
	process.direction = Vector3(0.06, -1, 0.03)
	process.spread = 1.0
	process.initial_velocity_min = 12.0
	process.initial_velocity_max = 15.0
	process.gravity = Vector3.ZERO
	process.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	_drop_material = StandardMaterial3D.new()
	_drop_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	_drop_material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	_drop_material.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	_drop_material.distance_fade_mode = BaseMaterial3D.DISTANCE_FADE_PIXEL_ALPHA
	_drop_material.distance_fade_min_distance = 1.7  # keeps the drops out of the cabin
	_drop_material.distance_fade_max_distance = 3.2
	var streak := QuadMesh.new()
	streak.size = Vector2(0.011, 0.5)
	streak.material = _drop_material
	_drops = GPUParticles3D.new()
	_drops.lifetime = 0.8
	_drops.local_coords = false
	_drops.process_material = process
	_drops.draw_pass_1 = streak
	_drops.visibility_aabb = AABB(Vector3(-40, -30, -40), Vector3(80, 60, 80))
	_drops.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_drops.emitting = false
	_drops.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_drops)
	_apply_graphics()
	Settings.changed.connect(_apply_graphics)
	_rain_sound = AudioStreamPlayer.new()
	_rain_sound.stream = SoundBank.rain()
	add_child(_rain_sound)
	_thunder = AudioStreamPlayer.new()
	_thunder.stream = SoundBank.one_shot(&"thunder")
	add_child(_thunder)


## Keeps rain out of a building. The box is in world space.
func add_roof(center: Vector3, size: Vector3) -> void:
	var box := GPUParticlesCollisionBox3D.new()
	box.size = size
	box.position = center
	add_child(box)


# --- Clock and weather ------------------------------------------------------

func clock_text() -> String:
	return "%02d:%02d" % [int(hours), int(fposmod(hours, 1.0) * 60.0)]


func weather_name() -> String:
	return NAMES[weather]


## Direction to the sun: rises in the east (+X), stands in the south at noon.
func sun_direction() -> Vector3:
	var a := (hours - 6.0) / 12.0 * PI
	return Vector3(cos(a), sin(a) * 0.74, sin(a) * 0.67).normalized()


func set_weather(kind: Weather, instantly := false) -> void:
	var changed := kind != weather
	weather = kind
	_next_change = rng.randf_range(240, 540)
	if instantly:
		var look: Vector3 = LOOKS[kind]
		clouds = look.x
		rain = look.y
		fog = look.z
		SurfaceMap.wetness = 1.0 if rain > 0.0 else 0.0
		_refresh()
	if changed:
		weather_changed.emit(kind)


func set_hours(value: float) -> void:
	hours = fposmod(value, 24.0)
	_refresh()


## Lets time jump forward to the given hour, for resting.
func skip_to(hour: float) -> void:
	var passed := fposmod(hour - hours, 24.0)
	if hour <= hours:
		day += 1
	hours = hour
	if automatic and passed > 2.0:
		set_weather(_draw_weather(), true)
	_refresh()


func _draw_weather() -> Weather:
	var roll := rng.randf()
	for kind in CHANCES.size():
		roll -= CHANCES[kind]
		if roll <= 0.0:
			if kind == Weather.FOG and hours > 10.0 and hours < 21.0:
				return Weather.CLOUDY  # fog belongs to the night and the morning
			return kind as Weather
	return Weather.CLEAR


func _physics_process(dt: float) -> void:
	if clock_running:
		hours += dt * 24.0 / DAY_SECONDS
		if hours >= 24.0:
			hours -= 24.0
			day += 1
	if automatic:
		_next_change -= dt
		if _next_change <= 0.0:
			set_weather(_draw_weather())
	var look: Vector3 = LOOKS[weather]
	var step := dt / CHANGE_SECONDS
	clouds = move_toward(clouds, look.x, step)
	fog = move_toward(fog, look.z, step)
	# Rain only falls from a closed sky
	rain = move_toward(rain, look.y if clouds > 0.8 else 0.0, step * 1.5)
	if rain > 0.05:
		SurfaceMap.wetness = minf(1.0, SurfaceMap.wetness + rain * 1.6 * dt / SOAK_SECONDS)
	else:
		SurfaceMap.wetness = maxf(0.0, SurfaceMap.wetness - dt / DRY_SECONDS)
	_since_refresh += dt
	if _since_refresh >= REFRESH:
		_refresh()
	_storm(dt)


func _storm(dt: float) -> void:
	if _thunder_in > 0.0:
		_thunder_in -= dt
		if _thunder_in <= 0.0:
			_thunder.pitch_scale = rng.randf_range(0.75, 1.1)
			_thunder.volume_linear = rng.randf_range(0.5, 1.0)
			_thunder.play()
	if weather != Weather.STORM or rain < 0.6:
		return
	_next_bolt -= dt
	if _next_bolt <= 0.0:
		_next_bolt = rng.randf_range(7, 22)
		_thunder_in = rng.randf_range(0.6, 3.0)
		_flash = 1.0
		lightning.emit()


# --- Looks ------------------------------------------------------------------

func _refresh() -> void:
	_since_refresh = 0.0
	var sun := sun_direction()
	var daylight := smoothstep(-0.16, 0.2, sun.y)
	darkness = 1.0 - daylight
	var dusk := smoothstep(-0.2, 0.02, sun.y) * smoothstep(0.38, 0.06, sun.y) * (1.0 - 0.8 * smoothstep(0.5, 0.95, clouds))
	var gloom := smoothstep(0.5, 1.0, clouds)
	var moonlit := smoothstep(-0.06, -0.22, sun.y)
	var by_day := sun.y > -0.06
	var source := sun if by_day else -sun
	_light.basis = Basis.looking_at(-source, Vector3.UP if absf(source.y) < 0.99 else Vector3.RIGHT)
	_light.light_color = Color(1.0, 0.95, 0.86).lerp(Color(1.0, 0.55, 0.28), dusk) if by_day else Color(0.6, 0.72, 1.0)
	_light.light_energy = 1.7 * smoothstep(-0.03, 0.22, sun.y) * lerpf(1.0, 0.12, gloom) if by_day \
			else 0.24 * moonlit * lerpf(1.0, 0.15, gloom)

	var top := Color(0.02, 0.03, 0.075).lerp(Color(0.2, 0.4, 0.72), daylight)
	var horizon := Color(0.06, 0.075, 0.125).lerp(Color(0.68, 0.76, 0.82), daylight).lerp(Color(0.95, 0.52, 0.28), dusk * 0.55)
	var gray := Color(0.03, 0.033, 0.04).lerp(Color(0.5, 0.53, 0.56), daylight)
	top = top.lerp(gray * 0.8, gloom * 0.85)
	horizon = horizon.lerp(gray, maxf(gloom * 0.85, fog * 0.9))
	var bright := Color(0.05, 0.055, 0.075).lerp(Color(0.95, 0.95, 0.95), daylight).lerp(Color(1.0, 0.66, 0.46), dusk * 0.8)
	bright = bright.lerp(gray * 1.15, gloom * 0.9)
	_sky.set_shader_parameter("top_color", top)
	_sky.set_shader_parameter("horizon_color", horizon)
	_sky.set_shader_parameter("ground_color", Color(0.02, 0.022, 0.02).lerp(Color(0.25, 0.27, 0.24), daylight))
	_sky.set_shader_parameter("cloud_bright", bright)
	_sky.set_shader_parameter("cloud_dark", bright.lerp(gray * 0.75, 0.8))
	_sky.set_shader_parameter("sun_color", _light.light_color)
	_sky.set_shader_parameter("sun_direction", sun)
	_sky.set_shader_parameter("night", smoothstep(0.65, 0.98, darkness))
	_sky.set_shader_parameter("cover", clouds)
	_sky.set_shader_parameter("drift", Vector2(day * 24.0 + hours, (day * 24.0 + hours) * 0.4) * 0.09)

	_env.ambient_light_color = Color(0.42, 0.52, 0.8).lerp(Color(0.86, 0.86, 0.84), daylight)
	_env.ambient_light_energy = lerpf(0.36, 0.68, daylight) * lerpf(1.0, 0.92, gloom)
	_env.fog_light_color = horizon
	_env.fog_density = 0.0011 + 0.0035 * rain + 0.024 * fog * fog
	_env.fog_sky_affect = 0.92 * fog + 0.3 * rain
	for property: StringName in [&"ambient_light_color", &"ambient_light_energy", &"fog_light_color", &"fog_density", &"fog_sky_affect"]:
		mirror_environment.set(property, _env.get(property))
	var tint := horizon.lerp(Color.WHITE, 0.25 * daylight)
	_drop_material.albedo_color = Color(tint, 0.34)

	var wet := SurfaceMap.wetness
	for mat in wet_materials:
		mat.roughness = lerpf(0.93, 0.2, smoothstep(0.0, 0.9, wet))
		mat.metallic_specular = lerpf(0.5, 0.75, wet)
		mat.albedo_color = Color.WHITE.lerp(Color(0.5, 0.5, 0.52), wet)
	if wet_ground:
		wet_ground.set_shader_parameter(&"wet", wet)
	var lamps := darkness > 0.45 or (gloom > 0.9 and darkness > 0.25)
	if lamps != lamps_on:
		lamps_on = lamps
		lamps_changed.emit(lamps)


func _process(dt: float) -> void:
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - dt * 3.0)
		_env.background_energy_multiplier = 1.0 + 2.5 * _flash * _flash
	var camera := get_viewport().get_camera_3d()
	_drops.emitting = rain > 0.02 and camera != null
	if not _drops.emitting:
		if _rain_sound.playing:
			_rain_sound.stop()
		return
	_drops.amount_ratio = rain
	var at := camera.global_position
	var velocity := (at - _camera_was) / maxf(dt, 0.001)
	_camera_was = at
	if velocity.length() > 80.0:
		velocity = Vector3.ZERO
	_drops.global_position = Vector3(at.x, maxf(at.y, 0.0) + 8.0, at.z) + Vector3(velocity.x, 0, velocity.z) * 0.45
	if not _rain_sound.playing:
		_rain_sound.play()
	if Engine.get_process_frames() % 10 == 0:
		_sheltered = is_sheltered(at)
	var level := rain * (0.16 if _sheltered else 0.42)
	_rain_sound.volume_linear = lerpf(_rain_sound.volume_linear, level, 1.0 - exp(-4.0 * dt))


## True under a roof.
func is_sheltered(at: Vector3) -> bool:
	var ray := PhysicsRayQueryParameters3D.create(at, at + Vector3.UP * 12.0, Layers.WORLD)
	return not get_world_3d().direct_space_state.intersect_ray(ray).is_empty()


# --- Saving -----------------------------------------------------------------

func to_dict() -> Dictionary:
	return {"hours": hours, "day": day, "weather": weather, "wetness": SurfaceMap.wetness}


func from_dict(data: Dictionary) -> void:
	hours = fposmod(float(data.get("hours", 9.0)), 24.0)
	day = maxi(1, int(data.get("day", 1)))
	set_weather(clampi(int(data.get("weather", 0)), 0, Weather.size() - 1) as Weather, true)
	SurfaceMap.wetness = clampf(float(data.get("wetness", 0.0)), 0.0, 1.0)
	_refresh()


func _asphalt_roughness() -> float:
	return wet_materials[0].roughness
