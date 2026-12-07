extends ScreenBase
## The toss (original 'toss' screen): the home participant calls heads or
## tails, the coin spins in the air, and the winner chooses to bat or field.

var s: Dictionary
var m: Dictionary
var _coin: _Coin
var _area: VBoxContainer
var _busy := false
var _net := ""     # online: the home side's laptop calls, the winner's laptop chooses

func _music() -> String: return ""
func _crowd() -> float: return 4.0

func _place() -> String: return "pitch"

func _build() -> void:
	s = Game.state
	m = MatchFlow.am(s)
	if m.is_empty():
		Router.go.call_deferred("res://scenes/fixtures.tscn")
		return
	s.screen = "toss"
	var home: Dictionary = s.teams[int(m.home)]
	var away: Dictionary = s.teams[int(m.away)]
	set_header("BACK TO FIXTURES", "res://scenes/fixtures.tscn", "\ue170  MATCH DAY · %d OVERS" % int(s.config.overs), "The toss.",
		"%s vs %s · %s calls for the toss." % [home.name, away.name, home.participant])
	var row := W.hbox(40)
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	body.add_child(row)
	var holder := Control.new()
	holder.custom_minimum_size = Vector2(420, 460)
	holder.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(holder)
	_coin = _Coin.new()
	_coin.size = Vector2(420, 460)
	holder.add_child(_coin)
	var card := PanelContainer.new()
	card.add_theme_stylebox_override("panel", UITheme.box(Color(0.057, 0.068, 0.093, 0.92), 22, UITheme.EDGE, 1, 22))
	card.custom_minimum_size = Vector2(640, 0)
	card.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	row.add_child(card)
	_area = W.vbox(16)
	card.add_child(W.margin(_area, 30))
	if m.get("coinResult") != null:
		_coin.face = String(m.coinResult)
		_coin.landed = true
	_net = MatchNet.mode()
	if _net == "host": Net.action.connect(_on_remote)
	elif _net == "client": Net.game_event.connect(_on_event)
	_render()

func _back() -> void:
	if _busy: return
	# leaving the toss abandons the match like the original "BACK TO FIXTURES"
	s.activeMatch = null
	s.screen = "fixtures"
	super._back()

func _render() -> void:
	for c in _area.get_children(): c.queue_free()
	_area.add_child(MatchUI.versus_strip(s, int(m.home), int(m.away), 52))
	_area.add_child(W.divider())
	if m.get("coinResult") == null:
		_area.add_child(UITheme.label("CALL IT IN THE AIR", 16, UITheme.GOLD, UITheme.display))
		_area.add_child(UITheme.label("%s, heads or tails?" % s.teams[int(m.home)].participant, 30, UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700)))
		if not MatchNet.can(int(m.home)):
			_area.add_child(MatchNet.waiting("Waiting for %s to call…" % MatchNet.who(int(m.home)), int(m.home), func(): _call(["heads", "tails"][randi() % 2])))
			_fade_in()
			return
		var h := W.hbox(14)
		for call in ["heads", "tails"]:
			var b := FancyButton.make(call.to_upper(), true, 220)
			b.pressed.connect(_call.bind(call))
			h.add_child(b)
		_area.add_child(h)
		_area.add_child(UITheme.label("Keys: H for heads · T for tails", 13, UITheme.MUTED))
	else:
		var w: Dictionary = s.teams[int(m.tossWinner)]
		_area.add_child(UITheme.label("%s · %s WINS THE TOSS" % [String(m.coinResult).to_upper(), String(w.participant).to_upper()], 16, UITheme.GOLD, UITheme.display))
		var name_row := W.hbox(14)
		name_row.add_child(W.crest(w.abbreviation, Color(w.color), 64))
		name_row.add_child(UITheme.label(w.name, 42, UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700)))
		_area.add_child(name_row)
		_area.add_child(UITheme.label("Choose whether to bat first or field.", 18, UITheme.SILVER))
		if not MatchNet.can(int(m.tossWinner)):
			_area.add_child(MatchNet.waiting("Waiting for %s to choose…" % MatchNet.who(int(m.tossWinner)), int(m.tossWinner), func(): _choose("bat")))
			_fade_in()
			return
		var h := W.hbox(14)
		var bat := FancyButton.make("\ue178  BAT FIRST", true, 240)
		bat.pressed.connect(_choose.bind("bat"))
		var fld := FancyButton.make("\ue17a  FIELD FIRST", true, 240)
		fld.pressed.connect(_choose.bind("field"))
		h.add_child(bat); h.add_child(fld)
		_area.add_child(h)
		_area.add_child(UITheme.label("Keys: B to bat · F to field", 13, UITheme.MUTED))
	_fade_in()

func _fade_in() -> void:
	_area.modulate.a = 0
	_area.create_tween().tween_property(_area, "modulate:a", 1.0, 0.3 / FX.spd())

func _call(call: String) -> void:
	if _busy or m.get("coinResult") != null: return
	if _net == "client":
		if not MatchNet.can(int(m.home)): return
		_busy = true
		Net.send_act({kind = "toss", call = call})
		AudioManager.play("ui_confirm")
		return
	_busy = true
	MatchFlow.call_toss(s, call, randf())
	if _net == "host":
		Game.autosave()
		Net.send_event("toss", {call = call})
	await _flip()

