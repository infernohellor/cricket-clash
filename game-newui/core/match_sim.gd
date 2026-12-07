class_name MatchSim
extends RefCounted
## Headless port of original components/cricket-match-engine.tsx (playDelivery,
## continueMatch, finishMatch). The match screen only *presents* the events
## this class returns, so animation can never change a result.
##
## home = team batting first, away = team batting second, each
## {name, color, squad: [player dicts in batting order with canBowl, bowlingPriority, isStartingWicketkeeper]}.

var home: Dictionary
var away: Dictionary
var home_index := 0
var away_index := 1
var overs := 5
var is_semifinal := false
var is_final := false
var home_bonus := {chemistry = 0, tactical = 0}
var away_bonus := {chemistry = 0, tactical = 0}
var pitch := "flat"
var innings := 1
var first_innings = null  # progress Dictionary
var first_innings_score := 0
var progress: Dictionary
var field_positions: Array = []  # [{player, x, y, role}] for the bowling side (0..100 coords)
var finished := false
var result: Dictionary = {}
var rng := RandomNumberGenerator.new()

const PITCHES := ["flat", "green", "dry", "overcast"]

func setup(p_home: Dictionary, p_away: Dictionary, p_home_index: int, p_away_index: int, p_overs: int, opts := {}) -> MatchSim:
	home = p_home; away = p_away; home_index = p_home_index; away_index = p_away_index; overs = p_overs
	is_semifinal = opts.get("isSemifinal", false); is_final = opts.get("isFinal", false)
	home_bonus = opts.get("homeBonus", home_bonus); away_bonus = opts.get("awayBonus", away_bonus)
	if opts.has("seed"): rng.seed = opts.seed
	else: rng.randomize()
	pitch = opts.get("pitch", PITCHES[rng.randi() % 4])
	progress = _initial_progress(home)
	return self

func rand() -> float:
	return rng.randf()

static func _initial_progress(team: Dictionary) -> Dictionary:
	var batters: Array = team.squad if team.squad.size() else [{name = "Opening batter", batting = 70, bowling = 20}]
	return {score = 0, wickets = 0, legalBalls = 0, log = [],
		battingStats = batters.map(func(p): return {name = p.name, runs = 0, balls = 0, fours = 0, sixes = 0, out = false}),
		striker = 0, nonStriker = mini(1, batters.size() - 1), nextBatter = 2, bowlerRuns = 0, bowlerWickets = 0,
		extras = 0, extrasBreakdown = {wides = 0, noBalls = 0, byes = 0, legByes = 0}, bowlerFigures = {},
		wicketsLog = [], deliveries = [], freeHit = false, conditions = {}}

static func format_overs(balls: int) -> String:
	return "%d.%d" % [balls / 6, balls % 6]

# ------------------------------------------------------------------ derived state
func batting_team() -> Dictionary: return home if innings == 1 else away
func bowling_team() -> Dictionary: return away if innings == 1 else home
func batters() -> Array:
	var s: Array = batting_team().squad
	return s if s.size() else [{name = "Opening batter", batting = 70, bowling = 20}]
func total_balls() -> int: return maxi(6, overs * 6)
func wicket_limit() -> int: return mini(10, maxi(0, batters().size() - 1))
func target() -> int: return first_innings_score + 1 if innings == 2 else 0

func bowling_options() -> Array:
	var squad: Array = bowling_team().squad
	var capable := squad.filter(func(p):
		var cb = p.get("canBowl")
		if cb != null: return cb
		return p.bowling >= 55 and (p.get("role") == "Bowler" or p.bowling >= 68))
	var list := (capable if capable.size() else squad).duplicate()
	list.sort_custom(func(a, b):
		var pa = a.get("bowlingPriority"); var pb = b.get("bowlingPriority")
		var ia: int = 1 << 50 if pa == null else int(pa)
		var ib: int = 1 << 50 if pb == null else int(pb)
		if ia != ib: return ia < ib
		return a.bowling > b.bowling)
	return list

func previous_over_bowler():
	var over_number: int = progress.legalBalls / 6
	if over_number > 0 and not progress.get("currentOverBowler"):
		return progress.deliveries[-1].bowler if progress.deliveries.size() else null
	return null

