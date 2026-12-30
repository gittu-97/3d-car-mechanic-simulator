class_name Effects
extends Node3D
## Short bursts of particles from a pool: made once, moved to where they are needed and used again.

const KINDS := {  # how many wait, particles in one burst, seconds
	&"sparks": [4, 28, 0.7],
	&"dust": [4, 14, 1.3],
	&"shards": [2, 22, 1.1],
}

static var _here: Effects

var bursts := 0
var _pool: Dictionary[StringName, Array] = {}
var _next: Dictionary[StringName, int] = {}


func _ready() -> void:
	_here = self
	for kind: StringName in KINDS:
		_pool[kind] = []
		_next[kind] = 0
		var process := _process_of(kind)
		var mesh := _mesh_of(kind)
		for i: int in KINDS[kind][0]:
			var node := GPUParticles3D.new()
			node.emitting = false
			node.one_shot = true
			node.explosiveness = 0.95
			node.amount = KINDS[kind][1]
			node.lifetime = KINDS[kind][2]
			node.process_material = process
			node.draw_pass_1 = mesh
			node.visibility_aabb = AABB(Vector3(-5, -2, -5), Vector3(10, 6, 10))
			node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			node.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
			node.transform_align = GPUParticles3D.TRANSFORM_ALIGN_Y_TO_VELOCITY if kind == &"sparks" else GPUParticles3D.TRANSFORM_ALIGN_DISABLED
			add_child(node)
			_pool[kind].append(node)


func _exit_tree() -> void:
	if _here == self:
		_here = null


## Starts one burst. The oldest of its kind is taken when all are busy.
static func burst(kind: StringName, at: Vector3) -> void:
	if _here == null or Settings.graphics == Settings.Graphics.LOW:
		return
	var pool := _here._pool[kind]
	var node: GPUParticles3D = pool[_here._next[kind]]
	_here._next[kind] = (_here._next[kind] + 1) % pool.size()
	node.global_position = at
	node.restart()
	_here.bursts += 1


static func _process_of(kind: StringName) -> ParticleProcessMaterial:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_SPHERE
	process.emission_sphere_radius = 0.18
	process.direction = Vector3.UP
	process.spread = 75.0
	process.initial_velocity_min = 1.5
	process.initial_velocity_max = 5.5
	process.scale_min = 0.5
	process.scale_max = 1.2
	var fade := Gradient.new()
	match kind:
		&"sparks":
			process.gravity = Vector3(0, -9.8, 0)
			fade.set_color(0, Color(1.0, 0.62, 0.2))
			fade.set_color(1, Color(1.0, 0.25, 0.05, 0.0))
		&"shards":
			process.gravity = Vector3(0, -9.8, 0)
			process.angle_max = 360.0
			process.angular_velocity_min = -500.0
			process.angular_velocity_max = 500.0
			fade.set_color(0, Color(0.75, 0.85, 0.85, 0.8))
			fade.set_color(1, Color(0.75, 0.85, 0.85, 0.5))
		&"dust":
			process.gravity = Vector3(0, 0.2, 0)
			process.initial_velocity_max = 2.0
			process.damping_min = 1.0
			process.damping_max = 2.0
			process.scale_min = 0.6
			process.scale_max = 1.6
			fade.set_color(0, Color(0.42, 0.39, 0.35, 0.12))
			fade.set_color(1, Color(0.42, 0.39, 0.35, 0.0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = fade
	process.color_ramp = ramp
	return process


static func _mesh_of(kind: StringName) -> Mesh:
	var quad := QuadMesh.new()
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.cull_mode = BaseMaterial3D.CULL_DISABLED
	match kind:
		&"sparks":
			quad.size = Vector2(0.014, 0.16)
			mat.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
			mat.albedo_color = Color(1.6, 1.5, 1.3)
		&"shards":
			quad.size = Vector2(0.03, 0.04)
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
		&"dust":
			quad.size = Vector2.ONE * 0.8
			mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
			mat.albedo_texture = puff()
	quad.material = mat
	return quad


static var _puff: GradientTexture2D

## Soft round spot.
static func puff() -> GradientTexture2D:
	if _puff == null:
		_puff = GradientTexture2D.new()
		_puff.fill = GradientTexture2D.FILL_RADIAL
		_puff.fill_from = Vector2(0.5, 0.5)
		_puff.fill_to = Vector2(1.0, 0.5)
		_puff.gradient = Gradient.new()
		_puff.gradient.set_color(0, Color.WHITE)
		_puff.gradient.set_color(1, Color(1, 1, 1, 0))
	return _puff


## Specks that float in the light of a room.
static func motes(parent: Node3D, center: Vector3, size: Vector3) -> void:
	var process := ParticleProcessMaterial.new()
	process.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	process.emission_box_extents = size * 0.5
	process.gravity = Vector3.ZERO
	process.direction = Vector3(0.3, 0.2, 0.1)
	process.spread = 180.0
	process.initial_velocity_min = 0.01
	process.initial_velocity_max = 0.05
	process.scale_min = 0.5
	process.turbulence_enabled = true
	process.turbulence_noise_strength = 0.05
	process.turbulence_noise_scale = 2.0
	var come_and_go := Gradient.new()
	come_and_go.set_color(0, Color(1, 1, 1, 0))
	come_and_go.add_point(0.5, Color(1, 1, 1, 0.42))
	come_and_go.set_color(come_and_go.get_point_count() - 1, Color(1, 1, 1, 0))
	var ramp := GradientTexture1D.new()
	ramp.gradient = come_and_go
	process.color_ramp = ramp
	var quad := QuadMesh.new()
	quad.size = Vector2.ONE * 0.008
	var mat := StandardMaterial3D.new()
	mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.vertex_color_use_as_albedo = true
	mat.billboard_mode = BaseMaterial3D.BILLBOARD_PARTICLES
	mat.albedo_texture = puff()
	mat.albedo_color = Color(1.0, 0.95, 0.85)
	quad.material = mat
	var node := GPUParticles3D.new()
	node.name = "Motes"
	node.amount = 140
	node.lifetime = 12.0
	node.preprocess = 12.0
	node.process_material = process
	node.draw_pass_1 = quad
	node.position = center
	node.visibility_aabb = AABB(-size * 0.5, size)
	node.visibility_range_end = 14.0
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
