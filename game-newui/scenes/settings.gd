extends ScreenBase
## Settings: audio, presentation, display, data.

var _return_to := "res://scenes/main_menu.tscn"

func _build() -> void:
	set_header("BACK", _return_to, "⚙  SETTINGS", "Make it yours.", "Sound, presentation and display. Changes save automatically.")
	var row := W.hbox(22)
	row.set_meta("stagger", true)
	body.add_child(row)
	var a := W.panel("Sound", "Music, stadium and effects", "01")
	a[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(a[0])
	a[1].add_child(W.setting_row("Music & stadium", "Menu theme and crowd ambience", _slider(Settings.music_volume, func(v): Settings.music_volume = v; Settings.save())))
	a[1].add_child(W.setting_row("Sound effects", "Bids, hammer, bat on ball, crowd reactions", _slider(Settings.sfx_volume, func(v): Settings.sfx_volume = v; Settings.save(); AudioManager.play("tick"))))
	a[1].add_child(W.setting_row("Mute everything", "The game is fully playable without audio", _toggle(Settings.muted, func(on): Settings.muted = on; Settings.save())))
	var b := W.panel("Presentation", "How matches and screens move", "02", UITheme.CYAN)
	b[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(b[0])
	var speed := W.Segmented.new(["NORMAL", "FAST"], 1 if Settings.animation_speed > 1.0 else 0)
	speed.picked.connect(func(i): Settings.animation_speed = [1.0, 2.0][i]; Settings.save())
	b[1].add_child(W.setting_row("Animation speed", "Fast halves every transition and celebration", speed))
	b[1].add_child(W.setting_row("Visual effects & motion", "Glow, particles, shake, sliding. Off = reduced motion", _toggle(Settings.visual_effects, func(on): Settings.visual_effects = on; Settings.save())))
	b[1].add_child(W.setting_row("Commentary captions", "Ball-by-ball text during matches", _toggle(Settings.commentary, func(on): Settings.commentary = on; Settings.save())))
	var c := W.panel("Display & data", "", "03", UITheme.PURPLE)
	c[0].size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(c[0])
	var gfx := W.Segmented.new(["HIGH", "BALANCED", "LOW"], maxi(0, Settings.GRAPHICS.find(Settings.graphics)))
	var gfx_note := UITheme.label(_gfx_text(), 13, UITheme.MUTED)
	gfx_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gfx.picked.connect(func(i):
		Settings.graphics = Settings.GRAPHICS[i]
		Settings.save()
		gfx_note.text = _gfx_text())
	c[1].add_child(W.setting_row("Graphics", "Lower it if the game stutters on your device", gfx))
	c[1].add_child(gfx_note)
	if not OS.has_feature("web"):
		c[1].add_child(W.setting_row("Fullscreen", "Or press F11 at any time", _toggle(Settings.fullscreen, func(on): Settings.fullscreen = on; Settings.save())))
	var del := W.small_button("DELETE AUTOSAVE", func():
		SaveManager.delete_slot(SaveManager.AUTOSAVE)
		Game.reset()
		W.toast(self, "Autosave deleted. You start fresh next time.", UITheme.RED))
	c[1].add_child(W.setting_row("Saved progress", "Removes the autosave used by CONTINUE", del))

func _gfx_text() -> String:
	match Settings.graphics:
		"low": return "LOW · capped at 30 fps, still background, no glow, lighter particles. Best for older laptops and tablets."
		"balanced": return "BALANCED · steady 60 fps: no bloom glow, lighter background. Best for laptops with built-in graphics."
	return "HIGH · every effect including bloom glow, at your screen's full refresh rate. Needs a gaming graphics card for 60 fps."

func _slider(value: float, cb: Callable) -> HSlider:
	var s := HSlider.new()
	s.min_value = 0; s.max_value = 1; s.step = 0.05; s.value = value
	s.custom_minimum_size = Vector2(220, 30)
	s.value_changed.connect(cb)
	return s

func _toggle(on: bool, cb: Callable) -> W.Segmented:
	var seg := W.Segmented.new(["OFF", "ON"], 1 if on else 0)
	seg.picked.connect(func(i): cb.call(i == 1))
	return seg
