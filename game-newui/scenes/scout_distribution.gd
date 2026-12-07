extends ScreenBase
## Scout Mode: pass the device; each participant privately reveals their
## secret intelligence card (original ScoutDistributionScreen).
##
## Online every laptop opens its own card at the same time (the others are
## never sent to it, see NetSession.public_state): the screen lists who has
## read theirs, and the host begins the auction once everyone has.

const CARD_COLORS := {"breakout-star": Color("f3b941"), "underdog-project": Color("37d67a"), "pookie-sabanth-deal": Color("ff5fa2"), "comeback-clause": Color("ff7a45")}
const TEAL := Color("3ee6c1")
const OSWALD := "res://assets/fonts/Oswald.ttf"

var _content: VBoxContainer
var _step: Label
var _card_area: Control
var _online := false
var _shown := false             # online: my card is open on this laptop
var _sent_read := false         # online: told the host I've read it
var _who: VBoxContainer      # online: who has read their card
var _drawn := ""                # online: what the card part shows (redrawn only when it changes)

func _music() -> String: return "auction_theme"
func _crowd() -> float: return -5.0

func _build() -> void:
	Game.state.screen = "scout-distribution"
	_online = MatchNet.mode() != ""
	backdrop.brightness = 0.45
	var grid := GridGlow.new()
	grid.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(grid)
	move_child(grid, 1)
	var head := W.hbox(16)
	head.add_child(Icon.make("lock", TEAL, 54))
	var hv := W.vbox(0)
	hv.add_child(UITheme.label("SECRET INTELLIGENCE DECK", 17, TEAL, UITheme.typewriter))
	hv.add_child(UITheme.label("Scout Mode", 60, UITheme.TEXT, UITheme.weight(OSWALD, 700)))
	head.add_child(hv)
	head.add_child(W.spacer())
	_step = W.tag("", TEAL, 18)
	head.add_child(_step)
	header.add_child(head)
	_content = W.vbox(18)
	_content.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(_content)
	var foot := W.hbox(10)
	foot.add_child(UITheme.label("NO CARD DETAILS APPEAR ON AUCTION, MATCH, OR GAZETTE SCREENS.", 14, UITheme.MUTED, UITheme.typewriter))
	foot.add_child(W.spacer())
	foot.add_child(UITheme.label("CRICKET CLASH · CLASSIFIED", 14, Color(TEAL, 0.7), UITheme.typewriter))
	body.add_child(foot)
	if _online:
		Net.game_event.connect(_on_net)
		Net.scout_changed.connect(_on_scout_changed)
		Net.lobby_changed.connect(_on_scout_changed)
		_render_online(false)
	else:
		_render(false)

func _sc() -> Dictionary: return Game.state.scout

func _render(animate := true) -> void:
	for c in _content.get_children(): c.queue_free()
	var sc := _sc()
	var total: int = sc.assignments.size()
	var idx: int = sc.distributionIndex
	_step.text = "DECK SEALED" if sc.distributionComplete else "PASS %d / %d" % [mini(idx + 1, total), total]
	if sc.distributionComplete:
		_complete()
	elif idx < total:
		var a: Dictionary = sc.assignments[idx]
		var ph := W.vbox(4)
		ph.add_child(UITheme.label("CLASSIFIED INTELLIGENCE — PLAYER %d" % (idx + 1), 16, TEAL, UITheme.typewriter))
		ph.add_child(UITheme.label(a.participantName, 46, UITheme.TEXT, UITheme.weight(OSWALD, 700)))
		var f := Franchises.get_by_id(a.teamId)
		ph.add_child(UITheme.label("%s · Pass the device privately. Only this participant should view the revealed card." % f.get("name", ""), 17, UITheme.SILVER))
		_content.add_child(ph)
		var cc := CenterContainer.new()
		cc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		_content.add_child(cc)
		if sc.cardVisible: cc.add_child(card_panel(a, "HIDE CARD & CONTINUE", _hide))
		else: cc.add_child(_sealed("Your card is sealed.", "👁  REVEAL MY CARD"))
		if animate:
			for n in [ph, cc]: FX.slide_in(n, Vector2(0, 40), 0.05, 0.45)
	else:
		_content.add_child(UITheme.label("Scout assignments are not available. Normal auction flow remains unchanged.", 18, UITheme.SILVER))

