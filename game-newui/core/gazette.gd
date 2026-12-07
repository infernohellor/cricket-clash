class_name Gazette
extends RefCounted
## Port of the original lib/cricket-gazette.ts: turns a finished match into a
## newspaper edition (headline, report, spotlight, leaders, standings).
##
## Corrections to the original (every sentence must be true):
##  * "Low total" needs fewer than 5 runs an over. The original used a flat
##    100 runs, so every 5-over match got the low-total headline.
##  * Low-total lines about "the first innings" / "the chase" are only used
##    when the low score really was the first innings.
##  * "Ten wickets down" is only printed when ten wickets fell.
##  * Wicket margins for "huge" and "close" scale with the squad size.
##  * A tight-spell line quotes the runs conceded (it printed the bowler's
##    own batting score).
##  * A tight spell needs a full quota (a fifth of the overs); the original
##    asked for a quarter, which the bowling limit never allows.
##  * Margins carry their unit ("35 runs"), and "win by 1 run" is understood.

static func overs_text(balls: int) -> String:
	return "%d.%d" % [balls / 6, balls % 6]

static func fow_over(ball: int) -> String:
	var b := maxi(0, ball - 1)
	return "%d.%d" % [b / 6, b % 6 + 1]

static func championship_headline(team_name: String) -> String:
	return GazetteData.CHAMPIONSHIP.get(team_name, "%s CLAIM THE CHAMPIONSHIP" % team_name.to_upper())

## FNV-1a, 32 bit (Math.imul in the original).
static func hash32(value: String) -> int:
	var h := 2166136261
	for i in value.length():
		h = ((h ^ value.unicode_at(i)) * 16777619) & 0xFFFFFFFF
	return h

static func _select_unused(ids: Array, used: Dictionary, seed_text: String) -> String:
	if ids.is_empty(): return ""
	var start := hash32(seed_text) % ids.size()
	for o in ids.size():
		var id: String = ids[(start + o) % ids.size()]
		if not used.has(id): return id
	return ""

static func fill(template: String, values: Dictionary) -> String:
	var out := template
	if values.has("margin") and out.contains("{margin} victory"):
		# "a commanding 10-wicket victory"
		out = out.replace("{margin} victory", String(values.margin).trim_suffix("s").replace(" ", "-") + " victory")
	for k in values: out = out.replace("{%s}" % k, str(values[k]))
	# a headline set in capitals keeps its capitals
	var plain := RegEx.create_from_string("\\{\\w+\\}").sub(template, "", true)
	return out.to_upper() if plain.length() > 12 and plain == plain.to_upper() else out

## First best element under `better(a, b)` (same as a stable sort + [0]).
static func _best(list: Array, better: Callable):
	var b = null
	for x in list:
		if b == null or better.call(x, b): b = x
	return b

static func _name_lt(a: String, b: String) -> bool:
	return a.nocasecmp_to(b) < 0

static func _team(teams: Array, index: int) -> Dictionary:
	for t in teams:
		if int(t.index) == index: return t
	return {}

static func _wicket_limit(inn: Dictionary) -> int:
	return mini(10, maxi(1, inn.battingStats.size() - 1))

static func all_out(inn: Dictionary) -> bool:
	return int(inn.wickets) >= _wicket_limit(inn)

static func _margin_from(comment: String, what: String) -> int:
	var re := RegEx.create_from_string("(?i)win by (\\d+) %ss?" % what)
	var m := re.search(comment)
	return int(m.get_string(1)) if m else 0

static func _batted(inn: Dictionary) -> Array:
	return inn.battingStats.filter(func(c): return int(c.balls) > 0 or c.out)

static func _bowlers(inn: Dictionary) -> Array:
	var out := []
	for n in inn.bowlingStats:
		var f: Dictionary = inn.bowlingStats[n]
		if int(f.balls) > 0: out.append({name = n, runs = int(f.runs), wickets = int(f.wickets), balls = int(f.balls), teamIndex = int(inn.bowlingTeamIndex)})
	return out

