extends ScreenBase
## The live auction floor (original page.tsx 'auction' screen).
## Star players: sealed bids. Each team takes a private turn at the screen
## (the others look away), seals one secret bid or no bid, then all the
## envelopes open together and the highest bid wins. Everyone else: open
## bidding, any team may raise at any moment.
## Every bid restarts the auctioneer call GOING ONCE / TWICE / THRICE.
## Rules live in AuctionEngine; this screen runs the clock and the show.

const RAIL_W := 380
const CONSOLE_W := 500
const ScoutDist := preload("res://scenes/scout_distribution.gd")

var s: Dictionary
var _now := 0.0               # ms clock, advanced in _process, stops while paused
var _jobs: Array = []         # [{due, token, cb}]
var _token := 0               # bumps per lot: cancels that lot's pending jobs
var _paused := false
var _pause_layer: Control
var _call_started := 0.0
var _call_len := float(AuctionEngine.CALL_DELAY_MS)
var _call_stage := -1
var _rng := RandomNumberGenerator.new()
var _shown_price := 0.0
var _last_bidder = null

var _round_tag: Label
var _lot_label: Label
var _tabs: W.Segmented
var _lot_big: Label
var _lot_of: Label
var _progress: Meter
var _rows: Array = []
var _floor: VBoxContainer
var _squads: ScrollContainer
var _stage: Control
var _card_holder: Control
var _card: PlayerCard
var _pno: Label
var _f1_title: VBoxContainer
var _chip: Label
var _name: Label
var _detail: Label
var _stats: HBoxContainer
var _radar: RadarChart
var _base: Label
var _bnote: Label
var _bid_label: Label
var _bidder_name: Label
var _bidder_crest: Control
var _inc_label: Label
var _banner: Banner
var _strap: Control          # broadcast lower-third on the stage (SOLD / UNSOLD / new lot)
var _gantry: Lights          # F1 start lights for a tied sealed bid
var _go_caption: Label
var _tiles: Array = []
var _history: VBoxContainer
var _history_count: Label
var _unsold_title: Label
var _unsold: Label
var _status: Label
var _mode_label: Label
var _done_bar: Control
# sealed bids
var _sealed_layer: Control
var _sealed_box: VBoxContainer
var _sealed_frame: PanelContainer
var _sealed_state := ""        # "", handover, panel, sealed
var _sealed_steps: Array = []
var _sealed_k := 0
var _sealed_amount: Label
var _sealed_slider: HSlider
var _revealed := {}            # team index -> sealed amount shown so far
# Online play (see NetSession): "" = one shared laptop, "host" = this laptop
# runs the auction and sends every event, "client" = this laptop only shows
# what the host sends and sends back its own team's presses.
const OFFLINE_SEAL_S := 20.0   # host: a disconnected team's sealed bid becomes NO BID
var _net := ""
var _mine := -1                # this laptop's team (online)
var _green_at := -1            # Time ticks when green showed on this screen
var _reported := false         # this laptop already pressed in this showdown
var _resolve_armed := false
var _offline := {}             # host: team -> seconds its player has been away (sealed bids)

func _music() -> String: return "auction_theme"
func _crowd() -> float: return -5.0

func _build() -> void:
	s = Game.state
	s.screen = "auction"
	_rng.randomize()
	if Net.online() and Net.lobby.get("started", false):
		_net = "host" if Net.is_host() else "client"
		_mine = Net.my_team()
	if _net != "client": AuctionEngine.resume(s)
	backdrop.brightness = 0.7
	var root := W.vbox(14)
	root.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(root)
	root.add_child(_top_bar())
	var main := W.hbox(16)
	main.size_flags_vertical = Control.SIZE_EXPAND_FILL
	root.add_child(main)
	main.add_child(_build_rail())
	var right := Control.new()
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	right.size_flags_vertical = Control.SIZE_EXPAND_FILL
	main.add_child(right)
	_floor = W.vbox(16)
	_floor.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	right.add_child(_floor)
	var upper := W.hbox(16)
	upper.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_floor.add_child(upper)
	upper.add_child(_build_stage())
	upper.add_child(_build_console())
	_floor.add_child(_build_tiles())
	_squads = ScrollContainer.new()
	_squads.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_squads.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	_squads.visible = false
	right.add_child(_squads)
	AudioManager.play("cheer", 1.0, -14.0)
	if _net == "host": Net.action.connect(_on_remote)
	if _net == "client":
		Net.game_event.connect(_on_event)
		Net.ended.connect(_on_net_ended)
	_start.call_deferred()

## Header strip: live round tag, lot counter, tabs, pause.
func _top_bar() -> Control:
	var h := W.hbox(16)
	h.custom_minimum_size.y = 50
	h.add_child(LiveDot.new())
	h.add_child(UITheme.label("THE AUCTION FLOOR", 20, UITheme.GOLD, UITheme.display))
	_round_tag = W.tag("TRADITIONAL ROUND", UITheme.CYAN, 15)
	h.add_child(_round_tag)
	h.add_child(W.spacer())
	_lot_label = UITheme.label("", 24, UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 600))
	h.add_child(_lot_label)
	h.add_child(W.spacer())
	_tabs = W.Segmented.new(["🔨  AUCTION FLOOR", "👥  TEAM SQUADS"], 0)
	_tabs.picked.connect(_show_tab)
	for b in _tabs.get_children(): b.custom_minimum_size.x = 200
	h.add_child(_tabs)
	# online Scout Mode: each laptop may look at its own secret card
	if _net != "" and s.config.scoutMode:
		h.add_child(W.small_button("🕵  MY CARD", _show_my_card))
	var pause := W.small_button("☰  MENU" if _net == "client" else "❚❚  PAUSE", _back if _net == "client" else _pause.bind(true))
	h.add_child(pause)
	for c in h.get_children(): if c is Control: c.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return h

func _show_my_card() -> void:
	var a := ScoutDist.my_card()
	if a.is_empty(): W.toast(self, "Your secret card hasn't arrived yet.", UITheme.RED)
	else: ScoutDist.show_card(self, a)

func _build_rail() -> Control:
	var rail := W.vbox(14)
	rail.custom_minimum_size.x = RAIL_W
	var lot := W.panel()
	rail.add_child(lot[0])
	var lv: VBoxContainer = lot[1]
	lv.add_theme_constant_override("separation", 4)
	var top := W.hbox(8)
	top.add_child(UITheme.label("THE AUCTION", 14, UITheme.GOLD, UITheme.display))
	top.add_child(W.spacer())
	top.add_child(LiveDot.new())
	top.add_child(UITheme.label("LIVE ROUND", 13, UITheme.RED, UITheme.display))
	lv.add_child(top)
	var cnt := W.hbox(14)
	_lot_big = UITheme.label("0", 64, UITheme.GOLD_LIGHT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700))
	cnt.add_child(_lot_big)
	_lot_of = UITheme.label("", 15, UITheme.MUTED, UITheme.display)
	_lot_of.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	cnt.add_child(_lot_of)
	lv.add_child(cnt)
	_progress = Meter.new()
	_progress.custom_minimum_size.y = 8
	_progress.color = UITheme.GOLD
	lv.add_child(_progress)
	var purse := W.panel()
	purse[0].size_flags_vertical = Control.SIZE_EXPAND_FILL
	rail.add_child(purse[0])
	var pv: VBoxContainer = purse[1]
	pv.add_theme_constant_override("separation", 6)
	pv.add_child(UITheme.label("LIVE PURSE TRACKER", 14, UITheme.GOLD, UITheme.display))
	var note := UITheme.label("Scout objectives stay private during the auction." if s.config.scoutMode else "Remaining purse percentage · bonus calculated after the auction.", 12, UITheme.MUTED)
	note.autowrap_mode = TextServer.AUTOWRAP_WORD
	pv.add_child(note)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	pv.add_child(scroll)
	var list := W.vbox(8)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	for i in s.teams.size(): list.add_child(_purse_row(i))
	return rail

func _purse_row(i: int) -> Control:
	var t: Dictionary = s.teams[i]
	var col := Color(t.color)
	var p := PanelContainer.new()
	var sb := UITheme.box(tint(col, 0.12), 12, Color(col, 0.45), 1)
	sb.border_width_left = 4
	p.add_theme_stylebox_override("panel", sb)
	p.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
	p.tooltip_text = "Show every purse figure for %s" % t.name
	var v := W.vbox(3)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var m := W.margin(v, 10)
	m.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_child(m)
	var h1 := W.hbox(8)
	h1.add_child(W.crest(t.abbreviation, col, 30))
	var nm := UITheme.label(t.name, 15, UITheme.TEXT, UITheme.display)
	nm.clip_text = true
	nm.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h1.add_child(nm)
	var tag := W.tag("READY", UITheme.GREEN, 11)
	h1.add_child(tag)
	v.add_child(h1)
	var h2 := W.hbox(8)
	var rem := UITheme.label("", 23, UITheme.GOLD_LIGHT, UITheme.weight("res://assets/fonts/Oswald.ttf", 600))
	rem.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h2.add_child(rem)
	var sq := UITheme.label("", 18, UITheme.TEXT, UITheme.display)
	h2.add_child(sq)
	v.add_child(h2)
	var meter := Meter.new()
	meter.custom_minimum_size.y = 7
	meter.color = col.lightened(0.15)
	v.add_child(meter)
	var small := UITheme.label("", 12, UITheme.MUTED)
	v.add_child(small)
	for c in [h1, h2, meter, small] + h1.get_children() + h2.get_children(): c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed and e.button_index == MOUSE_BUTTON_LEFT: _purse_details(i))
	_rows.append({panel = p, rem = rem, squad = sq, meter = meter, small = small, tag = tag, shown = float(t.budget)})
	return p

func _build_stage() -> Control:
	var panel := PanelContainer.new()
	panel.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	panel.add_theme_stylebox_override("panel", UITheme.box(Color(0.042, 0.05, 0.068, 0.82), 22, Color(UITheme.GOLD, 0.25), 1, 22))
	_stage = Control.new()
	_stage.clip_contents = false
	panel.add_child(_stage)
	var h := W.hbox(28)
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 30; h.offset_right = -24; h.offset_top = 22; h.offset_bottom = -18
	h.alignment = BoxContainer.ALIGNMENT_BEGIN
	_stage.add_child(h)
	var card_col := W.vbox(14)
	card_col.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(card_col)
	_card_holder = Control.new()
	_card_holder.custom_minimum_size = Vector2(PlayerCard.SIZE.x + 20, PlayerCard.SIZE.y)
	card_col.add_child(_card_holder)
	var info := W.vbox(8)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	info.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(info)
	_pno = UITheme.label("", 14, UITheme.MUTED, UITheme.display)
	info.add_child(_pno)
	_f1_title = W.vbox(0)
	_f1_title.add_child(UITheme.label("STAR PLAYER · SEALED BID", 26, Color(1.35, 0.43, 0.51), UITheme.weight("res://assets/fonts/Oswald.ttf", 700)))
	_f1_title.add_child(UITheme.label("ONE SECRET BID EACH · HIGHEST BID WINS", 14, UITheme.GOLD_LIGHT, UITheme.display))
	info.add_child(_f1_title)
	_chip = W.tag("", UITheme.GOLD, 14)
	_chip.size_flags_horizontal = Control.SIZE_SHRINK_BEGIN
	info.add_child(_chip)
	_name = UITheme.label("", 52, UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700))
	_name.add_theme_constant_override("outline_size", 8)
	_name.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.4))
	info.add_child(_name)
	_detail = UITheme.label("", 16, UITheme.SILVER, UITheme.display)
	info.add_child(_detail)
	_stats = W.hbox(22)
	info.add_child(_stats)
	_radar = RadarChart.new()
	info.add_child(_radar)
	_base = UITheme.label("", 20, UITheme.TEXT, UITheme.display)
	info.add_child(_base)
	_bnote = UITheme.label("Starting bid · final sale price can rise with demand", 13, UITheme.MUTED)
	info.add_child(_bnote)
	return panel

