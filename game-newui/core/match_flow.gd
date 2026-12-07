class_name MatchFlow
extends RefCounted
## Match-day rules around the delivery engine, ported from the original
## app/page.tsx (startMatch, orderedTeam, callToss, chooseInnings, the match
## onComplete handler, the fixtures screen), components/match-lineup-setup.tsx
## and components/field-setup-screen.tsx. Works on Game.state so a match in
## progress survives save / CONTINUE.
##
## Fixes to the original (v0.5.0):
##  * Standings: a league result now gives the loss to the losing team only
##    (the original added a loss to every team that did not win).
##  * Squads of 11 or fewer: everyone plays, so the "pick exactly 11" step is
##    skipped (the original demanded 11 and could never continue with the
##    default 6-player squads).
##
## Per-team dictionaries inside activeMatch use String keys (str(team_index))
## because saves go through JSON.

# ------------------------------------------------------------------ fixtures
static func fixtures(s: Dictionary) -> Array:
	return CricketRules.round_robin_fixtures(s.teams.size())

static func standings_rows(s: Dictionary) -> Array:
	if s.standings.size(): return s.standings
	return s.teams.map(func(t): return {name = t.name, w = 0, l = 0, pts = 0})

static func pts_of(s: Dictionary, team_name: String) -> int:
	for r in s.standings:
		if r.name == team_name: return int(r.pts)
	return 0

## Team indices by points, ties keep franchise order (JS sort is stable).
static func ranked(s: Dictionary) -> Array:
	var idx := range(s.teams.size())
	var keyed := idx.map(func(i): return [-pts_of(s, s.teams[i].name), i])
	keyed.sort()
	return keyed.map(func(k): return k[1])

## Play-off cards exactly as the original fixtures screen offers them.
static func playoff_cards(s: Dictionary) -> Array:
	var n: int = s.teams.size()
	var league_done: bool = int(s.fixtureIndex) >= fixtures(s).size()
	var played: Array = s.playedPlayoffMatchups
	var r := ranked(s)
	var winners: Array = s.playoffWinners
	var out := []
	if n == 3:
		out.append({id = "playoff:final", label = "FINAL · LEAGUE TOP TWO", home = r[0], away = r[1], semi = false,
			enabled = league_done and not played.has("playoff:final"), played = played.has("playoff:final")})
	elif n >= 4:
		out.append({id = "playoff:semi-1", label = "SEMI-FINAL 1 · SEEDS 1 & 4", home = r[0], away = r[3], semi = true,
			enabled = league_done and not played.has("playoff:semi-1"), played = played.has("playoff:semi-1")})
		out.append({id = "playoff:semi-2", label = "SEMI-FINAL 2 · SEEDS 2 & 3", home = r[1], away = r[2], semi = true,
			enabled = league_done and played.has("playoff:semi-1") and not played.has("playoff:semi-2"), played = played.has("playoff:semi-2")})
		out.append({id = "playoff:final", label = "CHAMPIONSHIP FINAL · SEMIFINAL WINNERS",
			home = winners[0] if winners.size() > 0 else -1, away = winners[1] if winners.size() > 1 else -1, semi = false,
			enabled = winners.size() >= 2 and not played.has("playoff:final"), played = played.has("playoff:final")})
	return out