# ------------------------------------------------------------------ the story of the match
static func event_type(result: Dictionary, overs: int, teams: Array) -> Dictionary:
	var first: Dictionary = result.innings[0]
	var second: Dictionary = result.innings[1]
	var w_index := int(result.winner)
	var win_inn: Dictionary = first if int(first.battingTeamIndex) == w_index else second
	var lose_inn: Dictionary = second if int(first.battingTeamIndex) == w_index else first
	var l_index := int(win_inn.bowlingTeamIndex) if int(win_inn.battingTeamIndex) == w_index else int(win_inn.battingTeamIndex)
	var winner := _team(teams, w_index)
	var loser := _team(teams, l_index)
	var run_margin := _margin_from(result.comment, "run")
	var wkt_margin := _margin_from(result.comment, "wicket")
	var limit := _wicket_limit(second)
	var chased: bool = int(second.battingTeamIndex) == w_index
	var last = second.deliveries[-1] if second.deliveries.size() else null
	var total := overs * 6
	var at_final_ball: bool = int(second.legalBalls) == total and last != null and last.legal and int(last.legalBalls) == total \
		and (chased or (run_margin > 0 and run_margin <= 3) or (all_out(second) and last.get("dismissal") != null))
	var at_final_over: bool = chased and int(second.legalBalls) > maxi(0, total - 6)
	var margin := ""
	if run_margin: margin = "%d run%s" % [run_margin, "" if run_margin == 1 else "s"]
	elif wkt_margin: margin = "%d wicket%s" % [wkt_margin, "" if wkt_margin == 1 else "s"]
	var choices := []
	var add := func(type: String, team: Dictionary, score: int, wickets: int, priority: int, player := "", extra := {}):
		choices.append({type = type, team = team, priority = priority, extra = extra, values = {team = team.name, winner = winner.name, loser = loser.name,
			score = score, wickets = wickets, margin = margin, target = int(result.target), player = player}})
	add.call("result", winner, int(win_inn.score), int(win_inn.wickets), 1)
	var five = null
	for inn in result.innings:
		for b in _bowlers(inn):
			if five == null and b.wickets >= 5: five = b
	if five != null: add.call("five-wicket-haul", _team(teams, five.teamIndex), five.runs, five.wickets, 140, five.name)
	var cards := []
	for inn in result.innings:
		for c in _batted(inn): cards.append({name = c.name, runs = int(c.runs), teamIndex = int(inn.battingTeamIndex)})
	var top = _best(cards, func(a, b): return a.runs > b.runs or (a.runs == b.runs and _name_lt(a.name, b.name)))
	if top != null and top.runs >= 100: add.call("century", _team(teams, top.teamIndex), top.runs, 0, 132, top.name)
	var lower := func(a, b): return int(a.score) < int(b.score) or (int(a.score) == int(b.score) and int(a.battingTeamIndex) < int(b.battingTeamIndex))
	var u75 = _best(result.innings.filter(func(i): return int(i.score) < 75 and all_out(i)), lower)
	var u100 = _best(result.innings.filter(func(i): return int(i.score) < 100 and all_out(i)), lower)
	if u75 != null and overs >= 20: add.call("under-75-all-out", _team(teams, int(u75.battingTeamIndex)), int(u75.score), int(u75.wickets), 138)
	elif u100 != null and overs >= 20: add.call("under-100-all-out", _team(teams, int(u100.battingTeamIndex)), int(u100.score), int(u100.wickets), 126)
	if at_final_ball: add.call("final-ball", winner, int(win_inn.score), int(win_inn.wickets), 136)
	if int(lose_inn.score) >= 200: add.call("lost-200-plus", loser, int(lose_inn.score), int(lose_inn.wickets), 130)
	var big := maxi(int(first.score), int(second.score))
	var big_team := _team(teams, int(first.battingTeamIndex) if int(first.score) >= int(second.score) else int(first.bowlingTeamIndex))
	if big >= 250: add.call("total-250-plus", big_team, big, 0, 124)
	if chased and int(result.target) >= 200: add.call("successful-200-chase", winner, int(win_inn.score), int(win_inn.wickets), 135)
	if at_final_over and not at_final_ball: add.call("final-over", winner, int(win_inn.score), int(win_inn.wickets), 116)
	if big >= 200: add.call("total-200-plus", big_team, big, 0, 112)
	for inn in result.innings:
		var early := 0
		for d in inn.deliveries:
			if int(d.legalBalls) <= overs * 3: early = int(d.teamScore)
		var late: int = inn.wicketsLog.filter(func(w): return int(w.ball) >= overs * 4).size()
		if int(inn.wickets) >= 4 and early >= 30 and late >= 3:
			add.call("collapse", _team(teams, int(inn.battingTeamIndex)), int(inn.score), int(inn.wickets), 106)
			break
	var huge_runs := 75 if overs >= 20 else (35 if overs >= 10 else 20)
	if run_margin >= huge_runs or wkt_margin >= maxi(2, ceili(limit * 0.7)): add.call("huge-win", winner, int(win_inn.score), int(win_inn.wickets), 105)
	var close: bool = (at_final_over or (wkt_margin > 0 and wkt_margin <= maxi(1, roundi(limit * 0.3)))) if chased else (run_margin > 0 and run_margin <= 3)
	if close and not at_final_ball: add.call("close-finish", winner, int(win_inn.score), int(win_inn.wickets), 108)
	for p in result.playerStats:
		var pt := _team_of(teams, p.name)
		if not pt.is_empty() and int(pt.index) == l_index and (int(p.runs) >= 100 or int(p.wickets) >= 5):
			add.call("exceptional-opposition", winner, int(lose_inn.score), int(lose_inn.wickets), 145, p.name)
			break
	var low = _best(result.innings.filter(func(i): return int(i.score) < mini(100, overs * 5)), lower)
	if low != null: add.call("low-total", _team(teams, int(low.battingTeamIndex)), int(low.score), int(low.wickets), 84, "", {chase = low == second})
	return _best(choices, func(a, b): return a.priority > b.priority or (a.priority == b.priority and a.type < b.type))