func _sealed(text: String, button: String) -> Control:
	var v := W.vbox(22)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	var env := Envelope.new()
	env.custom_minimum_size = Vector2(520, 330)
	env.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(env)
	v.add_child(UITheme.label(text, 20, UITheme.SILVER, null, HORIZONTAL_ALIGNMENT_CENTER))
	var b := FancyButton.make(button, true, 340)
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(_reveal.bind(env))
	v.add_child(b)
	return v

func _reveal(env: Control) -> void:
	AudioManager.play("card_reveal")
	var t := env.create_tween()
	env.pivot_offset = env.size / 2
	t.tween_property(env, "scale", Vector2(0, 1.05), 0.16 / FX.spd())
	await t.finished
	if _online:
		_shown = true
		_render_online(false)
	else:
		AuctionEngine.reveal_scout_card(Game.state)
		Game.autosave()
		_render(false)
	AudioManager.play("star_reveal", 1.0, -6.0)

## The card itself, with one button (also shown over the auction and the hub
## online, see show_card).
static func card_panel(a: Dictionary, button: String, on_button: Callable) -> Control:
	var def := ScoutMode.card(a.cardId)
	var col: Color = CARD_COLORS.get(a.cardId, TEAL)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(980, 0)
	var sb := UITheme.box(Color(0.04, 0.048, 0.065, 0.97), 20, col, 2, 30)
	sb.shadow_color = Color(col, 0.35)
	p.add_theme_stylebox_override("panel", sb)
	var v := W.vbox(12)
	p.add_child(W.margin(v, 30))
	var h := W.hbox(16)
	h.add_child(Icon.make(_icon_for(a.cardId), col, 58))
	var hv := W.vbox(0)
	hv.add_child(UITheme.label(def.category, 16, col, UITheme.typewriter))
	hv.add_child(UITheme.label("%s · CLASSIFIED" % def.rarity, 13, UITheme.MUTED, UITheme.typewriter))
	h.add_child(hv)
	h.add_child(W.spacer())
	var stamp := W.tag("TOP SECRET", UITheme.RED, 16)
	stamp.rotation = deg_to_rad(-6)
	h.add_child(stamp)
	v.add_child(h)
	v.add_child(UITheme.label(def.title, 46, Color(col.lightened(0.25), 1) * 1.15, UITheme.weight(OSWALD, 700)))
	var d := UITheme.label(def.description, 18, UITheme.TEXT)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(d)
	var rules := W.hbox(14)
	rules.add_child(_rule("OBJECTIVE", def.objective, col))
	rules.add_child(_rule("OPERATION", def.effect, col))
	v.add_child(rules)
	v.add_child(_private(a, col))
	var dur := UITheme.label("DURATION   " + def.duration, 15, UITheme.SILVER, UITheme.typewriter)
	dur.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(dur)
	var hide := FancyButton.make(button, false, 320)
	hide.size_flags_horizontal = Control.SIZE_SHRINK_END
	hide.pressed.connect(on_button)
	v.add_child(hide)
	p.pivot_offset = Vector2(490, 300)
	p.scale = Vector2(0, 1.05)
	p.create_tween().tween_property(p, "scale", Vector2.ONE, 0.28 / FX.spd()).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	return p

static func _rule(title: String, text: String, col: Color) -> Control:
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.add_theme_stylebox_override("panel", UITheme.box(Color(col, 0.07), 12, Color(col, 0.35), 1))
	var v := W.vbox(4)
	p.add_child(W.margin(v, 14))
	v.add_child(UITheme.label(title, 13, col, UITheme.typewriter))
	var l := UITheme.label(text, 16, UITheme.TEXT)
	l.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(l)
	return p