## League qualification, decided only when it is mathematically certain:
## team index -> "Q" (in the playoffs whatever happens), "E" (cannot get in)
## or "" (still open). Ties rank the earlier franchise higher, like ranked().
static func qualification(s: Dictionary) -> Dictionary:
	var n: int = s.teams.size()
	var slots := 4 if n >= 4 else (2 if n == 3 else 0)
	var out := {}
	if slots == 0 or n <= slots: return out   # everyone is in: nothing to decide
	var fx := fixtures(s)
	var pts := []
	var most := []
	for i in n:
		var left := 0
		for k in range(int(s.fixtureIndex), fx.size()):
			if fx[k].home == i or fx[k].away == i: left += 1
		pts.append(pts_of(s, s.teams[i].name))
		most.append(pts[i] + 2 * left)
	for i in n:
		var could_pass := 0     # teams that might still finish above i
		var surely_above := 0   # teams that finish above i whatever happens
		for j in n:
			if j == i: continue
			if not (most[j] < pts[i] or (most[j] == pts[i] and i < j)): could_pass += 1
			if pts[j] > most[i] or (pts[j] == most[i] and j < i): surely_above += 1
		out[i] = "Q" if could_pass < slots else ("E" if surely_above >= slots else "")
	return out

## The tournament's last match has been played (final, or the only league
## match of a two-team season).
static func champion(s: Dictionary) -> int:
	var lr = s.get("lastResult")
	if not lr is Dictionary: return -1
	var fid: String = lr.get("fixtureId", "")
	if fid == "playoff:final": return int(lr.winner)
	if s.teams.size() == 2 and int(s.fixtureIndex) >= fixtures(s).size(): return int(lr.winner)
	return -1

# ------------------------------------------------------------------ start
## startMatch(): returns false when the fixture is not playable now.
static func start_match(s: Dictionary, home: int, away: int, is_semi := false, fixture_id := "") -> bool:
	if fixture_id.begins_with("league:") and int(fixture_id.substr(7)) != int(s.fixtureIndex): return false
	if fixture_id.begins_with("playoff:") and s.playedPlayoffMatchups.has(fixture_id): return false
	if home < 0 or away < 0 or home >= s.teams.size() or away >= s.teams.size() or home == away: return false
	var scout_on: bool = s.config.scoutMode
	var bonuses := {}
	for i in [home, away]:
		var r = s.teams[i].get("smartSpending")
		var active: bool = not scout_on and r is Dictionary and r.get("eligible", false) and not r.get("firstMatchStarted", false) and not r.get("firstMatchCompleted", false) and not r.get("applied", false)
		bonuses[str(i)] = {chemistry = int(r.chemistry), tactical = int(r.tactical)} if active else {chemistry = 0, tactical = 0}
	if not scout_on:
		for i in [home, away]:
			var r = s.teams[i].get("smartSpending")
			if r is Dictionary:
				r.firstMatchStarted = true
				r.applied = r.get("applied", false) or bonuses[str(i)].chemistry > 0 or bonuses[str(i)].tactical > 0
	var boost := []
	for i in [home, away]:
		for a in s.scout.get("assignments", []):
			if a.cardId == "comeback-clause" and int(a.teamIndex) == i and a.get("comebackTriggerMatchId") and not a.get("comebackAppliedMatchId"):
				boost.append(i)
				break
	var fid := fixture_id if fixture_id != "" else "friendly:%d-%d" % [Time.get_ticks_msec(), randi() % 100000]
	var lineups := {}
	for i in [home, away]: lineups[str(i)] = s.teams[i].squad.map(func(p): return p.name)
	s.activeMatch = {home = home, away = away, isSemifinal = is_semi, fixtureId = fid, teamBonuses = bonuses,
		scoutBoostTeamIndices = boost, lineups = lineups, impactPlayers = {}, wicketkeepers = {}, backupKeepers = {},
		bowlingOptions = {}, bowlingPlans = {}, prepared = false, tossCall = null, coinResult = null, tossWinner = null,
		battingFirst = null, fieldPositionsByTeam = {}, fieldInnings = 1}
	s.matchCheckpoint = null
	s.lastResult = null
	s.screen = "comparison"
	return true

static func am(s: Dictionary) -> Dictionary:
	var m = s.get("activeMatch")
	return m if m is Dictionary else {}

static func team_bonus(s: Dictionary, idx: int) -> Dictionary:
	return am(s).get("teamBonuses", {}).get(str(idx), {chemistry = 0, tactical = 0})

