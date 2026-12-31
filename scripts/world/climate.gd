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
const DESERT_CHANCES := [0.6, 0.2, 0.05, 0.03, 0.12]  ## there the fog is a dust storm
const DUST := Color(0.66, 0.5, 0.33)
const CHANGE_SECONDS := 40.0
const SOAK_SECONDS := 60.0
const DRY_SECONDS := 220.0
const REFRESH := 0.5  ## seconds between updates of sky and light
const SUNLIGHT := 13.5  ## brightness of the sun above the air, for the sky
const SUN_LAYER := 128  ## render layer 8: cameras without it see neither the sun nor its costly shadows

static var rain := 0.0  ## 0..1, what falls right now anywhere outside

var hours := 9.0
var day := 1
var weather := Weather.CLEAR
var desert := false:  ## the camera is out on the desert road
	set(value):
		desert = value
		if is_inside_tree():
			_refresh()
var automatic := true  ## weather changes by itself
var clock_running := true
var clouds := 0.36
var fog := 0.0
var darkness := 0.0  ## 0 day .. 1 night
var lamps_on := false
var wet_ground: ShaderMaterial
var rng := RandomNumberGenerator.new()

var mirror_environment: Environment  ## the same air without the film look, for mirrors
var ground_environment: Environment  ## the same for PlanarMirror, brighter because the sun is left out there
var in_closed_room := Callable()  ## says whether a place sees nothing of the street
var _indoors := false
var blur := MotionBlur.new()

var _next_change := 300.0
var _since_refresh := 0.0
var _flash := 0.0
var _next_bolt := 8.0
var _thunder_in := -1.0
var _light: DirectionalLight3D
var mist := 0.0  ## 0..1, low mist over lawns and water
var _mist := FogVolume.new()
var _env: Environment
var _sky: ShaderMaterial
var _drops: GPUParticles3D
var _drop_material: StandardMaterial3D
var _splashes: GPUParticles3D
var _leaves: GPUParticles3D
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
	_sky.set_shader_parameter("cloud_light", preload("res://assets/sky/clouds_light.res"))
	_sky.set_shader_parameter("cloud_shape", preload("res://assets/sky/clouds_shape.res"))
	_sky.set_shader_parameter("wisps", Surfaces.noise())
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
	_env.tonemap_mode = Environment.TONE_MAPPER_AGX  # bright things fade to white softly instead of being cut off
	_env.tonemap_agx_white = 9.0
	_env.tonemap_agx_contrast = 1.32
	_env.glow_enabled = true
	_env.glow_intensity = 0.35
	_env.ssil_radius = 4.0
	_env.ssil_intensity = 0.8
	_env.ssao_radius = 1.1
	_env.ssao_intensity = 2.2
	_env.ssao_power = 1.5
	_env.ssao_light_affect = 0.15
	_env.fog_enabled = true
	_env.fog_sky_affect = 0.0
	_env.fog_aerial_perspective = 0.75  # far houses fade into the piece of sky behind them, not into one colour
	_env.fog_sun_scatter = 0.12
	mirror_environment = _env.duplicate()
	mirror_environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	mirror_environment.glow_enabled = false
	mirror_environment.ssao_enabled = false
	_env.glow_map = _lens_dust()
	_env.glow_map_strength = 0.45
	_env.sdfgi_use_occlusion = true
	_env.sdfgi_min_cell_size = 0.25
	_env.sdfgi_energy = 1.9  # as bright in the shade as the plain sky light it replaces
	_env.sdfgi_y_scale = Environment.SDFGI_Y_SCALE_75_PERCENT
	_env.volumetric_fog_length = 90.0
	_env.volumetric_fog_anisotropy = 0.55
	_env.volumetric_fog_ambient_inject = 0.6
	_env.volumetric_fog_sky_affect = 0.0
	_env.volumetric_fog_temporal_reprojection_enabled = true
	_env.adjustment_enabled = true
	_env.adjustment_color_correction = ColorGrade.film()
	ground_environment = mirror_environment.duplicate()
	var vapour := ShaderMaterial.new()
	vapour.shader = load("res://assets/shaders/mist.gdshader")
	vapour.set_shader_parameter(&"noise", Surfaces.noise())
	_mist.name = "Mist"
	_mist.material = vapour
	_mist.size = Vector3(130, 5, 130)
	_mist.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_mist)
	var holder := WorldEnvironment.new()
	holder.environment = _env
	var effects := Compositor.new()
	effects.compositor_effects = [blur]
	holder.compositor = effects
	add_child(holder)
	_light = DirectionalLight3D.new()
	_light.shadow_enabled = true
	_light.layers = SUN_LAYER
	_light.light_angular_distance = 0.5  # shadows get softer with the distance to what casts them
	_light.directional_shadow_mode = DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS
	_light.directional_shadow_max_distance = 110.0
	_light.directional_shadow_blend_splits = true  # no line on the road where one picture ends
	_light.directional_shadow_fade_start = 0.85
	_light.directional_shadow_pancake_size = 400.0  # houses in front of the picture keep their real distance; else the soft filter lost their shadows in the morning
	_light.shadow_bias = 0.05
	_light.shadow_normal_bias = 1.4
	_light.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(_light)


