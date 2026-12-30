class_name PlanarMirror
extends Node
## Draws the world upside down for wet streets, polished floors and still water (assets/shaders/street.gdshader).
## Works only while something nearby can mirror: in the rain, at the pond and in the garage and showroom.

const GROUND_LAYER := 4  ## render layer 3: things that lie on the ground, the mirror itself
const RANGE := 110.0
const SHARE := 0.5  ## of the size of the screen
const HIGHEST := 25.0  ## metres above the ground from which nobody notices anymore

var world: World
var power := 0.0
var _view := SubViewport.new()
var _camera := Camera3D.new()


## Takes a flat thing out of the mirror's picture. Every other camera still sees it.
static func lay(node: GeometryInstance3D) -> GeometryInstance3D:
	node.layers = GROUND_LAYER
	return node


func _ready() -> void:
	process_priority = 1000  # after every camera has moved
	process_mode = Node.PROCESS_MODE_ALWAYS
	_view.use_hdr_2d = true
	_view.use_occlusion_culling = true
	_view.positional_shadow_atlas_size = 0
	_view.mesh_lod_threshold = 4.0
	_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
	add_child(_view)
	_camera.cull_mask = 1  # without the sun: its shadows would be drawn twice
	_camera.environment = world.climate.ground_environment
	_camera.compositor = Compositor.new()  # without the effects of the main picture
	_camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
	_view.add_child(_camera)
	RenderingServer.global_shader_parameter_set(&"mirror_picture", _view.get_texture())
	RenderingServer.global_shader_parameter_set(&"mirror_power", 0.0)


func _exit_tree() -> void:
	RenderingServer.global_shader_parameter_set(&"mirror_power", 0.0)


## 0..1: how much of a mirror there is around this place.
func need(at: Vector3) -> float:
	if Settings.graphics < Settings.Graphics.HIGH or at.y > HIGHEST or at.y < 0.05:
		return 0.0
	var most := smoothstep(0.1, 0.35, SurfaceMap.wetness)
	most = maxf(most, smoothstep(45.0, 30.0, _distance(StreetLife.POND, at)))
	most = maxf(most, smoothstep(6.0, 2.0, _distance(Rect2(-6, -27, 12, 10), at)))
	most = maxf(most, smoothstep(6.0, 2.0, _distance(Rect2(World.DEALER_X - 8, -31.5, 16, 9), at)))
	return most * smoothstep(HIGHEST, HIGHEST * 0.6, at.y)


static func _distance(area: Rect2, at: Vector3) -> float:
	var p := Vector2(at.x, at.z)
	return p.distance_to(p.clamp(area.position, area.end))


func _process(_dt: float) -> void:
	var source := get_viewport().get_camera_3d()
	var wanted := need(source.global_position) if source else 0.0
	if wanted != power:
		power = wanted
		RenderingServer.global_shader_parameter_set(&"mirror_power", power)
	if power <= 0.0:
		_view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	var size := Vector2i(Vector2(get_viewport().get_visible_rect().size) * SHARE)
	var window := get_window().size
	if window.x > 0:
		size = Vector2i(Vector2(window) * SHARE)
	if _view.size != size:
		_view.size = size
	_view.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_camera.global_transform = mirrored(source.get_global_transform_interpolated())
	_camera.fov = source.fov
	_camera.keep_aspect = source.keep_aspect
	_camera.near = maxf(source.near, 0.1)
	_camera.far = RANGE


## The eye below the ground. Its picture is swapped left and right, because a camera cannot be a mirror image itself.
static func mirrored(eye: Transform3D) -> Transform3D:
	var flip := Basis.from_scale(Vector3(1, -1, 1))
	return Transform3D(flip * eye.basis.orthonormalized() * Basis.from_scale(Vector3(-1, 1, 1)), eye.origin * Vector3(1, -1, 1))
