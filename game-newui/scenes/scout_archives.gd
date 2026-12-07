extends ScreenBase
## Scout archives (original ScoutArchivesScreen): every finished Scout Mode
## tournament on this device, newest first.

const Finale := preload("res://scenes/finale.gd")

static var return_to := "res://scenes/fixtures.tscn"

func _build() -> void:
	var where := "FIXTURES" if return_to.contains("fixtures") else "TROPHY ROOM"
	set_header(where, return_to, "🗂  SAVED TOURNAMENTS", "Scout archives.", "Scout reports stay isolated by tournament.")
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	body.add_child(scroll)
	var v := W.vbox(12)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	scroll.add_child(v)
	var list: Array = Career.data().scoutArchives.duplicate()
	list.reverse()
	if list.is_empty():
		v.add_child(UITheme.label("Completed Scout Mode tournaments will be saved here.", 20, UITheme.MUTED))
	for a in list: v.add_child(_row(a))

func _row(a: Dictionary) -> Control:
	var open: bool = a.get("declassified", false)
	var w: Dictionary = a.teams[int(a.finalResult.winner)]
	var col := Color("3ee6c1") if open else UITheme.RED
	var p := PanelContainer.new()
	var sb := UITheme.box(Color(0.053, 0.063, 0.085, 0.92), 14, Color(col, 0.45), 1, 10)
	sb.border_width_left = 5
	p.add_theme_stylebox_override("panel", sb)
	var h := W.hbox(18)
	p.add_child(W.margin(h, 18))
	h.add_child(W.crest(w.abbreviation, Color(w.color), 58))
	var v := W.vbox(0)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.add_child(UITheme.label("DECLASSIFIED" if open else "FILES SEALED", 14, col, UITheme.typewriter))
	v.add_child(UITheme.label(a.tournamentName, 28, UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700)))
	v.add_child(UITheme.label("%s · %s" % [w.name, a.finalResult.comment], 16, UITheme.SILVER))
	h.add_child(v)
	var b := FancyButton.make("OPEN REPORT  →", true, 220)
	b.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	b.pressed.connect(func():
		Finale.archive_id = a.tournamentId
		Router.go("res://scenes/finale.tscn"))
	h.add_child(b)
	return p