func max_bowler_overs() -> int: return mini(4, ceili(overs / 5.0))

func _balls_bowled(p: Dictionary) -> int:
	return int(progress.bowlerFigures.get(p.name, {}).get("balls", 0))

## Who may bowl the next over, best choice first for part-timers. The original
## ran out of legal bowlers in a squad with few of them and then let the same
## star bowl every over; now the rest of the side has to bowl instead.
func legal_bowlers() -> Array:
	return _legal_after(previous_over_bowler())

## Who may bowl the NEXT over, seen from the middle of this one (anyone but
## the bowler on now). Checked again when the over starts. At an over break
## this is the same as legal_bowlers().
func next_over_choices() -> Array:
	if at_over_break(): return _legal_after(progress.deliveries[-1].bowler if progress.deliveries.size() else null)
	return _legal_after(current_bowler().name)

## No ball of the coming over has been bowled yet (a wide or no-ball first
## ball keeps the count at a multiple of six but the over has started).
func at_over_break() -> bool:
	var d: Array = progress.deliveries
	return d.is_empty() or (d[-1].legal and int(d[-1].legalBalls) % 6 == 0)

func _legal_after(prev) -> Array:
	var opts := bowling_options()
	var cap := max_bowler_overs() * 6
	var legal := opts.filter(func(p): return p.name != prev and _balls_bowled(p) < cap)
	if legal.size(): return legal
	var others: Array = bowling_team().squad.filter(func(p): return p.name != prev)
	others.sort_custom(func(a, b): return a.bowling > b.bowling)
	legal = others.filter(func(p): return _balls_bowled(p) < cap)
	if legal.size(): return legal
	# too few players for the limit: share the extra overs, never two in a row
	if others.size():
		var least: int = others.map(func(p): return _balls_bowled(p)).min()
		return others.filter(func(p): return _balls_bowled(p) == least)
	return opts

func current_bowler() -> Dictionary:
	var cur = progress.get("currentOverBowler")
	if cur:
		for p in bowling_team().squad:
			if p.name == cur: return p
	var legal := legal_bowlers()
	# the planned bowlers rotate; part-timers come on best first
	if not bowling_options().has(legal[0]): return legal[0]
	return legal[int(progress.legalBalls / 6) % legal.size()]

## Players a side has on the ground (never more than eleven).
static func on_ground(team: Dictionary) -> int: return mini(11, team.squad.size())

## How many players the fielding side is short of the batting side.
func field_gap() -> int:
	return maxi(0, on_ground(batting_team()) - on_ground(bowling_team()))

## "SHORT-HANDED ..." line for a fielding side, or "" when it is not short.
static func short_text(fielding: Dictionary, batting: Dictionary) -> String:
	var f := on_ground(fielding)
	var b := on_ground(batting)
	if f >= b: return ""
	return "SHORT-HANDED FIELD · %d V %d · FIELDING -%d%% · MORE BOUNDARIES" % [f, b, CricketRules.jround((1.0 - CricketRules.short_handed(b - f).field) * 100)]

func field_coverage() -> int:
	if field_positions.is_empty(): return 50
	var total := 0.0
	for i in 8:
		var ang := i * PI / 4.0
		var tx := 50 + cos(ang) * 34; var ty := 50 + sin(ang) * 27
		var best := INF
		for fp in field_positions: best = minf(best, Vector2(fp.x - tx, fp.y - ty).length())
		total += best
	return clampi(CricketRules.jround(100 - total / 8.0 * 2.2), 0, 100)