static func _team_of(teams: Array, player: String) -> Dictionary:
	for t in teams:
		if t.players.has(player): return t
	return {}

## Headline ids that are true for this event.
static func _headline_ids(ev: Dictionary) -> Array:
	var out := []
	for i in GazetteData.EVENT_LINES[ev.type].size():
		if ev.type == "low-total" and ev.extra.get("chase", false) and i != 2: continue
		if ev.type == "under-100-all-out" and i == 2 and int(ev.values.wickets) < 10: continue
		out.append("%s:%d" % [ev.type, i])
	return out

# ------------------------------------------------------------------ players
static func _categories(p: Dictionary, out: bool, match_overs: int) -> Array:
	var l := []
	var runs := int(p.runs)
	var wk := int(p.wickets)
	if runs == 0 and (int(p.balls) > 0 or out): l.append(["duck", 20.0])
	elif runs > 0 and runs <= 9: l.append(["lowScore", 24.0 + runs])
	elif runs >= 30 and runs <= 49: l.append(["useful", runs + 5.0])
	elif runs >= 50 and runs < 100: l.append(["halfCentury", runs + 15.0])
	elif runs >= 100: l.append(["century", runs + 30.0])
	if wk == 3: l.append(["threeWickets", 73.0])
	if wk == 4: l.append(["fourWickets", 92.0])
	if wk >= 5: l.append(["fiveWickets", 115.0 + wk])
	var min_balls := maxi(12, ceili(match_overs * 0.2 * 6))
	var eco: float = float(p.conceded) / float(p.overs) if float(p.overs) > 0 else INF
	if roundi(float(p.overs) * 6) >= min_balls and eco <= 4: l.append(["economy", 42.0 - eco])
	return l