## The private details block (original privateCardDetails()).
static func _private(a: Dictionary, col: Color) -> Control:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", UITheme.box(Color(0, 0, 0, 0.35), 12, Color(1, 1, 1, 0.08), 1))
	var h := W.hbox(30)
	p.add_child(W.margin(h, 16))
	match a.cardId:
		"breakout-star":
			var edge := "+%d %s" % [a.hiddenImprovement, "bowling skill" if a.get("hiddenAttribute") == "bowlingSkill" else "batting skill"] if a.get("hiddenImprovement") else "Unavailable"
			for pair in [["PLAYER TARGET", a.get("targetPlayerName", "No eligible player was available")], ["PUBLIC BASE OVR", str(a.get("targetOriginalOverall", "—"))], ["SEALED SCOUTING EDGE", edge]]:
				var v := W.vbox(2)
				v.add_child(UITheme.label(pair[0], 12, UITheme.MUTED, UITheme.typewriter))
				v.add_child(UITheme.label(str(pair[1]), 24, col * 1.2, UITheme.weight(OSWALD, 600)))
				h.add_child(v)
		"underdog-project":
			_box(h, "PRIVATE MISSION PROGRESS", "%d / 2 qualifying signings" % a.qualifyingPlayerIds.size(), " · ".join(a.qualifyingPlayerNames) if a.qualifyingPlayerNames.size() else "No qualifying purchases yet", col)
		"pookie-sabanth-deal":
			var g = a.get("sponsoredSigning")
			_box(h, "SPONSORSHIP LIMIT", "₹20 crore · highest eligible winning bid", ("Currently covered: %s · ₹%.2f crore" % [g.playerName, g.winningBidLakhs / 100.0]) if g != null else "Any regular Real Auction Pack player your team wins can qualify.", col)
		_:
			_box(h, "OPERATION WINDOW", "First completed league defeat → next completed match", ("Triggered by %s" % a.comebackTriggerMatchId) if a.get("comebackTriggerMatchId") else "No loss has triggered the clause yet.", col)
	return p

static func _box(h: HBoxContainer, title: String, big: String, small: String, col: Color) -> void:
	var v := W.vbox(2)
	v.add_child(UITheme.label(title, 12, UITheme.MUTED, UITheme.typewriter))
	v.add_child(UITheme.label(big, 24, col * 1.2, UITheme.weight(OSWALD, 600)))
	v.add_child(UITheme.label(small, 15, UITheme.SILVER))
	h.add_child(v)

func _hide() -> void:
	AudioManager.play("whoosh")
	if _online:
		_shown = false
		if not _sent_read and not _read_ids().has(_my_fid()):
			_sent_read = true
			Net.send_scout_read()
		_render_online()
		return
	AuctionEngine.hide_scout_card(Game.state)
	Game.autosave()
	_render()