func _build_console() -> Control:
	var col := W.vbox(14)
	col.custom_minimum_size.x = CONSOLE_W
	var bid := W.panel()
	col.add_child(bid[0])
	var bv: VBoxContainer = bid[1]
	bv.add_theme_constant_override("separation", 8)
	var boxes := W.hbox(12)
	bv.add_child(boxes)
	var b1 := W.vbox(0)
	b1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b1.add_child(UITheme.label("CURRENT BID", 13, UITheme.MUTED, UITheme.display))
	_bid_label = UITheme.label("", 44, Color(1.25, 0.4, 0.47), UITheme.weight("res://assets/fonts/Oswald.ttf", 700))
	b1.add_child(_bid_label)
	boxes.add_child(b1)
	var b2 := W.vbox(0)
	b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b2.add_child(UITheme.label("HIGHEST BIDDER", 13, UITheme.MUTED, UITheme.display))
	var bh := W.hbox(10)
	_bidder_crest = Control.new()
	_bidder_crest.custom_minimum_size = Vector2(38, 44)
	bh.add_child(_bidder_crest)
	_bidder_name = UITheme.label("—", 21, UITheme.TEXT, UITheme.display)
	_bidder_name.autowrap_mode = TextServer.AUTOWRAP_WORD
	_bidder_name.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_bidder_name.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	bh.add_child(_bidder_name)
	b2.add_child(bh)
	boxes.add_child(b2)
	_inc_label = UITheme.label("", 14, UITheme.SILVER, UITheme.display)
	bv.add_child(_inc_label)
	_banner = Banner.new()
	_banner.custom_minimum_size.y = 214
	col.add_child(_banner)
	var hist := W.panel()
	hist[0].size_flags_vertical = Control.SIZE_EXPAND_FILL
	col.add_child(hist[0])
	var hv: VBoxContainer = hist[1]
	hv.add_theme_constant_override("separation", 6)
	var hh := W.hbox(8)
	var ht := W.vbox(0)
	ht.add_child(UITheme.label("THE AUCTION FLOOR", 12, UITheme.GOLD, UITheme.display))
	ht.add_child(UITheme.label("Recent calls", 22, UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 600)))
	hh.add_child(ht)
	hh.add_child(W.spacer())
	_history_count = UITheme.label("", 13, UITheme.MUTED, UITheme.display)
	hh.add_child(_history_count)
	hv.add_child(hh)
	_history = W.vbox(4)
	hv.add_child(_history)
	hv.add_child(W.divider())
	_unsold_title = UITheme.label("", 12, UITheme.MUTED, UITheme.display)
	hv.add_child(_unsold_title)
	_unsold = UITheme.label("", 14, UITheme.SILVER)
	_unsold.autowrap_mode = TextServer.AUTOWRAP_WORD
	hv.add_child(_unsold)
	return col

func _build_tiles() -> Control:
	var wrap := W.vbox(8)
	var row := W.hbox(12)
	row.custom_minimum_size.y = 176
	wrap.add_child(row)
	for i in s.teams.size():
		var t: Dictionary = s.teams[i]
		var col := Color(t.color)
		var p := PanelContainer.new()
		p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var v := W.vbox(8)
		p.add_child(W.margin(v, 12))
		var h := W.hbox(10)
		h.add_child(W.crest(t.abbreviation, col, 40))
		var nv := W.vbox(-2)
		nv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		var short := UITheme.label(String(t.name).split(" ")[0].to_upper(), 20, UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700))
		short.clip_text = true
		nv.add_child(short)
		var who := UITheme.label(("YOU · " if _net != "" and i == _mine else "") + String(t.participant), 13, col.lightened(0.45), UITheme.display)
		who.clip_text = true
		nv.add_child(who)
		h.add_child(nv)
		v.add_child(h)
		var keys := W.hbox(8)
		keys.alignment = BoxContainer.ALIGNMENT_CENTER
		var km: Array = s.config.keyMap[i]
		var bid := W.keycap(km[0], "BID")
		var pas := W.keycap(km[1], "PASS")
		for k in [bid, pas]:
			k.custom_minimum_size = Vector2(78, 64)
			keys.add_child(k)
		bid.pressed.connect(_do_action.bind(i, "bid"))
		pas.pressed.connect(_do_action.bind(i, "pass"))
		v.add_child(keys)
		var tag := UITheme.label("", 13, UITheme.MUTED, UITheme.display, HORIZONTAL_ALIGNMENT_CENTER)
		v.add_child(tag)
		row.add_child(p)
		_tiles.append({panel = p, bid = bid, pass_btn = pas, tag = tag, color = col})
	var foot := W.hbox(12)
	_status = UITheme.label("", 15, UITheme.SILVER)
	_status.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_status.clip_text = true
	foot.add_child(_status)
	_mode_label = UITheme.label("", 13, UITheme.GOLD, UITheme.display)
	foot.add_child(_mode_label)
	wrap.add_child(foot)
	return wrap

# ------------------------------------------------------------------ clock
func _later(ms: float, cb: Callable, lot_bound := true) -> void:
	_jobs.append({due = _now + ms, token = _token if lot_bound else -1, cb = cb})

func _process(delta: float) -> void:
	if _paused: return
	_now += delta * 1000.0
	var due := _jobs.filter(func(j): return j.due <= _now)
	if due.size():
		_jobs = _jobs.filter(func(j): return j.due > _now)
		for j in due:
			if j.token == -1 or j.token == _token: j.cb.call()
	var a: Dictionary = s.auction
	if _net == "host" and a.phase == "sealed": _check_offline(delta)
	if a.phase == "countdown" and _call_stage >= 0:
		_banner.progress = clampf((_now - _call_started) / _call_len, 0.0, 1.0)
	_banner.queue_redraw()
	_pulse_tiles()

static func _thousands(n: int) -> String:
	var t := str(n)
	return t if t.length() <= 3 else t.substr(0, t.length() - 3) + "," + t.substr(t.length() - 3)

# ------------------------------------------------------------------ flow
func _start() -> void:
	if _net == "client":
		_sync_view(Net.last_extra)
		return
	if _net == "host": _emit("sync", _extra())
	var a: Dictionary = s.auction
	match a.phase:
		"done":
			_show_lot(false)
			_refresh()
			_show_done()
		"sold":
			_show_lot(false)
			_refresh()
			_later(AuctionEngine.SOLD_HOLD_MS, _advance)
		"countdown":
			_show_lot(false)
			_refresh()
			_start_countdown()
		"traditional":
			_show_lot(false)
			_refresh()
		"sealed":
			_show_lot(false)
			_dim_for_star()
			_refresh()
			if _net == "": _show_sealed_turn()
			else: _sealed_online()
		"reveal":
			_show_lot(false)
			_dim_for_star()
			_start_reveal()
		"lights":
			_show_lot(false)
			_dim_for_star()
			for i in s.auction.sealed.order: _revealed[int(i)] = int(s.auction.sealed.bids.get(str(i), 0))
			_start_showdown()
		_:
			_present_lot()

## New lot: deal the card, then hold before bidding opens.
func _present_lot() -> void:
	var notes := AuctionEngine.take_announcements(s)
	Game.autosave()
	_lot_fx(notes)
	_emit("lot", {notes = notes})
	_later(AuctionEngine.INTRO_HOLD_MS, _open)

## A new lot on every screen: deal the card, the strap, star-round drama.
func _lot_fx(notes: Array) -> void:
	if _gantry: _gantry.visible = false
	_token += 1
	_call_stage = -1
	_last_bidder = -99   # force the bidder box to refresh for the new lot
	_reported = false
	_resolve_armed = false
	_offline = {}
	var a: Dictionary = s.auction
	_show_lot(true)
	_refresh()
	for k in mini(3, s.pool.size()): PlayerDB.prefetch(s.pool[k].name)
	for k in notes.size():
		var msg: String = notes[k]
		_later(250 + k * 1600, func(): W.toast(_stage, msg, UITheme.GOLD_LIGHT, 3.4, true))
	_revealed = {}
	_close_sealed_layer()
	var f1: bool = a.current.f1
	_lot_strap()
	if f1:
		_dim_for_star()
		FX.caption(stage, "STAR PLAYER · SEALED BIDS", Color(1.4, 0.45, 0.53), 84, 0.6)
		AudioManager.play("roar", 1.0, -12.0)
	else:
		backdrop.create_tween().tween_property(backdrop, "brightness", 0.7, 0.5)

func _open() -> void:
	AuctionEngine.open_bidding(s)
	if s.auction.phase == "sealed": Game.autosave()
	_open_fx()
	_emit("open")

## Bidding opens on every screen.
func _open_fx() -> void:
	var a: Dictionary = s.auction
	if a.phase == "sealed":
		if _net == "": _show_sealed_turn()
		else: _sealed_online()
	elif a.phase == "traditional":
		AudioManager.play("ui_confirm", 1.0, -4.0)
		for i in a.eligible: FX.pop(_tiles[i].panel, 1.05, 0.3)
	_refresh()

## This laptop pressed BID or PASS for team i (key, button or click).
func _do_action(i: int, kind: String) -> void:
	if _paused or i >= s.teams.size(): return
	if _net != "" and i != _mine: return   # online: only your own team
	var a: Dictionary = s.auction
	var tile: Dictionary = _tiles[i]
	if a.phase in ["lights", "green"]:
		if kind == "bid" and AuctionEngine.showdown_left(s).has(i):
			W.keycap_flash(tile.bid)
			if _net == "": _showdown_key(i)
			else: _react(i)
		return
	if a.phase in ["sealed", "reveal"]:
		if a.phase == "sealed" and _sealed_team() == i:
			W.keycap_flash(tile.bid if kind == "bid" else tile.pass_btn)
			_sealed_key(kind)
		return
	W.keycap_flash(tile.bid if kind == "bid" else tile.pass_btn)
	if _net == "client":
		Net.send_act({kind = kind})
		return
	_apply_action(i, kind)

## The engine decides a BID or PASS (this laptop, or a player's over the network).
func _apply_action(i: int, kind: String) -> void:
	var a: Dictionary = s.auction
	var res := AuctionEngine.action(s, i, kind, int(_now))
	if res.result == "ignored": return
	_action_fx(i, res.result)
	_emit("act", {i = i, r = res.result})
	match res.result:
		"pass":
			if a.phase == "countdown":
				if _call_stage < 0: _start_countdown()
				elif AuctionEngine.uncontested(s):
					# last rival dropped out: the remaining calls come quickly
					var rev := AuctionEngine.hurry_calls(s)
					_call_len = AuctionEngine.FAST_CALL_MS
					_call_started = _now
					_emit("hurry", {len = _call_len})
					_later(AuctionEngine.FAST_CALL_MS, _call.bind(_call_stage + 1, rev))
		"pass_settled":
			_on_settled(res)
		"bid":
			_start_countdown()
	_refresh()

func _action_fx(i: int, result: String) -> void:
	var a: Dictionary = s.auction
	var tile: Dictionary = _tiles[i]
	match result:
		"pass", "pass_settled":
			AudioManager.play("ui_back", 0.9, -4.0)
			FX.pop(tile.panel, 0.96, 0.25)
		"blocked":
			AudioManager.play("bid_blocked")
			FX.shake(tile.panel, 12, 0.35)
			W.toast(_stage, a.status, UITheme.RED, 3.4)
		"bid":
			AudioManager.play("bid", 1.0 + minf(0.5, float(a.price) / 4000.0))
			FX.pop(tile.panel, 1.08, 0.3)
			var from: Vector2 = tile.panel.global_position - global_position + tile.panel.size / 2
			FX.burst(stage, from, Color(tile.color, 1.0) * 1.5, 14, "sparks")
	_refresh()

func _start_countdown() -> void:
	var rev: int = s.auction.revision
	_call(0, rev)

func _call(stage_i: int, rev: int) -> void:
	var a: Dictionary = s.auction
	if rev != int(a.revision) or a.phase != "countdown": return
	var r := AuctionEngine.countdown_call(s, stage_i)
	if r.is_empty(): return
	if r.has("settled"):
		_on_settled(r)
		return
	_call_fx(stage_i, float(AuctionEngine.call_delay(s)))
	_emit("call", {st = stage_i, len = _call_len})
	_later(_call_len, _call.bind(stage_i + 1, rev))

## GOING ONCE / TWICE / THRICE on every screen.
func _call_fx(stage_i: int, length: float) -> void:
	_call_stage = stage_i
	_call_started = _now
	_call_len = length
	AudioManager.play("call", 1.0 + stage_i * 0.15)
	if stage_i == AuctionEngine.CALLS.size() - 1:
		AudioManager.play("heartbeat", 1.0, -2.0)   # last call: hold your breath
		AudioManager.duck(-10.0, _call_len / 1000.0)
	_banner.stage = stage_i
	_banner.punch()
	_refresh()

# ------------------------------------------------------------------ sealed bids
func _dim_for_star() -> void:
	backdrop.create_tween().tween_property(backdrop, "brightness", 0.42, 0.8)

