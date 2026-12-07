extends CanvasLayer
## Everything that outlives one tournament: the Gazette archive, Scout
## archives, the roll of champions, past auctions and achievements. Kept in
## its own file (saves/career.json), so starting a new season never loses it.
##
## Career player figures are worked out from the archived editions, so
## replaying a match can never count it twice.

signal changed
signal unlocked(id: String)

const SLOT := "career"
const EMPTY := {"editions": [], "seasons": [], "scoutArchives": [], "auctions": [], "achievements": {}, "usedHeadlines": {}, "usedPlayerHeadlines": {}}

var _data := {}
var _dir := ""            # folder the data came from (the tests use their own)
var _totals := {}
var _queue: Array = []
var _showing := false
## A player in someone else's online game sees the host's newspapers; that
## career lives only in memory and is never saved over this laptop's own.
var _guest = null

func _ready() -> void:
	layer = 90

func data() -> Dictionary:
	if _guest != null: return _guest
	if _dir != SaveManager.dir: _load()
	return _data

## Player in an online game: show the host's editions (nothing is saved).
func guest(eds: Array) -> void:
	if _guest == null: _guest = EMPTY.duplicate(true)
	_guest.editions = eds
	_totals = {}
	changed.emit()

func guest_end() -> void:
	if _guest == null: return
	_guest = null
	_totals = {}
	changed.emit()

func is_guest() -> bool: return _guest != null

func _load() -> void:
	_dir = SaveManager.dir
	_totals = {}
	var exists := SaveManager.has_slot(SLOT)
	var d := SaveManager.load_state(SLOT) if exists else {}
	if exists and d.is_empty():
		# unreadable: keep the file aside instead of overwriting it
		DirAccess.rename_absolute(SaveManager.path(SLOT), SaveManager.path("career-unreadable-%d" % Time.get_unix_time_from_system()) )
	_data = EMPTY.duplicate(true)
	_data.merge(d, true)

func save() -> void:
	if _guest != null: return
	data()
	_totals = {}
	SaveManager.save_state(SLOT, _data, "Career")
	changed.emit()

## Tests only.
func wipe() -> void:
	data()
	_data = EMPTY.duplicate(true)
	_queue.clear()
	save()

func _upsert(list_name: String, key: String, entry: Dictionary) -> void:
	var l: Array = data()[list_name]
	for i in l.size():
		if l[i].get(key) == entry.get(key):
			l[i] = entry
			return
	l.append(entry)

# ------------------------------------------------------------------ editions
func editions(tournament_id := "") -> Array:
	if tournament_id == "": return data().editions
	return data().editions.filter(func(e): return e.tournamentId == tournament_id)

func edition(id: String) -> Dictionary:
	for e in data().editions:
		if e.id == id: return e
	return {}

func edition_for(tournament_id: String, match_id: String) -> Dictionary:
	return edition("%s:%s" % [tournament_id, match_id])

## Tournament names count up across every season on this device.
func tournament_number() -> int:
	var ids := {}
	for e in data().editions: ids[e.tournamentId] = true
	return ids.size() + 1

## Build and archive the edition for a match that was just completed.
func publish(input: Dictionary) -> Dictionary:
	var tid: String = input.tournamentId
	input.previousEditions = data().editions
	input.usedHeadlineIds = data().usedHeadlines.get(tid, [])
	input.usedPlayerHeadlineIds = data().usedPlayerHeadlines.get(tid, [])
	# a replayed match replaces its old edition and keeps its number
	var old := edition_for(tid, input.matchId)
	input.editionNumber = int(old.editionNumber) if not old.is_empty() else editions(tid).size() + 1
	var made := Gazette.create_edition(input)
	_upsert("editions", "id", made.edition)
	data().usedHeadlines[tid] = input.usedHeadlineIds + made.headlineIds
	data().usedPlayerHeadlines[tid] = input.usedPlayerHeadlineIds + made.playerHeadlineIds
	save()
	return made.edition

# ------------------------------------------------------------------ auctions, seasons, scouts
func record_auction(s: Dictionary) -> void:
	if s.tournamentId == "" or s.auctionRecords.is_empty(): return
	var sold: Array = s.auctionRecords.filter(func(r): return r.status == "SOLD").map(func(r):
		return {player = r.playerName, team = r.winningTeam, bidder = r.winningBidder, price = int(r.finalPrice), sealedMargin = r.get("sealedMargin")})
	_upsert("auctions", "tournamentId", {tournamentId = s.tournamentId, tournamentName = s.tournamentName, sold = sold})
	save()
	unlock_all(Achievements.auction(s))

func record_season(season: Dictionary) -> void:
	_upsert("seasons", "tournamentId", season)
	save()

func season(tournament_id: String) -> Dictionary:
	for x in data().seasons:
		if x.tournamentId == tournament_id: return x
	return {}

func record_scout(archive: Dictionary) -> void:
	_upsert("scoutArchives", "tournamentId", archive)
	save()

func scout_archive(tournament_id: String) -> Dictionary:
	for x in data().scoutArchives:
		if x.tournamentId == tournament_id: return x
	return {}

# ------------------------------------------------------------------ career figures
## name -> {matches, innings, runs, balls, fours, sixes, hs, hsOut, outs, fifties, hundreds,
##          wickets, ballsBowled, conceded, bestW, bestR, catches, potm, titles}
func totals() -> Dictionary:
	var d := data()
	if _totals.is_empty() and d.editions.size(): _totals = totals_of(d.editions)
	return _totals

