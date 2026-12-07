extends ScreenBase
## "Build your auction pool." Port of components/auction-pool-builder.tsx.
## The final pool ORDER matches the original: selected packs in the order they
## were picked, then the Real Auction Pack, then hand-added players; duplicates
## keep their first position; removed players are dropped.

const FAST_RE := "(?i)fast|pace|medium|swing|seam"
const SPIN_RE := "(?i)spin|orthodox|leg.?spin|off.?spin|wrist spin|mystery"

var players: Array
var selected: Array = []        # pack ids, in selection order
var manual: Array = []
var excluded: Array = []
var pack_size := 60
var revision := 0
var seed := 0
var loaded_preset = null        # Array of players or null
var _fast := RegEx.create_from_string(FAST_RE)
var _spin := RegEx.create_from_string(SPIN_RE)
var _catalog: Array = []
var _catalog_ids := {}

var _pack_cards := {}           # id -> {panel, badge, count, stats, button}
var _count_label: Label
var _breakdown: Label
var _warnings: Label
var _confirm: FancyButton
var _rows := {}                 # id -> {row, status, button}
var _search: LineEdit
var _role_f: OptionButton
var _rating_f: OptionButton
var _price_f: OptionButton
var _shown: Label
var _preset_name: LineEdit
var _preset_pick: OptionButton
var _size_pick: OptionButton

func _build() -> void:
	Game.state.screen = "pool"
	players = PlayerDB.all()
	selected = Game.cfg().poolInitialIds.duplicate()
	seed = int(Time.get_unix_time_from_system() * 1000) & 0x7FFFFFFF
	var c := Game.cfg()
	set_header("BACK TO GAME SETTINGS", "res://scenes/setup.tscn", "👥  AUCTION POOL · STEP 1", "Build your auction pool.",
		"Choose overlapping packs, then review the unique player pool before the auction locks.  ·  %d teams × %d slots = %d required" % [c.teamCount, c.squadSize, c.teamCount * c.squadSize])
	body.add_child(_toolbar())
	var split := W.hbox(22)
	split.set_meta("stagger", true)
	split.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(split)
	split.add_child(_packs_area())
	split.add_child(_pool_area())
	_recompute()

# ------------------------------------------------------------------ toolbar
func _toolbar() -> Control:
	var bar := W.hbox(12)
	bar.add_child(UITheme.label("PACK SIZE", 14, UITheme.MUTED, UITheme.display))
	_size_pick = W.option(["30 players", "60 players", "90 players"], 1)
	_size_pick.item_selected.connect(func(i): pack_size = [30, 60, 90][i]; _recompute())
	bar.add_child(_size_pick)
	bar.add_child(W.small_button("⟳  REROLL REAL", func(): revision += 1; AudioManager.play("card_reveal"); _recompute()))
	bar.add_child(W.small_button("RESET POOL", func(): selected = ["real"]; manual = []; excluded = []; loaded_preset = null; revision += 1; _recompute()))
	bar.add_child(W.spacer())
	_preset_name = W.line_edit("", "e.g. REAL IPL AUCTION", 40)
	_preset_name.custom_minimum_size.x = 230
	bar.add_child(_preset_name)
	bar.add_child(W.small_button("SAVE POOL", _save_preset))
	_preset_pick = W.option(["Load a saved pool…"], 0)
	_preset_pick.custom_minimum_size.x = 210
	_preset_pick.item_selected.connect(_load_preset)
	bar.add_child(_preset_pick)
	_fill_presets()
	return bar

func _fill_presets() -> void:
	_preset_pick.clear()
	_preset_pick.add_item("Load a saved pool…")
	for p in Game.state.savedPools: _preset_pick.add_item(p.name)
	_preset_pick.select(0)

func _save_preset() -> void:
	var n := _preset_name.text.strip_edges()
	if n == "" or _catalog.is_empty():
		W.toast(self, "Name the pool first.", UITheme.RED)
		return
	var keep: Array = Game.state.savedPools.filter(func(p): return p.name.to_lower() != n.to_lower())
	keep.append({name = n, playerIds = _catalog.map(func(p): return p.id)})
	Game.state.savedPools = keep
	_preset_name.text = ""
	_fill_presets()
	Game.autosave()
	AudioManager.play("ui_confirm")
	W.toast(self, "Saved “%s” · %d players" % [n, _catalog.size()])