func _close_sealed_layer() -> void:
	if is_instance_valid(_sealed_layer): _sealed_layer.queue_free()
	_sealed_layer = null
	_sealed_state = ""

## Full-screen private booth for one team at a time.
func _booth(col: Color) -> void:
	if not is_instance_valid(_sealed_layer):
		_sealed_layer = Control.new()
		_sealed_layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_sealed_layer.z_index = 60
		var dim := ColorRect.new()
		dim.color = Color(0.017, 0.02, 0.027, 0.93)
		dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		_sealed_layer.add_child(dim)
		var cc := CenterContainer.new()
		cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_sealed_layer.add_child(cc)
		_sealed_frame = PanelContainer.new()
		_sealed_frame.custom_minimum_size = Vector2(760, 0)
		cc.add_child(_sealed_frame)
		_sealed_box = W.vbox(14)
		_sealed_box.alignment = BoxContainer.ALIGNMENT_CENTER
		_sealed_frame.add_child(W.margin(_sealed_box, 34))
		add_child(_sealed_layer)
	_sealed_frame.add_theme_stylebox_override("panel", UITheme.box(Color(0.058, 0.07, 0.095, 0.99), 22, col.lightened(0.2), 3, 30))
	for c in _sealed_box.get_children(): c.queue_free()

func _center(n: Control) -> Control:
	n.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	if n is Label: n.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_sealed_box.add_child(n)
	return n

func _booth_button(text: String, cb: Callable, primary := false) -> Button:
	var b := W.small_button(text, func(): if not _paused: cb.call(), primary)
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size.y = 56
	return b

## Hand the screen to the next team: "everyone else, look away".
func _show_sealed_turn() -> void:
	var i := AuctionEngine.sealed_turn(s)
	if i < 0:
		_close_sealed_layer()
		return
	var t: Dictionary = s.teams[i]
	var col := Color(t.color)
	_booth(col)
	_sealed_state = "handover"
	var sd: Dictionary = s.auction.sealed
	_center(UITheme.label("SEALED BID  ·  %d OF %d" % [int(sd.at) + 1, sd.order.size()], 15, UITheme.GOLD, UITheme.display))
	var who := W.hbox(16)
	who.add_child(W.crest(t.abbreviation, col, 64))
	var nv := W.vbox(-2)
	nv.add_child(UITheme.label(t.name, 36, UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700)))
	nv.add_child(UITheme.label(String(t.participant), 18, col.lightened(0.45), UITheme.display))
	nv.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	who.add_child(nv)
	_center(who)
	_center(UITheme.label("Everyone else, look away.", 30, UITheme.GOLD_LIGHT, UITheme.weight("res://assets/fonts/Oswald.ttf", 600)))
	_center(UITheme.label("Only %s should see the next screen. Your bid stays secret until every team has bid." % String(t.participant), 16, UITheme.SILVER))
	_center(_booth_button("SHOW MY BID PANEL", _sealed_panel, true))
	_center(UITheme.label("or press your BID key (%s)" % String(s.config.keyMap[i][0]).to_upper(), 14, UITheme.MUTED, UITheme.display))
	FX.pop(_sealed_frame, 0.94, 0.3)
	AudioManager.play("ui_confirm", 1.0, -6.0)
	_refresh()

## Which team's private panel this laptop shows: the team on turn when the
## laptop is shared, your own team online.
func _sealed_team() -> int:
	return _mine if _net != "" else AuctionEngine.sealed_turn(s)

## Online: every team bids at the same time, each on its own laptop, so the
## panel opens straight away (no "look away" handover).
func _sealed_online() -> void:
	var sd: Dictionary = s.auction.get("sealed", {})
	if s.auction.phase != "sealed" or _mine < 0 or not sd.get("order", []).has(_mine) or sd.get("bids", {}).has(str(_mine)):
		_close_sealed_layer()
		return
	if _sealed_state in ["panel", "sealed"]: return
	_sealed_state = "handover"
	_sealed_panel()

## The private panel: pick an amount on your bid ladder, then seal it.
func _sealed_panel() -> void:
	var i := _sealed_team()
	if i < 0 or _sealed_state != "handover": return
	var t: Dictionary = s.teams[i]
	var col := Color(t.color)
	var p: Dictionary = s.auction.current
	_booth(col)
	_sealed_state = "panel"
	_sealed_steps = AuctionEngine.sealed_steps(s, i)
	_sealed_k = 0
	_center(UITheme.label("%s  ·  YOUR SECRET BID" % String(t.name).to_upper(), 15, col.lightened(0.45), UITheme.display))
	_center(UITheme.label("%s  ·  OVR %d  ·  BASE %s" % [p.name, int(p.overall), CricketRules.format_currency(p.price)], 22, UITheme.TEXT, UITheme.display))
	if _sealed_steps.is_empty():
		_center(UITheme.label("You can't afford this player any more.", 20, UITheme.SILVER))
		_center(_booth_button("OK · NO BID", _seal.bind(0), true))
		return
	var row := W.hbox(18)
	var minus := _booth_button("−", _sealed_step.bind(-1))
	var plus := _booth_button("+", _sealed_step.bind(1))
	for b in [minus, plus]:
		b.custom_minimum_size = Vector2(84, 84)
		b.add_theme_font_size_override("font_size", 46)
	row.add_child(minus)
	_sealed_amount = UITheme.label("", 72, Color(1.3, 0.42, 0.49), UITheme.weight("res://assets/fonts/Oswald.ttf", 700), HORIZONTAL_ALIGNMENT_CENTER)
	_sealed_amount.custom_minimum_size.x = 380
	row.add_child(_sealed_amount)
	row.add_child(plus)
	_center(row)
	_sealed_slider = HSlider.new()
	_sealed_slider.min_value = 0
	_sealed_slider.max_value = _sealed_steps.size() - 1
	_sealed_slider.step = 1
	_sealed_slider.focus_mode = Control.FOCUS_NONE
	_sealed_slider.custom_minimum_size = Vector2(620, 34)
	_sealed_slider.value_changed.connect(func(v: float): if not _paused: _sealed_set(int(v)))
	_center(_sealed_slider)
	var quick := W.hbox(10)
	quick.add_child(_booth_button("BASE", func(): _sealed_set(0)))
	quick.add_child(_booth_button("−5 STEPS", _sealed_step.bind(-5)))
	quick.add_child(_booth_button("+5 STEPS", _sealed_step.bind(5)))
	quick.add_child(_booth_button("MY LIMIT", func(): _sealed_set(_sealed_steps.size() - 1)))
	_center(quick)
	_center(UITheme.label("Your limit is %s (it keeps your reserve for the slots still to fill)." % CricketRules.format_currency(_sealed_steps[-1]), 15, UITheme.MUTED))
	var keys: Array = s.config.keyMap[i]
	_center(UITheme.label("%s raises  ·  %s lowers  ·  ENTER seals" % [String(keys[0]).to_upper(), String(keys[1]).to_upper()], 14, UITheme.MUTED, UITheme.display))
	var acts := W.hbox(14)
	acts.add_child(_booth_button("NO BID", _seal.bind(0)))
	acts.add_child(_booth_button("SEAL MY BID", _seal_current, true))
	_center(acts)
	_sealed_set(0)

func _sealed_set(k: int) -> void:
	if _sealed_state != "panel" or _sealed_steps.is_empty(): return
	var was := _sealed_k
	_sealed_k = clampi(k, 0, _sealed_steps.size() - 1)
	if is_instance_valid(_sealed_amount):
		_sealed_amount.text = CricketRules.format_currency(_sealed_steps[_sealed_k])
		if was != _sealed_k: FX.pop(_sealed_amount, 1.08, 0.2)
	if is_instance_valid(_sealed_slider): _sealed_slider.set_value_no_signal(_sealed_k)
	if was != _sealed_k: AudioManager.play("tick", 1.0 + 0.4 * float(_sealed_k) / _sealed_steps.size(), -6.0)

func _sealed_step(d: int) -> void: _sealed_set(_sealed_k + d)

## The team on turn pressed one of its own keys.
func _sealed_key(kind: String) -> void:
	match _sealed_state:
		"handover":
			if kind == "bid": _sealed_panel()
		"panel":
			_sealed_step(1 if kind == "bid" else -1)

func _seal_current() -> void:
	if _sealed_state != "panel": return
	_seal(_sealed_steps[_sealed_k] if _sealed_steps.size() else 0)

func _seal(amount: int) -> void:
	var i := _sealed_team()
	if i < 0 or _sealed_state != "panel": return
	if _net != "":
		if _net == "client": Net.send_act({kind = "seal", amount = amount})
		elif not _apply_seal(i, amount): return
		_booth_sealed(i, "Waiting for the other teams to bid…")
		_later(1400, func(): if _sealed_state == "sealed": _close_sealed_layer())
		return
	var res := AuctionEngine.seal_bid(s, i, amount)
	if res.result != "sealed": return
	_booth_sealed(i, "Hand over to the next team." if not res.done else "Every team has bid. Opening the envelopes…")
	_sealed_in_fx(i)
	Game.autosave()
	_refresh()
	_later(900, func():
		if s.auction.phase == "sealed": _show_sealed_turn()
		elif s.auction.phase == "reveal":
			_close_sealed_layer()
			_start_reveal())

func _booth_sealed(i: int, msg: String) -> void:
	_booth(Color(s.teams[i].color))
	_sealed_state = "sealed"
	_center(UITheme.label("ENVELOPE SEALED", 46, UITheme.GOLD_LIGHT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700)))
	_center(UITheme.label(msg, 18, UITheme.SILVER))
	FX.pop(_sealed_frame, 1.05, 0.3)
	AudioManager.play("coin")

## A team's envelope went in (every screen).
func _sealed_in_fx(i: int) -> void:
	if i < 0 or i >= _tiles.size(): return
	FX.pop(_tiles[i].panel, 1.06, 0.3)
	if _net != "" and i != _mine: AudioManager.play("tick", 0.8, -4.0)
	_refresh()

## Host: a team seals (this laptop or a player's). Any order online.
func _apply_seal(i: int, amount: int) -> bool:
	var res := AuctionEngine.seal_bid(s, i, amount, Callable(), true)
	if res.result != "sealed": return false
	_offline.erase(i)
	Game.autosave()
	_sealed_in_fx(i)
	_emit("sealed_in", {i = i})
	if res.done: _later(900, func():
		_close_sealed_layer()
		_start_reveal())
	return true

## Open the envelopes lowest first, then the hammer falls for the top bid.
func _start_reveal() -> void:
	var a: Dictionary = s.auction
	var sd: Dictionary = a.sealed
	var order: Array = sd.order.duplicate()
	order.sort_custom(func(x, y): return int(sd.bids.get(str(x), 0)) < int(sd.bids.get(str(y), 0)))
	_reveal_start_fx()
	_emit("reveal")
	var k := 0
	for i in order:
		_later(700 + k * AuctionEngine.REVEAL_STEP_MS, _reveal_one.bind(int(i), k, order.size()))
		k += 1
	_later(700 + k * AuctionEngine.REVEAL_STEP_MS + AuctionEngine.REVEAL_HOLD_MS, _finish_reveal)

func _reveal_start_fx() -> void:
	_close_sealed_layer()
	_revealed = {}
	FX.caption(stage, "OPENING THE ENVELOPES", Color(1.4, 0.45, 0.53), 72, 0.5)
	AudioManager.play("call")
	_refresh()

func _reveal_one(i: int, k: int, n: int) -> void:
	if s.auction.phase != "reveal": return
	var v := int(s.auction.sealed.bids.get(str(i), 0))
	_reveal_fx(i, v, k, n)
	_emit("env", {i = i, v = v, k = k, n = n})

func _reveal_fx(i: int, v: int, k: int, n: int) -> void:
	_revealed[i] = v
	var tile: Dictionary = _tiles[i]
	if v > 0:
		AudioManager.play("bid", 0.85 + 0.35 * float(k) / maxf(1, n - 1))
		FX.pop(tile.panel, 1.1, 0.3)
		var at: Vector2 = tile.panel.global_position - global_position + tile.panel.size / 2
		FX.burst(stage, at, Color(tile.color, 1.0) * 1.5, 12, "sparks")
	else:
		AudioManager.play("ui_back", 0.9, -4.0)
		FX.pop(tile.panel, 0.96, 0.25)
	_refresh()

