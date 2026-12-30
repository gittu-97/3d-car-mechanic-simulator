class_name MotionBlur
extends CompositorEffect
## Blur of an exposure time, for the camera and for everything that moves by itself (assets/shaders/motion_blur.glsl).

const EXPOSURE := 1.0 / 110.0  ## seconds the shutter is open, whatever the frame rate
const LONGEST := 0.1  ## seconds between two frames after which there is nothing to blur

var frames := 0  ## drawn with the effect, for tests
var _device: RenderingDevice
var _shader: RID
var _pipeline: RID
var _sampler: RID
var _projection: Projection
var _eye: Transform3D
var _then := 0


func _init() -> void:
	effect_callback_type = EFFECT_CALLBACK_TYPE_POST_TRANSPARENT
	needs_motion_vectors = true
	access_resolved_color = true
	access_resolved_depth = true
	RenderingServer.call_on_render_thread(_prepare)


func _prepare() -> void:
	_device = RenderingServer.get_rendering_device()
	if _device == null:
		return
	_shader = _device.shader_create_from_spirv((load("res://assets/shaders/motion_blur.glsl") as RDShaderFile).get_spirv())
	if _shader.is_valid():
		_pipeline = _device.compute_pipeline_create(_shader)
	var state := RDSamplerState.new()
	state.min_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	state.mag_filter = RenderingDevice.SAMPLER_FILTER_LINEAR
	_sampler = _device.sampler_create(state)


func _notification(what: int) -> void:
	if what == NOTIFICATION_PREDELETE and _device:
		for rid: RID in [_shader, _sampler]:  # the pipeline goes with its shader
			if rid.is_valid():
				_device.free_rid(rid)


func _render_callback(_type: int, data: RenderData) -> void:
	var buffers := data.get_render_scene_buffers() as RenderSceneBuffersRD
	var scene := data.get_render_scene_data()
	if _device == null or not _pipeline.is_valid() or buffers == null or scene == null:
		return
	var now := Time.get_ticks_usec()
	var passed := (now - _then) / 1e6
	_then = now
	var projection := scene.get_cam_projection()
	var eye := scene.get_cam_transform()
	var back := _projection * Projection(_eye.affine_inverse() * eye) * projection.inverse()
	var jumped := eye.origin.distance_to(_eye.origin) > 6.0
	_projection = projection
	_eye = eye
	if passed > LONGEST or jumped:
		return
	var size := buffers.get_internal_size()
	if size.x == 0 or size.y == 0:
		return
	const OWN := &"motion_blur"
	if not buffers.has_texture(OWN, &"copy"):
		buffers.create_texture(OWN, &"copy", RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT,
				RenderingDevice.TEXTURE_USAGE_SAMPLING_BIT | RenderingDevice.TEXTURE_USAGE_STORAGE_BIT, RenderingDevice.TEXTURE_SAMPLES_1, size, 1, 1, true, false)
	var copy := buffers.get_texture(OWN, &"copy")
	var params := PackedFloat32Array()
	for column in 4:
		for row in 4:
			params.append(back[column][row])
	params.append_array([size.x, size.y, clampf(EXPOSURE / maxf(passed, 0.001), 0.0, 3.0), 0.0])
	_dispatch(size, params, [_image(0, buffers.get_color_layer(0)), _picture(1, buffers.get_velocity_layer(0)), _picture(2, buffers.get_velocity_layer(0)), _picture(3, buffers.get_depth_layer(0)), _image(4, copy)])
	params[19] = 1.0
	var spare := buffers.get_velocity_layer(0)
	_dispatch(size, params, [_image(0, buffers.get_color_layer(0)), _picture(1, copy), _picture(2, spare), _picture(3, buffers.get_depth_layer(0)), _image(4, _scrap(buffers))])
	frames += 1


## The second pass must not write to what it reads, so its last place gets a texture nobody looks at.
func _scrap(buffers: RenderSceneBuffersRD) -> RID:
	const OWN := &"motion_blur"
	if not buffers.has_texture(OWN, &"scrap"):
		buffers.create_texture(OWN, &"scrap", RenderingDevice.DATA_FORMAT_R16G16B16A16_SFLOAT,
				RenderingDevice.TEXTURE_USAGE_STORAGE_BIT, RenderingDevice.TEXTURE_SAMPLES_1, Vector2i(8, 8), 1, 1, true, false)
	return buffers.get_texture(OWN, &"scrap")


func _dispatch(size: Vector2i, params: PackedFloat32Array, uniforms: Array[RDUniform]) -> void:
	var list := _device.compute_list_begin()
	_device.compute_list_bind_compute_pipeline(list, _pipeline)
	_device.compute_list_bind_uniform_set(list, UniformSetCacheRD.get_cache(_shader, 0, uniforms), 0)
	_device.compute_list_set_push_constant(list, params.to_byte_array(), params.size() * 4)
	_device.compute_list_dispatch(list, ceili(size.x / 8.0), ceili(size.y / 8.0), 1)
	_device.compute_list_end()


func _image(binding: int, texture: RID) -> RDUniform:
	var uniform := RDUniform.new()
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_IMAGE
	uniform.binding = binding
	uniform.add_id(texture)
	return uniform


func _picture(binding: int, texture: RID) -> RDUniform:
	var uniform := RDUniform.new()
	uniform.uniform_type = RenderingDevice.UNIFORM_TYPE_SAMPLER_WITH_TEXTURE
	uniform.binding = binding
	uniform.add_id(_sampler)
	uniform.add_id(texture)
	return uniform