func is_indoors() -> bool:
	return _indoors


## Specks and smears on the glass, seen only where something bright glows.
static func _lens_dust() -> ImageTexture:
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var image := Image.create_empty(256, 144, false, Image.FORMAT_L8)
	image.fill(Color(0.35, 0.35, 0.35))
	for i in 150:
		var middle := Vector2(rng.randf() * 256.0, rng.randf() * 144.0)
		var radius := 1.0 + 9.0 * pow(rng.randf(), 3.0)
		var bright := rng.randf_range(0.1, 0.45)
		for y in range(maxi(int(middle.y - radius), 0), mini(int(middle.y + radius) + 1, 144)):
			for x in range(maxi(int(middle.x - radius), 0), mini(int(middle.x + radius) + 1, 256)):
				var spot := image.get_pixel(x, y).r + bright * smoothstep(radius, radius * 0.6, middle.distance_to(Vector2(x, y)))
				image.set_pixel(x, y, Color(spot, spot, spot))
	return ImageTexture.create_from_image(image)


func _apply_graphics() -> void:
	var drops: int = [900, 1700, 2600][Settings.graphics]
	if _drops.amount != drops:  # setting it starts the rain anew
		_drops.amount = drops
	_env.ssao_enabled = Settings.graphics == Settings.Graphics.HIGH  # soft shade in corners and under things
	_env.ssil_enabled = Settings.graphics == Settings.Graphics.HIGH  # light thrown back by what is next to it
	_env.sdfgi_enabled = Settings.bounced_light and Settings.graphics == Settings.Graphics.HIGH
	_mist.visible = Settings.graphics == Settings.Graphics.HIGH
	# High: four pictures, the first for the 9 metres around the eye, the last so far that houses down the street have shadows
	var far: float = [60.0, 90.0, 190.0][Settings.graphics]
	_light.directional_shadow_max_distance = 24.0 if _indoors else far
	_light.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL if _indoors else (DirectionalLight3D.SHADOW_PARALLEL_4_SPLITS if Settings.graphics == Settings.Graphics.HIGH else DirectionalLight3D.SHADOW_PARALLEL_2_SPLITS)
	_light.directional_shadow_split_1 = 0.05 if Settings.graphics == Settings.Graphics.HIGH else 0.15
	_light.directional_shadow_split_2 = 0.14
	_light.directional_shadow_split_3 = 0.4
	_light.light_angular_distance = 0.5 if Settings.graphics == Settings.Graphics.HIGH and not _indoors else 0.0
	_env.volumetric_fog_enabled = Settings.graphics == Settings.Graphics.HIGH
	blur.enabled = Settings.motion_blur and Settings.graphics == Settings.Graphics.HIGH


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
	_build_splashes()
	_build_leaves()
	_apply_graphics()
	Settings.changed.connect(_apply_graphics)
	_rain_sound = AudioStreamPlayer.new()
	_rain_sound.stream = SoundBank.rain()
	add_child(_rain_sound)
	_thunder = AudioStreamPlayer.new()
	_thunder.stream = SoundBank.one_shot(&"thunder")
	add_child(_thunder)