func _finish_reveal() -> void:
	if s.auction.phase != "reveal": return
	var r := AuctionEngine.finish_sealed(s)
	if r.is_empty(): return
	for i in s.auction.sealed.order: _revealed[int(i)] = int(s.auction.sealed.bids.get(str(i), 0))
	if r.get("showdown", false):
		_start_showdown()
		return
	var note := ""
	if r.get("tie", false) and r.sold:
		note = "TIE AT %s · %s WINS THE DRAW" % [CricketRules.format_currency(r.price), String(s.teams[r.team].name).to_upper()]
	_on_settled(r, note)

# ------------------------------------------------------------------ tie showdown
## Tied top sealed bids: five red lights, then green. The first tied team to hit
## BID after green wins at the tied price; a press before green is a false start.
func _start_showdown() -> void:
	_showdown_fx(true)
	_emit("showdown")
	_later(1500 + AuctionEngine.LIGHT_FIRST_MS, _light.bind(1))

## The gantry over the stage (every screen). loud = the big TIE! moment.
func _showdown_fx(loud: bool) -> void:
	var a: Dictionary = s.auction
	_close_sealed_layer()
	if _gantry == null:
		_gantry = Lights.new()
		_gantry.z_index = 14
		_stage.add_child(_gantry)
	_gantry.size = Vector2(minf(620.0, _stage.size.x - 40), 104)
	_gantry.position = Vector2((_stage.size.x - _gantry.size.x) / 2, 18)
	_gantry.visible = true
	_gantry.lit = int(a.get("lights", 0)) if a.phase == "lights" else 0
	_gantry.green = a.phase == "green"
	_reported = false
	_green_at = Time.get_ticks_msec() if a.phase == "green" else -1
	if not loud: return
	AudioManager.duck(-22.0, 3.6)   # near silence while the lights come on
	_gantry.modulate.a = 0
	_gantry.create_tween().tween_property(_gantry, "modulate:a", 1.0, 0.4)
	var names: Array = a.sealed.tied.map(func(i): return String(s.teams[int(i)].abbreviation))
	FX.caption(stage, "TIE! REACTION SHOWDOWN", Color(1.4, 0.45, 0.53), 76, 0.8)
	W.toast(_stage, "%s tied at %s · wait for GREEN, then hit your BID key · jump early and you're out" % [" v ".join(names), CricketRules.format_currency(int(a.sealed.price))], UITheme.GOLD_LIGHT, 4.5, false)
	AudioManager.play("roar", 1.0, -10.0)
	_refresh()

func _light(n: int) -> void:
	if s.auction.phase != "lights": return
	AuctionEngine.light_on(s, n)
	_light_fx(n)
	_emit("light", {n = n})
	if n < 5: _later(AuctionEngine.LIGHT_STEP_MS, _light.bind(n + 1))
	else: _later(AuctionEngine.LIGHT_STEP_MS + 700.0 + _rng.randf() * 1500.0, _green)

func _light_fx(n: int) -> void:
	if _gantry == null: return
	_gantry.lit = n
	AudioManager.play("light", (260.0 + n * 55.0) / 520.0, -2.0)
	_refresh()

func _green() -> void:
	if s.auction.phase != "lights": return
	AuctionEngine.go_green(s, int(_now))
	_green_fx()
	_emit("green")

## GO! Online, this screen's own clock starts now: the reaction is timed here.
func _green_fx() -> void:
	if _gantry == null: return
	_green_at = Time.get_ticks_msec()
	_gantry.lit = 0
	_gantry.green = true
	AudioManager.play("green_light")
	FX.flash(stage, Color(0.2, 1.0, 0.45, 0.18), 0.4)
	_go_caption = FX.caption(stage, "GO!", Color(0.4, 2.0, 0.7), 170, 0.35)
	_refresh()

## One shared laptop: the host clock times every press.
func _showdown_key(i: int) -> void:
	_showdown_result(i, AuctionEngine.showdown_press(s, i, int(_now)))

## Online: this laptop pressed BID in the showdown. The time is measured from
## green on THIS screen, so internet delay doesn't matter.
func _react(i: int) -> void:
	if _reported: return
	_reported = true
	var early: bool = s.auction.phase != "green" or _green_at < 0
	var ms := -1 if early else maxi(1, Time.get_ticks_msec() - _green_at)
	if early:
		AudioManager.play("bid_blocked", 0.7)
		FX.shake(_tiles[i].panel, 10, 0.4)
	else:
		AudioManager.play("bid", 1.2)
		W.toast(_stage, "YOUR TIME · %d MS" % ms, UITheme.GREEN, 2.2, true)
	if _net == "client": Net.send_act({kind = "react", ms = ms})
	else: _apply_react(i, ms)

## Host: a showdown time (or a false start) arrived.
func _apply_react(i: int, ms: int) -> void:
	_showdown_result(i, AuctionEngine.showdown_report(s, i, ms))

func _showdown_result(i: int, res: Dictionary) -> void:
	match res.result:
		"false_start":
			_false_start_fx(i)
			_emit("false", {i = i})
		"reported":
			# wait a moment for slower connections, then the fastest time wins
			if not _resolve_armed:
				_resolve_armed = true
				_later(1500, _resolve_showdown)
		"showdown_won":
			var t = res.get("team", i)
			var p := {team = int(t) if t != null else i, reaction = res.get("reaction"), i = i}
			_won_fx(p)
			_emit("won", p)
			_on_settled(res)
			return
	_refresh()

func _resolve_showdown() -> void:
	_resolve_armed = false
	var res := AuctionEngine.showdown_resolve(s)
	if res.result == "showdown_won": _showdown_result(int(res.get("team", -1)), res)

func _false_start_fx(i: int) -> void:
	if i < 0 or i >= _tiles.size(): return
	var tile: Dictionary = _tiles[i]
	AudioManager.play("bid_blocked", 0.7)
	FX.shake(tile.panel, 10, 0.4)
	FX.flash(tile.panel, Color(1, 0.1, 0.1, 0.5), 0.5)
	W.toast(_stage, s.auction.status, UITheme.RED, 2.4, true)
	_refresh()

## The showdown has a winner (every screen).
func _won_fx(p: Dictionary) -> void:
	if is_instance_valid(_go_caption): _go_caption.queue_free()
	if _gantry: _gantry.visible = false
	var win: int = int(p.team)
	if win < 0 or win >= _tiles.size(): return
	var wt: Dictionary = _tiles[win]
	AudioManager.play("bid", 1.3)
	FX.pop(wt.panel, 1.1, 0.3)
	var at: Vector2 = wt.panel.global_position - global_position + wt.panel.size / 2
	FX.burst(stage, at, Color(wt.color, 1.0) * 1.6, 18, "sparks")
	if p.get("reaction") != null: FX.caption(stage, "%d MS" % int(p.reaction), Color(0.5, 2.0, 0.8), 110, 0.5)
	else:
		var pi := int(p.get("i", win))
		if pi >= 0 and pi < _tiles.size(): FX.shake(_tiles[pi].panel, 10, 0.4)
		W.toast(_stage, "FALSE START · %s wins the showdown" % String(s.teams[win].name).to_upper(), UITheme.GOLD_LIGHT, 3.0, true)

## Hammer falls: SOLD (stamp, confetti, card flies to the buyer) or UNSOLD.
func _on_settled(res: Dictionary, note := "") -> void:
	var t = res.get("team")
	var pr = res.get("price")
	var p := {sold = bool(res.get("sold", false)), team = int(t) if t != null else -1, price = int(pr) if pr != null else int(s.auction.price), note = note}
	_settled_fx(p)
	_emit("settled", p)
	Game.autosave()
	_later(AuctionEngine.SOLD_HOLD_MS, _advance)

func _settled_fx(res: Dictionary) -> void:
	_call_stage = -1
	_close_sealed_layer()
	var a: Dictionary = s.auction
	if String(res.get("note", "")) != "": W.toast(_stage, res.note, UITheme.GOLD_LIGHT, 3.4, true)
	if res.get("sold", false):
		var i: int = res.team
		var col := Color(s.teams[i].color)
		AudioManager.play("hammer")
		AudioManager.play("cheer", 1.0, -4.0 if a.current.f1 else -8.0)
		_banner.punch()
		_stamp("SOLD", col.lightened(0.2) * 1.3)
		FX.shake(stage, 9, 0.35)
		FX.flash(stage, Color(col, 0.18), 0.5)
		FX.confetti(stage, [col.lightened(0.3), UITheme.GOLD_LIGHT, Color.WHITE], 140 if a.current.f1 else 90)
		_fly_to_row(i)
		_show_strap(true, i, int(res.get("price", a.price)))
	else:
		AudioManager.play("unsold")
		AudioManager.play("groan", 1.0, -14.0)
		_stamp("UNSOLD", Color(0.75, 0.78, 0.85))
		_show_strap(false, -1, 0)
		if _card: _card.create_tween().tween_property(_card, "modulate", Color(0.55, 0.55, 0.6, 1), 0.5)
	_refresh()

func _advance() -> void:
	var r := AuctionEngine.next_player(s)
	match r:
		"skip":
			_refresh()
			_emit("state")
			_later(AuctionEngine.UNBID_SKIP_MS, _advance)
		"finish":
			_refresh()
			Game.autosave()
			_show_done()
			_emit("done")
		_:
			_present_lot()

func _show_done() -> void:
	var a: Dictionary = s.auction
	_close_sealed_layer()
	backdrop.create_tween().tween_property(backdrop, "brightness", 0.7, 0.5)
	AudioManager.play("fanfare")
	FX.caption(stage, "AUCTION COMPLETE", UITheme.GOLD_LIGHT * 1.3, 110, 1.1)
	FX.confetti(stage, [UITheme.GOLD, UITheme.GOLD_LIGHT, Color.WHITE], 160)
	if _done_bar: _done_bar.queue_free()
	var bar := PanelContainer.new()
	bar.add_theme_stylebox_override("panel", UITheme.box(Color(0.065, 0.077, 0.105, 0.97), 16, UITheme.GOLD, 2, 20))
	var h := W.hbox(18)
	bar.add_child(W.margin(h, 16))
	var l := UITheme.label("🏆  %s" % a.status, 19, UITheme.TEXT, UITheme.display)
	h.add_child(l)
	if _net == "client":
		l.text += "\nThe host starts each match and you'll be taken there. Your laptop picks your team's XI, toss call and field."
		h.add_child(W.small_button("TEAM SQUADS", func(): _tabs.set_selected(1); _show_tab(1)))
		h.add_child(W.small_button("TOURNAMENT HUB", func(): Router.go(MatchNet.HUB)))
		h.add_child(W.small_button("LEAVE GAME", _leave_online, true))
	else:
		h.add_child(W.small_button("REVIEW SQUADS", func(): Router.go("res://scenes/squads.tscn")))
		h.add_child(W.small_button("AUCTION SUMMARY  →", func(): Router.go("res://scenes/completion.tscn"), true))
	bar.z_index = 20
	stage.add_child(bar)
	await get_tree().process_frame
	bar.position = Vector2((stage.size.x - bar.size.x) / 2, stage.size.y - bar.size.y - 40)
	FX.slide_in(bar, Vector2(0, 60), 0.4, 0.5)