static func _player_headlines(input: Dictionary, players: Array) -> Dictionary:
	var used := {}
	for id in input.usedPlayerHeadlineIds: used[id] = true
	var used_players := {}
	var cands := []
	for p in players:
		if not GazetteData.FEATURED.has(p.name) or used_players.has(p.name): continue
		var out := false
		for inn in input.matchResult.innings:
			for c in inn.battingStats:
				if c.name == p.name and c.out: out = true
		var best = _best(_categories(p, out, int(input.oversPerInnings)), func(a, b): return a[1] > b[1])
		if best != null: cands.append({player = p, category = best[0], weight = best[1]})
	cands.sort_custom(func(a, b): return a.weight > b.weight or (a.weight == b.weight and _name_lt(a.player.name, b.player.name)))
	var heads := []
	for c in cands.slice(0, 3):
		var p: Dictionary = c.player
		var id_base := "%s:%s" % [GazetteData.FEATURED[p.name].slug, c.category]
		var id: String = "%s:fallback:%s" % [id_base, input.matchId] if used.has(id_base) else id_base
		var p_overs := overs_text(roundi(float(p.overs) * 6))
		var price := int(input.get("auctionPriceByPlayer", {}).get(p.name, 0))
		var stat := "%d from %d" % [int(p.runs), int(p.balls)]
		if c.category == "duck": stat = "0 runs"
		elif c.category in ["threeWickets", "fourWickets", "fiveWickets"]: stat = "%d/%d" % [int(p.wickets), int(p.conceded)]
		elif c.category == "economy": stat = "%d runs from %s overs" % [int(p.conceded), p_overs]
		var tag := "Edition %02d" % int(input.editionNumber)
		var neutral := [
			"%s posted %s; the scorecard carries the complete account. %s." % [p.name, stat, tag],
			"Numbers first: %s, %s. The rest stays in the figures. %s." % [p.name, stat, tag],
			"The official line for %s: %s, without editorial inflation. %s." % [p.name, stat, tag],
			"%s filed %s; the record needs no second draft. %s." % [p.name, stat, tag]]
		var tpl: String
		if used.has(id_base): tpl = neutral[hash32("%s:%s" % [id_base, input.matchId]) % neutral.size()]
		elif c.category == "duck" and price >= 150:
			tpl = "The bidding room paid %s; %s made 0. Today’s joke is on the invoice, not the batter." % [CricketRules.format_currency(price), p.name]
		else: tpl = GazetteData.PLAYER_LINES[p.name][c.category]
		var text := fill(tpl, {player = p.name, runs = int(p.conceded) if c.category == "economy" else int(p.runs), balls = int(p.balls),
			wickets = int(p.wickets), overs = p_overs, score = int(p.conceded), statistic = stat})
		used[id] = true
		used_players[p.name] = true
		heads.append({id = id, playerName = p.name, teamName = p.teamName, category = GazetteData.PLAYER_LABELS[c.category], text = text})
	for inn in input.matchResult.innings:
		var done := false
		for w in inn.wicketsLog:
			if w.dismissal == "run out": continue       # not the bowler's wicket
			if GazetteData.FEATURED.has(w.batter) and GazetteData.FEATURED.has(w.bowler) and not used_players.has(w.batter) and not used_players.has(w.bowler):
				var mid := "matchup:%s:%s:%s" % [w.bowler, w.batter, input.matchId]
				heads.append({id = mid, playerName = w.batter, teamName = _team(input.teams, int(inn.battingTeamIndex)).get("name", ""), category = "SCORECARD-VERIFIED MATCHUP",
					text = "The scorecard keeps the receipt: %s dismissed %s (%s) at %s." % [w.bowler, w.batter, w.dismissal, fow_over(int(w.ball))]})
				used[mid] = true
				done = true
				break
		if done: break
	return {headlines = heads, usedIds = used.keys()}

# ------------------------------------------------------------------ leaders
static func leaders(editions: Array) -> Dictionary:
	var totals := {}
	var bowling := []
	for e in editions:
		for st in e.playerMatchStats:
			var key := "%s|%s" % [st.teamName, st.name]
			if not totals.has(key): totals[key] = {name = st.name, teamName = st.teamName, runs = 0, wickets = 0, sixes = 0}
			totals[key].runs += int(st.runs)
			totals[key].wickets += int(st.wickets)
			totals[key].sixes += int(st.sixes)
		for inn in e.matchResult.innings:
			var tn: String = _team(e.teams, int(inn.bowlingTeamIndex)).get("name", "")
			for b in _bowlers(inn):
				bowling.append({name = b.name, teamName = tn, wickets = b.wickets, runs = b.runs, balls = b.balls, statistic = "%d/%d" % [b.wickets, b.runs]})
	var players := totals.values()
	var sorted := func(key: String, second := "") -> Array:
		var l := players.duplicate()
		l.sort_custom(func(a, b):
			if a[key] != b[key]: return a[key] > b[key]
			if second != "" and a[second] != b[second]: return a[second] > b[second]
			if a.name != b.name: return _name_lt(a.name, b.name)
			return _name_lt(a.teamName, b.teamName))
		return l
	var by_runs: Array = sorted.call("runs")
	var by_w: Array = sorted.call("wickets")
	var by_6: Array = sorted.call("sixes", "runs")
	var unit := {runs = "run", wickets = "wkt", sixes = "six"}
	var text := func(key: String, v: int) -> String:
		return "%d %s" % [v, unit[key] if v == 1 else (unit[key] + ("es" if key == "sixes" else "s"))]
	var lead := func(items: Array, key: String) -> Array:
		var v: int = items[0][key] if items.size() else 0
		if v <= 0: return []
		return items.filter(func(i): return i[key] == v).map(func(i): return {name = i.name, teamName = i.teamName, statistic = text.call(key, v), value = v})
	var tops := func(items: Array, key: String) -> Array:
		return items.filter(func(i): return i[key] > 0).slice(0, 5).map(func(i): return {name = i.name, teamName = i.teamName, statistic = text.call(key, i[key]), value = i[key]})
	var best = _best(bowling, func(a, b):
		if a.wickets != b.wickets: return a.wickets > b.wickets
		if a.runs != b.runs: return a.runs < b.runs
		if a.balls != b.balls: return a.balls < b.balls
		return _name_lt(a.name, b.name))
	return {orangeCap = lead.call(by_runs, "runs"), purpleCap = lead.call(by_w, "wickets"), mostSixes = lead.call(by_6, "sixes"),
		bestBowling = best, topRunScorers = tops.call(by_runs, "runs"), topWicketTakers = tops.call(by_w, "wickets")}

