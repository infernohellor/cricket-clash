class_name Backdrop
extends Control
## Reusable living stadium background, back to front:
##   stadium image (slow camera drift + mouse parallax)
##   floodlight beams & lamp halos (additive shader, switch on one by one)
##   crowd camera flashes (tiny HDR sparkles in the stands)
##   rolling haze/fog, obsidian colour grade + vignette, floating dust
## Also adds a WorldEnvironment so HDR colours (> 1.0) bloom.
##
## Performance: every layer is soft, so they are all drawn into one
## reduced-resolution SubViewport and shown with a single full-screen quad.
## On integrated GPUs each full-screen layer costs ~2.5 ms, so this one pass
## replaces five. "balanced" drops the bloom (a fixed ~7 ms per frame on
## built-in GPUs) and redraws the background 20 times a second; "low" also
## freezes the background (redrawn only when it changes), turns off HDR and
## drops particles.

const RES := {high = 0.75, balanced = 0.5, low = 0.5}
## Background redraws per second (0 = every frame). It moves slowly, so 20
## updates a second look the same and cost a third as much.
const UPDATE_HZ := {high = 0, balanced = 20, low = 0}

## Reddish identity: the grade washes everything in crimson-black and the
## stadium photo itself is pulled towards red.
const BASE_TINT := Color(0.10, 0.012, 0.028)
const IMG_TINT := Color(1.0, 0.7, 0.72)

var image_path := "res://assets/backgrounds/stadium-hero.png"
var dim := 0.5
var drift := true
var brightness := 1.0: set = set_brightness
var _vp: SubViewport
var _root: Control
var _view: TextureRect
var _img: TextureRect
var _lights: ColorRect
var _fog: ColorRect
var _flashes: GPUParticles2D
var _dust_p: GPUParticles2D
var _env: Environment
var _grade: ShaderMaterial
var _tint := BASE_TINT
var _t := 0.0
var _parallax := Vector2.ZERO
var _frozen := false
var _hz := 0
var _acc := 0.0

static func create(path := "res://assets/backgrounds/stadium-hero.png", p_dim := 0.5) -> Backdrop:
	var b := Backdrop.new()
	b.image_path = path
	b.dim = p_dim
	return b

func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip_contents = true
	_vp = SubViewport.new()
	_vp.disable_3d = true
	_vp.own_world_3d = true          # keep the main glow out of this pass
	_vp.transparent_bg = false
	_vp.gui_disable_input = true
	_vp.size_2d_override_stretch = true
	_vp.canvas_item_default_texture_filter = Viewport.DEFAULT_CANVAS_ITEM_TEXTURE_FILTER_LINEAR
	add_child(_vp)
	_root = Control.new()
	_root.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_vp.add_child(_root)
	_view = TextureRect.new()
	_view.texture = _vp.get_texture()
	_view.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_view.stretch_mode = TextureRect.STRETCH_SCALE
	_view.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_view.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_view)

	_img = TextureRect.new()
	_img.texture = load(image_path)
	_img.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	_img.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
	_img.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_root.add_child(_img)
	_lights = _layer("res://shaders/floodlights.gdshader")
	_flashes = _make_flashes()
	_root.add_child(_flashes)
	_fog = _layer("res://shaders/fog.gdshader")
	var grade := _layer("res://shaders/vignette.gdshader")
	(grade.material as ShaderMaterial).set_shader_parameter("dim", dim)
	_grade = grade.material
	_grade.set_shader_parameter("tint", BASE_TINT)
	_dust_p = _dust()
	_root.add_child(_dust_p)

	var env := WorldEnvironment.new()
	_env = Environment.new()
	_env.background_mode = Environment.BG_CANVAS
	_env.glow_intensity = 0.9
	_env.glow_strength = 1.1
	_env.glow_bloom = 0.0
	_env.glow_hdr_threshold = 1.0
	_env.glow_blend_mode = Environment.GLOW_BLEND_MODE_ADDITIVE
	for i in 7: _env.set_glow_level(i, i in [1, 2, 3, 4])
	env.environment = _env
	add_child(env)
	resized.connect(_layout)
	Settings.changed.connect(_apply_quality)
	_apply_quality()

func _layer(shader: String) -> ColorRect:
	var r := ColorRect.new()
	r.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	r.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := ShaderMaterial.new()
	m.shader = load(shader)
	r.material = m
	_root.add_child(r)
	return r

## Resolution, glow, particles and live/frozen updates from Settings.graphics.
func _apply_quality() -> void:
	var g: String = Settings.graphics
	var fx: bool = Settings.visual_effects
	_frozen = g == "low"
	_vp.use_hdr_2d = g != "low"
	_env.glow_enabled = fx and g == "high"   # glow alone is ~7 ms on built-in GPUs
	_fog.visible = fx
	_flashes.visible = fx and not _frozen
	_flashes.emitting = _flashes.visible
	_dust_p.visible = fx and not _frozen
	_dust_p.emitting = _dust_p.visible
	_hz = UPDATE_HZ.get(g, 0)
	if get_meta("resting", false):
		rest()
		return
	_vp.render_target_update_mode = SubViewport.UPDATE_ONCE if _frozen or _hz > 0 else SubViewport.UPDATE_ALWAYS
	_layout()