# ------------------------------------------------------------------ one delivery
## Plays one ball. Returns the event Dictionary for presentation, or {} if finished.
func step() -> Dictionary:
	if finished: return {}
	var cur := progress
	var bats := batters()
	var bowler := current_bowler()
	var prev_bowler = previous_over_bowler()
	var batter: Dictionary = bats[cur.striker] if cur.striker < bats.size() else bats[0]
	var wl := wicket_limit()
	var tb := total_balls()
	var runs_required = maxi(0, first_innings_score + 1 - cur.score) if innings == 2 else null
	var balls_remaining := maxi(0, tb - cur.legalBalls)
	var crr: float = cur.score * 6.0 / cur.legalBalls if cur.legalBalls else 0.0
	var rrr = null if runs_required == null or balls_remaining == 0 else runs_required * 6.0 / balls_remaining
	var style: String = bowler.get("bowlingStyle", bowler.get("bowl", ""))
	var bowling_style := "spin" if CricketRules.is_spin_style(style) else "pace"
	var recent: Array = cur.deliveries
	var recent_wickets := recent.slice(-18).filter(func(d): return d.outcome.contains("OUT")).size()
	var dots := -1
	for k in range(recent.size() - 1, -1, -1):
		if recent[k].runs != 0:
			dots = recent.size() - 1 - k
			break
	var dot_streak := mini(6, recent.size()) if dots < 0 else mini(6, dots)
	var pressure := CricketRules.calculate_match_pressure({
		requiredRunRate = rrr, currentRunRate = crr, runsRequired = runs_required, ballsRemaining = balls_remaining,
		wicketsRemaining = wl - cur.wickets, recentWickets = recent_wickets, consecutiveDots = dot_streak,
		criticalDelivery = balls_remaining <= 6 and ((runs_required if runs_required != null else 0) >= balls_remaining or wl - cur.wickets <= 3 or is_final),
		matchStage = "final" if is_final else ("semifinal" if is_semifinal else "group"),
		bowlerQuality = bowler.get("bowlingSkill", bowler.bowling)})
	var blank := {battingFatigue = 0.0, bowlingFatigue = 0.0, form = 0.0}
	var bc: Dictionary = cur.conditions.get(batter.name, blank)
	var wc: Dictionary = cur.conditions.get(bowler.name, blank)
	var bat_stamina := maxf(40, batter.get("stamina", 70))
	var bowl_stamina := maxf(40, bowler.get("stamina", 70))
	var bowl_bonus: Dictionary = away_bonus if innings == 1 else home_bonus
	var bteam: Array = bowling_team().squad
	var fielding_skill := 0.0
	for p in bteam: fielding_skill += p.get("fielding", 50) * 0.65 + p.get("catching", p.get("fielding", 50)) * 0.35
	fielding_skill = fielding_skill / maxi(1, bteam.size()) + mini(1, bowl_bonus.chemistry) * 0.5
	var keeping := 0.0
	for p in bteam:
		if p.get("isStartingWicketkeeper", false): keeping = maxf(keeping, p.get("wicketkeeping", 0))
	var bat_skill = batter.get("battingSkill", batter.batting)
	var run_base = batter.get("runningBetweenWickets", batter.get("running", batter.get("fielding", batter.batting)))
	var run_base2 = batter.get("runningBetweenWickets", batter.get("running", batter.batting))
	var d := CricketRules.simulate_delivery({
		batterSkill = bat_skill, battingSkill = bat_skill,
		timing = batter.get("timing", batter.batting), power = batter.get("power", batter.get("overall", batter.batting)),
		shotSelection = batter.get("shotSelection", batter.batting), technique = batter.get("technique", batter.batting),
		againstPace = batter.get("againstPace", batter.batting), againstSpin = batter.get("againstSpin", batter.batting),
		running = maxf(20, run_base - bc.battingFatigue * 0.45 + bc.form * 0.2),
		runningBetweenWickets = maxf(20, run_base2 - bc.battingFatigue * 0.45 + bc.form * 0.2),
		pressureHandling = batter.get("pressureHandling", batter.batting),
		bowlerSkill = bowler.get("bowlingSkill", bowler.bowling), bowlingSkill = bowler.get("bowlingSkill", bowler.bowling),
		accuracy = bowler.get("accuracy", bowler.bowling), variation = bowler.get("variation", bowler.get("overall", bowler.bowling)),
		pace = bowler.get("pace"), swing = bowler.get("swing"), seam = bowler.get("seam"), spin = bowler.get("spin"),
		deathBowling = bowler.get("deathBowling", bowler.bowling), bowlerPressureHandling = bowler.get("pressureHandling", bowler.bowling),
		fieldingSkill = fielding_skill, wicketkeeping = keeping, fieldCoverage = field_coverage(), fieldGap = field_gap(), control = bowler.get("control"),
		bowlingStyle = bowling_style, pitch = pitch, ballsRemaining = balls_remaining, wicketsRemaining = wl - cur.wickets,
		currentRunRate = crr, requiredRunRate = rrr, batterEstablished = cur.battingStats[cur.striker].balls >= 12 if cur.striker < cur.battingStats.size() else false,
		freeHit = cur.freeHit, matchPressure = pressure, batterFatigue = bc.battingFatigue, bowlerFatigue = wc.bowlingFatigue,
		form = bc.form, bowlerForm = wc.form, teamTacticalRatingBonus = bowl_bonus.tactical}, rand)

	var is_wicket: bool = d.kind == "wicket"
	var has_extras: bool = d.kind in ["wide", "no-ball", "bye", "leg-bye"]
	var runs: int = d.runs
	var batter_runs: int = d.batterRuns
	var legal: bool = d.legal
	var next_balls: int = cur.legalBalls + int(legal)
	var next_wickets: int = cur.wickets + int(is_wicket)
	var next_score: int = cur.score + runs
	var stats: Array = cur.battingStats.duplicate(true)
	if cur.striker < stats.size():
		var c: Dictionary = stats[cur.striker]
		c.runs += batter_runs; c.balls += int(d.kind != "wide"); c.fours += int(batter_runs == 4); c.sixes += int(batter_runs == 6); c.out = is_wicket
	var desc: String
	if is_wicket: desc = "%s · %s OUT" % [d.dismissal.to_upper(), batter.name]
	elif d.kind == "wide": desc = "WIDE · %d EXTRA%s" % [runs, "" if runs == 1 else "S"]
	elif d.kind == "no-ball": desc = "NO BALL · +1 EXTRA" + (" · %d OFF BAT" % batter_runs if batter_runs else "")
	elif d.kind == "bye": desc = "BYE · %d EXTRA" % runs
	elif d.kind == "leg-bye": desc = "LEG BYE · %d EXTRA" % runs
	elif runs == 0: desc = "DOT · DEFENDED"
	elif runs == 4: desc = "FOUR · DRIVEN TO THE ROPE"
	elif runs == 6: desc = "SIX · CLEARED THE BOUNDARY"
	else: desc = "%d RUN%s" % [runs, "" if runs == 1 else "S"]
	var extras_amt: int = (runs - batter_runs if d.kind == "no-ball" else runs) if has_extras else 0
	var prev_fig: Dictionary = cur.bowlerFigures.get(bowler.name, {runs = 0, wickets = 0, balls = 0})
	var fielders := bteam.filter(func(p): return p.name != bowler.name)
	var fielder = null
	if is_wicket and d.dismissal in ["caught", "run out", "stumped"]:
		fielder = fielders[rng.randi() % fielders.size()].name if fielders.size() else bowler.name
	var conditions: Dictionary = cur.conditions.duplicate(true)
	var pbc: Dictionary = conditions.get(batter.name, bc)
	var pwc: Dictionary = conditions.get(bowler.name, wc)
	var form_change := -2.2 if is_wicket else (0.9 if batter_runs == 6 else (0.65 if batter_runs == 4 else ((-0.2 if pressure >= 55 else 0.12) if batter_runs == 0 else 0.18)))
	var nbc := pbc.duplicate()
	nbc.battingFatigue = minf(28, pbc.battingFatigue + (0.0 if d.kind == "wide" else 0.4 * 90 / bat_stamina))
	nbc.form = clampf(pbc.form + form_change, -10, 10)
	conditions[batter.name] = nbc
	var nwc: Dictionary = conditions.get(bowler.name, pwc).duplicate()
	nwc.bowlingFatigue = minf(32, pwc.bowlingFatigue + 0.32 * 90 / bowl_stamina + (0.1 if batter_runs >= 4 else 0.0) + (0.45 if prev_bowler == bowler.name else 0.0))
	nwc.form = clampf(pwc.form + (0.8 if is_wicket else (0.18 if batter_runs == 0 else (-0.25 if batter_runs >= 4 else 0.05))), -10, 10)
	conditions[bowler.name] = nwc
	var figs: Dictionary = cur.bowlerFigures.duplicate(true)
	figs[bowler.name] = {runs = prev_fig.runs + (0 if d.kind in ["bye", "leg-bye"] else runs),
		wickets = prev_fig.wickets + int(is_wicket and d.dismissal != "run out"), balls = prev_fig.balls + int(legal)}
	var delivery_id := "%d-%d-%d" % [innings, cur.deliveries.size(), rng.randi()]
	var ball_label := "%d.%d" % [cur.legalBalls / 6, cur.legalBalls % 6 + 1]
	var nx := cur.duplicate(true)
	nx.score = next_score; nx.wickets = next_wickets; nx.legalBalls = next_balls; nx.battingStats = stats
	nx.log.append("%s · %s" % [ball_label, desc])
	nx.deliveries.append({id = delivery_id, batter = batter.name, bowler = bowler.name, outcome = desc, runs = runs, extras = extras_amt,
		legal = legal, legalBalls = next_balls, teamScore = next_score, wickets = next_wickets,
		dismissal = d.dismissal if is_wicket else null, fielder = fielder})
	if legal and next_balls > 0 and next_balls % 6 == 0: nx.erase("currentOverBowler")
	else: nx.currentOverBowler = bowler.name
	if is_wicket:
		nx.wicketsLog.append({batter = batter.name, bowler = bowler.name, dismissal = d.get("dismissal", "wicket"), runs = runs,
			teamScore = next_score, ball = cur.legalBalls + 1, fielder = fielder})
	nx.bowlerFigures = figs
	nx.bowlerRuns = figs[bowler.name].runs; nx.bowlerWickets = figs[bowler.name].wickets
	nx.extras = cur.extras + extras_amt
	var eb: Dictionary = cur.extrasBreakdown.duplicate()
	eb.wides += runs if d.kind == "wide" else 0
	eb.noBalls += runs - batter_runs if d.kind == "no-ball" else 0
	eb.byes += runs if d.kind == "bye" else 0
	eb.legByes += runs if d.kind == "leg-bye" else 0
	nx.extrasBreakdown = eb
	nx.freeHit = d.kind == "no-ball" or (cur.freeHit == true and not legal)
	nx.conditions = conditions
	var odd_swap: bool = (batter_runs % 2 == 1) if d.kind == "no-ball" else (runs % 2 == 1)
	if is_wicket:
		nx.striker = mini(cur.nextBatter, bats.size() - 1); nx.nonStriker = cur.nonStriker
		nx.nextBatter = mini(cur.nextBatter + 1, bats.size() - 1)
	elif d.kind == "wide":
		pass
	elif odd_swap:
		nx.striker = cur.nonStriker; nx.nonStriker = cur.striker
	var over_complete: bool = legal and next_balls > 0 and next_balls % 6 == 0
	if over_complete:
		var s = nx.striker; nx.striker = nx.nonStriker; nx.nonStriker = s
	progress = nx
	var direction: int = (cur.deliveries.size() * 137 + runs * 43 + (91 if is_wicket else 0)) % 360
	var nearest = fielders[int(floor(direction / 360.0 * maxi(1, fielders.size()))) % maxi(1, fielders.size())].name if fielders.size() else null
	var event := {id = delivery_id, innings = innings, ball = ball_label, batter = batter.name, bowler = bowler.name, kind = d.kind,
		outcome = desc, runs = runs, batterRuns = batter_runs, extras = extras_amt, legal = legal, dismissal = d.get("dismissal"),
		fielder = fielder if fielder != null else (nearest if is_wicket or (runs > 0 and runs < 4) else null),
		direction = direction, freeHit = cur.freeHit and legal, score = next_score, wickets = next_wickets,
		legalBalls = next_balls, overComplete = over_complete, pressure = pressure, bowlingStyle = bowling_style,
		inningsComplete = false, matchComplete = false}
	_continue(event)
	return event