static func tournament_leaders(editions: Array, tournament_id: String) -> Dictionary:
	return leaders(editions.filter(func(e): return e.tournamentId == tournament_id))

# ------------------------------------------------------------------ report
static func _top_bat(inn: Dictionary):
	return _best(_batted(inn), func(a, b):
		if int(a.runs) != int(b.runs): return int(a.runs) > int(b.runs)
		if int(a.balls) != int(b.balls): return int(a.balls) < int(b.balls)
		return _name_lt(a.name, b.name))

static func _top_bowl(inn: Dictionary):
	return _best(_bowlers(inn), func(a, b):
		if a.wickets != b.wickets: return a.wickets > b.wickets
		if a.runs != b.runs: return a.runs < b.runs
		return _name_lt(a.name, b.name))

static func _n(count: int, one: String, many := "") -> String:
	return "%d %s" % [count, one if count == 1 else (many if many != "" else one + "s")]

static func bat_figures(c: Dictionary) -> String:
	return "%d off %d (%s, %s)" % [int(c.runs), int(c.balls), _n(int(c.fours), "four"), _n(int(c.sixes), "six", "sixes")]

static func _report(inn: Dictionary, team: String, opp: String, result: Dictionary, number: int) -> String:
	var bat = _top_bat(inn)
	var bowl = _top_bowl(inn)
	var ov := overs_text(int(inn.legalBalls))
	var eb: Dictionary = inn.extrasBreakdown
	var parts := []
	var word := hash32("%s:%d:%d" % [team, number, int(result.target)]) % 3
	var sc := "%d/%d" % [int(inn.score), int(inn.wickets)]
	if number == 1:
		parts.append(["%s set %s in %s overs." % [team, sc, ov], "The first innings closed with %s at %s after %s overs." % [team, sc, ov], "%s%s innings finished on %s from %s overs." % [team, "'" if team.ends_with("s") else "'s", sc, ov]][word])
	else:
		var tg := int(result.target)
		parts.append(["%s replied with %s in %s overs against a target of %d." % [team, sc, ov, tg], "In the chase, %s finished at %s after %s overs; the target was %d." % [team, sc, ov, tg], "%s needed %d and posted %s in %s overs." % [team, tg, sc, ov]][word])
	parts.append("%s led the batting with %s." % [bat.name, bat_figures(bat)] if bat != null else "No batter recorded a completed delivery in the scorecard.")
	if bowl != null: parts.append("%s %d/%d from %s overs for %s." % [bowl.name, bowl.wickets, bowl.runs, overs_text(bowl.balls), opp])
	parts.append("Extras: %d (%s, %s, %s, %s)." % [int(inn.extras), _n(int(eb.wides), "wide"), _n(int(eb.noBalls), "no-ball"), _n(int(eb.byes), "bye"), _n(int(eb.legByes), "leg-bye")])
	return " ".join(parts)