## orderedTeam(): the selected XI in batting order with Scout effects, the
## starting keeper, bowling options and the bowling plan.
static func ordered_team(s: Dictionary, idx: int) -> Dictionary:
	var team: Dictionary = s.teams[idx]
	var m := am(s)
	var names: Array = m.get("lineups", {}).get(str(idx), team.squad.slice(0, 11).map(func(p): return p.name))
	var selected := []
	for n in names:
		for p in team.squad:
			if p.name == n:
				selected.append(p)
				break
	var options = m.get("bowlingOptions", {}).get(str(idx))
	var plan: Array = m.get("bowlingPlans", {}).get(str(idx), [])
	var effects := ScoutMode.team_effects(s.scout, idx)
	var keeper = m.get("wicketkeepers", {}).get(str(idx))
	var out := team.duplicate()
	out.squad = selected.map(func(p):
		var e := ScoutMode.apply_player_effects(p, effects)
		e.isStartingWicketkeeper = keeper != null and p.name == keeper
		e.canBowl = options.has(p.name) if options is Array and options.size() else is_bowling_option(p)
		e.bowlingPriority = plan.find(p.name)
		return e)
	return out

# ------------------------------------------------------------------ toss
static func call_toss(s: Dictionary, call: String, rand: float) -> void:
	var m := am(s)
	var coin := "heads" if rand < 0.5 else "tails"
	m.tossCall = call
	m.coinResult = coin
	m.tossWinner = m.home if coin == call else m.away

static func choose_innings(s: Dictionary, choice: String) -> void:
	var m := am(s)
	if m.get("tossWinner") == null: return
	var tw := int(m.tossWinner)
	m.battingFirst = tw if choice == "bat" else (int(m.away) if tw == int(m.home) else int(m.home))
	m.fieldInnings = 1
	s.screen = "field"

static func batting_first(s: Dictionary) -> int:
	var bf = am(s).get("battingFirst")
	return -1 if bf == null else int(bf)
static func bowling_first(s: Dictionary) -> int:
	var m := am(s)
	if m.get("battingFirst") == null: return -1
	return int(m.away) if int(m.battingFirst) == int(m.home) else int(m.home)

## The MatchSim for the active match (resumed from the checkpoint if any).
static func make_sim(s: Dictionary) -> MatchSim:
	var m := am(s)
	var bf := batting_first(s)
	var bw := bowling_first(s)
	var sim := MatchSim.new().setup(ordered_team(s, bf), ordered_team(s, bw), bf, bw, int(s.config.overs),
		{isSemifinal = m.isSemifinal, isFinal = m.fixtureId == "playoff:final", homeBonus = team_bonus(s, bf), awayBonus = team_bonus(s, bw)})
	var cp = s.get("matchCheckpoint")
	if cp is Dictionary and cp.has("match"):
		sim.load_checkpoint(cp)
	else:
		sim.field_positions = m.get("fieldPositionsByTeam", {}).get(str(bw), [])
	return sim