static func totals_of(list: Array) -> Dictionary:
	var out := {}
	for e in list:
		var winner_team := ""
		for t in e.teams:
			if int(t.index) == int(e.matchResult.winner): winner_team = t.name
		for t in e.teams:
			for n in t.players:
				var p := _blank(out, n)
				p.matches += 1
				p.teams[t.name] = true
				if e.isTournamentFinal and t.name == winner_team: p.titles += 1
		for st in e.playerMatchStats:
			var p := _blank(out, st.name)
			p.catches += int(st.catches)
			p.potm += int(st.playerOfMatch == true)
		for inn in e.matchResult.innings:
			for c in inn.battingStats:
				if int(c.balls) == 0 and not c.out: continue
				var p := _blank(out, c.name)
				var r := int(c.runs)
				p.innings += 1
				p.runs += r
				p.balls += int(c.balls)
				p.fours += int(c.fours)
				p.sixes += int(c.sixes)
				p.outs += int(c.out == true)
				if r >= 100: p.hundreds += 1
				elif r >= 50: p.fifties += 1
				if r > p.hs or (r == p.hs and p.hsOut and not c.out):
					p.hs = r
					p.hsOut = c.out == true
			for n in inn.bowlingStats:
				var f: Dictionary = inn.bowlingStats[n]
				if int(f.balls) == 0: continue
				var p := _blank(out, n)
				p.wickets += int(f.wickets)
				p.ballsBowled += int(f.balls)
				p.conceded += int(f.runs)
				if int(f.wickets) > p.bestW or (int(f.wickets) == p.bestW and int(f.runs) < p.bestR):
					p.bestW = int(f.wickets)
					p.bestR = int(f.runs)
	return out

static func _blank(out: Dictionary, n: String) -> Dictionary:
	if not out.has(n):
		out[n] = {name = n, matches = 0, innings = 0, runs = 0, balls = 0, fours = 0, sixes = 0, hs = -1, hsOut = true, outs = 0, fifties = 0, hundreds = 0,
			wickets = 0, ballsBowled = 0, conceded = 0, bestW = -1, bestR = 0, catches = 0, potm = 0, titles = 0, teams = {}}
	return out[n]

## Every sale of one player, newest first.
func sales_of(player: String) -> Array:
	var out := []
	for a in data().auctions:
		for x in a.sold:
			if x.player == player: out.push_front({tournament = a.tournamentName, team = x.team, bidder = x.bidder, price = x.price})
	return out

# ------------------------------------------------------------------ achievements
func has(id: String) -> bool:
	return data().achievements.has(id)

func unlock_all(found: Dictionary) -> Array:
	if _guest != null: return []   # the host's game earns nothing on this laptop
	var fresh := []
	for id in found:
		if has(id) or Achievements.by_id(id).is_empty(): continue
		data().achievements[id] = {at = Time.get_datetime_string_from_system(), detail = String(found[id])}
		fresh.append(id)
	if fresh.size():
		save()
		for id in fresh:
			_queue.append(id)
			unlocked.emit(id)
		_show_next()
	return fresh

## Gold card that slides in at the top right, above every screen.
func _show_next() -> void:
	if _showing or _queue.is_empty() or not is_inside_tree(): return
	_showing = true
	var id: String = _queue.pop_front()
	var a := Achievements.by_id(id)
	var col: Color = Achievements.TIERS[a.tier]
	var p := PanelContainer.new()
	p.theme = UITheme.get_theme()
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.add_theme_stylebox_override("panel", UITheme.box(Color(0.042, 0.05, 0.068, 0.97), 16, col, 2, 18))
	var h := W.hbox(16)
	p.add_child(W.margin(h, 16))
	h.add_child(_icon(a, 58))
	var v := W.vbox(0)
	v.add_child(UITheme.label("ACHIEVEMENT UNLOCKED", 12, col, UITheme.display))
	v.add_child(UITheme.label(a.title, 24, UITheme.TEXT, UITheme.weight("res://assets/fonts/Oswald.ttf", 700)))
	v.add_child(UITheme.label(a.desc, 14, UITheme.SILVER))
	h.add_child(v)
	for c in p.find_children("*", "Control", true, false): c.mouse_filter = Control.MOUSE_FILTER_IGNORE
	p.modulate.a = 0.0
	add_child(p)
	await get_tree().process_frame
	if not is_instance_valid(p): return
	var vw := get_viewport().get_visible_rect().size.x
	p.position = Vector2(vw + 20, 26)
	p.modulate.a = 1.0
	AudioManager.play("star_reveal", 1.2, -8.0)
	var t := p.create_tween()
	t.tween_property(p, "position:x", vw - p.size.x - 28, 0.5).set_trans(Tween.TRANS_BACK).set_ease(Tween.EASE_OUT)
	t.tween_interval(1.5 if _queue.size() else 3.0)      # a queue moves faster
	t.tween_property(p, "position:x", vw + 20, 0.35).set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_IN)
	await t.finished
	p.queue_free()
	_showing = false
	_show_next()

static func _icon(a: Dictionary, size: float, locked := false) -> Control:
	var l := UITheme.label("🔒" if locked else a.icon, int(size * 0.46), Color.WHITE, null, HORIZONTAL_ALIGNMENT_CENTER)
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	l.custom_minimum_size = Vector2(size, size)
	l.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	var col: Color = Achievements.TIERS[a.tier]
	l.add_theme_stylebox_override("normal", UITheme.box(Color(col, 0.05 if locked else 0.2), int(size / 2), Color(col, 0.25 if locked else 1.0), 2))
	return l