static func _turning_point(input: Dictionary) -> String:
	var r: Dictionary = input.matchResult
	var chase: Dictionary = r.innings[1]
	if int(chase.battingTeamIndex) == int(r.winner) and chase.deliveries.size():
		var last: Dictionary = chase.deliveries[-1]
		return "The chase was completed on %s at %s, with the score reaching %d." % [String(last.outcome).to_lower().replace(" · ", ", "), fow_over(int(last.legalBalls) if last.legal else maxi(1, int(last.legalBalls) + 1)), int(last.teamScore)]
	# a defended total turns on the last wicket of the chase (the original
	# could pick the first wicket of the longer innings)
	for inn in [r.innings[1], r.innings[0]]:
		if inn.wicketsLog.size():
			var w: Dictionary = inn.wicketsLog[-1]
			var at := int(w.teamScore) if w.get("teamScore") != null else int(w.runs)
			if w.dismissal == "run out": return "The last recorded wicket was %s, run out at %d (%s)." % [w.batter, at, fow_over(int(w.ball))]
			return "The last recorded wicket was %s, dismissed by %s at %d (%s)." % [w.batter, w.bowler, at, fow_over(int(w.ball))]
	return "No single delivery is identified as decisive in the recorded events; the final scoreline is the clearest account of the result."

# ------------------------------------------------------------------ edition
## input: tournamentId, tournamentName, matchId, editionNumber, playedAt,
## oversPerInnings, matchResult, teams [{index,name,abbreviation,color,players}],
## standings, previousEditions, usedPlayerHeadlineIds, usedHeadlineIds,
## auctionPriceByPlayer, upcomingFixture, tournamentProgress, isTournamentFinal
static func create_edition(input: Dictionary) -> Dictionary:
	var r: Dictionary = input.matchResult
	var first: Dictionary = r.innings[0]
	var second: Dictionary = r.innings[1]
	var winner := _team(input.teams, int(r.winner))
	var t1 := _team(input.teams, int(first.battingTeamIndex))
	var t2 := _team(input.teams, int(second.battingTeamIndex))
	var ev := event_type(r, int(input.oversPerInnings), input.teams)
	var values: Dictionary = ev.values
	var used := {}
	for id in input.usedHeadlineIds: used[id] = true
	var id := _select_unused(_headline_ids(ev), used, "%s:event:%s" % [input.matchId, ev.type])
	var headline := ""
	if id != "": headline = fill(GazetteData.EVENT_LINES[ev.type][int(id.get_slice(":", 1))], values)
	else:
		id = "fallback:%s:%s" % [ev.type, input.matchId]
		headline = "%s finish at %d/%d; the scorecard keeps the final word in Edition %02d." % [values.team, int(values.score), int(values.wickets), int(input.editionNumber)]
	used[id] = true
	var fr: String = GazetteData.TEAM_TO_FRANCHISE.get(values.team, "")
	var joke := ""
	if fr != "" and GazetteData.EVENT_FITS.get(fr, []).has(ev.type):
		var ids := range(GazetteData.HUMOUR[fr].size()).map(func(i): return "franchise:%s:%d" % [fr, i])
		var jid := _select_unused(ids, used, "%s:franchise:%s" % [input.matchId, fr])
		if jid != "":
			joke = GazetteData.HUMOUR[fr][int(jid.get_slice(":", 2))]
			used[jid] = true
	var players := []
	for st in r.playerStats:
		var t := _team_of(input.teams, st.name)
		if t.is_empty(): continue
		var x: Dictionary = st.duplicate()
		x.teamName = t.name
		players.append(x)
	var ph := _player_headlines(input, players)
	if ev.type in ["century", "five-wicket-haul"]:
		for h in ph.headlines:
			if h.category in ["CENTURY", "FIVE-WICKET HAUL"]:
				headline = h.text
				break
	var sub := [r.comment, "%s %d/%d; %s %d/%d" % [t1.name, int(first.score), int(first.wickets), t2.name, int(second.score), int(second.wickets)]]
	if joke != "": sub.append(joke)
	var same: Array = input.previousEditions.filter(func(e): return e.tournamentId == input.tournamentId and e.matchId != input.matchId)
	same.append({tournamentId = input.tournamentId, teams = input.teams, playerMatchStats = players, matchResult = r})
	var potm = null
	for st in players:
		if st.playerOfMatch: potm = {name = st.name, teamName = st.teamName, runs = int(st.runs), balls = int(st.balls), wickets = int(st.wickets), conceded = int(st.conceded), catches = int(st.catches)}
	var bats := []
	var bowls := []
	for inn in [first, second]:
		for c in _batted(inn): bats.append({card = c, team = _team(input.teams, int(inn.battingTeamIndex))})
		for b in _bowlers(inn): bowls.append({b = b, team = _team(input.teams, int(inn.bowlingTeamIndex))})
	# fewer balls wins a tie, as in the report (the original's spotlight
	# preferred the slower innings)
	var bb = _best(bats, func(a, b):
		if int(a.card.runs) != int(b.card.runs): return int(a.card.runs) > int(b.card.runs)
		if int(a.card.balls) != int(b.card.balls): return int(a.card.balls) < int(b.card.balls)
		return _name_lt(a.card.name, b.card.name))
	var bw = _best(bowls, func(a, b):
		if a.b.wickets != b.b.wickets: return a.b.wickets > b.b.wickets
		if a.b.runs != b.b.runs: return a.b.runs < b.b.runs
		return _name_lt(a.b.name, b.b.name))
	var turning := _turning_point(input)
	var is_final: bool = input.get("isTournamentFinal", false)
	var edition := {
		id = "%s:%s" % [input.tournamentId, input.matchId], tournamentId = input.tournamentId, tournamentName = input.tournamentName,
		matchId = input.matchId, editionNumber = int(input.editionNumber), playedAt = input.playedAt, oversPerInnings = int(input.oversPerInnings),
		teams = input.teams, matchResult = _slim_result(r), playerMatchStats = players,
		headline = headline, subheadline = ". ".join(sub.map(func(x): return String(x).trim_suffix("."))) + ".",
		category = GazetteData.CATEGORY_LABELS[ev.type], eventType = ev.type,
		report = {firstInnings = _report(first, t1.name, t2.name, r, 1), secondInnings = _report(second, t2.name, t1.name, r, 2),
			turningPoint = turning, result = "%s won. %s" % [winner.name, r.comment]},
		spotlight = {playerOfMatch = potm,
			bestBatting = {name = bb.card.name, teamName = bb.team.name, statistic = bat_figures(bb.card)} if bb != null else null,
			bestBowling = {name = bw.b.name, teamName = bw.team.name, statistic = "%d/%d (%s overs)" % [bw.b.wickets, bw.b.runs, overs_text(bw.b.balls)]} if bw != null else null,
			turningPoint = turning},
		playerHeadlines = ph.headlines, leaders = leaders(same), standings = input.standings,
		upcomingFixture = input.upcomingFixture, tournamentProgress = input.tournamentProgress, isTournamentFinal = is_final,
		champion = {name = winner.name, abbreviation = winner.abbreviation, color = winner.get("color", "#f3b941")} if is_final else null,
		championshipHeadline = championship_headline(winner.name) if is_final else null}
	return {edition = edition,
		playerHeadlineIds = ph.usedIds.filter(func(i): return not input.usedPlayerHeadlineIds.has(i)),
		headlineIds = used.keys().filter(func(i): return not input.usedHeadlineIds.has(i))}