func _continue(event: Dictionary) -> void:
	var complete: bool = progress.legalBalls >= total_balls() or progress.wickets >= wicket_limit()
	if innings == 1 and complete:
		first_innings = progress
		first_innings_score = progress.score
		innings = 2
		var second := _initial_progress(away)
		second.conditions = first_innings.conditions
		progress = second
		field_positions = []
		event.inningsComplete = true
		return
	if innings == 2 and (complete or progress.score >= first_innings_score + 1):
		event.inningsComplete = true
		event.matchComplete = true
		_finish(progress)

func _finish(final: Dictionary) -> void:
	finished = true
	var first: Dictionary = first_innings if first_innings != null else _initial_progress(home)
	var tgt: int = first.score + 1
	var chase_won: bool = final.score >= tgt
	var winner := away_index if chase_won else home_index
	var stats := {}
	var getp := func(n: String) -> Dictionary:
		if not stats.has(n): stats[n] = {name = n, runs = 0, balls = 0, fours = 0, sixes = 0, wickets = 0, overs = 0.0, conceded = 0, catches = 0, playerOfMatch = false}
		return stats[n]
	for card in first.battingStats + final.battingStats:
		var s: Dictionary = getp.call(card.name)
		s.runs += card.runs; s.balls += card.balls; s.fours += card.fours; s.sixes += card.sixes
	for figs in [first.bowlerFigures, final.bowlerFigures]:
		for n in figs:
			var s: Dictionary = getp.call(n)
			s.wickets += figs[n].wickets; s.overs += figs[n].balls / 6.0; s.conceded += figs[n].runs
	for w in first.wicketsLog + final.wicketsLog:
		if w.dismissal == "caught" and w.fielder: getp.call(w.fielder).catches += 1
	var perfs := stats.values()
	var score_of := func(p): return p.runs + p.wickets * 20 + p.catches * 8
	perfs.sort_custom(func(a, b): return score_of.call(a) > score_of.call(b))
	if perfs.size(): perfs[0].playerOfMatch = true
	var margin := maxi(1, wicket_limit() - final.wickets) if chase_won else maxi(1, first.score - final.score)
	var comment: String
	var plural := "" if margin == 1 else "s"
	if chase_won: comment = "%s win by %d wicket%s · %s overs" % [away.name, margin, plural, format_overs(final.legalBalls)]
	else: comment = "%s win by %d run%s · %s overs" % [home.name, margin, plural, format_overs(final.legalBalls)]
	var fow := []
	for pair in [[first.wicketsLog, 1], [final.wicketsLog, 2]]:
		for w in pair[0]:
			var x: Dictionary = w.duplicate()
			x.innings = pair[1]
			fow.append(x)
	var log: Array = final.log.slice(-10); log.reverse()
	result = {playerStats = perfs, winner = winner, home = home_index, away = away_index, score = final.score, wickets = final.wickets,
		target = tgt, balls = final.legalBalls, comment = comment, history = log, battingStats = final.battingStats,
		extras = first.extras + final.extras, fallOfWickets = fow, homeScore = first.score, homeWickets = first.wickets,
		awayScore = final.score, awayWickets = final.wickets, pitch = pitch,
		innings = [_innings_record(first, home_index, away_index), _innings_record(final, away_index, home_index)]}