## The coin goes up (the result is already decided) and the winner is shown.
func _flip() -> void:
	_busy = true
	AudioManager.play("coin")
	await _coin.flip(String(m.coinResult))
	AudioManager.play("hammer", 1.4, -6.0)
	var w: Dictionary = s.teams[int(m.tossWinner)]
	FX.burst(stage, _coin.global_position - global_position + _coin.size / 2, Color(w.color).lightened(0.3) * 1.4, 40, "sparks")
	team_colors(Color(w.color), 0.35)
	Game.autosave()
	_busy = false
	_render()

func _choose(choice: String) -> void:
	if _busy or m.get("coinResult") == null: return
	if _net == "client":
		if not MatchNet.can(int(m.tossWinner)): return
		_busy = true
		Net.send_act({kind = "innings", choice = choice})
		AudioManager.play("ui_confirm")
		return
	MatchFlow.choose_innings(s, choice)
	AudioManager.play("ui_confirm")
	Router.go("res://scenes/field_setup.tscn")

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo:
		if m.get("coinResult") == null:
			if not MatchNet.can(int(m.home)): pass
			elif e.keycode == KEY_H: _call("heads")
			elif e.keycode == KEY_T: _call("tails")
		elif MatchNet.can(int(m.tossWinner)):
			if e.keycode == KEY_B: _choose("bat")
			elif e.keycode == KEY_F: _choose("field")
	super._unhandled_input(e)

## Host: the call or the choice from the deciding team's laptop.
func _on_remote(team: int, d: Dictionary) -> void:
	if not is_inside_tree() or _busy: return
	match String(d.get("kind", "")):
		"toss":
			var c := String(d.get("call", ""))
			if team == int(m.home) and m.get("coinResult") == null and c in ["heads", "tails"]: _call(c)
		"innings":
			var c := String(d.get("choice", ""))
			if team == int(m.get("tossWinner", -1)) and m.get("coinResult") != null and c in ["bat", "field"]: _choose(c)

## Player: the host's coin is in the air.
func _on_event(e: String, _p: Dictionary) -> void:
	if not is_inside_tree() or e != "toss": return
	s = Game.state
	var am := MatchFlow.am(s)
	if am.is_empty() or am.get("coinResult") == null: return
	m = am
	await _flip()

## A real 3D gold coin (48 rendered frames, art/rooms.py): heads shows a
## batter, tails the stumps. It spins up into the air and lands on a face.
class _Coin extends Control:
	const FRAMES := 48
	const CELL := 320.0
	var face := ""
	var landed := false
	var _spin := 0.0      # radians; 0 = heads, PI = tails
	var _lift := 0.0      # 0..1 height of the throw
	var _t := 0.0
	var _glow := 0.0
	var _sheet: Texture2D
	func _ready() -> void:
		mouse_filter = Control.MOUSE_FILTER_IGNORE
		_sheet = load("res://assets/backgrounds/coin-sheet.webp")
		if landed: _spin = 0.0 if face == "heads" else PI
	func _process(d: float) -> void:
		_t += d
		_glow = maxf(0.0, _glow - d * 0.5)
		if not landed and face == "" and _lift <= 0.0: _spin = sin(_t * 1.2) * 0.42   # idle wobble
		queue_redraw()
	func flip(result: String) -> void:
		landed = false
		var turns := 7.0 + (0.0 if result == "heads" else 0.5)
		var t := create_tween().set_parallel()
		var dur := 1.7 / FX.spd()
		t.tween_property(self, "_spin", TAU * turns, dur).from(0.0).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
		t.tween_method(func(v): _lift = sin(v * PI), 0.0, 1.0, dur)
		await t.finished
		face = result
		landed = true
		_lift = 0.0
		_glow = 1.0
		_spin = 0.0 if result == "heads" else PI
	func _draw() -> void:
		var mid := size / 2 + Vector2(0, -26)
		var sh := 1.0 - _lift * 0.6
		draw_set_transform(size / 2 + Vector2(0, 158), 0, Vector2(1, 0.18))
		draw_circle(Vector2.ZERO, 150 * sh, Color(0, 0, 0, 0.45 * sh))
		draw_set_transform(Vector2.ZERO)
		for g in 6: if _glow > 0.0: draw_circle(mid, 160 + 14.0 * g * _glow, Color(1, 0.8, 0.35, 0.05 * _glow))
		var i := posmod(roundi(_spin / TAU * FRAMES), FRAMES)
		var k := 1.0 + _lift * 0.22
		var w := 344.0 * k
		draw_texture_rect_region(_sheet, Rect2(mid - Vector2(w, w) / 2 - Vector2(0, _lift * 170), Vector2(w, w)), Rect2(Vector2(i % 8, i / 8) * CELL, Vector2(CELL, CELL)))
		if landed:
			draw_string(UITheme.weight("res://assets/fonts/Oswald.ttf", 700), Vector2(0, size.y - 2), face.to_upper(), HORIZONTAL_ALIGNMENT_CENTER, size.x, 54, UITheme.GOLD_LIGHT)
