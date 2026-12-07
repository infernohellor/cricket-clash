extends ScreenBase
## Set your field (original 'field' screen): the bowling side places its
## fielders before the first ball, then the match starts.

var s: Dictionary
var m: Dictionary
var _bowl := -1

func _music() -> String: return ""
func _crowd() -> float: return 3.0

func _place() -> String: return "pitch"

func _build() -> void:
	s = Game.state
	m = MatchFlow.am(s)
	if m.is_empty() or m.get("battingFirst") == null:
		Router.go.call_deferred("res://scenes/fixtures.tscn")
		return
	s.screen = "field"
	var bat := MatchFlow.batting_first(s)
	var bowl := MatchFlow.bowling_first(s)
	var bt: Dictionary = s.teams[bat]
	var team := MatchFlow.ordered_team(s, bowl)
	set_header("BACK", "res://scenes/toss.tscn", "\ue17a  MATCH TACTICS · INNINGS %d" % int(m.get("fieldInnings", 1)), "Set your field.",
		"%s batting · %s bowling. Drag players to place each fielder before the first ball." % [bt.name, team.name])
	team_colors(Color(team.color), 0.5)
	_bowl = bowl
	var short := MatchSim.short_text(team, MatchFlow.ordered_team(s, bat))
	if short != "": body.add_child(W.tag(short, Color(1, 0.72, 0.4), 15))
	# online: only the bowling side's laptop places the fielders
	if not MatchNet.can(bowl):
		var cc := CenterContainer.new()
		cc.size_flags_vertical = Control.SIZE_EXPAND_FILL
		var w := MatchNet.waiting("Waiting for %s to set their field…" % MatchNet.who(bowl), bowl, func(): _start(_saved(bowl)))
		w.custom_minimum_size.x = 760
		cc.add_child(w)
		body.add_child(cc)
	else:
		var ed := FieldEditor.new().setup(team, m.wicketkeepers.get(str(bowl)), m.fieldPositionsByTeam.get(str(bowl), []))
		ed.confirmed.connect(func(pos: Array):
			if MatchNet.mode() == "client":
				Net.send_act({kind = "field", pos = pos})
				ed.queue_free()
				var cc := CenterContainer.new()
				cc.size_flags_vertical = Control.SIZE_EXPAND_FILL
				var w := MatchNet.waiting("Field sent. The match starts in a moment…", bowl)
				w.custom_minimum_size.x = 760
				cc.add_child(w)
				body.add_child(cc)
				return
			_start(pos))
		body.add_child(ed)
	if MatchNet.mode() == "host": Net.action.connect(_on_remote)

func _start(pos: Array) -> void:
	if not is_inside_tree() or s.screen != "field": return
	m.fieldPositionsByTeam[str(_bowl)] = pos
	s.matchCheckpoint = null
	# online: the match (its pitch) is fixed now, so every laptop starts from it
	if MatchNet.mode() == "host": s.matchCheckpoint = MatchFlow.make_sim(s).to_checkpoint()
	s.screen = "match"
	Router.go("res://scenes/match.tscn")

## The field a side used before (or the usual one) when the host decides for them.
func _saved(idx: int) -> Array:
	var pos: Array = m.fieldPositionsByTeam.get(str(idx), [])
	if pos.size(): return pos
	return MatchFlow.field_positions(MatchFlow.ordered_team(s, idx).squad.slice(0, 11), m.wicketkeepers.get(str(idx)), "Balanced")

## Host: the bowling side's laptop sent its field.
func _on_remote(team: int, d: Dictionary) -> void:
	if team != _bowl or String(d.get("kind", "")) != "field": return
	var pos := MatchNet.clean_field(MatchFlow.ordered_team(s, team), d.get("pos"))
	if pos.size(): _start(pos)