# ------------------------------------------------------------------ complete
## The match onComplete handler: Smart Spending flags, player stats,
## fixture progress, play-off winners, standings and Scout objectives.
static func complete_match(s: Dictionary, result: Dictionary) -> void:
	var m := am(s)
	var home := int(m.home)
	var away := int(m.away)
	var fid: String = m.fixtureId
	var is_semi: bool = m.isSemifinal
	if not s.config.scoutMode:
		for i in [home, away]:
			var r = s.teams[i].get("smartSpending")
			if r is Dictionary: r.firstMatchCompleted = true
	s.matchCheckpoint = null
	# season player stats
	var by_name := {}
	for p in s.playerStats: by_name[p.name] = p.duplicate()
	for perf in result.get("playerStats", []):
		var prev: Dictionary = by_name.get(perf.name, {})
		var awards: int = int(prev.get("awards", 0)) + int(perf.playerOfMatch)
		by_name[perf.name] = {name = perf.name, runs = int(prev.get("runs", 0)) + int(perf.runs), balls = int(prev.get("balls", 0)) + int(perf.balls),
			fours = int(prev.get("fours", 0)) + int(perf.fours), sixes = int(prev.get("sixes", 0)) + int(perf.sixes),
			wickets = int(prev.get("wickets", 0)) + int(perf.wickets), overs = float(prev.get("overs", 0)) + float(perf.overs),
			conceded = int(prev.get("conceded", 0)) + int(perf.conceded), catches = int(prev.get("catches", 0)) + int(perf.catches),
			playerOfMatch = awards > 0, awards = awards}
	s.playerStats = by_name.values()
	var league := fid.begins_with("league:")
	var n_fix := fixtures(s).size()
	var was_index := int(s.fixtureIndex)
	if league: s.fixtureIndex = mini(was_index + 1, n_fix)
	if fid.begins_with("playoff:") and not s.playedPlayoffMatchups.has(fid): s.playedPlayoffMatchups.append(fid)
	var winner := int(result.winner)
	if is_semi and not s.playoffWinners.has(winner): s.playoffWinners.append(winner)
	if league:
		var loser := away if winner == home else home
		var rows := standings_rows(s).map(func(r): return r.duplicate())
		for i in rows.size():
			if i == winner: rows[i].w = int(rows[i].w) + 1; rows[i].pts = int(rows[i].pts) + 2
			elif i == loser: rows[i].l = int(rows[i].l) + 1
		s.standings = rows
	_record_scout(s, result, fid, league, was_index, n_fix)
	var is_final: bool = fid == "playoff:final" or (s.teams.size() == 2 and league and was_index + 1 >= n_fix)
	_publish(s, result, fid, league, is_semi, is_final, n_fix)
	if not s.has("fixtureResults") or not s.fixtureResults is Dictionary: s.fixtureResults = {}
	s.fixtureResults[fid] = {winner = winner, comment = result.comment}
	var lr := result.duplicate(true)
	lr.fixtureId = fid
	lr.isSemifinal = is_semi
	lr.teamBonuses = m.teamBonuses
	lr.lineups = m.lineups
	s.lastResult = lr
	if is_final:
		_record_season(s, result)
		Game.archive_scout(s)
	Career.unlock_all(Achievements.match_done(s, result, Career.editions(), Career.totals()))
	s.activeMatch = null
	s.screen = "gazette"

## What the next edition announces as the next match. Uses the same seeding
## as the bracket (the original broke ties by name here, so the paper could
## announce the wrong semi-final).
static func upcoming_text(s: Dictionary) -> String:
	var fx := fixtures(s)
	var i := int(s.fixtureIndex)
	if i < fx.size(): return "Match %d · %s vs %s" % [i + 1, s.teams[fx[i].home].name, s.teams[fx[i].away].name]
	for c in playoff_cards(s):
		if c.enabled:
			var what: String = "Championship final" if not c.semi else ("Semi-final 1" if c.id == "playoff:semi-1" else "Semi-final 2")
			return "%s · %s vs %s" % [what, s.teams[c.home].name, s.teams[c.away].name]
	return "Tournament complete"