func _load_preset(i: int) -> void:
	if i <= 0: return
	var cfg_: Dictionary = Game.state.savedPools[i - 1]
	loaded_preset = cfg_.playerIds.map(func(id): return PlayerDB.by_id(id)).filter(func(p): return not p.is_empty())
	selected = []; manual = []; excluded = []
	_recompute()
	W.toast(self, "Loaded “%s”" % cfg_.name)

# ------------------------------------------------------------------ packs
func _packs_area() -> Control:
	var scroll := ScrollContainer.new()
	scroll.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.size_flags_stretch_ratio = 1.25
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var grid := GridContainer.new()
	grid.columns = 3
	grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid.add_theme_constant_override("h_separation", 14)
	grid.add_theme_constant_override("v_separation", 14)
	scroll.add_child(grid)
	for pack in AuctionPacks.PACKS:
		grid.add_child(_pack_card(pack))
	return scroll

func _pack_card(pack: Dictionary) -> Control:
	var accent := UITheme.GOLD if pack.id in ["real", "f1"] else UITheme.CYAN
	var p := PanelContainer.new()
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	p.custom_minimum_size = Vector2(0, 236)
	var v := W.vbox(6)
	p.add_child(W.margin(v, 16))
	var top := W.hbox(8)
	var badge := UITheme.label("PLAYER PACK", 12, UITheme.MUTED, UITheme.display)
	badge.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(badge)
	var count := UITheme.label("0", 30, accent, UITheme.weight("res://assets/fonts/Oswald.ttf", 700))
	top.add_child(count)
	v.add_child(top)
	v.add_child(UITheme.label(pack.name, 21, UITheme.TEXT, UITheme.display))
	var d := UITheme.label(pack.description, 13, UITheme.MUTED)
	d.autowrap_mode = TextServer.AUTOWRAP_WORD
	d.custom_minimum_size.y = 34
	v.add_child(d)
	var stats := UITheme.label("", 12, UITheme.SILVER, UITheme.display)
	stats.autowrap_mode = TextServer.AUTOWRAP_WORD
	stats.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(stats)
	var btns := W.hbox(8)
	var toggle := W.small_button("SELECT", func(): _toggle_pack(pack.id))
	toggle.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	btns.add_child(toggle)
	btns.add_child(W.small_button("PREVIEW", func(): _preview(pack)))
	v.add_child(btns)
	_pack_cards[pack.id] = {panel = p, badge = badge, count = count, stats = stats, button = toggle, accent = accent}
	return p

func _toggle_pack(id: String) -> void:
	loaded_preset = null
	if selected.has(id): selected.erase(id)
	else: selected.append(id)
	AudioManager.play("card_reveal" if selected.has(id) else "ui_back", 1.2)
	FX.pop(_pack_cards[id].panel, 1.04, 0.3)
	_recompute()

func _pack_players(id: String) -> Array:
	if id == "real": return AuctionPacks.make_balanced_pack(players, pack_size, revision + seed)
	return AuctionPacks.pack_players(id, players)

func _preview(pack: Dictionary) -> void:
	var list := _pack_players(pack.id)
	var overlay := Control.new()
	overlay.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.z_index = 40
	add_child(overlay)
	var dim := ColorRect.new()
	dim.color = Color(0.017, 0.02, 0.027, 0.78)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	overlay.add_child(dim)
	var pnl := W.panel(pack.name, "PACK PREVIEW · %d players · first 18 shown" % list.size())
	var p: PanelContainer = pnl[0]
	p.custom_minimum_size = Vector2(1300, 0)
	overlay.add_child(p)
	var grid := GridContainer.new()
	grid.columns = 6
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	pnl[1].add_child(grid)
	for i in mini(18, list.size()):
		grid.add_child(_mini_tile(list[i]))
	var close := FancyButton.make("CLOSE")
	pnl[1].add_child(close)
	await get_tree().process_frame
	p.position = (Vector2(1920, 1080) - p.size) / 2
	FX.slide_in(p, Vector2(0, 50), 0, 0.4)
	for i in grid.get_child_count(): FX.slide_in(grid.get_child(i), Vector2(0, 30), 0.05 + i * 0.025, 0.35)
	var shut := func(): overlay.queue_free(); AudioManager.play("ui_back")
	close.pressed.connect(shut)
	dim.gui_input.connect(func(e): if e is InputEventMouseButton and e.pressed: shut.call())