static func _innings_record(p: Dictionary, bat_idx: int, bowl_idx: int) -> Dictionary:
	return {battingTeamIndex = bat_idx, bowlingTeamIndex = bowl_idx, score = p.score, wickets = p.wickets, legalBalls = p.legalBalls,
		battingStats = p.battingStats, bowlingStats = p.bowlerFigures, extras = p.extras, extrasBreakdown = p.extrasBreakdown,
		wicketsLog = p.wicketsLog, deliveries = p.deliveries}

## Simulates to the end (skip button / tests).
func simulate_to_end(max_steps := 2000) -> Dictionary:
	var n := 0
	while not finished and n < max_steps:
		step(); n += 1
	return result

# ------------------------------------------------------------------ checkpoints
func to_checkpoint() -> Dictionary:
	return {innings = innings, firstInnings = first_innings, firstInningsScore = first_innings_score, match = progress, pitch = pitch, fieldPositions = field_positions, rngState = str(rng.state)}

func load_checkpoint(c: Dictionary) -> void:
	innings = int(c.innings); first_innings = c.firstInnings; first_innings_score = int(c.firstInningsScore)
	progress = c.match; pitch = c.get("pitch", pitch); field_positions = c.get("fieldPositions", [])
	if c.has("rngState"): rng.state = int(str(c.rngState))