## Write and archive the Gazette edition for the match just completed.
static func _publish(s: Dictionary, result: Dictionary, fid: String, league: bool, is_semi: bool, is_final: bool, n_fix: int) -> void:
	var m := am(s)
	if s.tournamentId == "": s.tournamentId = Game.new_tournament_id()
	if s.tournamentName == "": s.tournamentName = "Cricket Clash Tournament %02d" % Career.tournament_number()
	var teams := []
	for i in [int(m.home), int(m.away)]:
		var t: Dictionary = s.teams[i]
		teams.append({index = i, name = t.name, abbreviation = t.abbreviation, color = t.color, players = m.get("lineups", {}).get(str(i), t.squad.map(func(p): return p.name))})
	# seasons auctioned before v0.6 have no auction record yet
	if not Career.data().auctions.any(func(a): return a.tournamentId == s.tournamentId): Career.record_auction(s)
	var prices := {}
	for r in s.auctionRecords:
		if r.status == "SOLD" and r.finalPrice != null: prices[r.playerName] = int(r.finalPrice)
	var rows := standings_rows(s)
	var ordered := ranked(s).map(func(i): return rows[i].duplicate() if i < rows.size() else {name = s.teams[i].name, w = 0, l = 0, pts = 0})
	var played: int = s.get("fixtureResults", {}).size() + (0 if s.get("fixtureResults", {}).has(fid) else 1)
	var stage := "%d of %d league fixtures" % [int(s.fixtureIndex), n_fix]
	if is_final: stage = "the championship is decided"
	elif is_semi: stage = "the semi-finals"
	var e := Career.publish({tournamentId = s.tournamentId, tournamentName = s.tournamentName, matchId = fid,
		playedAt = Time.get_datetime_string_from_system(), oversPerInnings = int(s.config.overs), matchResult = result, teams = teams,
		standings = ordered, auctionPriceByPlayer = prices, isTournamentFinal = is_final, upcomingFixture = upcoming_text(s),
		tournamentProgress = "%d completed match%s · %s" % [played, "" if played == 1 else "es", stage]})
	s.gazetteId = e.id

static func _record_season(s: Dictionary, result: Dictionary) -> void:
	var w := int(result.winner)
	var l := int(result.away) if w == int(result.home) else int(result.home)
	var rows := standings_rows(s)
	var order := ranked(s)
	var side := func(i: int) -> Dictionary:
		var t: Dictionary = s.teams[i]
		return {index = i, name = t.name, abbreviation = t.abbreviation, color = t.color, participant = t.participant,
			losses = int(rows[i].l) if i < rows.size() else 0, seed = order.find(i) + 1}
	var season := {tournamentId = s.tournamentId, tournamentName = s.tournamentName, at = Time.get_datetime_string_from_system(),
		teamCount = s.teams.size(), overs = int(s.config.overs), scout = s.scout.get("enabled", false), champion = side.call(w), runnerUp = side.call(l),
		homeName = s.teams[int(result.home)].name, awayName = s.teams[int(result.away)].name,
		homeScore = "%d/%d" % [int(result.homeScore), int(result.homeWickets)], awayScore = "%d/%d" % [int(result.awayScore), int(result.awayWickets)],
		comment = result.comment, leaders = Gazette.tournament_leaders(Career.editions(), s.tournamentId),
		awards = SeasonAwards.list(s.playerStats).map(func(a):
			return {id = a.id, label = a.label, value = a.value, player = a.player.name if a.player else "", team = SeasonAwards.team_of(s, a.player.name).get("name", "") if a.player else ""})}
	Career.record_season(season)
	Career.unlock_all(Achievements.season_done(s, season, Career.data().seasons))

## recordScoutMatchResult()
static func _record_scout(s: Dictionary, result: Dictionary, fid: String, league: bool, was_index: int, n_fix: int) -> void:
	if not s.scout.get("enabled", false): return
	var real := {}
	for p in s.selectedPool:
		if not p.f1: real[p.id] = true
	var ids := {}
	var names := {}
	var ovrs := {}
	for i in s.teams.size():
		var q: Array = s.teams[i].squad.filter(func(p): return real.has(p.id) and p.overall <= 80)
		ids[i] = q.map(func(p): return p.id)
		names[i] = q.map(func(p): return p.name)
		var o := {}
		for p in q: o[p.id] = p.overall
		ovrs[i] = o
	var ftype := "league" if league else ("playoff" if fid.begins_with("playoff:") else "friendly")
	var up := ScoutMode.update_after_match(s.scout, {matchId = fid, fixtureType = ftype, winnerTeamIndex = int(result.winner),
		qualifyingPlayerIdsByTeam = ids, qualifyingPlayerNamesByTeam = names, qualifyingPlayerOverallsByTeam = ovrs,
		comebackBoostTeamIndices = am(s).get("scoutBoostTeamIndices", [])})
	if fid == "playoff:final" or (s.teams.size() == 2 and league and was_index + 1 >= n_fix):
		up.finalTeams = s.teams.map(func(t): return {id = t.id, name = t.name, participant = t.participant, abbreviation = t.abbreviation, color = t.color})
		up.finalResult = {winner = result.winner, home = result.home, away = result.away, homeScore = result.homeScore,
			homeWickets = result.homeWickets, awayScore = result.awayScore, awayWickets = result.awayWickets, comment = result.comment}
		up = ScoutMode.finalize_tournament(up)
	s.scout = up