func _complete() -> void:
	var cc := CenterContainer.new()
	cc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.add_child(cc)
	var v := W.vbox(16)
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	cc.add_child(v)
	var ic := Icon.make("check", TEAL, 90)
	ic.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	v.add_child(ic)
	v.add_child(UITheme.label("DISTRIBUTION COMPLETE", 18, TEAL, UITheme.typewriter, HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UITheme.label("INTELLIGENCE DISTRIBUTED.\nTHE AUCTION BEGINS.", 54, UITheme.TEXT, UITheme.weight(OSWALD, 700), HORIZONTAL_ALIGNMENT_CENTER))
	v.add_child(UITheme.label("Keep every card private. The same auction, players, order, and bidding rules remain in force.", 18, UITheme.SILVER, null, HORIZONTAL_ALIGNMENT_CENTER))
	var b := FancyButton.make("🔨  BEGIN THE EXISTING AUCTION", true, 420)
	b.custom_minimum_size.y = 64
	b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(_begin)
	v.add_child(b)
	_complete_label = UITheme.label("", 16, UITheme.RED, null, HORIZONTAL_ALIGNMENT_CENTER)
	v.add_child(_complete_label)
	FX.pop(ic, 1.4, 0.5)
	AudioManager.play("ui_confirm")

var _complete_label: Label

func _begin() -> void:
	var err := AuctionEngine.launch(Game.state)
	if err != "" and err != "scout":
		if is_instance_valid(_complete_label): _complete_label.text = err
		else: W.toast(self, err, UITheme.RED)
		return
	AudioManager.play("hammer")
	Router.go(Router.SCREENS.get(Game.state.screen, "res://scenes/auction.tscn"))

func _back() -> void: pass   # no going back while the deck is being dealt

static func _icon_for(id: String) -> String:
	return {"breakout-star": "star", "underdog-project": "shield", "pookie-sabanth-deal": "deal", "comeback-clause": "lock"}.get(id, "lock")

# ------------------------------------------------------------------ online
func _my_fid() -> String:
	var p = Net.me()
	return String(p.fid) if p != null else ""

func _mine() -> Dictionary:
	var a := NetSession.card_of(Game.state, _my_fid())
	return a if String(a.get("cardId", "")) != "" else {}

func _read_ids() -> Array:
	return _sc().get("readIds", [])

func _render_online(animate := true) -> void:
	# out of the layout at once: a slide-in measured with the old card still
	# there would end in the wrong place
	for c in _content.get_children():
		_content.remove_child(c)
		c.queue_free()
	var mine := _mine()
	var read := _read_ids().has(_my_fid()) or _sent_read
	_drawn = "%s|%s|%s" % [mine.get("cardId", ""), read, _shown]
	var ph := W.vbox(4)
	ph.add_child(UITheme.label("CLASSIFIED INTELLIGENCE — FOR YOUR EYES ONLY", 16, TEAL, UITheme.typewriter))
	var me = Net.me()
	ph.add_child(UITheme.label(String(me.name) if me != null else "", 46, UITheme.TEXT, UITheme.weight(OSWALD, 700)))
	var f := Franchises.get_by_id(_my_fid())
	ph.add_child(UITheme.label("%s · Only your laptop has your card. Everyone else is opening theirs on their own screen." % f.get("name", ""), 17, UITheme.SILVER))
	_content.add_child(ph)
	var cc := CenterContainer.new()
	cc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_content.add_child(cc)
	if mine.is_empty():
		cc.add_child(UITheme.label("Your card is on its way from the host…", 20, UITheme.SILVER, null, HORIZONTAL_ALIGNMENT_CENTER))
	elif _shown:
		cc.add_child(card_panel(mine, "SEAL MY CARD" if read else "I'VE READ IT · SEAL MY CARD", _hide))
	elif read:
		cc.add_child(_sealed("Your card is sealed. You can open it again any time, here, in the auction and on the hub.", "👁  SHOW MY CARD AGAIN"))
	else:
		cc.add_child(_sealed("Your card is sealed.", "👁  REVEAL MY CARD"))
	_who = W.vbox(10)
	_content.add_child(_who)
	_fill_who()
	if animate:   # fade only: the list below may re-lay the screen at any moment
		cc.modulate.a = 0.0
		cc.create_tween().tween_property(cc, "modulate:a", 1.0, 0.3 / FX.spd())

## Who has read their card; the host's BEGIN button.
func _fill_who() -> void:
	if not is_instance_valid(_who): return
	for c in _who.get_children(): c.queue_free()
	var sc := _sc()
	var read := _read_ids()
	_step.text = "%d / %d READ" % [read.size(), sc.assignments.size()]
	var row := W.hbox(12)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	var waiting := []
	var away := []
	for a in sc.assignments:
		var fid := String(a.teamId)
		var o = Net.seat_owner(fid)
		var on: bool = o != null and (o.online or o.host)
		var done: bool = read.has(fid)
		if not done and on: waiting.append(String(a.participantName))
		elif not done: away.append(String(a.participantName))
		var col := UITheme.GREEN if done else (Color("ff9f43") if not on else UITheme.MUTED)
		var t := W.tag("%s · %s  ·  %s" % [a.participantName, Franchises.get_by_id(fid).get("abbreviation", ""), "READ ✓" if done else ("AWAY" if not on else "READING…")], col, 15)
		row.add_child(t)
	_who.add_child(row)
	var msg := ""
	if waiting.size(): msg = "Waiting for %s to read their card." % _names(waiting)
	elif Net.is_host(): msg = "Everyone here has read their card."
	else: msg = "Everyone here has read their card. Waiting for %s to begin the auction." % Net.lobby.get("hostName", "the host")
	if away.size(): msg += "  %s %s away: they can open their card when they're back." % [_names(away), "is" if away.size() == 1 else "are"]
	_who.add_child(UITheme.label(msg, 17, UITheme.SILVER, null, HORIZONTAL_ALIGNMENT_CENTER))
	if Net.is_host():
		var b := FancyButton.make("🔨  BEGIN THE AUCTION", true, 380)
		b.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
		b.disabled = waiting.size() > 0
		b.pressed.connect(_begin_online)
		_who.add_child(b)

static func _names(l: Array) -> String:
	if l.size() <= 1: return "".join(l)
	return ", ".join(l.slice(0, l.size() - 1)) + " and " + String(l[-1])

## Host: everyone here has read their card.
func _begin_online() -> void:
	var sc := _sc()
	sc.distributionComplete = true
	sc.distributionIndex = sc.assignments.size()
	sc.cardVisible = false
	_begin()

func _on_scout_changed() -> void:
	if not is_inside_tree(): return
	_redraw_online()

func _on_net(e: String, _p: Dictionary) -> void:
	if not is_inside_tree() or not e in ["scout", "sync", "card", "goto"]: return
	_redraw_online()

func _redraw_online() -> void:
	var key := "%s|%s|%s" % [_mine().get("cardId", ""), _read_ids().has(_my_fid()) or _sent_read, _shown]
	if key != _drawn: _render_online(false)
	else: _fill_who()

## Online: this laptop's own secret card over any screen (auction, hub).
static func show_card(parent: Node, a: Dictionary) -> void:
	var layer := CanvasLayer.new()
	layer.layer = 60
	parent.add_child(layer)
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.78)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(cc)
	AudioManager.play("card_reveal")
	cc.add_child(card_panel(a, "CLOSE", func():
		AudioManager.play("whoosh")
		layer.queue_free()))

