class_name LiveMirrors
extends Node
## Shows what is behind the car in the interior mirror and the driver's door mirror.
## Only from the driver's seat, and only one of them is drawn per frame.

const SIZES := [Vector2i(384, 90), Vector2i(192, 116)]

var player: Player
var climate: Climate
var showing := false
var _car: Vehicle
var _views: Array[SubViewport] = []
var _cameras: Array[Camera3D] = []
var _panes: Array[MeshInstance3D] = []
var _turn := 0
var _frame := 0


func _ready() -> void:
	for i in 2:
		var view := SubViewport.new()
		view.size = SIZES[i]
		view.render_target_update_mode = SubViewport.UPDATE_DISABLED
		view.positional_shadow_atlas_size = 0
		add_child(view)
		var camera := Camera3D.new()
		camera.near = 0.06
		camera.far = 260.0
		camera.fov = [11.5, 15.0][i]
		camera.cull_mask = 1 | PlanarMirror.GROUND_LAYER | Climate.SUN_LAYER  # without grass and small things
		camera.environment = climate.mirror_environment
		camera.physics_interpolation_mode = Node.PHYSICS_INTERPOLATION_MODE_OFF
		view.add_child(camera)
		_views.append(view)
		_cameras.append(camera)


func _process(_dt: float) -> void:
	var car := player.vehicle
	var rig: VehicleCameraRig = car.get_node("CameraRig") if car else null
	var wanted := rig != null and Settings.live_mirrors and rig.mode == VehicleCameraRig.Mode.COCKPIT
	if not wanted or car != _car:
		_put_away()
	if not wanted:
		return
	if _car == null:
		_fit(car)
	_frame += 1
	if _frame % 2 == 0:
		return  # the picture is small, half the frames are enough
	_turn = 1 - _turn
	var model := car.model as BodyModel
	var pane := _panes[_turn]
	var glass := pane.get_parent() as MeshInstance3D
	# A cracked mirror shows its cracks instead
	pane.visible = glass.visible and glass.material_overlay == null
	if not pane.is_visible_in_tree():
		return
	var at: Transform3D = car.get_global_transform_interpolated() * (car.global_transform.affine_inverse() * pane.global_transform)
	var back := car.get_global_transform_interpolated().basis
	var outward := model.driver_side * (0.0 if _turn == 0 else 0.13)
	var course := (back * Vector3(outward, -0.012 if _turn == 0 else -0.05, 1.0)).normalized()
	_cameras[_turn].global_transform = Transform3D(Basis.looking_at(course, back.y), at.origin + course * 0.03)
	_views[_turn].render_target_update_mode = SubViewport.UPDATE_ONCE


func _fit(car: Vehicle) -> void:
	_car = car
	showing = true
	var model := car.model as BodyModel
	for i in 2:
		var mount := model.mirror_mounts[i]
		var quad := QuadMesh.new()
		quad.size = mount.size
		var mat := StandardMaterial3D.new()
		mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		mat.albedo_texture = _views[i].get_texture()
		mat.albedo_color = Color(0.86, 0.88, 0.9)
		mat.uv1_scale = Vector3(-1, 1, 1)  # a mirror swaps left and right
		mat.uv1_offset = Vector3(1, 0, 0)
		quad.material = mat
		var pane := MeshInstance3D.new()
		pane.mesh = quad
		pane.transform = mount.at
		mount.glass.add_child(pane)
		_panes.append(pane)


func _put_away() -> void:
	for pane in _panes:
		if is_instance_valid(pane):
			pane.queue_free()
	_panes.clear()
	_car = null
	showing = false