## The saved copy of a match: everything the paper prints, without the
## ball-by-ball log (kept small because every edition is archived).
static func _slim_result(r: Dictionary) -> Dictionary:
	var inns: Array = r.innings.map(func(i):
		var x: Dictionary = i.duplicate(true)
		x.erase("deliveries")
		return x)
	return {winner = int(r.winner), home = int(r.home), away = int(r.away), target = int(r.target), comment = r.comment, extras = int(r.extras),
		homeScore = int(r.homeScore), homeWickets = int(r.homeWickets), awayScore = int(r.awayScore), awayWickets = int(r.awayWickets), innings = inns}

static func is_unique(editions: Array, tournament_id: String, match_id: String) -> bool:
	return not editions.any(func(e): return e.tournamentId == tournament_id and e.matchId == match_id)

# ------------------------------------------------------------------ scorecards
static func dismissal_text(inn: Dictionary, card: Dictionary) -> String:
	for w in inn.wicketsLog:
		if w.batter != card.name: continue
		var f = w.get("fielder")
		match String(w.dismissal):
			"caught": return "c & b %s" % w.bowler if f == w.bowler else ("c %s b %s" % [f, w.bowler] if f else "c b %s" % w.bowler)
			"run out": return "run out (%s)" % f if f else "run out"
			"stumped": return "st %s b %s" % [f, w.bowler] if f else "st b %s" % w.bowler
			"lbw": return "lbw b %s" % w.bowler
			"bowled": return "b %s" % w.bowler
			"hit wicket": return "hit wicket b %s" % w.bowler
		return "%s b %s" % [w.dismissal, w.bowler]
	if card.out: return "out"
	return "not out" if int(card.balls) > 0 else "did not bat"