## Online: this laptop's own card in the running game ({} = none / sealed).
static func my_card() -> Dictionary:
	if MatchNet.mode() == "": return {}
	var p = Net.me()
	if p == null: return {}
	var a := NetSession.card_of(Game.state, String(p.fid))
	return a if String(a.get("cardId", "")) != "" else {}

# ------------------------------------------------------------------ drawn bits
class Icon extends Control:
	var kind := "lock"
	var color := Color.WHITE
	static func make(k: String, c: Color, s: float) -> Icon:
		var i := Icon.new()
		i.kind = k; i.color = c
		i.custom_minimum_size = Vector2(s, s)
		i.mouse_filter = Control.MOUSE_FILTER_IGNORE
		return i
	func _draw() -> void:
		var s := minf(size.x, size.y)
		var c := size / 2
		draw_circle(c, s * 0.5, Color(color, 0.12))
		draw_arc(c, s * 0.5 - 1, 0, TAU, 48, Color(color, 0.7), 2, true)
		var col := color * 1.3
		match kind:
			"star":
				var pts := PackedVector2Array()
				for k in 10:
					var r := s * (0.3 if k % 2 == 0 else 0.13)
					var ang := -PI / 2 + k * PI / 5
					pts.append(c + Vector2(cos(ang), sin(ang)) * r)
				draw_colored_polygon(pts, col)
			"shield":
				var w := s * 0.5; var hh := s * 0.56
				var o := c - Vector2(w / 2, hh / 2)
				draw_colored_polygon(PackedVector2Array([o, o + Vector2(w, 0), o + Vector2(w, hh * 0.5), o + Vector2(w / 2, hh), o + Vector2(0, hh * 0.5)]), col)
				draw_rect(Rect2(c + Vector2(-2, -hh * 0.3), Vector2(4, hh * 0.35)), Color(0, 0, 0, 0.7))
				draw_circle(c + Vector2(0, hh * 0.2), 2.5, Color(0, 0, 0, 0.7))
			"deal":
				draw_string(UITheme.weight("res://assets/fonts/Oswald.ttf", 700), Vector2(0, c.y + s * 0.17), "₹", HORIZONTAL_ALIGNMENT_CENTER, size.x, int(s * 0.5), col)
			"check":
				draw_polyline(PackedVector2Array([c + Vector2(-s * 0.2, 0), c + Vector2(-s * 0.05, s * 0.16), c + Vector2(s * 0.22, -s * 0.16)]), col, s * 0.07, true)
			_:
				draw_arc(c + Vector2(0, -s * 0.06), s * 0.14, PI, TAU, 24, col, s * 0.06, true)
				draw_rect(Rect2(c + Vector2(-s * 0.2, -s * 0.06), Vector2(s * 0.4, s * 0.3)), col)
				draw_circle(c + Vector2(0, s * 0.08), s * 0.04, Color(0, 0, 0, 0.7))