## Where drops hit the ground around the camera.
func _build_splashes() -> void:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(9, 0.0, 9)
	process.gravity = Vector3.ZERO
	process.collision_mode = ParticleProcessMaterial.COLLISION_HIDE_ON_CONTACT
	process.scale_min = 0.5
	var growth := Curve.new()
	growth.add_point(Vector2(0, 0.2))
	growth.add_point(Vector2(1, 1.0))
	var sizes := CurveTexture.new()
	sizes.curve = growth
	process.scale_curve = sizes
	var fade := Gradient.new()
	fade.set_color(0, Color(1, 1, 1, 1))
	fade.set_color(1, Color(1, 1, 1, 0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	process.color_ramp = ramp
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.vertex_color_use_as_albedo = true
	mat.albedo_texture = Effects.puff()
	mat.albedo_color = Color(0.85, 0.88, 0.92, 0.32)
	var quad := QuadMesh.new()
	quad.size = Vector2(0.075, 0.05)
	quad.center_offset = Vector3(0, 0.02, 0)
	quad.material = mat
	_splashes = _around_camera(process, quad, 0.22, AABB(Vector3(-12, -1, -12), Vector3(24, 3, 24)))
	_splashes.name = "Splashes"
	_splashes.amount = 420


## Single leaves that sail through the park.
func _build_leaves() -> void:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = Vector3(14, 2.0, 14)
	process.direction = Vector3(1, -0.6, 0.3)
	process.spread = 25.0
	process.initial_velocity_min = 0.3
	process.initial_velocity_max = 0.9
	process.gravity = Vector3(0.05, -0.09, 0)
	process.angle_max = 360.0
	process.angular_velocity_min = -120.0
	process.angular_velocity_max = 120.0
	process.turbulence_enabled = true
	process.turbulence_noise_strength = 0.6
	process.turbulence_noise_scale = 5.0
	process.color = Color(0.4, 0.42, 0.12)
	process.hue_variation_min = -0.09
	process.hue_variation_max = 0.03
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	var leaf := PrismMesh.new()
	leaf.size = Vector3(0.05, 0.07, 0.002)
	leaf.material = mat
	_leaves = _around_camera(process, leaf, 7.0, AABB(Vector3(-25, -10, -25), Vector3(50, 20, 50)))
	_leaves.name = "Leaves"
	_leaves.amount = 26


func _around_camera(process: ParticleProcessMaterial, mesh: Mesh, lifetime: float, bounds: AABB) -> GPUParticles3D:
	var node := GPUParticles3D.new()
	node.lifetime = lifetime
	node.local_coords = false
	node.process_material = process
	node.draw_pass_1 = mesh
	node.visibility_aabb = bounds
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.emitting = false
	node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	add_child(node)
	return node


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
	return "Dust storm" if desert and weather == Weather.FOG else NAMES[weather]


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
	var chances := DESERT_CHANCES if desert else CHANCES
	for kind in chances.size():
		roll -= chances[kind]
		if roll <= 0.0:
			if kind == Weather.FOG and hours > 10.0 and hours < 21.0 and not desert:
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
	var aerosol := 0.004 + 0.012 * fog + 0.004 * clouds
	# White light, minus what the air takes away: about 5600 K at noon, orange when it is low
	var left := Air.passing(maxf(sun.y, 0.035), 0.0, aerosol)
	left /= maxf(left.x, 0.001)
	_light.light_color = Color(1.0, left.y, left.z).linear_to_srgb().lerp(Color(1.0, 0.62, 0.36), 0.35 * dusk) if by_day else Color(0.6, 0.72, 1.0)
	_light.light_energy = 2.5 * smoothstep(-0.03, 0.28, sun.y) * lerpf(1.0, 0.12, gloom) if by_day \
			else 0.2 * moonlit * lerpf(1.0, 0.15, gloom)

	var top := Color(0.02, 0.03, 0.075).lerp(Color(0.2, 0.4, 0.72), daylight)
	top = top.lerp(Color(0.16, 0.2, 0.42), dusk * 0.6)
	var horizon := Color(0.06, 0.075, 0.125).lerp(Color(0.68, 0.76, 0.82), daylight).lerp(Color(0.95, 0.52, 0.28), dusk * 0.55)
	var gray := Color(0.03, 0.033, 0.04).lerp(Color(0.5, 0.53, 0.56), daylight)
	top = top.lerp(gray * 0.8, gloom * 0.85)
	horizon = horizon.lerp(gray, maxf(gloom * 0.85, fog * 0.9))
	var bright := Color(0.05, 0.055, 0.075).lerp(Color(1.25, 1.2, 1.12), daylight).lerp(Color(1.3, 0.82, 0.58), dusk * 0.75) * lerpf(1.0, 0.55, gloom) * lerpf(0.4, 1.0, maxf(smoothstep(-0.1, 0.16, sun.y), moonlit))
	var shaded := Color(0.02, 0.024, 0.036).lerp(Color(0.52, 0.58, 0.68), daylight).lerp(Color(0.34, 0.32, 0.44), dusk * 0.7).lerp(gray * 0.75, gloom)
	# By day the shader works the sky out; the gradient keeps the night and gray weather
	var clear := (1.0 - gloom * 0.85) * (1.0 - fog * 0.8) * smoothstep(-0.2, -0.08, sun.y)
	var side := Vector3(sun.z, 0.0, -sun.x).normalized() if Vector2(sun.x, sun.z).length() > 0.01 else Vector3.RIGHT
	var glow := Air.sky((side + Vector3(0, 0.03, 0)).normalized(), sun, aerosol) * SUNLIGHT * clear
	var night_top := Color(0.02, 0.03, 0.075).lerp(gray * 0.8, gloom * 0.85)
	var night_rim := Color(0.06, 0.075, 0.125).lerp(gray, maxf(gloom * 0.85, fog * 0.9))
	var fade := smoothstep(-0.3, 0.05, sun.y)
	night_top = night_top * lerpf(1.0, maxf(gloom, fog) , fade)
	night_rim = night_rim * lerpf(1.0, maxf(gloom, fog), fade)
	horizon = (night_rim.srgb_to_linear() + Color(glow.x, glow.y, glow.z)).linear_to_srgb()
	horizon = Color(minf(horizon.r, 1.0), minf(horizon.g, 1.0), minf(horizon.b, 1.0))
	if desert and fog > 0.0:
		var dust := DUST * lerpf(0.05, 1.0, daylight)
		dust.a = 1.0
		horizon = horizon.lerp(dust, fog)
		night_top = night_top.lerp(dust, 0.95 * fog)
		night_rim = night_rim.lerp(dust, fog)
	_sky.set_shader_parameter("top_color", night_top)
	_sky.set_shader_parameter("horizon_color", night_rim)
	_sky.set_shader_parameter("sunlight", SUNLIGHT * clear)
	_sky.set_shader_parameter("aerosol", aerosol)
	_sky.set_shader_parameter("veil", 0.45 * (1.0 - gloom) * (1.0 - fog))
	_sky.set_shader_parameter("ground_color", Color(0.02, 0.022, 0.02).lerp(Color(0.25, 0.27, 0.24), daylight))
	_sky.set_shader_parameter("cloud_bright", Vector3(bright.r, bright.g, bright.b))
	_sky.set_shader_parameter("cloud_dark", Vector3(shaded.r, shaded.g, shaded.b))
	_sky.set_shader_parameter("sun_color", _light.light_color)
	_sky.set_shader_parameter("sun_direction", sun)
	_sky.set_shader_parameter("night", smoothstep(0.65, 0.98, darkness))
	_sky.set_shader_parameter("cover", clouds)
	_sky.set_shader_parameter("drift", fposmod((day * 24.0 + hours) * 0.02, 1.0))
	_sky.set_shader_parameter("haze", fog * 0.9)

	_env.ambient_light_color = Color(0.62, 0.6, 0.68).lerp(Color(0.78, 0.86, 1.0), daylight).lerp(Color(0.8, 0.82, 0.84), gloom * daylight)
	if _indoors:  # lamps, not the sky
		_env.ambient_light_color = Color(0.86, 0.85, 0.82)
	# At night the lamps draw the picture: between them it may be dark
	_env.ambient_light_energy = lerpf(0.6 if _indoors else 0.34, 0.82 if _indoors else 0.86, smoothstep(0.0, 0.75, daylight)) * lerpf(1.0, 0.92, gloom)
	_env.fog_light_color = horizon * lerpf(0.5, 1.0, daylight)  # haze over dark streets must not hide how dark they are
	_env.fog_density = 0.0009 + 0.0035 * rain + 0.024 * fog * fog
	_env.fog_sky_affect = 0.92 * fog + 0.3 * rain
	for property: StringName in [&"ambient_light_color", &"ambient_light_energy", &"fog_light_color", &"fog_density", &"fog_sky_affect"]:
		mirror_environment.set(property, _env.get(property))
		ground_environment.set(property, _env.get(property))
	ground_environment.ambient_light_energy *= 1.0 + _light.light_energy * 0.45
	var morning := smoothstep(4.0, 5.5, hours) * smoothstep(9.0, 7.2, hours)
	var evening := 0.45 * smoothstep(20.0, 22.5, hours) + 0.45 * smoothstep(4.0, 2.0, hours)
	mist = clampf(maxf(morning, evening) * (1.0 - 0.6 * gloom) + 0.35 * SurfaceMap.wetness * (1.0 - rain) + 0.5 * fog, 0.0, 1.0)
	(_mist.material as ShaderMaterial).set_shader_parameter(&"amount", 0.16 * mist)
	_env.fog_height = 2.0  # without volumetric fog only a hint of it
	_env.fog_height_density = 0.0 if _env.volumetric_fog_enabled else 0.03 * mist
	_grade(daylight, dusk, gloom)
	var tint := horizon.lerp(Color.WHITE, 0.25 * daylight)
	_drop_material.albedo_color = Color(tint, 0.34)

	# For smoke, which is not lit by the engine
	var beam := _light.light_color.srgb_to_linear() * _light.light_energy * 0.42
	var fill := _env.ambient_light_color.srgb_to_linear() * _env.ambient_light_energy * lerpf(0.42, 0.75, daylight)
	RenderingServer.global_shader_parameter_set(&"sun_way", source)
	RenderingServer.global_shader_parameter_set(&"sun_light", Vector3(beam.r, beam.g, beam.b))
	RenderingServer.global_shader_parameter_set(&"sky_shine", Vector3(fill.r, fill.g, fill.b))

	var wet := SurfaceMap.wetness
	RenderingServer.global_shader_parameter_set(&"wetness", wet)
	RenderingServer.global_shader_parameter_set(&"film_roughness", _asphalt_roughness())
	RenderingServer.global_shader_parameter_set(&"raining", rain)
	if wet_ground:
		wet_ground.set_shader_parameter(&"wet", wet)
	var lamps := darkness > 0.45 or (gloom > 0.9 and darkness > 0.25)
	if lamps != lamps_on:
		lamps_on = lamps
		lamps_changed.emit(lamps)


## Haze that beams of light show up in, and the look of the film for this hour.
func _grade(daylight: float, dusk: float, gloom: float) -> void:
	_env.volumetric_fog_density = lerpf(0.017, 0.0016, daylight) + 0.004 * dusk + 0.004 * rain + 0.003 * fog
	_env.volumetric_fog_albedo = Color(0.86, 0.88, 0.92)
	_light.light_volumetric_fog_energy = 1.0 + 1.2 * dusk
	_env.glow_intensity = lerpf(0.35, 0.5, darkness)
	_env.adjustment_saturation = 1.2 + 0.1 * dusk - 0.14 * gloom - 0.06 * fog
	_env.adjustment_contrast = 1.0  # more would swallow the dark road and the cabin; the curve of ColorGrade does it softly


func _process(dt: float) -> void:
	if _flash > 0.0:
		_flash = maxf(0.0, _flash - dt * 3.0)
		_env.background_energy_multiplier = 1.0 + 2.5 * _flash * _flash
	var camera := get_viewport().get_camera_3d()
	_drops.emitting = rain > 0.02 and camera != null
	if camera:
		_mist.global_position = Vector3(snappedf(camera.global_position.x, 4.0), 2.4, snappedf(camera.global_position.z, 4.0))
	if camera and in_closed_room.is_valid() and Engine.get_process_frames() % 15 == 0:
		var inside: bool = in_closed_room.call(camera.global_position)
		if inside != _indoors:
			_indoors = inside
			_apply_graphics()
	_splashes.emitting = _drops.emitting and Settings.graphics > Settings.Graphics.LOW and camera.global_position.y < 12.0
	_leaves.emitting = camera != null and Settings.graphics > Settings.Graphics.LOW and Ambience.nature(camera.global_position) > 0.85
	if _leaves.emitting:
		_leaves.global_position = camera.global_position + Vector3(0, 2.5, 0)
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
	_splashes.amount_ratio = rain
	var ahead := -camera.global_basis.z * Vector3(1, 0, 1)
	_splashes.global_position = Vector3(at.x, 0.03, at.z) + ahead.normalized() * 6.0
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
	return lerpf(0.93, 0.2, smoothstep(0.0, 0.9, SurfaceMap.wetness))