## Compact portrait tile used in previews.
func _mini_tile(pl: Dictionary) -> Control:
	var rar := UITheme.rarity(pl)
	var p := PanelContainer.new()
	p.custom_minimum_size = Vector2(196, 0)
	p.add_theme_stylebox_override("panel", UITheme.box(Color(rar.b, 0.35), 10, Color(rar.a, 0.7), 1))
	var v := W.vbox(2)
	p.add_child(W.margin(v, 8))
	v.add_child(_portrait(pl, Vector2(180, 120)))
	var h := W.hbox(6)
	var n := UITheme.label(pl.name, 15, UITheme.TEXT, UITheme.display)
	n.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	n.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	h.add_child(n)
	h.add_child(UITheme.label(str(pl.overall), 18, rar.a, UITheme.weight("res://assets/fonts/Oswald.ttf", 700)))
	v.add_child(h)
	v.add_child(UITheme.label("%s · %s" % [UITheme.ROLE_SHORT[pl.role], CricketRules.format_currency(pl.price)], 12, UITheme.MUTED, UITheme.display))
	return p

func _portrait(pl: Dictionary, sz: Vector2) -> Control:
	var frame := Panel.new()
	frame.custom_minimum_size = sz
	frame.clip_children = CanvasItem.CLIP_CHILDREN_ONLY
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var rar := UITheme.rarity(pl)
	frame.add_theme_stylebox_override("panel", UITheme.box(rar.b.darkened(0.3), 8))
	var tex := PlayerDB.portrait(pl.name)
	if tex:
		var t := TextureRect.new()
		t.texture = tex
		t.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		t.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		t.size = sz + Vector2(0, sz.y * 0.25)
		t.mouse_filter = Control.MOUSE_FILTER_IGNORE
		frame.add_child(t)
	else:
		var l := UITheme.label(PlayerDB.initials(pl.name), int(sz.y * 0.38), rar.a, UITheme.display, HORIZONTAL_ALIGNMENT_CENTER)
		l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		l.size = sz
		frame.add_child(l)
	return frame

# ------------------------------------------------------------------ pool + database
func _pool_area() -> Control:
	var pnl := W.panel("", "")
	var p: PanelContainer = pnl[0]
	p.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var v: VBoxContainer = pnl[1]
	var head := W.hbox(14)
	var tv := W.vbox(0)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_child(UITheme.label("FINAL UNIQUE PLAYER POOL", 14, UITheme.GOLD, UITheme.display))
	_count_label = UITheme.label("0 PLAYERS", 44, UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700))
	tv.add_child(_count_label)
	head.add_child(tv)
	_confirm = FancyButton.make("CONFIRM POOL  →", true)
	_confirm.custom_minimum_size.y = 60
	_confirm.pressed.connect(_confirm_pool)
	head.add_child(_confirm)
	v.add_child(head)
	_breakdown = UITheme.label("", 14, UITheme.SILVER, UITheme.display)
	v.add_child(_breakdown)
	_warnings = UITheme.label("", 14, Color("ff9b5e"))
	_warnings.autowrap_mode = TextServer.AUTOWRAP_WORD
	v.add_child(_warnings)
	v.add_child(W.divider())
	var filters := W.hbox(8)
	_search = W.line_edit("", "🔍 Search players")
	_search.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_search.custom_minimum_size.x = 150
	_search.text_changed.connect(func(_t): _apply_filters())
	filters.add_child(_search)
	_role_f = W.option(["All", "Batter", "Wicketkeeper", "All-rounder", "Fast bowler", "Spin bowler", "Indian", "Overseas"])
	_rating_f = W.option(["Any rating", "90+", "85–89", "Under 85"])
	_price_f = W.option(["Any price", "Premium", "Value"])
	for o in [_role_f, _rating_f, _price_f]:
		o.custom_minimum_size.x = 128
		o.item_selected.connect(func(_i): _apply_filters())
		filters.add_child(o)
	v.add_child(filters)
	_shown = UITheme.label("", 13, UITheme.MUTED, UITheme.display)
	v.add_child(_shown)
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	var list := W.vbox(6)
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(list)
	v.add_child(scroll)
	for pl in players: list.add_child(_db_row(pl))
	return p