# ------------------------------------------------------------------ lineup helpers
static func is_spinner(p: Dictionary) -> bool:
	return CricketRules.is_spin_style(String(p.get("bowlingStyle", p.get("bowl", ""))))

static func is_bowling_option(p: Dictionary) -> bool:
	return p.bowling >= 55 and (p.role == "Bowler" or p.bowling >= 68)

static func eligible_keeper(p: Dictionary) -> bool:
	return p.get("wicketkeeping", 0) >= 55 or p.role == "Wicketkeeper"

static func ai_score(p: Dictionary) -> float:
	return p.overall * 0.34 + p.batting * 0.18 + p.bowling * 0.2 + p.fielding * 0.08 + p.get("wicketkeeping", 0) * 0.04 + p.get("form", 0) * 0.16

static func suggested_xi(squad: Array) -> Array:
	var ranked_p := squad.duplicate()
	ranked_p.sort_custom(func(a, b): return ai_score(a) > ai_score(b))
	var sel := []
	var add_best := func(pred: Callable):
		for p in ranked_p:
			if not sel.has(p) and pred.call(p):
				sel.append(p)
				return
	add_best.call(func(p): return p.get("wicketkeeping", 0) >= 65 or p.role == "Wicketkeeper")
	add_best.call(func(p): return is_bowling_option(p) and is_spinner(p))
	add_best.call(func(p): return is_bowling_option(p) and not is_spinner(p))
	for p in ranked_p:
		if sel.size() < 11 and not sel.has(p): sel.append(p)
	return sel.slice(0, 11).map(func(p): return p.name)

static func batting_order(squad: Array, style: String) -> Array:
	var score := func(p: Dictionary) -> float:
		if style == "aggressive":
			return p.get("power", p.batting) * 0.43 + p.batting * 0.3 + p.get("pressureHandling", p.overall) * 0.15 + p.overall * 0.12
		return p.get("technique", p.batting) * 0.28 + p.get("timing", p.batting) * 0.22 + p.batting * 0.3 + p.get("pressureHandling", p.overall) * 0.2
	var l := squad.duplicate()
	l.sort_custom(func(a, b): return score.call(a) > score.call(b))
	return l.map(func(p): return p.name)

static func bowling_order(squad: Array) -> Array:
	var l := squad.filter(is_bowling_option)
	l.sort_custom(func(a, b): return a.bowling > b.bowling)
	return l.map(func(p): return p.name)

static func default_keeper(xi: Array):
	var l := xi.filter(eligible_keeper)
	l.sort_custom(func(a, b): return a.get("wicketkeeping", 0) > b.get("wicketkeeping", 0))
	return l[0].name if l.size() else null

const TACTICS := ["AI RECOMMENDED", "PACE ATTACK", "SPIN ATTACK", "BALANCED", "DEFENSIVE", "AGGRESSIVE"]