func _layout() -> void:
	if size.x < 1 or size.y < 1: return
	var res: float = RES.get(Settings.graphics, 0.5)
	_vp.size = Vector2i(maxi(1, int(size.x * res)), maxi(1, int(size.y * res)))
	_vp.size_2d_override = Vector2i(int(size.x), int(size.y))
	_root.size = size
	_img.size = size * 1.14
	var aspect := size.x / maxf(1.0, size.y)
	for r in [_lights, _fog]:
		(r.material as ShaderMaterial).set_shader_parameter("aspect", aspect)
	_flashes.position = Vector2(size.x / 2, size.y * 0.47)
	(_flashes.process_material as ParticleProcessMaterial).emission_box_extents = Vector3(size.x / 2, size.y * 0.09, 0)
	_dust_p.position = size / 2
	_move(0.0)
	_redraw()

## Frozen (low graphics): draw the background once more after a change.
func _redraw() -> void:
	if _frozen and _vp: _vp.render_target_update_mode = SubViewport.UPDATE_ONCE

func _process(delta: float) -> void:
	if _frozen: return
	_t += delta
	_move(delta)
	if _hz > 0:
		_acc += delta
		if _acc >= 1.0 / _hz:
			_acc = fmod(_acc, 1.0 / _hz)
			_vp.render_target_update_mode = SubViewport.UPDATE_ONCE

func _move(delta: float) -> void:
	var mouse := get_local_mouse_position() / maxf(1.0, size.x) - Vector2(0.5, 0.5)
	_parallax = _parallax.lerp(mouse if drift else Vector2.ZERO, minf(1.0, delta * 2.5))
	var wander := Vector2(sin(_t * 0.07) * 0.035, cos(_t * 0.05) * 0.02) if drift else Vector2.ZERO
	_img.position = -size * 0.07 + Vector2(size.x * (wander.x - _parallax.x * 0.03), size.y * (wander.y - _parallax.y * 0.03))
	(_lights.material as ShaderMaterial).set_shader_parameter("parallax", Vector2(wander.x - _parallax.x * 0.03, wander.y - _parallax.y * 0.03) * 0.8)

func set_brightness(v: float) -> void:
	brightness = v
	if _img: _img.modulate = Color(IMG_TINT.r * v, IMG_TINT.g * v, IMG_TINT.b * v)
	if _fog: _fog.modulate.a = v
	_redraw()

## Wash the place in a franchise's colour (eases in); strength 0 = back to red.
func tint_to(col: Color, strength := 0.5) -> void:
	var dark := Color(col.r * 0.22, col.g * 0.22, col.b * 0.22)
	var target := BASE_TINT.lerp(dark, strength)
	var from := _tint
	create_tween().tween_method(func(k: float):
		_tint = from.lerp(target, k)
		_grade.set_shader_parameter("tint", _tint)
		_redraw(), 0.0, 1.0, 0.6)

## Stop drawing the place (for a screen that paints its own full background).
func rest() -> void:
	_view.visible = false
	_vp.render_target_update_mode = SubViewport.UPDATE_DISABLED
	set_process(false)
	set_meta("resting", true)

## 0..6 lights on. Use power_on() for the animated version.
func set_power(v: float) -> void:
	(_lights.material as ShaderMaterial).set_shader_parameter("power", v)
	_redraw()

## Switch the floodlights on one by one with a "clunk" each; returns when done.
func power_on(duration := 1.2) -> void:
	set_power(0.0)
	var per := duration / 6.0 / Settings.animation_speed
	for i in 6:
		AudioManager.play("light", 0.8 + i * 0.07, -6.0)
		var t := create_tween()
		t.tween_method(set_power, float(i), float(i + 1), per * 0.6).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
		await get_tree().create_timer(per).timeout
	set_power(6.0)

func _make_flashes() -> GPUParticles2D:
	# Phone/camera flashes twinkling in the crowd.
	var p := GPUParticles2D.new()
	p.amount = 26
	p.lifetime = 0.22
	p.randomness = 1.0
	p.explosiveness = 0.0
	p.speed_scale = 0.35
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(960, 100, 0)
	pm.gravity = Vector3.ZERO
	pm.scale_min = 0.5; pm.scale_max = 1.4
	var ramp := Gradient.new()
	ramp.set_color(0, Color(3, 3, 3.2, 1)); ramp.set_color(1, Color(1.5, 1.5, 1.8, 0))
	var gt := GradientTexture1D.new(); gt.gradient = ramp
	pm.color_ramp = gt
	p.process_material = pm
	p.texture = PlayerCard._dot_texture()
	return p

func _dust() -> GPUParticles2D:
	var p := GPUParticles2D.new()
	p.amount = 18        # a few faint motes; they must never smudge the text
	p.lifetime = 9.0
	p.preprocess = 3.0
	p.position = Vector2(960, 540)
	var pm := ParticleProcessMaterial.new()
	pm.emission_shape = ParticleProcessMaterial.EMISSION_SHAPE_BOX
	pm.emission_box_extents = Vector3(1100, 600, 0)
	pm.gravity = Vector3(4, -10, 0)
	pm.initial_velocity_min = 2; pm.initial_velocity_max = 10
	pm.direction = Vector3(0.3, -1, 0)
	pm.scale_min = 0.15; pm.scale_max = 0.45
	pm.turbulence_enabled = true
	pm.turbulence_noise_strength = 0.4
	var ramp := Gradient.new()
	ramp.set_color(0, Color(1, 0.9, 0.9, 0)); ramp.add_point(0.4, Color(1.2, 1.15, 1.15, 0.5)); ramp.set_color(ramp.get_point_count() - 1, Color(0.8, 0.82, 0.9, 0))
	var gt := GradientTexture1D.new(); gt.gradient = ramp
	pm.color_ramp = gt
	p.process_material = pm
	p.texture = PlayerCard._dot_texture()
	return p
