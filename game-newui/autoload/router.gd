extends CanvasLayer
## Scene changes with a cinematic wipe (gold-edged dark sweep).

signal scene_changed(path: String)

## Game.state.screen id -> scene, used to resume from an autosave.
const SCREENS := {
	"home": "res://scenes/main_menu.tscn",
	"setup": "res://scenes/setup.tscn",
	"pool": "res://scenes/pool_builder.tscn",
	"franchises": "res://scenes/franchises.tscn",
	"controls": "res://scenes/controls.tscn",
	"settings": "res://scenes/settings.tscn",
	"auction": "res://scenes/auction.tscn",
	"scout-distribution": "res://scenes/scout_distribution.tscn",
	"completion": "res://scenes/completion.tscn",
	"squads": "res://scenes/squads.tscn",
	"comparison": "res://scenes/comparison.tscn",
	"fixtures": "res://scenes/fixtures.tscn",
	"lineup": "res://scenes/lineup.tscn",
	"toss": "res://scenes/toss.tscn",
	"field": "res://scenes/field_setup.tscn",
	"match": "res://scenes/match.tscn",
	"results": "res://scenes/results.tscn",
	"gazette": "res://scenes/gazette.tscn",
	"finale": "res://scenes/finale.tscn",
	"hq": "res://scenes/hq.tscn",
}

var _rect: ColorRect
var _busy := false
var current_path := ""

func _ready() -> void:
	layer = 100
	_rect = ColorRect.new()
	_rect.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_rect.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/wipe.gdshader")
	mat.set_shader_parameter("progress", 0.0)
	_rect.material = mat
	add_child(_rect)

func go(path: String, instant := false) -> void:
	if _busy: return
	_busy = true
	var mat: ShaderMaterial = _rect.material
	if not instant:
		AudioManager.play("whoosh", 1.0, -6.0)
		var t := create_tween()
		t.tween_method(func(v): mat.set_shader_parameter("progress", v), 0.0, 1.0, 0.35 / Settings.animation_speed).set_ease(Tween.EASE_IN).set_trans(Tween.TRANS_CUBIC)
		await t.finished
	get_tree().change_scene_to_file(path)
	current_path = path
	await get_tree().process_frame
	scene_changed.emit(path)
	if not instant:
		var t2 := create_tween()
		t2.tween_method(func(v): mat.set_shader_parameter("progress", v), 1.0, 2.0, 0.45 / Settings.animation_speed).set_ease(Tween.EASE_OUT).set_trans(Tween.TRANS_CUBIC)
		await t2.finished
	mat.set_shader_parameter("progress", 0.0)
	_busy = false