# ------------------------------------------------------------------ view
## Update the player stage for the current lot (animate = deal a fresh card).
func _show_lot(animate: bool) -> void:
	var a: Dictionary = s.auction
	var p: Dictionary = a.current
	if p.is_empty(): return
	if _card:
		var old := _card
		_card = null
		old.animate_out(Vector2(-80, 0))
	for c in _card_holder.get_children():
		if c is ColorRect or c.has_meta("stamp"): c.queue_free()
	_card = PlayerCard.create(p)
	_card.interactive = false
	_card_holder.add_child(_card)
	_card.position = Vector2(10, 0)
	if animate: _card.reveal(0.15, Vector2(0, 300))
	var rar := UITheme.rarity(p)
	_pno.text = "PLAYER NO. %02d" % (int(String(p.id).substr(1)) + 1)
	_f1_title.visible = p.f1
	_chip.text = "%s PLAYER" % PlayerDB.category(p)
	_chip.add_theme_color_override("font_color", rar.a)
	var csb := UITheme.box(Color(rar.a, 0.14), 6, Color(rar.a, 0.6), 1)
	csb.content_margin_left = 10; csb.content_margin_right = 10; csb.content_margin_top = 2; csb.content_margin_bottom = 2
	_chip.add_theme_stylebox_override("normal", csb)
	_name.text = p.name
	_name.add_theme_font_size_override("font_size", 52 if p.name.length() <= 15 else (44 if p.name.length() <= 19 else 38))
	_detail.text = "%s  ·  %s  ·  %s" % [String(p.get("nationality", "India")).to_upper(), String(p.role).to_upper(), String(p.style).to_upper()]
	for c in _stats.get_children(): c.queue_free()
	for st in [["OVR", p.overall, rar.a], ["BAT", p.batting, UITheme.CYAN], ["BOWL", p.bowling, Color("ff7a45")], ["FIELD", p.fielding, UITheme.GREEN]]:
		var b := W.vbox(-4)
		b.add_child(UITheme.label(st[0], 12, UITheme.MUTED, UITheme.display))
		var num := UITheme.label(str(st[1]), 34, st[2], UITheme.weight("res://assets/fonts/Oswald.ttf", 700))
		b.add_child(num)
		_stats.add_child(b)
		if animate: FX.count_to(num, 0, float(st[1]), 0.9)
	_radar.setup(p, UITheme.GOLD)
	_radar.custom_minimum_size = Vector2(330, 236)
	_radar.play(0.5 if animate else 0.0)
	_base.text = "BASE PRICE   %s" % CricketRules.format_currency(p.price)
	_bnote.text = "Sealed bid · one secret bid per team · highest bid wins" if p.f1 else "Starting bid · final sale price can rise with demand"
	if animate:
		var k := 0
		for n in [_pno, _f1_title, _chip, _name, _detail, _stats, _radar, _base]:
			_appear(n, 0.2 + k * 0.06)
			k += 1

## Broadcast lower-third across the bottom of the stage: a crimson SOLD block,
## then the buyer's colours, crest, name and the price (or a steel UNSOLD).
func _show_strap(sold: bool, team: int, price: int) -> void:
	_clear_strap()
	var p: Dictionary = s.auction.current
	var w := _stage.size.x
	var h := 96.0
	var clip := Control.new()
	clip.clip_contents = true
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.position = Vector2(0, _stage.size.y - h - 14)
	clip.size = Vector2(w, h)
	clip.z_index = 12
	_stage.add_child(clip)
	_strap = clip
	var inner := Control.new()
	inner.size = clip.size
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.add_child(inner)
	var col := Color(s.teams[team].color) if sold else Color(0.32, 0.34, 0.4)
	var lw := 220.0
	inner.draw.connect(func():
		inner.draw_rect(Rect2(0, 0, lw, h), UITheme.GOLD if sold else Color(0.2, 0.21, 0.25))
		var dark := Color(0.04, 0.03, 0.04, 1.0)
		inner.draw_polygon(PackedVector2Array([Vector2(lw, 0), Vector2(w, 0), Vector2(w, h), Vector2(lw, h)]),
			PackedColorArray([Color(col.darkened(0.2), 1.0), dark, dark, Color(col.darkened(0.2), 1.0)]))
		inner.draw_rect(Rect2(lw, 0, 4, h), Color(1.3, 1.3, 1.3) if sold else UITheme.MUTED)
		inner.draw_rect(Rect2(0, h - 4, w, 4), Color(col.lightened(0.2), 0.9)))
	var word := UITheme.label("SOLD" if sold else "UNSOLD", 54 if sold else 44, Color.WHITE, UITheme.spaced(UITheme.heading(700), 3), HORIZONTAL_ALIGNMENT_CENTER)
	word.size = Vector2(lw, h)
	word.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	inner.add_child(word)
	var x := lw + 28
	if sold:
		var crest := W.crest(s.teams[team].abbreviation, col, 62)
		crest.position = Vector2(x, (h - 62 * 1.12) / 2)
		inner.add_child(crest)
		x += 84
	var v := W.vbox(0)
	v.position = Vector2(x, 8)
	v.size = Vector2(w - x - 20, h - 16)
	inner.add_child(v)
	var top := UITheme.label(("TO " + String(s.teams[team].name).to_upper()) if sold else String(p.get("name", "")).to_upper(), 28, Color.WHITE, UITheme.heading(700))
	top.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	top.custom_minimum_size.x = w - x - 20
	v.add_child(top)
	if sold:
		var line := W.hbox(12)
		line.add_child(UITheme.label(CricketRules.format_currency(price), 30, UITheme.GOLD_LIGHT * 1.15, UITheme.heading(700)))
		var who := UITheme.label(String(p.get("name", "")) + (" · sealed bid" if p.get("f1", false) else ""), 16, UITheme.SILVER)
		who.size_flags_vertical = Control.SIZE_SHRINK_CENTER
		line.add_child(who)
		v.add_child(line)
	else:
		v.add_child(UITheme.label("No bids · moves to the unsold list", 17, UITheme.SILVER))
	inner.position.x = -w
	inner.create_tween().tween_property(inner, "position:x", 0.0, 0.4 / FX.spd()).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)

## A short "now on the block" strap for each new lot (fades by itself).
func _lot_strap() -> void:
	_clear_strap()
	var p: Dictionary = s.auction.current
	if p.is_empty(): return
	var clip := Control.new()
	clip.clip_contents = true
	clip.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.position = Vector2(0, _stage.size.y - 70)
	clip.size = Vector2(620, 56)
	clip.z_index = 12
	_stage.add_child(clip)
	_strap = clip
	var inner := Control.new()
	inner.size = clip.size
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	clip.add_child(inner)
	inner.draw.connect(func():
		inner.draw_rect(Rect2(0, 0, 150, 56), UITheme.GOLD)
		inner.draw_polygon(PackedVector2Array([Vector2(150, 0), Vector2(600, 0), Vector2(620, 56), Vector2(150, 56)]),
			PackedColorArray([Color(0.05, 0.04, 0.05, 0.95), Color(0.05, 0.04, 0.05, 0.6), Color(0.05, 0.04, 0.05, 0.6), Color(0.05, 0.04, 0.05, 0.95)])))
	var lot := UITheme.label("LOT %02d" % AuctionEngine.lot_number(s), 26, Color.WHITE, UITheme.spaced(UITheme.heading(700), 2), HORIZONTAL_ALIGNMENT_CENTER)
	lot.size = Vector2(150, 56)
	lot.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	inner.add_child(lot)
	var t := UITheme.label("NOW ON THE BLOCK  ·  %s" % String(p.get("role", "")).to_upper(), 20, UITheme.SILVER, UITheme.spaced(UITheme.heading(600), 2))
	t.position = Vector2(172, 14)
	inner.add_child(t)
	inner.position.x = -620
	var tw := inner.create_tween()
	tw.tween_property(inner, "position:x", 0.0, 0.4 / FX.spd()).set_trans(Tween.TRANS_EXPO).set_ease(Tween.EASE_OUT)
	tw.tween_interval(1.8 / FX.spd())
	tw.tween_property(clip, "modulate:a", 0.0, 0.4 / FX.spd())
	tw.tween_callback(func(): if _strap == clip: _clear_strap())

func _clear_strap() -> void:
	if _strap and is_instance_valid(_strap): _strap.queue_free()
	_strap = null

func _stamp(text: String, col: Color) -> void:
	var l := UITheme.label(text, 92, col, UITheme.weight("res://assets/fonts/Oswald.ttf", 700), HORIZONTAL_ALIGNMENT_CENTER)
	l.set_meta("stamp", true)
	l.add_theme_constant_override("outline_size", 16)
	l.add_theme_color_override("font_outline_color", Color(0.026, 0.031, 0.042, 0.9))
	var sb := UITheme.box(Color(0, 0, 0, 0.35), 14, col, 6)
	sb.content_margin_left = 26; sb.content_margin_right = 26
	l.add_theme_stylebox_override("normal", sb)
	l.z_index = 10
	_card_holder.add_child(l)
	l.size = l.get_combined_minimum_size()
	l.position = Vector2((_card_holder.size.x - l.size.x) / 2, PlayerCard.SIZE.y * 0.42 - l.size.y / 2)
	l.pivot_offset = l.size / 2
	l.rotation = deg_to_rad(-14)
	l.scale = Vector2(3, 3)
	l.modulate.a = 0
	var t := l.create_tween().set_parallel()
	t.tween_property(l, "scale", Vector2.ONE, 0.22 / FX.spd()).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_property(l, "modulate:a", 1.0, 0.1)

## Fade + grow in place (safe inside containers, which own position).
func _appear(n: Control, delay: float) -> void:
	n.modulate.a = 0.0
	n.pivot_offset = Vector2(0, n.size.y / 2)
	n.scale = Vector2(0.94, 0.94)
	var t := n.create_tween().set_parallel()
	t.tween_property(n, "modulate:a", 1.0, 0.35 / FX.spd()).set_delay(delay / FX.spd())
	t.tween_property(n, "scale", Vector2.ONE, 0.45 / FX.spd()).set_delay(delay / FX.spd()).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)

## Team colour mixed into the navy base (predictable on the HDR canvas).
static func tint(col: Color, k: float, alpha := 0.94) -> Color:
	return Color(UITheme.NAVY.lerp(col, k), alpha)

## A miniature of the card flies from the stage to the buyer's purse row.
func _fly_to_row(i: int) -> void:
	if not _card or i >= _rows.size(): return
	var p: Dictionary = s.auction.current
	var mini := SquadView.thumb(p, 120)
	mini.z_index = 45
	add_child(mini)
	mini.global_position = _card.global_position + Vector2(PlayerCard.SIZE.x / 2 - 60, 90)
	var row: Control = _rows[i].panel
	var target := row.global_position + Vector2(row.size.x - 60, row.size.y / 2 - 30)
	mini.pivot_offset = Vector2(60, 60)
	mini.modulate.a = 0.0
	var t := mini.create_tween()
	t.tween_interval(0.5 / FX.spd())
	t.tween_property(mini, "modulate:a", 1.0, 0.1)
	t.tween_property(mini, "global_position", target - Vector2(30, 30), 0.55 / FX.spd()).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_IN_OUT)
	t.parallel().tween_property(mini, "scale", Vector2(0.45, 0.45), 0.55 / FX.spd())
	t.tween_callback(func():
		FX.burst(self, target - global_position, Color(s.teams[i].color) * 1.8, 30, "sparks")
		FX.pop(row, 1.05, 0.3)
		AudioManager.play("coin", 1.0, -6.0))
	t.tween_property(mini, "modulate:a", 0.0, 0.2)
	t.finished.connect(mini.queue_free)

