class_name Lens
extends CanvasLayer
## What a camera adds: angle of view, focus on close work, darker corners and grain. The film lies under the HUD.

const RUSH := 7.0  ## degrees the view opens at full speed
const CLOSE := 1.7  ## metres: nearer things get the focus

var player: Player
var focus := 0.0  ## 0..1, how much of the background is blurred
var _film := ColorRect.new()
var _rate := Label.new()  ## frames per second, when wanted
var _attributes := CameraAttributesPractical.new()
var _aim := 5.0
var _rush := 0.0


func _ready() -> void:
	layer = 0
	_film.set_anchors_preset(Control.PRESET_FULL_RECT)
	_film.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://assets/shaders/film.gdshader")
	_film.material = mat
	add_child(_film)
	_rate.position = Vector2(20, 64)
	_rate.add_theme_font_size_override("font_size", 18)
	_rate.add_theme_constant_override("outline_size", 6)
	_rate.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	add_child(_rate)
	player.camera.attributes = _attributes
	_attributes.dof_blur_far_transition = 2.5
	Settings.changed.connect(_apply)
	_apply()


func _apply() -> void:
	_film.visible = Settings.film_look and Settings.graphics > 0
	_rate.visible = Settings.show_fps
	player.camera.fov = Settings.field_of_view


func _process(dt: float) -> void:
	if _rate.visible and Engine.get_process_frames() % 20 == 0:
		_rate.text = "%d fps" % Engine.get_frames_per_second()
	var camera := get_viewport().get_camera_3d()
	var car := player.vehicle if player.state == Player.State.DRIVING else null
	if car:
		_rush = lerpf(_rush, smoothstep(40.0, 170.0, car.speed_kmh()) * RUSH, 1.0 - exp(-2.0 * dt))
		(car.get_node("CameraRig") as VehicleCameraRig).camera.fov = Settings.field_of_view + _rush
	var goal := 0.0
	if camera == player.camera and Settings.depth_of_field and Settings.graphics == Settings.Graphics.HIGH and not Settings.third_person and player.state == Player.State.ON_FOOT:
		var from := camera.global_position
		var query := PhysicsRayQueryParameters3D.create(from, from - camera.global_basis.z * 3.0, 0xFFFFFFFF, [player.get_rid()])
		query.collide_with_areas = true
		var hit := camera.get_world_3d().direct_space_state.intersect_ray(query)
		if hit:
			var away := from.distance_to(hit.position)
			_aim = lerpf(_aim, away, 1.0 - exp(-8.0 * dt))
			goal = smoothstep(CLOSE, CLOSE * 0.6, away)
	focus = lerpf(focus, goal, 1.0 - exp(-5.0 * dt))
	_attributes.dof_blur_far_enabled = focus > 0.02
	_attributes.dof_blur_far_distance = _aim + 1.3
	_attributes.dof_blur_amount = 0.07 * focus