## Reorders `options` (names) by a bowling tactic preset.
static func tactic_plan(options: Array, xi: Array, tactic: String) -> Array:
	var find := func(n: String) -> Dictionary:
		for p in xi:
			if p.name == n: return p
		return {}
	var score := func(p: Dictionary) -> float:
		match tactic:
			"PACE ATTACK": return (0.0 if is_spinner(p) else 100.0) + p.bowling
			"SPIN ATTACK": return (100.0 if is_spinner(p) else 0.0) + p.bowling
			"DEFENSIVE": return p.fielding * 0.4 + p.bowling * 0.6
			"AGGRESSIVE": return p.bowling * 0.7 + p.get("power", p.batting) * 0.3
		return p.bowling
	var l := options.duplicate()
	l.sort_custom(func(a, b): return score.call(find.call(a)) > score.call(find.call(b)))
	return l

## Players taking the field for this match (whole squad when 11 or fewer).
static func xi_size(team: Dictionary) -> int:
	return mini(11, team.squad.size())

static func needs_xi_step(s: Dictionary) -> bool:
	var m := am(s)
	return s.teams[int(m.home)].squad.size() > 11 or s.teams[int(m.away)].squad.size() > 11

static func has_impact_step(s: Dictionary) -> bool:
	if int(s.config.squadSize) != 15: return false
	var m := am(s)
	return m.is_empty() or has_reserves(s.teams[int(m.home)]) or has_reserves(s.teams[int(m.away)])

## Only a squad bigger than the XI has someone to name as impact player.
static func has_reserves(team: Dictionary) -> bool:
	return team.squad.size() > xi_size(team)

# ------------------------------------------------------------------ field
const FIELD_BASE := [
	["WICKETKEEPER", 50, 18], ["SLIP", 59, 22], ["THIRD MAN", 27, 29], ["POINT", 24, 48], ["COVER", 37, 57], ["MID-OFF", 63, 57],
	["MID-ON", 76, 48], ["SQUARE LEG", 73, 29], ["FINE LEG", 63, 18], ["LONG-ON", 68, 78], ["BOWLER", 32, 78]]
const FIELD_PRESETS := {
	"Attacking": [[50, 18], [56, 22], [29, 30], [23, 45], [35, 53], [64, 53], [76, 43], [73, 28], [62, 19], [66, 77], [50, 78]],
	"Balanced": [[50, 18], [59, 22], [27, 29], [24, 48], [37, 57], [63, 57], [76, 48], [73, 29], [63, 18], [68, 78], [32, 78]],
	"Defensive": [[50, 18], [58, 22], [20, 29], [22, 49], [37, 58], [63, 58], [78, 49], [78, 30], [67, 20], [72, 79], [50, 78]],
}
const MAX_OUTSIDE := 2

static func outside_circle(x: float, y: float) -> bool:
	return Vector2((x - 50) / 41.0, (y - 50) / 40.0).length() > 1.0

static func outside_count(positions: Array) -> int:
	return positions.filter(func(p): return outside_circle(p.x, p.y)).size()

## Field positions for the bowling team's XI from a preset. The keeper
## takes the wicketkeeper spot (the original handed out spots by list order,
## so a keeper listed fifth stood at cover).
static func field_positions(roster: Array, keeper, preset: String) -> Array:
	var sel_keeper = keeper if keeper != null and roster.any(func(p): return p.name == keeper) else (roster[0].name if roster.size() else null)
	var ordered := roster.filter(func(p): return p.name == sel_keeper) + roster.filter(func(p): return p.name != sel_keeper)
	var out := []
	var pre: Array = FIELD_PRESETS[preset]
	for i in ordered.size():
		var p: Dictionary = ordered[i]
		var xy: Array = pre[i] if i < pre.size() else ([FIELD_BASE[i][1], FIELD_BASE[i][2]] if i < FIELD_BASE.size() else [50, 50])
		out.append({player = p.name, x = xy[0], y = xy[1],
			role = "keeper" if p.name == sel_keeper else ("bowler" if i == ordered.size() - 1 else "fielder")})
	return out
