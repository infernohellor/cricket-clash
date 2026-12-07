extends Node
## Entry point. `-- --autotest [--only=section] [--out=dir]` runs the automated
## tests; otherwise the game opens normally.

func _ready() -> void:
	get_tree().root.theme = UITheme.get_theme()
	var args := OS.get_cmdline_user_args()
	if "--autotest" in args:
		var runner = load("res://tests/autotest.gd").new()
		get_tree().root.add_child.call_deferred(runner)
		return
	var ui := Control.new()
	ui.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(ui)
	await FX.warm_up(ui)
	Router.go.call_deferred("res://scenes/main_menu.tscn", true)
