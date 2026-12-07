extends ScreenBase
## "Test your controls." Press any assigned key; nothing is bid.

var _caps := {}   # key -> Button
var _cards: Array = []
var _feedback: Label

func _build() -> void:
	Game.state.screen = "controls"
	set_header("BACK TO SETUP", "res://scenes/setup.tscn", "⚡  KEYBOARD CHECK", "Test your controls.", "Press any assigned key. No bids are placed during this test.")
	var c := Game.cfg()
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 18)
	body.add_child(grid)
	for i in c.teamCount:
		var f: Dictionary = Game.seat_franchise(i)
		var col := Color(f.color)
		var p := PanelContainer.new()
		p.custom_minimum_size = Vector2(560, 0)
		var sb := UITheme.box(Color(col, 0.08), 16, Color(col, 0.5), 1, 10)
		sb.border_width_left = 5
		p.add_theme_stylebox_override("panel", sb)
		var h := W.hbox(18)
		p.add_child(W.margin(h, 18))
		h.add_child(W.crest(f.abbreviation, col, 60))
		var t := W.vbox(2)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		t.add_child(UITheme.label("PLAYER %d" % (i + 1), 26, UITheme.TEXT, UITheme.display))
		t.add_child(UITheme.label(f.name, 15, UITheme.MUTED))
		h.add_child(t)
		for kind in 2:
			var k: String = c.keyMap[i][kind]
			var cap := W.keycap(k, "BID" if kind == 0 else "PASS")
			cap.mouse_filter = Control.MOUSE_FILTER_IGNORE
			h.add_child(cap)
			_caps[k] = {button = cap, team = i, kind = kind, panel = p}
		grid.add_child(p)
	_feedback = UITheme.label("Press any assigned key to test your controls.", 30, UITheme.GOLD_LIGHT, UITheme.display, HORIZONTAL_ALIGNMENT_CENTER)
	_feedback.custom_minimum_size.y = 70
	body.add_child(_feedback)
	var ready := FancyButton.make("CONTROLS READY  →", true, 320)
	ready.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	ready.pressed.connect(func(): Router.go("res://scenes/setup.tscn"))
	body.add_child(ready)

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and e.unicode > 31:
		var k := String.chr(e.unicode).to_lower()
		if _caps.has(k):
			var info: Dictionary = _caps[k]
			W.keycap_flash(info.button)
			FX.pop(info.panel, 1.03, 0.25)
			var kind := "BID" if info.kind == 0 else "PASS"
			_feedback.text = "%s · %s detected (%s)" % [Game.seat_franchise(info.team).name, kind, k.to_upper()]
			FX.pop(_feedback, 1.15, 0.3)
			AudioManager.play("bid" if info.kind == 0 else "tick", 1.0 + info.team * 0.06)
			get_viewport().set_input_as_handled()
			return
	super._unhandled_input(e)