## Sealed dossier envelope with a wax seal.
class Envelope extends Control:
	var _t := 0.0
	func _process(d: float) -> void:
		_t += d
		queue_redraw()
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_style_box(UITheme.box(Color("1c212d"), 16, Color(0.24, 0.9, 0.76, 0.6), 2, 24), r)
		for i in range(-10, 40):
			var x := i * 16.0
			draw_line(Vector2(x, 0), Vector2(x - size.y * 0.6, size.y), Color(0.24, 0.9, 0.76, 0.04), 1)
		draw_colored_polygon(PackedVector2Array([Vector2(8, 8), Vector2(size.x - 8, 8), Vector2(size.x / 2, size.y * 0.55)]), Color("262d3d"))
		draw_polyline(PackedVector2Array([Vector2(8, 8), Vector2(size.x / 2, size.y * 0.55), Vector2(size.x - 8, 8)]), Color(0.24, 0.9, 0.76, 0.35), 2, true)
		var c := Vector2(size.x / 2, size.y * 0.55)
		var pulse := 1.0 + 0.04 * sin(_t * 3)
		draw_circle(c, 48 * pulse, Color("8f1d2c"))
		draw_circle(c, 38 * pulse, Color("b3263a"))
		draw_string(UITheme.weight("res://assets/fonts/Oswald.ttf", 700), c + Vector2(-60, 12), "CC", HORIZONTAL_ALIGNMENT_CENTER, 120, 34, Color(1.2, 0.8, 0.7))
		draw_string(UITheme.typewriter, Vector2(0, size.y - 34), "CLASSIFIED · EYES ONLY", HORIZONTAL_ALIGNMENT_CENTER, size.x, 20, Color(0.24, 0.9, 0.76, 0.8))

## Slowly scrolling teal grid behind the dossier.
class GridGlow extends Control:
	var _t := 0.0
	func _init() -> void: mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _process(d: float) -> void:
		_t += d
		queue_redraw()
	func _draw() -> void:
		var step := 64.0
		var off := fmod(_t * 12.0, step)
		var col := Color(0.24, 0.9, 0.76, 0.05)
		var x := -step + off
		while x < size.x:
			draw_line(Vector2(x, 0), Vector2(x, size.y), col, 1)
			x += step
		var y := -step + off
		while y < size.y:
			draw_line(Vector2(0, y), Vector2(size.x, y), col, 1)
			y += step
		var sweep := fmod(_t * 0.15, 1.4) - 0.2
		draw_rect(Rect2(Vector2(0, sweep * size.y), Vector2(size.x, 3)), Color(0.24, 0.9, 0.76, 0.12))