func _refresh() -> void:
	var a: Dictionary = s.auction
	var cur: Dictionary = a.current
	var total: int = s.selectedPool.size()
	var called: int = total - s.pool.size() + (0 if a.phase in ["sold", "done"] else 1)
	_lot_big.text = str(clampi(called, 0, total))
	_lot_of.text = "OF %d PLAYERS\nCALLED" % total
	_progress.value = float(total - s.pool.size()) / maxf(1, total)
	_lot_label.text = "LOT  %d  /  %d" % [clampi(called, 1, maxi(1, total)), total] if a.phase != "done" else "AUCTION COMPLETE"
	var f1: bool = cur.get("f1", false)
	_round_tag.text = "★ STAR PLAYER ROUND" if f1 else "OPEN ROUND"
	_round_tag.add_theme_color_override("font_color", UITheme.GOLD_LIGHT if f1 else UITheme.CYAN)
	_mode_label.text = "STAR ROUND · SEALED BIDS · HIGHEST BID WINS" if f1 else "OPEN BIDDING · ANY TEAM, ANY TIME"
	if _net != "" and _mine >= 0: _mode_label.text = ("SEALED BIDS" if f1 else "OPEN BIDDING") + "  ·  SPACE = BID  ·  BACKSPACE = PASS"
	_status.text = a.status
	if _net != "" and a.phase == "sealed":   # the engine's wording is for taking turns on one laptop
		_status.text = "SEALED BIDS · %d of %d sealed · every team bids on its own laptop" % [a.get("sealed", {}).get("bids", {}).size(), a.get("sealed", {}).get("order", []).size()]
	_status.add_theme_color_override("font_color", UITheme.RED if String(a.status).begins_with("BID BLOCKED") else UITheme.SILVER)
	# bid console (during the reveal it follows the highest envelope opened)
	var shown_bidder = a.bidder
	var price := float(a.price)
	if a.phase == "reveal":
		price = float(cur.get("price", 0))
		shown_bidder = null
		for i in _revealed:
			if int(_revealed[i]) > 0 and (shown_bidder == null or int(_revealed[i]) > price):
				price = float(_revealed[i])
				shown_bidder = i
	if absf(price - _shown_price) > 0.5:
		var from := _shown_price
		_shown_price = price
		var tw := _bid_label.create_tween()
		tw.tween_method(func(v: float): _bid_label.text = CricketRules.format_currency(roundi(v)), from, price, 0.35 / FX.spd()).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
		FX.pop(_bid_label, 1.12, 0.3)
	else:
		_bid_label.text = CricketRules.format_currency(a.price)
	if shown_bidder != _last_bidder:
		_last_bidder = shown_bidder
		for c in _bidder_crest.get_children(): c.queue_free()
		if shown_bidder != null:
			var bt: Dictionary = s.teams[shown_bidder]
			_bidder_crest.add_child(W.crest(bt.abbreviation, Color(bt.color), 38))
			_bidder_name.text = bt.name
			FX.pop(_bidder_name, 1.1, 0.3)
		else:
			_bidder_name.text = "—"
	if a.current.get("f1", false): _inc_label.text = "SEALED BIDS · HIDDEN UNTIL EVERY TEAM HAS BID"
	else: _inc_label.text = "NEXT BID INCREMENT   %s" % CricketRules.format_currency(CricketRules.bid_increment_lakhs(a.price))
	_refresh_banner()
	_refresh_tiles()
	_refresh_rows()
	# history
	for c in _history.get_children(): c.queue_free()
	_history_count.text = "%d EVENTS" % s.history.size()
	if s.history.is_empty():
		_history.add_child(UITheme.label("First call coming up. Make it count.", 15, UITheme.MUTED))
	for k in mini(4, s.history.size()):
		var line: String = s.history[k]
		var l := UITheme.label(("●  " if k == 0 else "○  ") + line, 14, UITheme.GOLD_LIGHT if line.begins_with("SOLD") and k == 0 else (UITheme.TEXT if line.begins_with("SOLD") else UITheme.MUTED))
		l.autowrap_mode = TextServer.AUTOWRAP_WORD
		_history.add_child(l)
	_unsold_title.text = "UNSOLD PLAYERS · %d" % s.unsold.size()
	_unsold.text = "  ·  ".join(s.unsold.slice(maxi(0, s.unsold.size() - 5)).map(func(p): return p.name)) if s.unsold.size() else "—"
	if _squads.visible: _fill_squads()

func _refresh_banner() -> void:
	var a: Dictionary = s.auction
	var f1: bool = a.current.get("f1", false)
	var b := _banner
	b.lights = -1
	b.marks = []
	b.value = ""
	b.progress = -1.0
	match a.phase:
		"intro":
			if f1:
				b.mode = "sealed"
				b.title = "SEALED BID ROUND"
				b.sub = "One secret bid per team · the highest bid wins"
			else:
				b.mode = "turn"
				b.title = "OPEN BIDDING"
				b.sub = "Bidding opens in a moment…"
		"lights":
			b.mode = "lights"
			b.lights = int(a.lights)
			b.title = "TIE · REACTION SHOWDOWN"
			b.sub = "%s · WAIT FOR GREEN" % " v ".join(AuctionEngine.showdown_left(s).map(func(i): return String(s.teams[int(i)].abbreviation)))
		"green":
			b.mode = "green"
			b.title = "GO!"
			b.value = CricketRules.format_currency(int(a.sealed.price))
			b.sub = "FIRST BID WINS · " + " v ".join(AuctionEngine.showdown_left(s).map(func(i): return String(s.teams[int(i)].abbreviation)))
		"sealed", "reveal":
			b.mode = "sealed"
			var sd: Dictionary = a.get("sealed", {})
			var turn := AuctionEngine.sealed_turn(s) if _net == "" else -1
			if a.phase == "sealed" and _net != "":
				b.title = "SEALED BIDS"
				b.sub = "%d of %d bids sealed · every team bids on its own laptop" % [sd.get("bids", {}).size(), sd.get("order", []).size()]
			elif a.phase == "sealed" and turn >= 0:
				b.title = "%s TO BID" % String(s.teams[turn].name).split(" ")[0].to_upper()
				b.sub = "%d of %d bids sealed · the rest look away" % [int(sd.get("at", 0)), sd.get("order", []).size()]
			else:
				b.title = "OPENING THE ENVELOPES"
				b.sub = "Lowest bid first · the highest bid wins"
			for i in sd.get("order", []):
				var done: bool = sd.get("bids", {}).has(str(i))
				var shown := ""
				if _revealed.has(int(i)): shown = CricketRules.format_currency(int(_revealed[int(i)])) if int(_revealed[int(i)]) > 0 else "NO BID"
				b.marks.append([Color(s.teams[int(i)].color), done, String(s.teams[int(i)].abbreviation), shown, int(i) == turn])
		"traditional":
			b.mode = "turn"
			b.title = "WHO OPENS?"
			b.sub = "Any team can open at %s · press your BID key" % CricketRules.format_currency(a.price)
		"countdown":
			b.mode = "call"
			b.title = a.status if String(a.status).begins_with("GOING") else "%s bids %s" % [s.teams[a.bidder].name if a.bidder != null else "—", CricketRules.format_currency(a.price)]
			b.sub = "No rival can bid · closing fast" if AuctionEngine.uncontested(s) else "A higher valid bid restarts the auctioneer call."
			b.progress = 0.0 if _call_stage < 0 else clampf((_now - _call_started) / _call_len, 0, 1)
			b.stage = maxi(0, _call_stage)
		"sold":
			b.mode = "sold"
			var sold: bool = s.auctionRecords.size() > 0 and s.auctionRecords[-1].status == "SOLD"
			if sold and f1: b.title = "SEALED BID WINNER"
			else: b.title = "SOLD" if sold else "UNSOLD"
			b.sub = a.status
		"done":
			b.mode = "sold"
			b.title = "AUCTION COMPLETE"
			b.sub = a.status
	b.accent = Color(s.teams[a.bidder].color) if a.bidder != null and a.phase in ["countdown", "sold"] else UITheme.GOLD
	if a.phase == "sold" and b.title == "UNSOLD": b.accent = UITheme.SILVER

func _tile_state(i: int) -> Array:
	var a: Dictionary = s.auction
	var f1: bool = a.current.get("f1", false)
	var t: Dictionary = s.teams[i]
	var size := int(s.config.squadSize)
	if a.phase in ["sold", "done"]:
		if a.phase == "sold" and s.auctionRecords.size() and s.auctionRecords[-1].winningTeam == t.name: return ["WON THE LOT", UITheme.GOLD_LIGHT, "won"]
		if a.phase == "sold" and f1 and _revealed.has(i): return ["BID " + CricketRules.format_currency(int(_revealed[i])) if int(_revealed[i]) > 0 else "NO BID", UITheme.MUTED, "idle"]
		return ["SQUAD FULL" if t.squad.size() >= size else "", UITheme.MUTED, "idle"]
	if a.phase in ["lights", "green"]:
		var sdt: Dictionary = a.get("sealed", {})
		if sdt.get("out", []).has(i): return ["FALSE START", UITheme.RED, "out"]
		if sdt.get("tied", []).has(i): return ["HIT BID!" if a.phase == "green" else "WAIT FOR GREEN", UITheme.GREEN if a.phase == "green" else UITheme.GOLD_LIGHT, "turn" if a.phase == "green" else "live"]
		if _revealed.has(i): return ["BID " + CricketRules.format_currency(int(_revealed[i])) if int(_revealed[i]) > 0 else "NO BID", UITheme.MUTED, "out"]
		return ["", UITheme.MUTED, "out"]
	if a.phase in ["sealed", "reveal"]:
		var sd: Dictionary = a.get("sealed", {})
		if sd.get("order", []).has(i):
			if a.phase == "reveal":
				if not _revealed.has(i): return ["ENVELOPE SEALED", UITheme.SILVER, "live"]
				var v := int(_revealed[i])
				var top := true
				for j in _revealed: if int(_revealed[j]) > v: top = false
				if v <= 0: return ["NO BID", UITheme.MUTED, "out"]
				return [CricketRules.format_currency(v), Color(t.color).lightened(0.4) if top else UITheme.TEXT, "leader" if top else "live"]
			if sd.get("bids", {}).has(str(i)): return ["BID SEALED", UITheme.GOLD_LIGHT, "live"]
			if _net != "": return ["BIDDING NOW", UITheme.GOLD_LIGHT, "turn" if i == _mine else "live"]
			if AuctionEngine.sealed_turn(s) == i: return ["BIDDING NOW", UITheme.GOLD_LIGHT, "turn"]
			return ["WAITING TO BID", UITheme.SILVER, "live"]
	if a.bidder == i: return ["HIGHEST BID", Color(t.color).lightened(0.4), "leader"]
	if a.passed.has(i): return ["PASSED", UITheme.MUTED, "out"]
	if not a.eligible.has(i):
		if t.squad.size() >= size: return ["SQUAD FULL", UITheme.MUTED, "out"]
		return ["CAN'T AFFORD", UITheme.MUTED, "out"]
	if a.phase == "traditional": return ["CAN BID", UITheme.GOLD_LIGHT, "live"]
	if a.phase == "countdown": return ["CAN RAISE", UITheme.TEXT, "live"]
	return ["IN THE ROOM", UITheme.SILVER, "live"]

func _refresh_tiles() -> void:
	var a: Dictionary = s.auction
	var f1: bool = a.current.get("f1", false)
	for i in _tiles.size():
		var tile: Dictionary = _tiles[i]
		var st := _tile_state(i)
		tile.tag.text = st[0]
		tile.tag.add_theme_color_override("font_color", st[1])
		var col: Color = tile.color
		var border := Color(col, 0.45)
		var bw := 1
		var bg := tint(col, 0.1)
		match st[2]:
			"leader", "won": border = col.lightened(0.35) * 1.3; bw = 3; bg = tint(col, 0.24, 0.97)
			"turn": border = UITheme.GOLD * 1.3; bw = 3
		var sb := UITheme.box(bg, 16, border, bw, 10 if st[2] in ["leader", "won", "turn"] else 0)
		if st[2] in ["leader", "won"]: sb.shadow_color = Color(col, 0.5)
		tile.panel.add_theme_stylebox_override("panel", sb)
		tile.panel.modulate = Color(1, 1, 1, 0.42 if st[2] == "out" else 1.0)
		var base_off: bool = a.phase in ["intro", "sold", "done", "reveal"] or not a.eligible.has(i) or a.passed.has(i) or (not f1 and a.bidder == i)
		if a.phase == "sealed": base_off = _sealed_team() != i
		var bid_off: bool = base_off
		if a.phase in ["lights", "green"]:
			base_off = true
			bid_off = not AuctionEngine.showdown_left(s).has(i)
		if _net != "" and i != _mine:
			bid_off = true
			base_off = true
		tile.bid.disabled = bid_off
		tile.pass_btn.disabled = base_off
		tile.bid.modulate.a = 0.35 if bid_off else 1.0
		tile.pass_btn.modulate.a = 0.35 if base_off else 1.0

func _pulse_tiles() -> void:
	var a: Dictionary = s.auction
	for i in _tiles.size():
		var tile: Dictionary = _tiles[i]
		var st := _tile_state(i)
		if (a.phase == "traditional" and st[2] == "live") or st[2] == "turn":
			tile.tag.modulate.a = 0.6 + 0.4 * sin(_now / 160.0)
		else:
			tile.tag.modulate.a = 1.0

func _refresh_rows() -> void:
	var data := AuctionEngine.purse_rows(s)
	for i in mini(_rows.size(), data.size()):
		var r: Dictionary = _rows[i]
		var d: Dictionary = data[i]
		var target := float(d.remaining)
		if absf(r.shown - target) > 0.5:
			var from: float = r.shown
			r.shown = target
			var lbl: Label = r.rem
			lbl.create_tween().tween_method(func(v: float): lbl.text = CricketRules.format_currency(roundi(v)), from, target, 0.8 / FX.spd()).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
		else:
			r.rem.text = CricketRules.format_currency(d.remaining)
		r.squad.text = "%d/%d" % [d.squad, int(s.config.squadSize)]
		r.meter.value = d.percent / 100.0
		r.small.text = "Max bid %s  ·  Reserve %s  ·  %.1f%% left" % [CricketRules.format_currency(d.max_bid), CricketRules.format_currency(d.reserve), d.percent]
		r.tag.text = "LOW BALANCE" if d.low else ("SQUAD FULL" if d.slots == 0 else "READY")
		var tc: Color = UITheme.RED if d.low else (UITheme.MUTED if d.slots == 0 else UITheme.GREEN)
		r.tag.add_theme_color_override("font_color", tc)
		var tsb := UITheme.box(Color(tc, 0.14), 6, Color(tc, 0.6), 1)
		tsb.content_margin_left = 10; tsb.content_margin_right = 10; tsb.content_margin_top = 2; tsb.content_margin_bottom = 2
		r.tag.add_theme_stylebox_override("normal", tsb)

