extends ScreenBase
## The Squad Room (original 'squads' screen): every squad with READY badges,
## role targets and the players. Click a player for the full card.

func _place() -> String: return "dressing"

func _build() -> void:
	var s := Game.state
	s.screen = "squads"
	set_header("AUCTION FLOOR", "res://scenes/auction.tscn", "\ue172  THE SQUAD ROOM", "Meet your contenders.", "Every champion starts with a well-balanced squad.")
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var v := W.vbox(18)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 16)
	grid.add_theme_constant_override("v_separation", 16)
	v.add_child(grid)
	for t in s.teams: grid.add_child(SquadView.card(t, int(s.config.squadSize), s.config.requirements, true, true))
	var cta := PanelContainer.new()
	cta.add_theme_stylebox_override("panel", UITheme.box(Color(0.066, 0.079, 0.107, 0.92), 18, UITheme.EDGE, 1, 14))
	var h := W.hbox(16)
	cta.add_child(W.margin(h, 12))
	var tv := W.vbox(2)
	tv.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tv.add_child(UITheme.label("UP NEXT", 13, UITheme.GOLD, UITheme.display))
	tv.add_child(UITheme.label("First-class rivalry. %d-over fireworks." % int(s.config.overs), 26, UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700)))
	tv.add_child(UITheme.label("Match simulation runs every delivery against squad ratings.", 15, UITheme.MUTED))
	h.add_child(tv)
	h.add_child(W.small_button("COMPARE TEAMS", func(): Router.go("res://scenes/comparison.tscn")))
	h.add_child(W.small_button("AUCTION SUMMARY", func(): Router.go("res://scenes/completion.tscn")))
	var go := FancyButton.make("VIEW LEAGUE FIXTURES  →", true, 320)
	go.pressed.connect(func(): Router.go("res://scenes/fixtures.tscn"))
	h.add_child(go)
	body.add_child(cta)      # pinned below the scroll area