func _db_row(pl: Dictionary) -> Control:
	var row := PanelContainer.new()
	row.add_theme_stylebox_override("panel", UITheme.box(Color(1, 1, 1, 0.025), 10))
	var h := W.hbox(12)
	row.add_child(W.margin(h, 6))
	h.add_child(_portrait(pl, Vector2(46, 46)))
	var info := W.vbox(0)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var top := W.hbox(8)
	top.add_child(UITheme.label(pl.name, 17, UITheme.TEXT, UITheme.weight("res://assets/fonts/Inter.ttf", 650)))
	top.add_child(W.tag(UITheme.ROLE_SHORT[pl.role], UITheme.ROLE_COLORS[pl.role], 11))
	if pl.f1: top.add_child(W.tag("STAR", UITheme.GOLD, 11))
	info.add_child(top)
	var status := UITheme.label("", 13, UITheme.MUTED)
	info.add_child(status)
	h.add_child(info)
	var ovr := UITheme.label(str(pl.overall), 26, UITheme.rarity(pl).a, UITheme.weight("res://assets/fonts/Oswald.ttf", 700))
	ovr.custom_minimum_size.x = 44
	h.add_child(ovr)
	var btn := W.small_button("ADD", func(): _toggle_player(pl))
	btn.custom_minimum_size = Vector2(110, 40)
	h.add_child(btn)
	_rows[pl.id] = {row = row, status = status, button = btn, player = pl}
	return row

func _toggle_player(pl: Dictionary) -> void:
	loaded_preset = null
	if _catalog_ids.has(pl.id):
		if not excluded.has(pl.id): excluded.append(pl.id)
		manual.erase(pl.id)
	else:
		excluded.erase(pl.id)
		if not manual.has(pl.id): manual.append(pl.id)
	_recompute()

## Exactly the original `catalog` memo.
func compute_catalog() -> Array:
	var ordered: Array = []
	if loaded_preset != null:
		ordered = loaded_preset
	else:
		for id in selected:
			if id != "real": ordered.append_array(AuctionPacks.pack_players(id, players))
		if selected.has("real"): ordered.append_array(AuctionPacks.make_balanced_pack(players, pack_size, revision + seed))
		ordered.append_array(players.filter(func(p): return manual.has(p.id)))
	var seen := {}
	var out := []
	for p in ordered:
		if seen.has(p.id): continue
		seen[p.id] = true
		if loaded_preset == null and excluded.has(p.id): continue
		out.append(p)
	return out