## All twelve original TeamPurseTracker figures for one team.
func _purse_details(i: int) -> void:
	AudioManager.play("ui_click")
	var a: Dictionary = s.auction
	var d: Dictionary = AuctionEngine.purse_rows(s)[i]
	var t: Dictionary = s.teams[i]
	var cur: Dictionary = a.current
	var fields := [["Total purse", CricketRules.format_currency(d.total)], ["Spent", CricketRules.format_currency(d.spent)],
		["Remaining", CricketRules.format_currency(d.remaining)], ["Remaining %", "%.1f%%" % d.percent],
		["Squad", "%d/%d" % [d.squad, int(s.config.squadSize)]], ["Slots left", str(d.slots)],
		["Base price", CricketRules.format_currency(cur.get("price", 0))], ["Current highest bid", CricketRules.format_currency(a.price)],
		["Highest bidder", "No bids" if a.bidder == null else s.teams[a.bidder].name], ["Bid increment", CricketRules.format_currency(CricketRules.bid_increment_lakhs(a.price))],
		["Required reserve", CricketRules.format_currency(d.reserve)], ["Maximum allowable bid", CricketRules.format_currency(d.max_bid)]]
	var layer := _modal("%s · %s" % [t.name, "LOW BALANCE" if d.low else "READY"])
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 26)
	grid.add_theme_constant_override("v_separation", 14)
	for f in fields:
		var v := W.vbox(0)
		v.custom_minimum_size.x = 210
		v.add_child(UITheme.label(String(f[0]).to_upper(), 12, UITheme.MUTED, UITheme.display))
		v.add_child(UITheme.label(f[1], 22, UITheme.RED if f[0] == "Maximum allowable bid" and d.low else UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 600)))
		grid.add_child(v)
	layer.get_meta("box").add_child(grid)

func _modal(title: String) -> Control:
	var layer := Control.new()
	layer.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.z_index = 70
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.82)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	layer.add_child(dim)
	var cc := CenterContainer.new()
	cc.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	cc.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(cc)
	var pnl := W.panel(title)
	cc.add_child(pnl[0])
	pnl[0].custom_minimum_size.x = 720
	pnl[0].add_theme_stylebox_override("panel", UITheme.box(Color(0.066, 0.078, 0.106, 0.99), 18, Color(UITheme.GOLD, 0.5), 1, 24))
	layer.set_meta("box", pnl[1])
	dim.gui_input.connect(func(e):
		if e is InputEventMouseButton and e.pressed:
			AudioManager.play("ui_back")
			layer.queue_free())
	add_child(layer)
	FX.pop(pnl[0], 0.9, 0.3)
	return layer

func _show_tab(i: int) -> void:
	_floor.visible = i == 0
	_squads.visible = i == 1
	if i == 1: _fill_squads()

func _fill_squads() -> void:
	for c in _squads.get_children(): c.queue_free()
	var v := W.vbox(12)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(UITheme.label("SQUAD ROOM", 14, UITheme.GOLD, UITheme.display))
	v.add_child(UITheme.label("The teams so far.", 40, UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700)))
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	for t in s.teams: grid.add_child(SquadView.card(t, int(s.config.squadSize), s.config.requirements, true, false))
	v.add_child(grid)
	var foot := W.hbox(12)
	foot.add_child(W.small_button("←  BACK TO AUCTION", func(): _tabs.set_selected(0); _show_tab(0)))
	if (s.pool.is_empty() or s.auction.phase == "done") and _net != "client":
		foot.add_child(W.small_button("SQUAD COMPLETION  →", func(): Router.go("res://scenes/squads.tscn"), true))
	v.add_child(foot)
	_squads.add_child(v)

# ------------------------------------------------------------------ input / pause
func _back() -> void:
	if _net == "client": _client_menu()
	else: _pause(not _paused)

func _pause(on: bool) -> void:
	if on == _paused: return
	_paused = on
	_emit("pause", {on = on})
	if on:
		AudioManager.play("ui_back")
		_pause_layer = _modal("Auction paused")
		var box: VBoxContainer = _pause_layer.get_meta("box")
		box.add_child(UITheme.label("The clock is stopped. Your auction is saved.", 17, UITheme.SILVER))
		var h := W.hbox(14)
		h.add_child(W.small_button("▶  RESUME", _pause.bind(false), true))
		h.add_child(W.small_button("TEAM SQUADS", func(): _pause(false); _tabs.set_selected(1); _show_tab(1)))
		h.add_child(W.small_button("SAVE & EXIT TO MENU", func():
			Game.autosave()
			Router.go("res://scenes/main_menu.tscn")))
		box.add_child(h)
		_pause_layer.tree_exited.connect(func():
			if _paused:
				_paused = false
				_emit("pause", {on = false}))
		Game.autosave()
	else:
		AudioManager.play("ui_confirm")
		if is_instance_valid(_pause_layer): _pause_layer.queue_free()

func _unhandled_input(e: InputEvent) -> void:
	if e is InputEventKey and e.pressed and not e.echo and not (e.ctrl_pressed or e.alt_pressed or e.meta_pressed):
		if (e.keycode == KEY_ENTER or e.keycode == KEY_KP_ENTER) and not _paused and _sealed_state == "panel":
			get_viewport().set_input_as_handled()
			_seal_current()
			return
		if _net != "" and _mine >= 0 and not _paused and e.keycode in [KEY_SPACE, KEY_BACKSPACE] and _sealed_state != "panel":
			get_viewport().set_input_as_handled()
			_do_action(_mine, "bid" if e.keycode == KEY_SPACE else "pass")
			return
		if e.keycode == KEY_TAB and not _paused:
			var to := 1 if _floor.visible else 0
			_tabs.set_selected(to)
			_show_tab(to)
			get_viewport().set_input_as_handled()
			return
		if e.unicode > 32 and not _paused:
			var k := String.chr(e.unicode).to_lower()
			var km: Array = s.config.keyMap
			for i in mini(km.size(), s.teams.size()):
				if km[i].has(k):
					get_viewport().set_input_as_handled()
					_do_action(i, "bid" if km[i][0] == k else "pass")
					return
	super._unhandled_input(e)

# ------------------------------------------------------------------ online
## Host: what a player who (re)joins needs besides the game itself.
func _extra() -> Dictionary:
	return {revealed = _revealed.duplicate(), call = _call_stage, callLen = _call_len, paused = _paused}

## Host: tell every player's screen what just happened.
func _emit(e: String, p := {}) -> void:
	if _net != "host": return
	Net.sync_extra = _extra()
	Net.send_event(e, p)

## Host: a player pressed something for their team.
func _on_remote(i: int, d: Dictionary) -> void:
	if _paused or not is_inside_tree() or i < 0 or i >= s.teams.size(): return
	var a: Dictionary = s.auction
	match String(d.get("kind", "")):
		"bid", "pass":
			if not a.phase in ["lights", "green", "sealed", "reveal"]: _apply_action(i, String(d.kind))
		"seal":
			if a.phase == "sealed": _apply_seal(i, int(d.get("amount", 0)))
		"react":
			if a.phase in ["lights", "green"]: _apply_react(i, int(d.get("ms", -1)))

## Host: a player who drops out during sealed bids gets NO BID after a while,
## so the lot never waits forever.
func _check_offline(delta: float) -> void:
	var sd: Dictionary = s.auction.get("sealed", {})
	for o in sd.get("order", []):
		var i := int(o)
		if i == _mine or sd.get("bids", {}).has(str(i)): continue
		if Net.team_online(i):
			_offline.erase(i)
			continue
		_offline[i] = float(_offline.get(i, 0.0)) + delta
		if _offline[i] > OFFLINE_SEAL_S and _apply_seal(i, 0):
			W.toast(_stage, "%s is offline · NO BID" % s.teams[i].name, UITheme.MUTED, 3.0, true)

## Player: the host sent an event; Game.state is already the host's game.
func _on_event(e: String, p: Dictionary) -> void:
	if not is_inside_tree(): return
	s = Game.state
	match e:
		"sync": _sync_view(p)
		"lot": _lot_fx(p.get("notes", []))
		"open": _open_fx()
		"act": _action_fx(int(p.get("i", 0)), String(p.get("r", "")))
		"call": _call_fx(int(p.get("st", 0)), float(p.get("len", AuctionEngine.CALL_DELAY_MS)))
		"hurry":
			_call_len = float(p.get("len", AuctionEngine.FAST_CALL_MS))
			_call_started = _now
		"settled": _settled_fx(p)
		"done": _show_done()
		"sealed_in": _sealed_in_fx(int(p.get("i", -1)))
		"reveal": _reveal_start_fx()
		"env": _reveal_fx(int(p.get("i", 0)), int(p.get("v", 0)), int(p.get("k", 0)), int(p.get("n", 1)))
		"showdown":
			for o in s.auction.sealed.get("order", []): _revealed[int(o)] = int(s.auction.sealed.bids.get(str(o), 0))
			_showdown_fx(true)
		"light": _light_fx(int(p.get("n", 1)))
		"green": _green_fx()
		"false": _false_start_fx(int(p.get("i", -1)))
		"won": _won_fx(p)
		"pause": _client_pause(bool(p.get("on", false)))
	_refresh()

## Player: draw the auction as it stands (on arrival or after a reconnect).
func _sync_view(p: Dictionary) -> void:
	s = Game.state
	var a: Dictionary = s.auction
	_token += 1
	_last_bidder = -99
	_revealed = {}
	var rv = p.get("revealed", {})
	if rv is Dictionary:
		for k in rv: _revealed[int(k)] = int(rv[k])
	_call_stage = int(p.get("call", -1))
	_call_len = float(p.get("callLen", AuctionEngine.CALL_DELAY_MS))
	_call_started = _now
	if not a.current.is_empty(): _show_lot(false)
	if a.current.get("f1", false) and a.phase in ["intro", "sealed", "reveal", "lights", "green"]: _dim_for_star()
	if a.phase != "sealed": _close_sealed_layer()
	match a.phase:
		"sealed": _sealed_online()
		"lights", "green":
			for o in a.sealed.get("order", []): _revealed[int(o)] = int(a.sealed.bids.get(str(o), 0))
			_showdown_fx(false)
		"done": _show_done()
	_client_pause(bool(p.get("paused", false)))
	_refresh()

## Player: the host paused (or resumed) the auction.
func _client_pause(on: bool) -> void:
	if on == _paused: return
	_paused = on
	if is_instance_valid(_pause_layer): _pause_layer.queue_free()
	if not on: return
	_pause_layer = _modal("Auction paused")
	var box: VBoxContainer = _pause_layer.get_meta("box")
	box.add_child(UITheme.label("The host has paused the auction. It carries on when they resume.", 17, UITheme.SILVER))
	var h := W.hbox(14)
	h.add_child(W.small_button("TEAM SQUADS", func(): _pause_layer.queue_free(); _tabs.set_selected(1); _show_tab(1)))
	h.add_child(W.small_button("LEAVE GAME", _leave_online))
	box.add_child(h)

## Player: Esc / MENU.
func _client_menu() -> void:
	if is_instance_valid(_pause_layer): return
	_pause_layer = _modal("Online game")
	var box: VBoxContainer = _pause_layer.get_meta("box")
	box.add_child(UITheme.label("Room %s · hosted by %s. The host runs the auction; leaving gives up your team's seat until you rejoin with the code." % [Net.code, Net.lobby.get("hostName", "")], 17, UITheme.SILVER))
	var h := W.hbox(14)
	h.add_child(W.small_button("BACK TO THE AUCTION", func(): _pause_layer.queue_free(), true))
	h.add_child(W.small_button("LEAVE GAME", _leave_online))
	box.add_child(h)

func _leave_online() -> void:
	Net.leave()
	AudioManager.play("ui_back")
	Router.go("res://scenes/online.tscn")

func _on_net_ended(reason: String) -> void:
	if not is_inside_tree(): return
	W.toast(_stage, NetSession.reason_text(reason), UITheme.RED, 3.0, true)
	get_tree().create_timer(1.8).timeout.connect(func(): Router.go("res://scenes/online.tscn"))