func _recompute() -> void:
	_catalog = compute_catalog()
	_catalog_ids = {}
	for p in _catalog: _catalog_ids[p.id] = true
	var c := Game.cfg()
	var required: int = c.teamCount * c.squadSize
	var tween_from := int(_count_label.text.split(" ")[0])
	FX.count_to(_count_label, tween_from, _catalog.size(), 0.4, "%d PLAYERS")
	var summary := AuctionPacks.summarize(_catalog)
	var fast := _catalog.filter(func(p): return _fast.search(p.bowl) != null).size()
	var spin := _catalog.filter(func(p): return _spin.search(p.bowl) != null).size()
	_breakdown.text = "BATTERS %d   ·   KEEPERS %d   ·   ALL-ROUNDERS %d   ·   FAST %d   ·   SPIN %d   ·   INDIAN / OVR %d / %d" % [
		_catalog.filter(func(p): return p.role == "Batter").size(), _catalog.filter(func(p): return p.role == "Wicketkeeper").size(),
		_catalog.filter(func(p): return p.role == "All-rounder").size(), fast, spin, summary.indian, summary.overseas]
	var warn := []
	if _catalog.size() < required: warn.append("POOL SIZE: %d players for %d squad slots." % [_catalog.size(), required])
	if _catalog.filter(func(p): return p.role == "Wicketkeeper").size() < c.teamCount: warn.append("KEEPERS: fewer than %d for this game." % c.teamCount)
	if fast == 0 or spin == 0: warn.append("BOWLING VARIETY: include both pace and spin options.")
	for r in summary.roles:
		if summary.roles[r] / float(maxi(1, _catalog.size())) > 0.55:
			warn.append("ROLE BALANCE: one role is over 55% of the pool.")
			break
	var tail := "%d Indian · %d overseas. Role mix is not forced—teams choose their own composition." % [summary.indian, summary.overseas]
	_warnings.text = (" ".join(warn) if warn.size() else "✓ Pool size is ready for %d squad slots." % required) + "  " + tail
	_warnings.add_theme_color_override("font_color", Color("ff9b5e") if warn.size() else UITheme.GREEN)
	_confirm.disabled = _catalog.is_empty()
	# packs
	for pack in AuctionPacks.PACKS:
		var info: Dictionary = _pack_cards[pack.id]
		var entries := _pack_players(pack.id)
		var st := AuctionPacks.summarize(entries)
		var on := selected.has(pack.id)
		info.count.text = str(entries.size())
		var roles_txt := " · ".join(st.roles.keys().map(func(k): return "%s %d" % [k, st.roles[k]]))
		info.stats.text = "AVG OVR %d   ·   TOP %s %s\nIND / OVR %d / %d\n%s" % [st.average, st.highest.name if st.highest else "—", str(st.highest.overall) if st.highest else "", st.indian, st.overseas, roles_txt if roles_txt != "" else "No players"]
		info.badge.text = "✓ SELECTED" if on else "PLAYER PACK"
		info.badge.add_theme_color_override("font_color", info.accent if on else UITheme.MUTED)
		info.button.text = "✓ REMOVE" if on else "SELECT"
		var sb := UITheme.box(Color(info.accent, 0.1) if on else Color(0.049, 0.059, 0.08, 0.82), 16, info.accent * 1.15 if on else Color(1, 1, 1, 0.08), 2 if on else 1, 14)
		info.panel.add_theme_stylebox_override("panel", sb)
	# database rows
	for id in _rows:
		var r: Dictionary = _rows[id]
		var pl: Dictionary = r.player
		var inside := _catalog_ids.has(id)
		r.status.text = "%s (%s) · %s · %s   ·   BAT %d · BOWL %d · WK %d · BASE %s" % [pl.nationality, pl.nationalityCategory, pl.role, "IN POOL" if inside else "NOT SELECTED", pl.batting, pl.bowling, pl.wicketkeeping, CricketRules.format_currency(pl.price)]
		r.status.add_theme_color_override("font_color", UITheme.SILVER if inside else UITheme.MUTED)
		r.button.text = "REMOVE" if inside else "ADD"
		r.row.add_theme_stylebox_override("panel", UITheme.box(Color(UITheme.GOLD, 0.06) if inside else Color(1, 1, 1, 0.02), 10, Color(UITheme.GOLD, 0.25) if inside else Color.TRANSPARENT, 1))
	_apply_filters()

func _matches(p: Dictionary) -> bool:
	var role := _role_f.get_item_text(_role_f.selected)
	var rating := _rating_f.get_item_text(_rating_f.selected)
	var price := _price_f.get_item_text(_price_f.selected)
	var ok_role: bool = role == "All" or p.role == role or (role == "Fast bowler" and _fast.search(p.bowl) != null) or (role == "Spin bowler" and _spin.search(p.bowl) != null) or (role == "Indian" and p.nationalityCategory == "Indian") or (role == "Overseas" and p.nationalityCategory == "Overseas")
	var ok_rating: bool = rating == "Any rating" or (rating == "90+" and p.overall >= 90) or (rating == "85–89" and p.overall >= 85 and p.overall < 90) or (rating == "Under 85" and p.overall < 85)
	var ok_price: bool = price == "Any price" or (price == "Premium" and p.price >= 150) or (price == "Value" and p.price <= 75)
	var q := _search.text.strip_edges().to_lower()
	return ok_role and ok_rating and ok_price and (q == "" or p.name.to_lower().contains(q))

func _apply_filters() -> void:
	var n := 0
	for id in _rows:
		var vis := _matches(_rows[id].player)
		_rows[id].row.visible = vis
		if vis: n += 1
	_shown.text = "%d SHOWN" % n

func _confirm_pool() -> void:
	if _catalog.is_empty(): return
	Game.state.selectedPool = _catalog.duplicate(true)
	Game.sync_franchises_to_count()
	AudioManager.play("ui_confirm")
	Router.go("res://scenes/franchises.tscn")