# ------------------------------------------------------------------ drawn widgets
class LiveDot extends Control:
	var _t := 0.0
	func _init() -> void:
		custom_minimum_size = Vector2(14, 14)
		mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _process(d: float) -> void:
		_t += d
		queue_redraw()
	func _draw() -> void:
		var c := size / 2
		draw_circle(c, 7 + 3 * fmod(_t, 1.2), Color(1, 0.25, 0.3, maxf(0, 0.4 - fmod(_t, 1.2) * 0.35)))
		draw_circle(c, 5, Color(1.6, 0.3, 0.35))

class Meter extends Control:
	var value := 0.0: set = _set_value
	var color := Color.WHITE
	var _shown := 0.0
	func _set_value(v: float) -> void:
		value = clampf(v, 0, 1)
		create_tween().tween_property(self, "_shown", value, 0.6).set_trans(Tween.TRANS_QUART).set_ease(Tween.EASE_OUT)
	func _process(_d: float) -> void: queue_redraw()
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		draw_style_box(UITheme.box(Color(1, 1, 1, 0.08), int(size.y / 2)), r)
		if _shown > 0.005:
			draw_style_box(UITheme.box(color * 1.2, int(size.y / 2)), Rect2(Vector2.ZERO, Vector2(size.x * _shown, size.y)))

## The F1 start gantry over the stage: five pods of red lights (from v0.6.2).
class Lights extends Control:
	var lit := 0: set = _set_lit
	var green := false: set = _set_green
	var _flash := 0.0
	func _init() -> void: mouse_filter = Control.MOUSE_FILTER_IGNORE
	func _set_lit(v: int) -> void:
		lit = v
		queue_redraw()
	func _set_green(v: bool) -> void:
		green = v
		if v:
			_flash = 1.0
			create_tween().tween_property(self, "_flash", 0.0, 0.9)
		queue_redraw()
	func _process(_d: float) -> void: queue_redraw()
	func _draw() -> void:
		var r := Rect2(Vector2(0, 12), Vector2(size.x, size.y - 12))
		draw_rect(Rect2(Vector2(size.x * 0.1, 0), Vector2(size.x * 0.8, 14)), Color(0.08, 0.09, 0.12))
		draw_style_box(UITheme.box(Color(0.03, 0.035, 0.05, 0.96), 14, Color(1, 1, 1, 0.12), 1, 12), r)
		var pod_w := (size.x - 60) / 5.0
		for i in 5:
			var x := 30 + pod_w * i + pod_w / 2
			var pw := minf(56.0, pod_w - 6.0)
			draw_style_box(UITheme.box(Color(0.07, 0.08, 0.1), 10), Rect2(Vector2(x - pw / 2, r.position.y + 8), Vector2(pw, r.size.y - 16)))
			for row in 2:
				var c := Vector2(x, r.position.y + 28 + row * 32)
				var on := i < lit
				var col := Color(2.4, 0.12, 0.08) if on else Color(0.18, 0.05, 0.05)
				if green: col = Color(0.15, 2.2, 0.5) * _flash + Color(0.06, 0.12, 0.07) * (1 - _flash)
				if on: draw_circle(c, 20, Color(1, 0.1, 0.05, 0.25))
				draw_circle(c, 13, col)
				draw_circle(c - Vector2(4, 4), 4, Color(1, 1, 1, 0.25 if on else 0.06))

## Console state banner: sealed bids / turn / auctioneer call / sold.
class Banner extends Control:
	var mode := "turn"
	var title := ""
	var sub := ""
	var value := ""
	var lights := -1
	var marks: Array = []     # sealed bids: [colour, sealed?, abbr, revealed text, on turn?]
	var progress := -1.0
	var stage := 0
	var accent := UITheme.GOLD
	var _punch := 0.0
	var _t := 0.0
	var _gavel := 0.0
	func punch() -> void:
		_punch = 1.0
		_gavel = 1.0
		create_tween().tween_property(self, "_punch", 0.0, 0.35)
		create_tween().tween_property(self, "_gavel", 0.0, 0.45).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	func _process(d: float) -> void: _t += d
	func _draw() -> void:
		var r := Rect2(Vector2.ZERO, size)
		var bg := Color(0.049, 0.059, 0.08, 0.94)
		var edge := Color(accent, 0.5)
		match mode:
			"sealed": bg = Color(0.09, 0.07, 0.03, 0.95); edge = UITheme.GOLD * 1.2
			"green": bg = Color(0.02, 0.16, 0.08, 0.95); edge = UITheme.GREEN * 1.4
			"lights": bg = Color(0.1, 0.02, 0.03, 0.95); edge = Color(UITheme.RED, 0.7)
			"call": bg = Color(accent.darkened(0.75), 0.95); edge = accent * (1.2 + 0.4 * _punch)
			"sold": bg = Color(accent.darkened(0.7), 0.96); edge = accent * 1.4
		draw_style_box(UITheme.box(bg, 18, edge, 2 + int(_punch * 3), 16), r)
		var big := UITheme.weight("res://assets/fonts/Oswald.ttf", 700)
		var w := size.x - 40
		match mode:
			"sealed":
				draw_string(big, Vector2(20, 54), title, HORIZONTAL_ALIGNMENT_CENTER, w, 34 if title.length() < 22 else 28, UITheme.GOLD_LIGHT)
				var n := marks.size()
				if n:
					var ew := minf(96.0, (w - (n - 1) * 10.0) / n)
					var x0 := 20 + (w - (ew * n + 10.0 * (n - 1))) / 2
					for k in n:
						var m: Array = marks[k]
						var col: Color = m[0]
						var er := Rect2(Vector2(x0 + k * (ew + 10), 76), Vector2(ew, 62))
						var lift := 4.0 * sin(_t * 6.0) if m[4] else 0.0
						er.position.y -= lift
						var fill := Color(col.darkened(0.35), 0.95) if m[1] else Color(0.099, 0.118, 0.161, 0.9)
						draw_style_box(UITheme.box(fill, 6, col.lightened(0.3) * (1.4 if m[4] else 1.0), 3 if m[4] else 1), er)
						if m[3] == "":   # still an envelope: flap + wax seal
							draw_polyline(PackedVector2Array([er.position + Vector2(4, 4), er.position + Vector2(ew / 2, 30), er.position + Vector2(ew - 4, 4)]), Color(1, 1, 1, 0.35 if m[1] else 0.12), 2.0)
							if m[1]: draw_circle(er.position + Vector2(ew / 2, 30), 8, UITheme.GOLD * 1.3)
							draw_string(UITheme.display, er.position + Vector2(0, 56), m[2], HORIZONTAL_ALIGNMENT_CENTER, ew, 13, UITheme.TEXT if m[1] else UITheme.MUTED)
						else:
							draw_string(UITheme.display, er.position + Vector2(0, 22), m[2], HORIZONTAL_ALIGNMENT_CENTER, ew, 12, UITheme.SILVER)
							draw_string(big, er.position + Vector2(0, 52), m[3], HORIZONTAL_ALIGNMENT_CENTER, ew, 20 if m[3].length() <= 7 else 15, UITheme.GOLD_LIGHT if m[3] != "NO BID" else UITheme.MUTED)
				draw_string(UITheme.display, Vector2(20, 176), sub, HORIZONTAL_ALIGNMENT_CENTER, w, 15, UITheme.SILVER)
			"green":
				draw_string(big, Vector2(20, 74), title, HORIZONTAL_ALIGNMENT_LEFT, w, 64, Color(0.5, 2.0, 0.8))
				draw_string(big, Vector2(20, 74), value, HORIZONTAL_ALIGNMENT_RIGHT, w, 52, Color(1.3, 1.25, 1.1))
				draw_string(UITheme.display, Vector2(20, 112), sub, HORIZONTAL_ALIGNMENT_RIGHT, w, 15, UITheme.GREEN)
				draw_string(UITheme.display, Vector2(20, 170), "GREEN LIGHT · FIRST BID WINS · HIT YOUR BID KEY", HORIZONTAL_ALIGNMENT_CENTER, w, 15, UITheme.TEXT)
			"lights":
				draw_string(big, Vector2(20, 54), title, HORIZONTAL_ALIGNMENT_CENTER, w, 30, UITheme.TEXT)
				var n := maxi(0, lights)
				for i in 5:
					var c := Vector2(size.x / 2 + (i - 2) * 62, 112)
					var on := i < n
					if on: draw_circle(c, 26, Color(1, 0.1, 0.05, 0.2))
					draw_circle(c, 19, Color(2.4, 0.15, 0.1) if on else Color(0.2, 0.06, 0.07))
				draw_string(UITheme.display, Vector2(20, 176), sub, HORIZONTAL_ALIGNMENT_CENTER, w, 15, UITheme.SILVER)
			"call":
				var ttl := title
				# shrink to fit: a clipped call read like a wrong price ("… at ₹1")
				var fs := 30
				while fs > 16 and big.get_string_size(ttl, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > w - 90: fs -= 2
				draw_string(big, Vector2(20, 60), ttl, HORIZONTAL_ALIGNMENT_LEFT, w - 90, fs, UITheme.TEXT * (1.0 + 0.3 * _punch))
				for i in 3:
					var pr := Rect2(Vector2(20 + i * ((w - 90) / 3.0), 92), Vector2((w - 90) / 3.0 - 10, 10))
					draw_style_box(UITheme.box(Color(1, 1, 1, 0.1), 5), pr)
					var f := 1.0 if i < stage else (progress if i == stage and progress >= 0 else 0.0)
					if f > 0: draw_style_box(UITheme.box(accent * 1.4, 5), Rect2(pr.position, Vector2(pr.size.x * f, pr.size.y)))
					draw_string(UITheme.display, pr.position + Vector2(0, 32), ["ONCE", "TWICE", "THRICE"][i], HORIZONTAL_ALIGNMENT_LEFT, pr.size.x, 13, UITheme.TEXT if i <= stage else UITheme.MUTED)
				draw_string(UITheme.display, Vector2(20, 180), sub, HORIZONTAL_ALIGNMENT_LEFT, w, 14, UITheme.SILVER)
				_draw_gavel(Vector2(size.x - 62, 70))
			"sold":
				draw_string(big, Vector2(20, 74), title, HORIZONTAL_ALIGNMENT_CENTER, w, 46 if title.length() < 16 else 32, accent.lightened(0.4) * 1.3)
				var lines := _wrap(sub, UITheme.display, 17, w)
				for k in lines.size(): draw_string(UITheme.display, Vector2(20, 120 + k * 24), lines[k], HORIZONTAL_ALIGNMENT_CENTER, w, 17, UITheme.TEXT)
			_:
				draw_circle(Vector2(30, 54), 6, Color(1.6, 0.3, 0.35))
				draw_string(big, Vector2(48, 68), title, HORIZONTAL_ALIGNMENT_LEFT, w - 30, 40, UITheme.GOLD_LIGHT)
				draw_string(UITheme.display, Vector2(20, 120), sub, HORIZONTAL_ALIGNMENT_LEFT, w, 20, UITheme.TEXT)
				draw_string(UITheme.body, Vector2(20, 170), "PASS drops you out of this lot · a bid restarts the auctioneer", HORIZONTAL_ALIGNMENT_LEFT, w, 14, UITheme.MUTED)
	func _draw_gavel(at: Vector2) -> void:
		var ang := -0.9 + 1.1 * _gavel
		var xf := Transform2D(ang, at)
		draw_set_transform_matrix(xf)
		draw_rect(Rect2(Vector2(-4, -6), Vector2(8, 62)), Color("8a5a2b"))
		draw_style_box(UITheme.box(Color("b07a3a"), 6, Color(1.2, 0.38, 0.46), 2), Rect2(Vector2(-28, -24), Vector2(56, 24)))
		draw_set_transform_matrix(Transform2D())
		draw_rect(Rect2(at + Vector2(-34, 62), Vector2(68, 8)), Color("5a3a1b"))
	static func _wrap(text: String, font: Font, fs: int, width: float) -> Array:
		var out := []
		var line := ""
		for word in text.split(" "):
			var test := word if line == "" else line + " " + word
			if font.get_string_size(test, HORIZONTAL_ALIGNMENT_LEFT, -1, fs).x > width and line != "":
				out.append(line)
				line = word
			else:
				line = test
		if line != "": out.append(line)
		return out.slice(0, 3)
