extends Node
## Automated tests. Run:
##   Godot_v4.7.2-stable_win64_console.exe --path game -- --autotest [--only=rules,scout,match,save,ui] [--out=DIR]
## Writes results.txt (+ screenshots for ui) into DIR.

var out_dir := "user://autotest"
var only: Array = []
var lines: Array[String] = []
var passed := 0
var failed := 0
var section := ""

func _ready() -> void:
	# FIRST: never touch the player's saves or settings.
	var prof := Settings.profile()
	SaveManager.dir = "user://autotest_saves" if prof == "" else "user://autotest_%s_saves" % prof
	Settings.path = "user://autotest_settings.cfg" if prof == "" else "user://autotest_%s_settings.cfg" % prof
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--out="): out_dir = a.substr(6)
		if a.begins_with("--only="): only = Array(a.substr(7).split(","))
	DirAccess.make_dir_recursive_absolute(out_dir)
	# Ignore real mouse/keyboard so clicks on the test window cannot change what
	# is being tested; the tests call input handlers directly.
	get_tree().root.set_disable_input(true)
	# Tests run silently (the player's own sound settings are untouched).
	AudioManager.force_mute = true
	var safety := get_tree().create_timer(600)
	safety.timeout.connect(func(): _log("TIMEOUT"); _finish())
	await _run()
	_finish()

func _want(s: String) -> bool: return only.is_empty() or only.has(s)

func _run() -> void:
	if _want("parse"): _section("parse"); _test_parse(); check(AudioServer.is_bus_mute(AudioServer.get_bus_index("Master")), "tests run muted"); check(SaveManager.path("autosave").begins_with("user://autotest_saves/") and Settings.path == "user://autotest_settings.cfg", "tests use their own saves and settings")
	if _want("rules"): _section("rules"); _test_rules()
	if _want("scout"): _section("scout"); _test_scout()
	if _want("match"): _section("match"); _test_match()
	if _want("save"): _section("save"); _test_save()
	if _want("ui"): _section("ui"); await _test_ui()
	if _want("menu"): _section("menu"); await _test_menu()
	if _want("auction"): _section("auction"); _test_auction()
	if _want("auctionui"): _section("auctionui"); await _test_auction_ui()
	if _want("matchflow"): _section("matchflow"); _test_matchflow()
	if _want("matchui"): _section("matchui"); await _test_match_ui()
	if _want("gazette"): _section("gazette"); _test_gazette()
	if _want("season"): _section("season"); _test_season()
	if _want("seasonui"): _section("seasonui"); await _test_season_ui()
	if only.has("stage3"): _section("stage3"); await _test_stage3()
	if only.has("stage4"): _section("stage4"); await _test_stage4()
	if only.has("stage6"): _section("stage6"); await _test_stage6()
	if only.has("fit"): _section("fit"); await _test_fit()
	if only.has("fit6"): _section("fit6"); await _test_fit6()
	if only.has("perf6"): _section("perf6"); await _test_perf6()
	if only.has("oldsave"): _section("oldsave"); await _test_oldsave()
	if only.has("play"): _section("play"); await _test_playthrough()
	if only.has("perf"): _section("perf"); await _test_perf()
	if only.has("perfx"): _section("perfx"); await _test_perfx()
	if only.has("net"): _section("net"); await _test_net()
	if only.has("netui"): _section("netui"); await _test_net_ui()
	if only.has("net2"): _section("net2"); await _test_net2(); await _test_net2_player()
	if only.has("net3"): _section("net3"); await _test_net3(); await _test_net3_player()
	if only.has("net4"): _section("net4"); await _test_net4()
	if only.has("mp"): _section("mp"); await _test_mp()
	if only.has("net5"): _section("net5"); await _test_net5()
	if only.has("mps"): _section("mps"); await _test_mps()
	if only.has("icon"): make_icon()

func _section(s: String) -> void:
	section = s
	_log("== " + s)

func _log(s: String) -> void:
	lines.append(s)
	print(s)

func check(cond: bool, name: String, detail = "") -> void:
	if cond: passed += 1
	else:
		failed += 1
		_log("FAIL [%s] %s %s" % [section, name, str(detail)])

func eq(a, b, name: String) -> void:
	check(a == b, name, "got %s expected %s" % [str(a), str(b)])

func _finish() -> void:
	_log("RESULT passed=%d failed=%d" % [passed, failed])
	var f := FileAccess.open(out_dir + "/results.txt", FileAccess.WRITE)
	if f: f.store_string("\n".join(lines))
	get_tree().quit(1 if failed else 0)

# ------------------------------------------------------------------ rules (ports lib/cricket-game.test.mjs + more)
func _sold(n: int, team := "Rajasthan Royals") -> Array:
	var out := []
	for i in n: out.append({playerId = "p%d" % i, winningTeam = team, finalPrice = 100, status = "SOLD"})
	return out

func _ids(n: int) -> Array:
	var out := []
	for i in n: out.append("p%d" % i)
	return out

func _reward_at(pct: float, ended := true) -> Dictionary:
	return CricketRules.calculate_smart_spending_reward(1000, pct * 10, true, true, ended)

func _test_rules() -> void:
	var R := CricketRules
	# smart spending (original test file, case by case)
	check(R.is_squad_complete(11, 11), "11/11 complete")
	check(R.has_valid_auction_transactions("Rajasthan Royals", _ids(11), _sold(11)), "11 valid sales")
	check(R.calculate_smart_spending_reward(1000, 150, true, true, true).eligible, "11/11 eligible")
	check(not R.is_squad_complete(10, 11), "10/11 incomplete")
	check(not R.calculate_smart_spending_reward(1000, -1, true, true, true).eligible, "over purse not eligible")
	eq(R.calculate_smart_spending_reward(1000, -1, true, true, true).remainingPursePercent, null, "over purse pct null")
	var tiers := [[4, 0, 0], [5, 1, 0], [9.9, 1, 0], [10, 0, 1], [20, 0, 1], [20.1, 1, 1]]
	for t in tiers:
		var r := _reward_at(t[0])
		check(r.eligible and r.chemistry == t[1] and r.tactical == t[2] and is_equal_approx(r.remainingPursePercent, t[0]), "tier %s" % t[0], r)
	check(not R.has_valid_auction_transactions("Rajasthan Royals", ["p0", "p1"], _sold(1)), "missing sale")
	check(not R.has_valid_auction_transactions("Rajasthan Royals", ["p0", "p1"], _sold(2, "Mumbai Indians")), "other team")
	check(not R.has_valid_auction_transactions("Rajasthan Royals", ["p0", "p1"], _sold(2) + [{playerId = "p0", winningTeam = "Rajasthan Royals", finalPrice = 100, status = "SOLD"}]), "double sale")
	check(not R.has_valid_auction_transactions("Rajasthan Royals", ["p0", "p1"], _sold(1) + [{playerId = "p1", winningTeam = "Rajasthan Royals", finalPrice = 0, status = "SOLD"}]), "zero price")
	check(not _reward_at(15, false).eligible, "not before auction end")
	# money
	eq(R.bid_increment_lakhs(45), 5, "inc <50"); eq(R.bid_increment_lakhs(50), 10, "inc 50")
	eq(R.bid_increment_lakhs(200), 20, "inc 200"); eq(R.bid_increment_lakhs(500), 25, "inc 500"); eq(R.bid_increment_lakhs(1000), 50, "inc 1000")
	eq(R.format_currency(75), "₹75 lakh", "fmt lakh"); eq(R.format_currency(150), "₹1.5 crore", "fmt crore")
	eq(R.format_currency(13000), "₹130 crore", "fmt purse"); eq(R.format_currency(1234567), "₹12,345.67 crore", "fmt grouping")
	eq(R.player_base_price_lakhs({name = "Virat Kohli", overall = 10}), 200, "star price")
	eq(R.player_base_price_lakhs({name = "X", overall = 80, role = "Batter", batting = 80}), 50, "tier 80")
	eq(R.player_base_price_lakhs({name = "X", overall = 90, nationalityCategory = "Overseas", role = "Batter", batting = 90}), 200, "overseas 90")
	# purse reserve
	var team := {budget = 1000, squad = [{id = "a"}, {id = "b"}]}
	eq(R.maximum_allowed_bid(team, 6, 100), 1000 - 3 * 30, "max bid keeps 30L per remaining slot")
	eq(R.maximum_allowed_bid({budget = 1000, squad = [1, 2, 3, 4, 5, 6]}, 6, 100), 0, "full squad")
	var pl := {id = "x", price = 50}
	check(R.can_team_buy(team, pl, 910, 6, 100), "can bid max"); check(not R.can_team_buy(team, pl, 911, 6, 100), "cannot exceed")
	check(not R.can_team_buy(team, pl, 40, 6, 100), "below base")
	# fixtures: each pair exactly once
	for n in range(2, 7):
		var fx := R.round_robin_fixtures(n)
		eq(fx.size(), n * (n - 1) / 2, "fixtures count %d" % n)
		var seen := {}
		for f in fx: seen["%d-%d" % [mini(f.home, f.away), maxi(f.home, f.away)]] = true
		eq(seen.size(), fx.size(), "fixtures unique %d" % n)
	# requirements
	for s in [6, 7, 8, 9, 10, 11, 15, 20, 25]: check(R.requirements_are_valid(s, R.recommended_requirements(s)), "preset %d" % s)
	# player DB
	var players := PlayerDB.all()
	eq(players.size(), 76, "76 players")
	eq(players.filter(func(p): return p.f1).size(), 12, "12 F1 stars")
	eq(players.filter(func(p): return PlayerDB.portrait(p.name) != null).size(), 38, "portraits found")
	var kohli := PlayerDB.by_name("Virat Kohli")
	eq(kohli.timing, 96, "featured rating applied"); eq(kohli.price, 200, "kohli price"); eq(kohli.overall, 96, "kohli ovr")
	eq(PlayerDB.by_name("Travis Head").nationalityCategory, "Overseas", "overseas flag")
	eq(PlayerDB.by_name("Travis Head").overall, 92, "requested overall")
	eq(PlayerDB.by_name("Jasprit Bumrah").control, 91, "control derived")
	var spin := PlayerDB.by_name("Kuldeep Yadav")
	eq(spin.pace, 35, "spinner pace 35")
	check(PlayerDB.by_name("Mohammed Siraj").battingSkill <= 55, "bowler batting capped")
	# delivery engine: probabilities normalised, sensible outcome rates
	var ctx := _ctx()
	var probs := R.calculate_delivery_probabilities(ctx)
	var total := 0.0
	for p in probs: total += p.probability
	check(is_equal_approx(total, 1.0), "probabilities sum to 1")
	var rng := RandomNumberGenerator.new(); rng.seed = 42
	var counts := {}
	for i in 20000:
		var d := R.simulate_delivery(ctx, rng.randf)
		var k: String = d.kind if d.kind != "runs" else str(d.runs)
		counts[k] = counts.get(k, 0) + 1
	var wr: float = counts.get("wicket", 0) / 20000.0
	check(wr > 0.02 and wr < 0.07, "wicket rate plausible", wr)
	var free := _ctx(); free.freeHit = true
	for i in 300:
		var d := R.simulate_delivery(free, rng.randf)
		if d.kind == "wicket": check(d.dismissal == "run out", "free hit only run out")
	eq(R.calculate_match_pressure({requiredRunRate = null, currentRunRate = 8, runsRequired = null, ballsRemaining = 30, wicketsRemaining = 10, recentWickets = 0, consecutiveDots = 0, matchStage = "group", bowlerQuality = 65}), 12, "baseline pressure")
	var tc := R.calculate_team_comparison(players.slice(0, 40))
	check(tc.overall > 40 and tc.overall < 100, "team comparison", tc)
	# auction packs
	var pack := AuctionPacks.make_balanced_pack(players, 60, 12345)
	eq(pack.size(), 60, "real pack size")
	var pack2 := AuctionPacks.make_balanced_pack(players, 60, 12345)
	eq(pack.map(func(p): return p.id), pack2.map(func(p): return p.id), "pack seed repeatable")
	var uniq := {}
	for p in pack: uniq[p.id] = true
	eq(uniq.size(), 60, "pack has no duplicates")
	eq(AuctionPacks.pack_players("f1", players).size(), 12, "f1 pack")
	eq(AuctionPacks.pack_players("keepers", players).size(), players.filter(func(p): return p.role == "Wicketkeeper").size(), "keeper pack")

func _ctx() -> Dictionary:
	return {batterSkill = 80, timing = 80, power = 80, shotSelection = 78, technique = 78, running = 70, pressureHandling = 75,
		bowlerSkill = 82, accuracy = 82, variation = 75, bowlingStyle = "pace", pitch = "flat", ballsRemaining = 60,
		wicketsRemaining = 10, currentRunRate = 8.0, requiredRunRate = null, batterEstablished = false}

# ------------------------------------------------------------------ scout
func _seq(values: Array) -> Callable:
	var i := [0]
	return func() -> float:
		var v: float = values[i[0] % values.size()]
		i[0] += 1
		return v

func _test_scout() -> void:
	var S := ScoutMode
	var teams := []
	for i in 6: teams.append({id = "t%d" % i, index = i, participantName = "P%d" % (i + 1)})
	var pool := PlayerDB.all().filter(func(p): return not p.f1)
	var rng := RandomNumberGenerator.new(); rng.seed = 3
	var a := S.assign_cards(teams, pool, "T1", rng.randf)
	eq(a.size(), 6, "six assignments")
	var counts := {}
	for x in a: counts[x.cardId] = counts.get(x.cardId, 0) + 1
	eq(counts.size(), 4, "all four cards dealt before repeats")
	check(counts.get("breakout-star", 0) <= 1, "breakout max 1 copy")
	for x in a:
		if x.cardId == "breakout-star":
			check(x.hiddenImprovement in [2, 3, 4, 5], "boost 2-5")
			check(pool.any(func(p): return p.id == x.targetPlayerId), "target from pool")
	# Two-team deck, forced: breakout to team 0, pookie to team 1
	var two := [teams[0], teams[1]]
	var target: Dictionary = pool[0]
	var st := S.create_state(true, "T2")
	st.assignments = S.assign_cards(two, [target], "T2", _seq([0.0, 0.0, 0.0, 0.0, 0.5]))
	eq(st.assignments[0].cardId, "breakout-star", "forced breakout")
	var by := {0: {id = "t0", participantName = "P1"}, 1: {id = "t1", participantName = "P2"}}
	var res := S.resolve_auction_player(st, {playerId = target.id, playerName = target.name, originalOverall = target.overall, isF1 = false, isRealAuctionPlayer = true, winnerTeamIndex = 0, winningBidLakhs = 300, transactionId = "x1", teamByIndex = by})
	eq(res.state.assignments[0].status, "SUCCESS", "breakout success")
	check(res.breakoutBoost != null and res.breakoutBoost.playerId == target.id, "breakout boost returned")
	# Pookie: covers highest eligible bid, charges the previous one
	var pk := S.create_state(true, "T3")
	pk.assignments = [{assignmentId = "a", tournamentId = "T3", cardId = "pookie-sabanth-deal", teamId = "t1", teamIndex = 1, participantName = "P2", status = "ASSIGNED", qualifyingPlayerIds = [], qualifyingPlayerNames = [], qualifyingPlayerOveralls = {}}]
	var r1 := S.resolve_auction_player(pk, {playerId = "p1", playerName = "A", originalOverall = 85, isF1 = false, isRealAuctionPlayer = true, winnerTeamIndex = 1, winningBidLakhs = 200, transactionId = "t1", teamByIndex = by})
	check(r1.purseCovered and r1.purseChargeLakhs == 0, "first sponsored signing free")
	var r2 := S.resolve_auction_player(r1.state, {playerId = "p2", playerName = "B", originalOverall = 85, isF1 = false, isRealAuctionPlayer = true, winnerTeamIndex = 1, winningBidLakhs = 500, transactionId = "t2", teamByIndex = by})
	check(r2.purseCovered and r2.purseChargeLakhs == 200, "bigger bid sponsored, previous now charged", r2.purseChargeLakhs)
	var r3 := S.resolve_auction_player(r2.state, {playerId = "p3", playerName = "C", originalOverall = 85, isF1 = false, isRealAuctionPlayer = true, winnerTeamIndex = 1, winningBidLakhs = 100, transactionId = "t3", teamByIndex = by})
	check(not r3.purseCovered and r3.purseChargeLakhs == 100, "smaller bid charged normally")
	eq(r3.state.sponsoredSignings.size(), 1, "one sponsored signing per team")
	var r4 := S.resolve_auction_player(r3.state, {playerId = "p4", playerName = "D", originalOverall = 85, isF1 = false, isRealAuctionPlayer = true, winnerTeamIndex = 1, winningBidLakhs = 2025, transactionId = "t4", teamByIndex = by})
	check(not r4.purseCovered and r4.purseChargeLakhs == 2025, "bid over ₹20 crore cap is not sponsored")
	var r5 := S.resolve_auction_player(r4.state, {playerId = "p5", playerName = "E", originalOverall = 85, isF1 = false, isRealAuctionPlayer = true, winnerTeamIndex = 1, winningBidLakhs = 2000, transactionId = "t5", teamByIndex = by})
	check(r5.purseCovered and r5.purseChargeLakhs == 500, "exactly ₹20 crore still qualifies", r5.purseChargeLakhs)
	eq(S.MAX_SPONSORED_BID_LAKHS, 2000, "Pookie cap is ₹20 crore")
	# Underdog + comeback over matches
	var ud := S.create_state(true, "T4")
	ud.assignments = [
		{assignmentId = "u", tournamentId = "T4", cardId = "underdog-project", teamId = "t0", teamIndex = 0, participantName = "P1", status = "ASSIGNED", qualifyingPlayerIds = [], qualifyingPlayerNames = [], qualifyingPlayerOveralls = {}},
		{assignmentId = "c", tournamentId = "T4", cardId = "comeback-clause", teamId = "t1", teamIndex = 1, participantName = "P2", status = "ASSIGNED", qualifyingPlayerIds = [], qualifyingPlayerNames = [], qualifyingPlayerOveralls = {}}]
	var m1 := S.update_after_match(ud, {matchId = "league:0", fixtureType = "league", winnerTeamIndex = 0, qualifyingPlayerIdsByTeam = {0: ["a", "b"]}, comebackBoostTeamIndices = []})
	eq(m1.assignments[0].status, "SUCCESS", "underdog success with 2 qualifiers + league win")
	eq(S.team_effects(m1, 0).batting, 2, "underdog +2 batting")
	eq(m1.assignments[1].status, "ACTIVATED", "comeback triggered by defeat")
	eq(S.team_effects(m1, 1), {batting = 1, bowling = 1, fielding = 1}, "comeback +1 all")
	var m2 := S.update_after_match(m1, {matchId = "league:1", fixtureType = "league", winnerTeamIndex = 0, qualifyingPlayerIdsByTeam = {}, comebackBoostTeamIndices = [1]})
	eq(m2.assignments[1].comebackAppliedMatchId, "league:1", "comeback used once")
	eq(S.team_effects(m2, 1).batting, 0, "comeback not stacked after use")
	var boosted := S.apply_player_effects({batting = 99, bowling = 50, scoutBoost = {attribute = "bowling", amount = 3}}, {batting = 2, bowling = 0, fielding = 0})
	check(boosted.batting == 100 and boosted.bowling == 53, "effects capped at 100 + boost", boosted)
	var fin := S.finalize_tournament(S.create_state(true, "T5").merged({assignments = [ud.assignments[1].duplicate()]}, true))
	eq(fin.assignments[0].status, "NOT ACTIVATED", "comeback not activated")

# ------------------------------------------------------------------ match engine
func _team(name: String, ids: Array) -> Dictionary:
	var squad := []
	for id in ids: squad.append(PlayerDB.by_id(id).duplicate(true))
	squad[0].isStartingWicketkeeper = true
	return {name = name, color = "#ffffff", squad = squad}

func _test_match() -> void:
	var all := PlayerDB.all()
	var totals := []
	var t0 := Time.get_ticks_msec()
	for m in 150:
		var rng := RandomNumberGenerator.new(); rng.seed = 1000 + m
		var ids := all.map(func(p): return p.id)
		var shuffled := []
		while ids.size():
			shuffled.append(ids.pop_at(rng.randi() % ids.size()))
		var size: int = [6, 7, 8, 9, 11][m % 5]
		var overs: int = [2, 5, 5, 10, 20][m % 5]
		var a := _team("A", shuffled.slice(0, size))
		var b := _team("B", shuffled.slice(size, size * 2))
		var sim := MatchSim.new().setup(a, b, 0, 1, overs, {seed = m})
		var over_bowlers := {}  # innings -> over -> bowler
		var steps := 0
		while not sim.finished and steps < 2000:
			var e := sim.step()
			steps += 1
			if e.legal:
				var key := "%d:%d" % [e.innings, (e.legalBalls - 1) / 6]
				if over_bowlers.has(key): check(over_bowlers[key] == e.bowler, "one bowler per over", key)
				over_bowlers[key] = e.bowler
		check(sim.finished, "match finishes", m)
		var r := sim.result
		totals.append(r.homeScore)
		for inn in r.innings:
			var bat := 0
			for c in inn.battingStats: bat += c.runs
			eq(bat + inn.extras, inn.score, "runs add up (match %d)" % m)
			check(inn.legalBalls <= overs * 6, "balls within overs")
			check(inn.wickets <= mini(10, size - 1), "wickets within limit")
			var eb: Dictionary = inn.extrasBreakdown
			eq(eb.wides + eb.noBalls + eb.byes + eb.legByes, inn.extras, "extras breakdown")
			for bname in inn.bowlingStats:
				check(inn.bowlingStats[bname].balls <= maxi(mini(4, ceili(overs / 5.0)) * 6, 6 * ceili(overs * 1.0 / maxi(1, size))) + 6 * overs, "bowler cap sane")
			var outs: int = inn.battingStats.filter(func(c): return c.out).size()
			eq(outs, inn.wickets, "out flags match wickets")
		# consecutive overs by same bowler only allowed when nobody else eligible
		var chased: bool = r.awayScore >= r.target
		eq(r.winner, 1 if chased else 0, "winner correct")
		if chased: check(r.awayScore - r.target < 7, "chase stops at target")
		eq(r.playerStats.filter(func(p): return p.playerOfMatch).size(), 1, "one player of the match")
	var avg := 0.0
	for t in totals: avg += t
	_log(run_rate_report())
	_log("match: 150 sims in %d ms" % (Time.get_ticks_msec() - t0))
	# checkpoint: resume gives identical continuation
	var a2 := _team("A", all.slice(0, 11).map(func(p): return p.id))
	var b2 := _team("B", all.slice(11, 22).map(func(p): return p.id))
	var s1 := MatchSim.new().setup(a2, b2, 0, 1, 5, {seed = 77})
	for i in 23: s1.step()
	var cp: Dictionary = SaveManager.normalize(JSON.parse_string(JSON.stringify(s1.to_checkpoint())))
	var s2 := MatchSim.new().setup(a2, b2, 0, 1, 5, {seed = 1})
	s2.load_checkpoint(cp)
	var r1 := s1.simulate_to_end(); var r2 := s2.simulate_to_end()
	eq(r2.comment, r1.comment, "checkpoint resume identical result")
	eq(r2.homeScore, r1.homeScore, "checkpoint first innings identical")
	# field coverage feeds engine
	var s3 := MatchSim.new().setup(a2, b2, 0, 1, 5, {seed = 5})
	eq(s3.field_coverage(), 50, "default coverage 50")
	s3.field_positions = [{x = 50, y = 18}, {x = 59, y = 22}, {x = 27, y = 29}, {x = 24, y = 48}, {x = 37, y = 57}, {x = 63, y = 57}, {x = 76, y = 48}, {x = 73, y = 29}, {x = 63, y = 18}, {x = 68, y = 78}, {x = 32, y = 78}]
	check(s3.field_coverage() >= 0 and s3.field_coverage() <= 100, "coverage in range", s3.field_coverage())

	# ---- short-handed fielding (house rule)
	var base := {batterSkill = 75, bowlerSkill = 75, timing = 75, power = 75, shotSelection = 75, technique = 75, running = 70, pressureHandling = 70,
		accuracy = 75, variation = 70, bowlingStyle = "pace", pitch = "flat", ballsRemaining = 60, wicketsRemaining = 8, currentRunRate = 7.0,
		requiredRunRate = null, batterEstablished = true, fieldingSkill = 75, wicketkeeping = 75, fieldCoverage = 50}
	var level := CricketRules.calculate_delivery_probabilities(base)
	eq(CricketRules.calculate_delivery_probabilities(base.merged({fieldGap = 0})), level, "equal sides: odds untouched")
	eq(CricketRules.calculate_delivery_probabilities(base.merged({fieldGap = -3})), level, "more fielders than the opponent: no bonus")
	var prev4: float = level[4].probability; var prev6: float = level[5].probability; var prevw: float = level[6].probability
	for g in range(1, 11):
		var pr := CricketRules.calculate_delivery_probabilities(base.merged({fieldGap = g}))
		check(pr[4].probability > prev4 and pr[5].probability >= prev6 and pr[6].probability < prevw, "every missing player means more fours and sixes, fewer wickets (%d)" % g, [pr[4], pr[5], pr[6]])
		check(absf(pr.reduce(func(t, o): return t + o.probability, 0.0) - 1.0) < 0.0001, "odds add up")
		prev4 = pr[4].probability; prev6 = pr[5].probability; prevw = pr[6].probability
	var ids2 := all.map(func(p): return p.id)
	var last_b := 0.0
	for n in [11, 10, 9, 8, 7, 6, 5, 3, 2, 1]:
		var balls := 0; var bnd := 0; var runs := 0; var wk := 0; var ct := 0
		for k in 120:
			var rg := RandomNumberGenerator.new(); rg.seed = 500 + k
			var sh := ids2.duplicate()
			for i in range(sh.size() - 1, 0, -1):
				var j := rg.randi() % (i + 1)
				var tmp = sh[i]; sh[i] = sh[j]; sh[j] = tmp
			var sm := MatchSim.new().setup(_team("Full", sh.slice(0, 11)), _team("Short", sh.slice(11, 11 + n)), 0, 1, 10, {seed = k})
			eq(sm.field_gap(), 11 - n, "gap counted")
			var res := sm.simulate_to_end()
			check(sm.finished and sm.field_gap() == 0, "full side never penalised when the short side bats")
			var inn: Dictionary = res.innings[0]
			balls += inn.legalBalls; runs += inn.score; wk += inn.wickets
			for c in inn.battingStats: bnd += c.fours + c.sixes
			ct += inn.wicketsLog.filter(func(w): return w.dismissal in ["caught", "run out"]).size() if inn.has("wicketsLog") else 0
		var rate := bnd * 100.0 / balls
		_log("11 batting v %d fielding: %.1f%% of balls to the boundary, %.2f runs an over, %.1f wickets, %d caught/run out" % [n, rate, runs * 6.0 / balls, wk / 120.0, ct])
		check(rate > last_b, "boundaries rise as the field shrinks (%d)" % n, [rate, last_b])
		last_b = rate
	# one real bowler in the side: he must not bowl every over (reported by the player)
	for n in [2, 3, 5, 6, 8, 11]:
		for ov in [5, 10, 20]:
			var bats := all.filter(func(p): return p.bowling < 55).slice(0, n - 1).map(func(p): return p.id)
			var star: Dictionary = all.filter(func(p): return p.role == "Bowler")[0]
			var sm := MatchSim.new().setup(_team("Big", all.slice(0, 11).map(func(p): return p.id)), _team("One bowler", [star.id] + bats), 0, 1, ov, {seed = n * 100 + ov})
			var per := {}; var last := ""; var twice := 0
			while sm.innings == 1:
				var starting: bool = sm.progress.legalBalls % 6 == 0 and not sm.progress.get("currentOverBowler")
				if starting: check(sm.legal_bowlers().any(func(p): return p.name == sm.current_bowler().name), "AI bowler is one the player could pick")
				var e := sm.step()
				if starting:
					twice += int(e.bowler == last)
					last = e.bowler
				per[e.bowler] = per.get(e.bowler, 0) + int(e.legal)
			eq(twice, 0, "nobody bowls two overs in a row (%d players, %d overs)" % [n, ov])
			var fair := maxi(sm.max_bowler_overs(), ceili(float(ov) / n))
			check(per[star.name] <= fair * 6 + (6 if n == 2 or fair > sm.max_bowler_overs() else 0), "the star keeps to the limit (%d players, %d overs)" % [n, ov], per)
			if fair == sm.max_bowler_overs(): check(per.values().all(func(b): return b <= fair * 6 + (6 if n * fair - ov < fair else 0)), "everyone keeps to the limit (%d players, %d overs)" % [n, ov], per)
	eq(MatchSim.short_text({squad = range(8)}, {squad = range(11)}), "SHORT-HANDED FIELD · 8 V 11 · FIELDING -58% · MORE BOUNDARIES", "warning text")
	eq(MatchSim.short_text({squad = range(11)}, {squad = range(15)}), "", "both field eleven: not short")
	eq(MatchSim.short_text({squad = range(11)}, {squad = range(8)}), "", "bigger side: no warning")

# ------------------------------------------------------------------ save
func _test_save() -> void:
	var st := Game.default_state()
	st.teams = [{id = "csk", name = "Chennai Super Kings", budget = 12345, squad = [PlayerDB.by_id("p0")]}]
	st.scout = ScoutMode.create_state(true, "T")
	st.scout.assignments = [{teamIndex = 2, cardId = "comeback-clause"}]
	check(SaveManager.save_state("autotest", st, "test"), "save ok")
	var back := SaveManager.load_state("autotest")
	eq(back.teams[0].budget, 12345, "int survives")
	eq(typeof(back.teams[0].budget), TYPE_INT, "int type restored")
	check([2].has(back.scout.assignments[0].teamIndex), "Array.has works after load")
	eq(back.teams[0].squad[0].name, "Virat Kohli", "nested player")
	check(SaveManager.list_slots().any(func(s): return s.slot == "autotest"), "slot listed")
	SaveManager.delete_slot("autotest")
	check(not SaveManager.has_slot("autotest"), "slot deleted")

# ------------------------------------------------------------------ ui
func _test_ui() -> void:
	get_tree().root.theme = UITheme.get_theme()
	var scene: Control = load("res://scenes/foundation_gallery.tscn").instantiate()
	get_tree().root.add_child(scene)
	await get_tree().create_timer(1.2).timeout
	await _shot("intro_1_lights")
	await get_tree().create_timer(1.6).timeout
	await _shot("intro_2_title")
	await get_tree().create_timer(1.1).timeout
	await _shot("intro_3_deal")
	await get_tree().create_timer(3.5).timeout
	await _shot("intro_4_final")
	check(not scene._intro_running, "intro finished")
	var cards: Array = scene._cards_layer.get_children().filter(func(c): return c is PlayerCard)
	eq(cards.size(), 5, "five cards shown")
	var names := {}
	for c in cards: names[c.player.name] = true
	eq(names.size(), 5, "no duplicate cards")
	check(cards.all(func(c): return not c.show_back), "all cards flipped face up")
	check(cards.any(func(c): return c.player.f1), "an Icon card is dealt")
	# inspector
	var ins: CardInspector = CardInspector.open(scene, cards[2].player)
	await get_tree().create_timer(1.6).timeout
	await _shot("inspector")
	ins.close()
	await get_tree().create_timer(0.5).timeout
	check(not is_instance_valid(ins), "inspector closes")
	# live match
	scene.play_match()
	var shot_taken := false
	for i in 120:
		await get_tree().create_timer(0.1).timeout
		if not shot_taken and scene._chips.get_child_count() >= 8:
			await _shot("match_live")
			shot_taken = true
			scene._skip_match = true
		if scene._sim.finished: break
	if not shot_taken: scene._skip_match = true
	for i in 50:
		if scene._sim.finished and not scene._play_btn.disabled: break
		await get_tree().create_timer(0.1).timeout
	check(scene._sim.finished, "match completes")
	await get_tree().create_timer(0.5).timeout
	await _shot("match_result")
	scene.queue_free()

func _shot(name: String) -> void:
	if DisplayServer.get_name() == "headless": return
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	if get_viewport().use_hdr_2d:  # HDR viewports hold linear half-float colour
		img.convert(Image.FORMAT_RGBA8)
		img.linear_to_srgb()
	img.save_png(out_dir + "/" + name + ".png")
	_log("screenshot " + name)

## Diagnostic only: average run rate of full 20-over innings between full XIs.
func run_rate_report() -> String:
	var all := PlayerDB.all()
	var runs := 0; var balls := 0
	for m in 40:
		var ids := all.map(func(p): return p.id); ids.shuffle()
		var sim := MatchSim.new().setup(_team("A", ids.slice(0, 11)), _team("B", ids.slice(11, 22)), 0, 1, 20, {seed = m})
		var r := sim.simulate_to_end()
		runs += r.innings[0].score; balls += r.innings[0].legalBalls
	return "first-innings run rate over 40 T20s: %.2f per over" % (runs * 6.0 / balls)

# ------------------------------------------------------------------ online play (--only=net, netui; need --relay=URL)
func _session(who: String, token: String) -> NetSession:
	var s := NetSession.new()
	s.adopt = false   # extra test players must not take over this program's Game.state
	s.name = "test_" + who
	add_child(s)
	return s

func _net_ready() -> bool:
	if Net.has_relay(): return true
	_log("SKIP: no relay. Start it with `npx wrangler dev` in relay/ and pass --relay=ws://127.0.0.1:8787")
	return false

func _test_net() -> void:
	if not _net_ready(): return
	var base := Net.relay_url()
	var pool := _real().slice(0, 30)
	_auction_setup(3, pool)
	Net.host(base, "Hosty", "tok-host")
	check(await _wait_for(func(): return Net.status == "lobby" and Net.code.length() == 4), "host gets a room code", Net.status)
	var seats: Array = Net.lobby.seats
	eq(seats.size(), 3, "seats follow the team count")
	eq(Net.lobby.settings.pool, 30, "lobby shows pool size")

	var a := _session("a", "tok-a")
	a.join(base, Net.code.to_lower(), "Asha", "tok-a")
	check(await _wait_for(func(): return a.status == "lobby" and a.lobby.get("players", []).size() == 2), "player joins with the code", a.status)
	eq(a.lobby.hostName, "Hosty", "player sees host name")
	eq(a.lobby.seats, seats, "player sees the seats")

	# Wrong version is turned away.
	var bad := RelayLink.new()
	var got := {}
	bad.welcomed.connect(func(_i): bad.send({t = "hello", name = "Old", token = "tok-old", ver = "0.0.1"}))
	bad.message.connect(func(_f, d): got.merge(d))
	bad.open(RelayLink.join_url(base, Net.code))
	var pump := func(): bad.poll(0.016); return got.has("t")
	check(await _wait_for(pump), "old version gets an answer")
	eq(got.get("reason", ""), "version", "old version rejected")
	bad.close()
	await _wait_for(func(): return Net.lobby.players.size() == 2, 2.0)
	eq(Net.lobby.players.size(), 2, "rejected player not in lobby")

	var b := _session("b", "tok-b")
	b.join(base, Net.code, "Bilal", "tok-b")
	check(await _wait_for(func(): return b.status == "lobby" and b.lobby.players.size() == 3), "second player joins")

	a.ask_claim(seats[0])
	check(await _wait_for(func(): return Net.seat_owner(seats[0]) != null and b.lobby.players.any(func(p): return p.fid == seats[0])), "claim reaches host and everyone")
	b.ask_claim(seats[0])
	await _wait_for(func(): return false, 0.6)
	eq(Net.seat_owner(seats[0]).name, "Asha", "taken seat cannot be stolen")
	b.ask_claim(seats[1])
	Net.ask_claim(seats[2])
	check(await _wait_for(func(): return Net.seat_owner(seats[1]) != null and a.lobby.players.all(func(p): return p.fid != "")), "everyone seated")
	check(Net.start_problem().contains("ready"), "start waits for ready", Net.start_problem())
	a.ask_ready(true)
	b.ask_ready(true)
	check(await _wait_for(func(): return Net.start_problem() == ""), "everyone ready -> can start", Net.start_problem())
	b.ask_claim(seats[1])
	a.ask_name("Asha K")
	check(await _wait_for(func(): return a.me() != null and a.me().name == "Asha K"), "rename")

	# A drops; seat is kept and comes back with the token.
	a.link.ws.close()
	check(await _wait_for(func(): return not Net.seat_owner(seats[0]).online), "dropped player shown offline")
	eq(Net.seat_owner(seats[0]).token, "tok-a", "dropped player keeps the seat")
	check(Net.start_problem() != "", "cannot start with someone offline")
	check(await _wait_for(func(): return a.status == "lobby" and Net.seat_owner(seats[0]).online, 15.0), "dropped player reconnects by itself")
	eq(Net.lobby.players.size(), 3, "no duplicate after rejoin")
	check(not Net.seat_owner(seats[0]).ready, "rejoined player must ready again")
	a.ask_ready(true)
	check(await _wait_for(func(): return Net.seat_owner(seats[0]).ready), "ready again")

	# Host drops and comes back with its key.
	Net.link.ws.close()
	check(await _wait_for(func(): return not a.lobby.get("hostOnline", true)), "players see host disconnected")
	check(await _wait_for(func(): return Net.status == "lobby" and a.lobby.get("hostOnline", false), 15.0), "host reconnects to the same room")
	check(await _wait_for(func(): return Net.lobby.players.all(func(p): return p.online)), "players re-introduce themselves")

	# Fewer teams: a seat disappears and its player stands up.
	Game.configure_count(2)
	Net.sync_from_game()
	check(await _wait_for(func(): return b.lobby.seats.size() == 2), "seat list shrinks for everyone")
	var holders: Array = Net.lobby.players.filter(func(p): return p.fid == seats[2])
	eq(holders.size(), 0, "nobody left on a removed seat")
	Game.configure_count(3)
	Net.sync_from_game()
	Net.ask_claim(seats[2])
	await _wait_for(func(): return b.lobby.seats.size() == 3)

	# Kick.
	var c := _session("c", "tok-c")
	var kicked := []
	c.ended.connect(func(r): kicked.append(r))
	c.join(base, Net.code, "Chandu", "tok-c")
	await _wait_for(func(): return Net.lobby.players.size() == 4)
	Net.kick("tok-c")
	check(await _wait_for(func(): return kicked.size() > 0), "kicked player is told")
	eq(kicked[0] if kicked.size() else "", "kicked", "kick reason")
	eq(Net.lobby.players.size(), 3, "kicked player removed")

	# Start.
	check(await _wait_for(func(): return Net.start_problem() == ""), "ready to start again", Net.start_problem())
	var a_started := []
	a.started.connect(func(): a_started.append(true))
	Net.apply_names_to_game()
	eq(Game.cfg().participants[0], "Asha K", "player names become owners")
	eq(Game.cfg().participants[2], "Hosty", "host name on host seat")
	Net.announce_start()
	check(await _wait_for(func(): return a_started.size() > 0 and a.lobby.get("started", false)), "players hear START")
	var d := _session("d", "tok-d")
	var late := []
	d.ended.connect(func(r): late.append(r))
	d.join(base, Net.code, "Late", "tok-d")
	check(await _wait_for(func(): return late.size() > 0), "late joiner turned away")
	eq(late[0] if late.size() else "", "started", "late reason")

	# Wrong code.
	var e := _session("e", "tok-e")
	var nope := []
	e.ended.connect(func(r): nope.append(r))
	e.join(base, "QQQQ", "Nobody", "tok-e")
	check(await _wait_for(func(): return nope.size() > 0), "bad code answered")
	eq(nope[0] if nope.size() else "", "no_room", "bad code reason")

	# Host closes the room.
	var closed := []
	b.ended.connect(func(r): closed.append(r))
	Net.leave()
	check(await _wait_for(func(): return closed.size() > 0), "players told the room closed")
	eq(closed[0] if closed.size() else "", "host_closed", "close reason")
	check(not Net.online(), "host left")
	for s in [a, b, c, d, e]:
		s.leave()
		s.queue_free()

## Online Phase 2, host side: the real auction screen runs on this laptop
## (Net = host) and two test sessions bid, seal and race as remote players.
func _test_net2() -> void:
	if not _net_ready(): return
	get_tree().root.theme = UITheme.get_theme()
	SaveManager.delete_slot(SaveManager.AUTOSAVE)
	var base := Net.relay_url()
	var s := _auction_setup(3, [_p("Virat Kohli")] + _real().slice(0, 14))
	s.config.scoutMode = false
	Net.host(base, "Hosty", "tok-h2")
	check(await _wait_for(func(): return Net.status == "lobby"), "host room")
	var a := _session("a", "tok-a5")
	var b := _session("b", "tok-b5")
	a.join(base, Net.code, "Asha", "tok-a5")
	b.join(base, Net.code, "Bilal", "tok-b5")
	await _wait_for(func(): return a.status == "lobby" and b.status == "lobby")
	var seats: Array = Net.lobby.seats
	a.ask_claim(seats[0])
	b.ask_claim(seats[1])
	Net.ask_claim(seats[2])
	await _wait_for(func(): return Net.seat_owner(seats[0]) != null and Net.seat_owner(seats[1]) != null)
	a.ask_ready(true)
	b.ask_ready(true)
	check(await _wait_for(func(): return Net.start_problem() == ""), "ready to start", Net.start_problem())
	var a_ev := []
	var b_ev := []
	a.game_event.connect(func(e, _p): a_ev.append(e))
	b.game_event.connect(func(e, _p): b_ev.append(e))
	Game.cfg().scoutMode = true
	eq(Net.start_problem(), "", "Scout Mode may be played online")
	Game.cfg().scoutMode = false
	Net.apply_names_to_game()
	var r := Game.launch_season()
	eq(r.error, "", "season launches")
	Net.announce_start()
	Router.go(r.path, true)
	await get_tree().create_timer(0.6).timeout
	var sc = get_tree().current_scene
	eq(sc._net, "host", "host screen runs the auction")
	var ia := Net.team_index(seats[0])
	var ib := Net.team_index(seats[1])
	var ih := Net.team_index(seats[2])
	eq(sc._mine, ih, "host plays its own seat")
	check(await _wait_for(func(): return a_ev.has("sync") and b_ev.has("sync")), "players receive the auction", a_ev)
	eq(String(a.game.get("screen", "")), "auction", "players get the host's game")
	# --- star lot: sealed bids from every laptop at once
	var st: Dictionary = Game.state.auction
	check(await _wait_for(func(): return st.phase == "sealed", 10), "Kohli goes to sealed bids", st.phase)
	await get_tree().create_timer(0.4).timeout
	eq(sc._sealed_state, "panel", "host sees its own private panel straight away")
	await _shot("n2_host_sealed")
	var tl := AuctionEngine.sealed_steps(Game.state, ib)
	b.send_act({kind = "seal", amount = tl[2]})
	check(await _wait_for(func(): return st.sealed.bids.has(str(ib))), "a remote player seals out of turn")
	check(await _wait_for(func(): return a.game.get("auction", {}).get("sealed", {}).get("bids", {}).has(str(ib))), "others see that B has sealed")
	eq(int(a.game.auction.sealed.bids[str(ib)]), -1, "but not how much")
	a.send_act({kind = "seal", amount = tl[2]})
	await _wait_for(func(): return st.sealed.bids.has(str(ia)))
	sc._seal(0)
	check(await _wait_for(func(): return st.phase in ["reveal", "lights"], 4), "all sealed -> envelopes open", st.phase)
	check(await _wait_for(func(): return st.phase == "lights", 12), "tied top bids -> reaction showdown", st.phase)
	check(await _wait_for(func(): return a_ev.has("env") and a_ev.has("showdown")), "players see the envelopes and the showdown", a_ev)
	check(await _wait_for(func(): return st.phase == "green", 12), "green light")
	check(await _wait_for(func(): return a_ev.has("green")), "players see green")
	await _shot("n2_host_green")
	a.send_act({kind = "react", ms = 320})
	b.send_act({kind = "react", ms = 240})
	check(await _wait_for(func(): return st.phase == "sold", 4), "both times in -> the showdown is decided", st.phase)
	check(Game.state.teams[ib].squad.any(func(p): return p.name == "Virat Kohli"), "the faster LAPTOP time wins (B, 240 ms)")
	eq(int(st.reaction), 240, "the reported reaction is recorded")
	check(await _wait_for(func(): return a_ev.has("won") and a_ev.has("settled")), "players see the result")
	# --- open bidding from the laptops
	check(await _wait_for(func(): return st.phase == "traditional", 12), "next lot opens", st.phase)
	sc._do_action(ia, "bid")
	await get_tree().create_timer(0.2).timeout
	eq(st.bidder, null, "the host can't press for a player's team")
	a.send_act({kind = "bid"})
	check(await _wait_for(func(): return st.bidder == ia), "a player's BID arrives")
	check(await _wait_for(func(): return a.game.auction.get("bidder") == ia), "and every laptop sees it")
	b.send_act({kind = "bid"})
	check(await _wait_for(func(): return st.bidder == ib), "a rival raises from another laptop")
	await _shot("n2_host_open")
	sc._do_action(ih, "pass")
	a.send_act({kind = "pass"})
	check(await _wait_for(func(): return st.phase == "sold", 8), "everyone else passed -> SOLD", st.phase)
	check(await _wait_for(func(): return b.game.auction.phase == "sold"), "players see SOLD")
	# --- pause reaches the players
	sc._pause(true)
	check(await _wait_for(func(): return b_ev.has("pause")), "pause reaches players")
	sc._pause(false)
	# --- a player rejoining mid-auction gets the floor again
	var before := a_ev.count("sync")
	a.link.ws.close()
	check(await _wait_for(func(): return a_ev.count("sync") > before, 15), "a dropped player reconnects to the live auction")
	Net.leave()
	for x in [a, b]:
		x.leave()
		x.queue_free()
	Router.go("res://scenes/main_menu.tscn", true)
	await get_tree().create_timer(0.8).timeout

## Online Phase 2, player side: this laptop is a player (Net = client); a test
## session plays host and sends crafted auction events.
func _test_net2_player() -> void:
	if not _net_ready(): return
	get_tree().root.theme = UITheme.get_theme()
	var base := Net.relay_url()
	var own := _auction_setup(2, _real().slice(0, 10))
	own.tournamentName = "MY OWN SEASON"
	var mine_before := Game.state
	var hs := _auction_setup(3, [_p("Virat Kohli")] + _real().slice(0, 12))
	hs.config.participants = ["Hosty", "Krish", "Bilal"]
	hs.tournamentName = "HOST SEASON"
	Game.state = mine_before
	var h := _session("h", "tok-h6")
	h.host(base, "Hosty", "tok-h6")
	await _wait_for(func(): return h.status == "lobby")
	h.lobby.seats = [hs.config.franchiseIds[0], hs.config.franchiseIds[1], hs.config.franchiseIds[2]]
	Net.join(base, h.code, "Krish", "tok-k6")
	await _wait_for(func(): return Net.status == "lobby")
	Net.ask_claim(hs.config.franchiseIds[1])
	await _wait_for(func(): return Net.me() != null and Net.me().fid == hs.config.franchiseIds[1])
	var acts := []
	h.action.connect(func(i, d): acts.append([i, d]))
	h.lobby.started = true
	h.push_lobby()
	await _wait_for(func(): return Net.lobby.get("started", false))
	AuctionEngine.launch(hs)
	AuctionEngine.open_bidding(hs)   # Kohli: sealed
	hs.tournamentName = "HOST SEASON"
	hs.screen = "auction"
	h.link.send(NetSession.pack("sync", {}, NetSession.public_state(hs)), 0, true)
	check(await _wait_for(func(): return get_tree().current_scene != null and get_tree().current_scene.name == "Auction" and Router.current_path.ends_with("auction.tscn"), 8), "player is taken to the auction floor")
	await get_tree().create_timer(1.0).timeout
	var sc = get_tree().current_scene
	eq(sc._net, "client", "player screen only shows the host's auction")
	eq(sc._mine, 1, "player's own team")
	eq(Game.state.tournamentName, "HOST SEASON", "showing the host's game")
	eq(sc._sealed_state, "panel", "the private sealed panel opens on the player's laptop")
	await _shot("n2_player_sealed")
	sc._sealed_set(1)
	sc._seal_current()
	check(await _wait_for(func(): return acts.any(func(x): return x[1].get("kind") == "seal")), "SEAL goes to the host")
	var seal: Array = acts.filter(func(x): return x[1].get("kind") == "seal")[0]
	eq(seal[0], 1, "for the player's own team")
	eq(int(seal[1].amount), AuctionEngine.sealed_steps(hs, 1)[1], "with the chosen amount")
	# showdown on the player's screen: own clock
	hs.auction.phase = "lights"
	hs.auction.lights = 0
	hs.auction.sealed.tied = [1, 2]
	hs.auction.sealed.out = []
	hs.auction.sealed.price = 2000
	hs.auction.sealed.bids = {"0": 0, "1": 2000, "2": 2000}
	h.link.send(NetSession.pack("showdown", {}, NetSession.public_state(hs)), 0, true)
	await _wait_for(func(): return Game.state.auction.phase == "lights")
	await get_tree().create_timer(0.3).timeout
	hs.auction.phase = "green"
	h.link.send(NetSession.pack("green", {}, NetSession.public_state(hs)), 0, true)
	await _wait_for(func(): return Game.state.auction.phase == "green")
	await get_tree().create_timer(0.25).timeout
	await _shot("n2_player_green")
	check(not is_instance_valid(sc._sealed_layer), "the sealed-bid box is gone for the showdown")
	sc._do_action(1, "bid")
	check(await _wait_for(func(): return acts.any(func(x): return x[1].get("kind") == "react")), "showdown press goes to the host")
	var rc: Dictionary = acts.filter(func(x): return x[1].get("kind") == "react")[0][1]
	check(int(rc.ms) >= 200 and int(rc.ms) < 2000, "timed on the player's own screen from green", rc.ms)
	sc._do_action(1, "bid")
	await get_tree().create_timer(0.3).timeout
	eq(acts.filter(func(x): return x[1].get("kind") == "react").size(), 1, "only one press counts")
	# open bidding: only your own team's keys work
	var hs2 := hs.duplicate(true)
	hs2.auction.phase = "traditional"
	hs2.auction.current = hs2.pool[0]
	hs2.auction.current.f1 = false
	hs2.auction.bidder = null
	hs2.auction.passed = []
	hs2.auction.eligible = [0, 1, 2]
	hs2.auction.price = int(hs2.pool[0].price)
	h.link.send(NetSession.pack("lot", {notes = []}, NetSession.public_state(hs2)), 0, true)
	h.link.send(NetSession.pack("open", {}, NetSession.public_state(hs2)), 0, true)
	await _wait_for(func(): return Game.state.auction.phase == "traditional")
	await get_tree().create_timer(1.0).timeout
	var n := acts.size()
	sc._do_action(0, "bid")
	sc._do_action(1, "bid")
	check(await _wait_for(func(): return acts.size() > n), "BID goes to the host")
	await get_tree().create_timer(0.3).timeout
	eq(acts.size(), n + 1, "pressing another team's key does nothing")
	eq(acts[-1][1].get("kind"), "bid", "it was a bid")
	check(sc._tiles[0].bid.disabled and not sc._tiles[1].bid.disabled, "other teams' buttons are disabled, yours work")
	await _shot("n2_player_open")
	_fits(sc, "player auction screen")
	# the host leaves: the player's own game comes back
	var ended := []
	Net.ended.connect(func(r): ended.append(r), CONNECT_ONE_SHOT)
	h.leave()
	check(await _wait_for(func(): return ended.size() > 0), "player told the host closed")
	eq(Game.state.tournamentName, "MY OWN SEASON", "the player's own season is back in memory")
	await get_tree().create_timer(2.5).timeout
	eq(get_tree().current_scene.name, "Online", "back on Play Together")
	h.queue_free()

## Online Phase 3, host side: the real match screens run on this laptop
## (Net = host, its team not playing) while two test sessions play the two
## teams: lineups, toss, field, bowler plans, the chase field, the result.
func _test_net3() -> void:
	if not _net_ready(): return
	get_tree().root.theme = UITheme.get_theme()
	SaveManager.delete_slot(SaveManager.AUTOSAVE)
	Career.wipe()
	var base := Net.relay_url()
	var s := _season(3, 6)
	var f0: Dictionary = MatchFlow.fixtures(s)[0]
	var th := int(f0.home)
	var tb := int(f0.away)
	var t3 := 3 - th - tb          # the host's team watches the first match
	for i in 3: s.teams[i].participant = {th: "Asha", tb: "Bilal", t3: "Hosty"}[i]
	Net.host(base, "Hosty", "tok-h8")
	check(await _wait_for(func(): return Net.status == "lobby"), "host room")
	var a := _session("a", "tok-a8")
	var b := _session("b", "tok-b8")
	a.join(base, Net.code, "Asha", "tok-a8")
	b.join(base, Net.code, "Bilal", "tok-b8")
	await _wait_for(func(): return a.status == "lobby" and b.status == "lobby")
	var seats: Array = Net.lobby.seats
	eq(Net.team_index(seats[th]), th, "seats follow the teams")
	a.ask_claim(seats[th])
	b.ask_claim(seats[tb])
	Net.ask_claim(seats[t3])
	await _wait_for(func(): return Net.seat_owner(seats[th]) != null and Net.seat_owner(seats[tb]) != null)
	a.ask_ready(true)
	b.ask_ready(true)
	check(await _wait_for(func(): return Net.start_problem() == ""), "ready to start", Net.start_problem())
	var a_ev := []
	var b_ev := []
	a.game_event.connect(func(e, p): a_ev.append([e, p]))
	b.game_event.connect(func(e, p): b_ev.append([e, p]))
	var has := func(l: Array, e: String, path := "") -> bool:
		return l.any(func(x): return x[0] == e and (path == "" or String(x[1].get("path", "")).ends_with(path)))
	var last := func(l: Array, e: String) -> Dictionary:
		for i in range(l.size() - 1, -1, -1):
			if l[i][0] == e: return l[i][1]
		return {}
	Net.announce_start()
	Router.go("res://scenes/fixtures.tscn", true)
	check(await _wait_for(func(): return has.call(a_ev, "goto", "fixtures.tscn")), "players hear where the host is")
	await get_tree().create_timer(1.0).timeout
	get_tree().current_scene._play(th, tb, false, "league:0")
	check(await _wait_for(func(): return _scene_is("comparison.tscn")), "host opens the match")
	check(await _wait_for(func(): return has.call(a_ev, "goto", "comparison.tscn") and has.call(b_ev, "goto", "comparison.tscn")), "players are called to the match")
	check(a.game.get("activeMatch") is Dictionary, "with the match in their copy of the game")
	await get_tree().create_timer(0.8).timeout
	# --- lineups: each side on its own laptop, kept secret
	Router.go("res://scenes/lineup.tscn")
	check(await _wait_for(func(): return _scene_is("lineup.tscn")), "lineups")
	await get_tree().create_timer(1.2).timeout
	var ln = get_tree().current_scene
	eq(ln._side, -1, "the host's own team isn't playing: it watches")
	await _shot("n3_host_lineup_wait")
	var order: Array = s.teams[tb].squad.map(func(p): return p.name)
	order.reverse()
	b.send_act({kind = "lineup", d = {lineup = order, impact = null, keeper = null, backup = null, bowlOpts = [], bowlPlans = []}})
	check(await _wait_for(func(): return Array(Game.state.activeMatch.get("netReady", [])).has(str(tb))), "a player's lineup arrives")
	check(await _wait_for(func(): return has.call(a_ev, "lineup_in")), "the other laptop is told that side is ready")
	check(a.game.get("activeMatch") is Dictionary and not a.game.activeMatch.has("netPrep"), "but never sees the lineup itself")
	a.send_act({kind = "lineup", d = {lineup = ["Nobody", "Fake Player"]}})
	await get_tree().create_timer(0.6).timeout
	check(not Array(Game.state.activeMatch.get("netReady", [])).has(str(th)), "a lineup with players from elsewhere is refused")
	a.send_act({kind = "lineup", d = {lineup = s.teams[th].squad.map(func(p): return p.name)}})
	check(await _wait_for(func(): return _scene_is("toss.tscn")), "both lineups in -> the toss")
	var m: Dictionary = Game.state.activeMatch
	eq(m.lineups[str(tb)], order, "the player's batting order is used")
	check(not m.has("netPrep") and not m.has("netReady"), "no leftovers in the match")
	# --- toss: the home side calls, the winner chooses
	await get_tree().create_timer(1.0).timeout
	await _shot("n3_host_toss_wait")
	b.send_act({kind = "toss", call = "heads"})
	await get_tree().create_timer(0.6).timeout
	eq(m.get("coinResult"), null, "only the home side calls")
	a.send_act({kind = "toss", call = "tails"})
	check(await _wait_for(func(): return m.get("coinResult") != null), "the home side's call tosses the coin")
	check(await _wait_for(func(): return has.call(b_ev, "toss")), "every laptop sees the coin go up")
	var win := int(m.tossWinner)
	var lose := tb if win == th else th
	var ws: NetSession = a if win == th else b
	var ls: NetSession = b if win == th else a
	await get_tree().create_timer(2.6).timeout
	ls.send_act({kind = "innings", choice = "bat"})
	await get_tree().create_timer(0.6).timeout
	eq(m.get("battingFirst"), null, "only the toss winner chooses")
	ws.send_act({kind = "innings", choice = "bat"})
	check(await _wait_for(func(): return _scene_is("field_setup.tscn")), "the winner's choice -> field setup")
	eq(int(m.battingFirst), win, "the winner bats first as asked")
	# --- field: only the bowling side
	await get_tree().create_timer(1.0).timeout
	await _shot("n3_host_field_wait")
	var pos := MatchFlow.field_positions(MatchFlow.ordered_team(Game.state, lose).squad.slice(0, 11), m.wicketkeepers.get(str(lose)), "Attacking")
	ws.send_act({kind = "field", pos = pos})
	await get_tree().create_timer(0.6).timeout
	check(_scene_is("field_setup.tscn"), "the batting side can't set the field")
	ls.send_act({kind = "field", pos = pos})
	check(await _wait_for(func(): return _scene_is("match.tscn")), "the bowling side's field -> the match starts")
	eq(m.fieldPositionsByTeam[str(lose)].size(), pos.size(), "with their field")
	check(await _wait_for(func(): return has.call(a_ev, "goto", "match.tscn")), "players are taken to the match")
	check(a.game.get("matchCheckpoint") is Dictionary, "and start from the same match (pitch)")
	# --- the match
	await get_tree().create_timer(0.6).timeout
	var ms = get_tree().current_scene
	eq(ms._net, "host", "host screen runs the match")
	check(not ms._field_btn.visible, "the host can't move another team's fielders")
	ms._cycle_speed()
	ms._cycle_speed()
	check(await _wait_for(func(): return has.call(a_ev, "ball"), 15), "players receive the balls")
	var bp: Dictionary = last.call(a_ev, "ball")
	check(bp.get("ev") is Dictionary and bp.get("cp") is Dictionary, "each ball comes with the scoreboard")
	var choices: Array = ms.sim.next_over_choices().map(func(p): return p.name)
	var pick: String = choices[-1]
	ws.send_act({kind = "bowler", name = pick})
	await get_tree().create_timer(0.5).timeout
	check(not ms.sim.progress.has("nextBowler"), "the batting side can't pick bowlers")
	ls.send_act({kind = "bowler", name = pick})
	check(await _wait_for(func(): return ms.sim.progress.get("nextBowler") == pick or ms.sim.progress.get("currentOverBowler") == pick), "the bowling side plans its next bowler")
	check(await _wait_for(func(): return has.call(a_ev, "plan")), "every laptop sees the plan")
	ms._toggle_pause()
	check(await _wait_for(func(): return has.call(b_ev, "pause")), "pause reaches the players")
	ms._toggle_pause()
	check(await _wait_for(func(): return ms.sim.innings == 2 and ms._overlay != null and not ms._overlay.get_meta("runs_clock", false), 120), "the first innings plays out")
	var d1: Array = ms.sim.first_innings.deliveries.filter(func(d): return d.legal and int(d.legalBalls) == 7)
	if d1.size(): eq(d1[0].bowler, pick, "the planned bowler bowls the next over")
	else: _log("first innings ended inside an over: bowler plan not checked")
	check(await _wait_for(func(): return has.call(a_ev, "break")), "players get the innings break")
	await get_tree().create_timer(0.8).timeout
	await _shot("n3_host_break")
	check(ms._overlay.find_children("*", "", true, false).any(func(n): return n is MatchNet.Waiting), "the host waits for the side that bowls next")
	var pos2 := MatchFlow.field_positions(MatchFlow.ordered_team(Game.state, win).squad.slice(0, 11), m.wicketkeepers.get(str(win)), "Defensive")
	ls.send_act({kind = "field", pos = pos2})
	await get_tree().create_timer(0.6).timeout
	check(ms._awaiting_field2(), "the batting side can't set the chase field")
	ws.send_act({kind = "field", pos = pos2})
	check(await _wait_for(func(): return not ms._awaiting_field2() and ms._overlay == null), "the bowling side's chase field arrives")
	check(await _wait_for(func(): return has.call(a_ev, "field2")), "players see the chase start")
	await get_tree().create_timer(1.0).timeout
	ms._sim_arm = true
	ms._sim_to_end()
	check(await _wait_for(func(): return has.call(a_ev, "over")), "players get the result")
	var op: Dictionary = last.call(a_ev, "over")
	check(op.get("result") is Dictionary and op.result.has("winner"), "with the result")
	check(op.get("eds") is Array and op.eds.size() > 0, "and the Gazette")
	eq(a.game.get("activeMatch"), null, "the players' copy of the game moves on")
	eq(int(a.game.get("fixtureIndex", 0)), 1, "the match counts")
	# --- the host reads the paper; a dropped player comes back to the game
	Router.go("res://scenes/gazette.tscn")
	check(await _wait_for(func(): return has.call(a_ev, "goto", "gazette.tscn")), "players hear the host moved on")
	var n := a_ev.filter(func(x): return x[0] == "sync").size()
	a.link.ws.close()
	check(await _wait_for(func(): return a_ev.filter(func(x): return x[0] == "sync").size() > n, 15), "a dropped player gets the game back")
	var sp: Dictionary = last.call(a_ev, "sync")
	check(String(sp.get("path", "")).ends_with("gazette.tscn"), "with where the host is")
	check(sp.get("eds") is Array and sp.eds.size() > 0, "and the newspapers")
	# --- next match: the host plays; a player who left gets decided for
	Router.go("res://scenes/fixtures.tscn")
	check(await _wait_for(func(): return _scene_is("fixtures.tscn")), "back to the hub")
	await get_tree().create_timer(1.0).timeout
	var f1: Dictionary = MatchFlow.fixtures(Game.state)[1]
	get_tree().current_scene._play(int(f1.home), int(f1.away), false, "league:1")
	check(await _wait_for(func(): return _scene_is("comparison.tscn")), "second match")
	await get_tree().create_timer(0.6).timeout
	Router.go("res://scenes/lineup.tscn")
	check(await _wait_for(func(): return _scene_is("lineup.tscn")), "second lineups")
	await get_tree().create_timer(1.0).timeout
	ln = get_tree().current_scene
	check(ln._side >= 0, "the host prepares its own team")
	check(ln._tabs.get_child(1 - ln._side).disabled, "and can't open the other team's")
	var other := int(f1.away) if int(f1.home) == t3 else int(f1.home)
	var gone: NetSession = a if other == th else b
	ln._submit()
	gone.leave()
	check(await _wait_for(func(): return not Net.team_online(other)), "a player leaves")
	await get_tree().create_timer(0.5).timeout
	var wt: Array = ln.find_children("*", "", true, false).filter(func(x): return x is MatchNet.Waiting)
	check(wt.size() == 1 and wt[0]._btn != null and wt[0]._btn.visible, "the host can decide for a player who has gone")
	await _shot("n3_host_step_in")
	if wt.size(): wt[0]._btn.pressed.emit()
	check(await _wait_for(func(): return _scene_is("toss.tscn")), "the AI's lineup -> the toss")
	await get_tree().create_timer(0.8).timeout
	var stay: NetSession = b if gone == a else a
	var ev_stay: Array = b_ev if stay == b else a_ev
	get_tree().current_scene._back()
	check(await _wait_for(func(): return _scene_is("fixtures.tscn")), "the host calls the match off")
	check(await _wait_for(func(): return ev_stay.filter(func(x): return x[0] == "goto").size() > 0 and String(last.call(ev_stay, "goto").get("path", "")).ends_with("fixtures.tscn")), "players are sent back to the hub")
	Net.leave()
	for x in [a, b]:
		x.leave()
		x.queue_free()
	Router.go("res://scenes/main_menu.tscn", true)
	await get_tree().create_timer(0.8).timeout

## Online Phase 4: the dropped-player banner, and the host opening a saved
## online game again (same room, players get their teams back, a new laptop
## may take over a team, a new room when the old one is gone).
func _test_net4() -> void:
	if not _net_ready(): return
	get_tree().root.theme = UITheme.get_theme()
	SaveManager.delete_slot(SaveManager.AUTOSAVE)
	Career.wipe()
	var base := Net.relay_url()
	var s := _season(3, 6)
	s.screen = "fixtures"
	for i in 3: s.teams[i].participant = ["Hosty", "Asha", "Bilal"][i]
	Net.host(base, "Hosty", "tok-h9")
	check(await _wait_for(func(): return Net.status == "lobby"), "host room")
	var room := Net.code
	var a := _session("a", "tok-a9")
	var b := _session("b", "tok-b9")
	a.join(base, room, "Asha", "tok-a9")
	b.join(base, room, "Bilal", "tok-b9")
	await _wait_for(func(): return a.status == "lobby" and b.status == "lobby")
	var seats: Array = Net.lobby.seats
	Net.ask_claim(seats[0])
	a.ask_claim(seats[1])
	b.ask_claim(seats[2])
	await _wait_for(func(): return Net.seat_owner(seats[1]) != null and Net.seat_owner(seats[2]) != null)
	a.ask_ready(true)
	b.ask_ready(true)
	check(await _wait_for(func(): return Net.start_problem() == ""), "ready to start", Net.start_problem())
	Net.announce_start()
	Router.go("res://scenes/fixtures.tscn", true)
	await get_tree().create_timer(1.2).timeout
	# --- the game remembers its room and who plays which team
	var on = Game.state.get("online")
	check(on is Dictionary and on.code == room and String(on.key) != "", "the game keeps its room", str(on))
	var toks: Array = (on.players as Array).map(func(p): return p.token)
	toks.sort()
	eq(toks, ["tok-a9", "tok-b9", "tok-h9"], "and who plays in it")
	var saved := SaveManager.load_state(SaveManager.AUTOSAVE)
	check(saved.get("online") is Dictionary and saved.online.code == room, "the room is in the save")
	check(not NetSession.public_state(Game.state).has("online"), "players never get the room key")
	await _wait_for(func(): return a.game.size() > 0)
	check(not a.game.has("online"), "not even in their copy of the game")
	var sv := Net.saved_online_game()
	eq(sv.get("code", ""), room, "Play Together can offer to resume it")
	# --- a player drops: banner on the host's screen, and in the badge
	var dropped := []
	var back := []
	Net.player_dropped.connect(func(p): dropped.append(p.name))
	Net.player_back.connect(func(p): back.append(p.name))
	a.link.close()
	check(await _wait_for(func(): return dropped.has("Asha")), "the host hears that a player dropped")
	await get_tree().create_timer(0.4).timeout
	check(Net._banner.visible and Net._banner_text.text.contains("ASHA") and Net._banner_text.text.contains("LOST CONNECTION") and Net._banner_text.text.contains(room), "a banner says who dropped and the code to rejoin", Net._banner_text.text)
	eq(Net.away_names(), ["Asha"], "Asha is away")
	check(Net._badge.text.contains("1 AWAY"), "the badge counts who's away", Net._badge.text)
	await _shot("n4_dropped_banner")
	a.join(base, room, "Asha", "tok-a9")
	check(await _wait_for(func(): return back.has("Asha")), "and that they came back")
	await get_tree().create_timer(0.4).timeout
	check(Net._banner.visible and Net._banner_text.text.contains("IS BACK"), "the banner says they're back", Net._banner_text.text)
	await _shot("n4_back_banner")
	check(await _wait_for(func(): return not Net._banner.visible, 6.0), "the banner goes away by itself")
	eq(Net.away_names(), [], "nobody away")
	# --- a player's view when the host is gone (banner with LEAVE GAME)
	var keep_role := Net.role
	var keep_lobby := Net.lobby
	Net.role = "client"
	Net.lobby = {started = true, hostOnline = false, players = [], code = room}
	Net._refresh_banner()
	check(Net._banner.visible and Net._banner_text.text.contains("HOST HAS DISCONNECTED") and Net._banner_btn.visible, "players see that the host is gone, with a way out")
	await _shot("n4_host_gone_banner")
	Net.role = keep_role
	Net.lobby = keep_lobby
	Net._refresh_banner()
	check(not Net._banner.visible, "banner cleared")
	# --- the host's game closes without saying goodbye
	var a_ev := []
	a.game_event.connect(func(e, p): a_ev.append([e, p]))
	Net.link.close()
	Net._reset()
	Net._set_status("idle")
	check(await _wait_for(func(): return not a.lobby.get("hostOnline", true) and not b.lobby.get("hostOnline", true)), "players see the host go")
	Game.reset()
	Router.go("res://scenes/settings.tscn", true)
	await get_tree().create_timer(0.6).timeout
	check(SaveManager.load_state(SaveManager.AUTOSAVE).get("teams", []).size() == 3, "opening a screen from the home menu keeps the saved season")
	Router.go("res://scenes/online.tscn", true)
	await get_tree().create_timer(1.2).timeout
	var ol = get_tree().current_scene
	check(ol._resume_btn != null and not ol._resume_btn.disabled, "Play Together offers RESUME ONLINE")
	await _shot("n4_play_together_resume")
	ol._name.text = "Hosty"
	ol._resume()
	check(await _wait_for(func(): return _scene_is("lobby.tscn")), "resume -> the lobby")
	eq(Net.code, room, "the same room as before")
	check(Net.lobby.get("resumed", false) and Net.lobby.started, "a resumed, started game")
	check(await _wait_for(func(): return a.lobby.get("hostOnline", false) and b.lobby.get("hostOnline", false)), "players still in the room get the host back")
	check(await _wait_for(func(): return Net.away_names().is_empty() and Net.seat_owner(seats[1]).online and Net.seat_owner(seats[2]).online), "and their teams")
	check(await _wait_for(func(): return a_ev.any(func(x): return x[0] == "sync" and String(x[1].get("path", "")).ends_with("lobby.tscn"))), "they're told to wait in the lobby")
	eq(Game.state.teams.size(), 3, "the host's game is back")
	await get_tree().create_timer(1.0).timeout
	var lb = get_tree().current_scene
	eq(lb._start.text, "CONTINUE THE GAME  →", "the host continues instead of starting")
	check(not lb._start.disabled, "and may continue")
	await _shot("n4_resume_lobby_host")
	# --- Bilal is on another laptop now: the new laptop takes over his team
	b.leave()
	check(await _wait_for(func(): return not Net.seat_owner(seats[2]).online), "Bilal's old laptop is gone")
	var c := _session("c", "tok-c9")
	c.join(base, room, "Bilal", "tok-c9")
	check(await _wait_for(func(): return c.status == "lobby" and c.me() != null), "a new laptop may join a resumed game")
	eq(c.me().fid, "", "without a team at first")
	var c_sync := []
	c.game_event.connect(func(e, _p): c_sync.append(e))
	c.ask_claim(seats[1])
	await get_tree().create_timer(0.6).timeout
	eq(Net.seat_owner(seats[1]).token, "tok-a9", "it can't take a team whose player is back")
	c.ask_claim(seats[2])
	check(await _wait_for(func(): return Net.seat_owner(seats[2]) != null and Net.seat_owner(seats[2]).token == "tok-c9"), "it takes over the team that's missing")
	check(await _wait_for(func(): return c_sync.has("sync")), "and gets the game")
	check(Net._player("tok-b9") == null, "the old laptop's seat is given up")
	var toks2: Array = (Game.state.online.players as Array).map(func(p): return p.token)
	var want := ["tok-a9", "tok-c9", Net.my_token]
	want.sort()
	toks2.sort()
	eq(toks2, want, "the save knows the new laptop")
	lb._start_game()
	check(await _wait_for(func(): return _scene_is("fixtures.tscn")), "CONTINUE -> where the game was")
	check(not Net.lobby.has("resumed"), "the lobby is closed to new laptops")
	check(await _wait_for(func(): return a_ev.any(func(x): return x[0] == "goto" and String(x[1].get("path", "")).ends_with("fixtures.tscn"))), "players follow the host")
	var d := _session("d", "tok-d9")
	var d_end := []
	d.ended.connect(func(r): d_end.append(r))
	d.join(base, room, "Dev", "tok-d9")
	check(await _wait_for(func(): return d_end.has("started")), "strangers can't join once it continues")
	# --- the old room is gone: a new room
	Net.leave()
	for x in [a, c, d]:
		if x.online(): x.leave()
	await get_tree().create_timer(0.8).timeout
	Game.state.online.key = "not-the-key"
	Game.autosave()
	Net.resume(base, "Hosty", "tok-h9")
	check(await _wait_for(func(): return Net.status == "lobby"), "resume still opens a room")
	check(Net.code.length() == 4 and Net.code != room, "a new one when the old room can't be used", Net.code)
	eq(String(Game.state.online.code), Net.code, "the save remembers the new code")
	eq(SaveManager.load_state(SaveManager.AUTOSAVE).online.code, Net.code, "on disk too")
	check(Net.lobby.get("resumed", false) and Net.seat_owner(seats[1]) != null and not Net.seat_owner(seats[1]).online, "the teams wait for their players")
	Net.leave()
	# --- a new season forgets the room
	Game.prepare_new_season(["real"])
	check(not Game.state.has("online"), "a new season isn't an online game any more")
	for x in [a, b, c, d]: x.queue_free()
	Router.go("res://scenes/main_menu.tscn", true)
	await get_tree().create_timer(0.8).timeout

## Online Phase 5: Scout Mode online. This laptop hosts; two test sessions
## are the other laptops. Each laptop must get only its own secret card.
func _test_net5() -> void:
	if not _net_ready(): return
	get_tree().root.theme = UITheme.get_theme()
	SaveManager.delete_slot(SaveManager.AUTOSAVE)
	Career.wipe()
	var base := Net.relay_url()
	_auction_setup(3, _real().slice(0, 30), true)
	Net.host(base, "Hosty", "tok-h5")
	check(await _wait_for(func(): return Net.status == "lobby"), "host room")
	var room := Net.code
	var a := _session("a", "tok-a5")
	var b := _session("b", "tok-b5")
	a.join(base, room, "Asha", "tok-a5")
	b.join(base, room, "Bilal", "tok-b5")
	await _wait_for(func(): return a.status == "lobby" and b.status == "lobby")
	var seats: Array = Net.lobby.seats
	a.ask_claim(seats[0])
	b.ask_claim(seats[1])
	Net.ask_claim(seats[2])
	await _wait_for(func(): return Net.seat_owner(seats[0]) != null and Net.seat_owner(seats[1]) != null)
	a.ask_ready(true)
	b.ask_ready(true)
	check(await _wait_for(func(): return Net.start_problem() == ""), "Scout Mode game may start online", Net.start_problem())
	check(a.lobby.settings.get("scoutMode", false), "the lobby tells players it's Scout Mode")
	var a_ev := []
	var b_ev := []
	a.game_event.connect(func(e, _p): a_ev.append(e))
	b.game_event.connect(func(e, _p): b_ev.append(e))
	Net.apply_names_to_game()
	var r := Game.launch_season()
	eq(r.path, "res://scenes/scout_distribution.tscn", "the cards are dealt first")
	Net.announce_start()
	Router.go(r.path, true)
	await get_tree().create_timer(0.8).timeout
	var sd = get_tree().current_scene
	check(_scene_is("scout_distribution.tscn") and sd._online, "the host's card screen runs online")
	eq(Game.state.scout.assignments.size(), 3, "one card per team")
	eq(Net.saved_online_game().get("screen", ""), "scout-distribution", "the host can resume from the card deal")
	# --- every laptop gets only its own card
	var pub := NetSession.public_state(Game.state)
	check(pub.scout.assignments.all(func(x): return x.cardId == "" and not x.has("targetPlayerName")), "the game sent to everyone has every card sealed")
	check(await _wait_for(func(): return a.my_card.size() > 0 and b.my_card.size() > 0 and a.game.size() > 0 and b.game.size() > 0), "each laptop gets its card")
	for x in [[a, seats[0], "Asha"], [b, seats[1], "Bilal"]]:
		var s5: NetSession = x[0]
		var real := NetSession.card_of(Game.state, x[1])
		eq(s5.my_card.get("assignmentId", "?"), real.assignmentId, x[2] + " gets the card dealt to their team")
		var open_cards: Array = s5.game.scout.assignments.filter(func(c): return c.cardId != "")
		eq(open_cards.size(), 1, x[2] + "'s copy of the game holds one open card")
		eq(String(open_cards[0].teamId) if open_cards.size() else "", x[1], "and it's their own")
		var others: Array = Game.state.scout.assignments.filter(func(c): return c.teamId != x[1])
		var txt := JSON.stringify(s5.game)
		check(others.all(func(c): return not txt.contains(c.assignmentId) and (not c.has("targetPlayerName") or not txt.contains("\"targetPlayerName\":\"%s\"" % c.targetPlayerName))), x[2] + " can't find anyone else's card in the data")
	check(await _wait_for(func(): return a_ev.has("goto")), "players are sent to the card screen")
	# --- reading the cards
	check(sd._step.text == "0 / 3 READ", "nobody has read a card yet", sd._step.text)
	check(_press("REVEAL MY CARD"), "host reveals their own card")
	await get_tree().create_timer(0.6).timeout
	var mine := NetSession.card_of(Game.state, seats[2])
	check(sd._content.find_children("*", "Label", true, false).any(func(l): return l.text == ScoutMode.card(mine.cardId).title), "the host sees their card")
	await _shot("n5_host_card")
	check(_press("I'VE READ IT"), "and seals it")
	check(await _wait_for(func(): return Game.state.scout.get("readIds", []).has(seats[2])), "the host has read theirs")
	await get_tree().create_timer(0.3).timeout
	a.send_scout_read()
	check(await _wait_for(func(): return Game.state.scout.readIds.has(seats[0])), "a player's laptop says they've read theirs")
	check(await _wait_for(func(): return a.game.scout.get("readIds", []).has(seats[0]) and a_ev.has("scout")), "everyone hears who has read")
	check(a.game.scout.assignments.any(func(c): return c.teamId == seats[0] and c.cardId != ""), "a laptop keeps its own card when the game updates")
	await get_tree().create_timer(0.4).timeout
	eq(sd._step.text, "2 / 3 READ", "the host's screen counts them")
	var begin = sd.find_children("*", "BaseButton", true, false).filter(func(x): return String(x.text).contains("BEGIN THE AUCTION"))
	check(begin.size() == 1 and begin[0].disabled, "the auction waits for Bilal")
	await _shot("n5_host_waiting")
	# --- Bilal drops; the host may go on without him, his card waits
	b.link.close()
	check(await _wait_for(func(): return not Net.seat_owner(seats[1]).online), "Bilal drops")
	await get_tree().create_timer(0.5).timeout
	begin = sd.find_children("*", "BaseButton", true, false).filter(func(x): return String(x.text).contains("BEGIN THE AUCTION"))
	check(begin.size() == 1 and not begin[0].disabled, "the host may begin without a player who is away")
	check(sd._who.find_children("*", "Label", true, false).any(func(l): return l.text.contains("away")), "the screen says Bilal is away")
	await _shot("n5_host_bilal_away")
	b.my_card = {}
	b.join(base, room, "Bilal", "tok-b5")
	check(await _wait_for(func(): return Net.seat_owner(seats[1]).online and b.my_card.size() > 0), "Bilal rejoins and gets his card again")
	check(await _wait_for(func(): return b_ev.has("sync")), "and the card screen")
	b.send_scout_read()
	check(await _wait_for(func(): return Game.state.scout.readIds.size() == 3), "everyone has read their card")
	await get_tree().create_timer(0.4).timeout
	check(_press("BEGIN THE AUCTION"), "the host begins the auction")
	check(await _wait_for(func(): return _scene_is("auction.tscn")), "-> the auction")
	check(await _wait_for(func(): return String(a.game.get("screen", "")) == "auction" and a.game.scout.distributionComplete), "players get the auction")
	check(a.game.scout.assignments.filter(func(c): return c.cardId != "").size() == 1, "still only their own card during the auction")
	await get_tree().create_timer(1.0).timeout
	check(_press("MY CARD"), "MY CARD on the auction screen")
	await get_tree().create_timer(0.6).timeout
	await _shot("n5_auction_my_card")
	check(_press("CLOSE"), "and close it again")
	# --- hidden effects are hidden too
	var t := Game.state.duplicate(true)
	t.teams[1].squad.append({id = "x1", name = "Boosted Guy", scoutBoost = {attribute = "battingSkill", amount = 4}})
	t.scout.sponsoredSignings = [{teamIndex = 1, playerName = "Boosted Guy"}]
	t.activeMatch = {scoutBoostTeamIndices = [1]}
	var pt := NetSession.public_state(t)
	check(not JSON.stringify(pt).contains("\"scoutBoost\""), "a Breakout Star's boost isn't sent")
	eq(pt.scout.sponsoredSignings, [], "nor who the sponsor paid for")
	eq(pt.activeMatch.scoutBoostTeamIndices, [], "nor a Comeback Clause in play")
	t.scout.finalResult = {winner = 0}
	pt = NetSession.public_state(t)
	check(pt.scout.assignments.all(func(c): return c.cardId != ""), "once the champion is decided every laptop gets every card (the reveal)")
	# --- the hub: MY SECRET CARD
	Router.go("res://scenes/fixtures.tscn", true)
	await get_tree().create_timer(1.0).timeout
	check(_press("MY SECRET CARD"), "the hub has MY SECRET CARD online")
	await get_tree().create_timer(0.6).timeout
	await _shot("n5_hub_my_card")
	_press("CLOSE")
	Net.leave()
	for x in [a, b]:
		if x.online(): x.leave()
		x.queue_free()
	Router.go("res://scenes/main_menu.tscn", true)
	await get_tree().create_timer(0.8).timeout

## Scout Mode in three game windows on one PC (Online Phase 5): like --only=mp
## (same arguments), but the host starts a Scout Mode season from the lobby;
## every window opens its own card, the host begins the auction and each
## player looks at their card again from the auction screen.
func _test_mps() -> void:
	if not _net_ready(): return
	var role := ""
	var dir := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mp="): role = a.substr(5)
		if a.begins_with("--mpdir="): dir = a.substr(8)
	check(role in ["host", "p1", "p2"] and dir != "", "mps: role and shared folder given")
	if dir == "": return
	get_tree().root.theme = UITheme.get_theme()
	if role == "host": await _mps_host(dir)
	else: await _mps_player(dir, role)

## How many open (not sealed) cards this window's game holds, and its own.
func _mps_cards() -> Dictionary:
	var open: Array = Game.state.scout.get("assignments", []).filter(func(c): return String(c.get("cardId", "")) != "")
	var p = Net.me()
	var mine := NetSession.card_of(Game.state, String(p.fid) if p != null else "")
	return {open = open.size(), team = String(mine.get("teamId", "")), card = String(mine.get("cardId", "")), id = String(mine.get("assignmentId", ""))}

func _mps_host(dir: String) -> void:
	SaveManager.delete_slot(SaveManager.AUTOSAVE)
	Career.wipe()
	_auction_setup(3, _real().slice(0, 30), true)
	Net.host_game("Hosty")
	check(await _wait_for(func(): return Net.status == "lobby", 20), "host: room open")
	Router.go("res://scenes/lobby.tscn")
	await get_tree().create_timer(1.0).timeout
	var seats: Array = Net.lobby.seats
	Net.ask_claim(seats[2])
	_mp_write(dir, "code", {code = Net.code, p1 = seats[0], p2 = seats[1]})
	check(await _wait_for(func(): return Net.start_problem() == "", 120), "host: both players joined and are ready", Net.start_problem())
	await get_tree().create_timer(1.0).timeout
	await _shot("mps_host_lobby")
	get_tree().current_scene._start_game()
	check(await _wait_for(func(): return _scene_is("scout_distribution.tscn"), 15), "host: the cards are dealt")
	await get_tree().create_timer(1.5).timeout
	_press("REVEAL MY CARD")
	await get_tree().create_timer(1.0).timeout
	await _shot("mps_host_card")
	_press("I'VE READ IT")
	check(await _wait_for(func(): return Game.state.scout.get("readIds", []).size() == 3, 120), "host: both players read their cards on their own windows")
	await get_tree().create_timer(1.0).timeout
	await _shot("mps_host_all_read")
	_press("BEGIN THE AUCTION")
	check(await _wait_for(func(): return _scene_is("auction.tscn"), 15), "host: the auction begins")
	var got1 := await _mp_wait(dir, "p1_cards", 90)
	var got2 := await _mp_wait(dir, "p2_cards", 90)
	check(got1 and got2, "host: both players looked at their cards in the auction")
	for r in ["p1", "p2"]:
		var c := _mp_read(dir, r + "_cards")
		var real := NetSession.card_of(Game.state, String(c.get("team", "?")))
		eq(String(c.get("id", "")), String(real.get("assignmentId", "-")), "host: %s's window shows the card dealt to their team" % r)
		eq(int(c.get("open", -1)), 1, "host: and %s's window holds no other card" % r)
	_mp_write(dir, "finish", {})
	await get_tree().create_timer(2.0).timeout
	Net.leave()

func _mps_player(dir: String, role: String) -> void:
	var me_name := "Asha" if role == "p1" else "Bilal"
	check(await _mp_wait(dir, "code", 90), role + ": the host's room code")
	var info := _mp_read(dir, "code")
	Router.go("res://scenes/online.tscn")
	await get_tree().create_timer(1.5).timeout
	var ol = get_tree().current_scene
	ol._name.text = me_name
	ol._code.text = String(info.get("code", ""))
	ol._refresh()
	_press("JOIN GAME")
	check(await _wait_for(func(): return _scene_is("lobby.tscn"), 20), role + ": joined")
	await get_tree().create_timer(1.0).timeout
	Net.ask_claim(String(info.get(role, "")))
	check(await _wait_for(func(): return Net.me() != null and Net.me().fid == info.get(role, "?"), 10), role + ": took its team")
	await get_tree().create_timer(0.6).timeout
	_press("I'M READY")
	check(await _wait_for(func(): return _scene_is("scout_distribution.tscn"), 120), role + ": the card screen opens on its own window")
	check(await _wait_for(func(): return _mps_cards().card != "", 20), role + ": its card arrives")
	await get_tree().create_timer(1.5).timeout
	await _shot("mps_%s_sealed" % role)
	if role == "p2": await get_tree().create_timer(4.0).timeout   # the other one reads first
	_press("REVEAL MY CARD")
	await get_tree().create_timer(1.0).timeout
	await _shot("mps_%s_card" % role)
	_press("I'VE READ IT")
	await get_tree().create_timer(1.2).timeout
	await _shot("mps_%s_waiting" % role)
	check(await _wait_for(func(): return _scene_is("auction.tscn"), 120), role + ": follows the host into the auction")
	await get_tree().create_timer(2.0).timeout
	_press("MY CARD")
	await get_tree().create_timer(1.0).timeout
	await _shot("mps_%s_auction_card" % role)
	var c := _mps_cards()
	eq(c.open, 1, role + ": holds only its own card")
	eq(c.team, String(info.get(role, "")), role + ": for its own team")
	_mp_write(dir, role + "_cards", c)
	_press("CLOSE")
	await _mp_wait(dir, "finish", 120)
	Net.leave()

## Several game windows on one PC (Online Phase 4). Run three copies at once:
##   --only=mp --mp=host --profile=mphost --mpdir=DIR --relay=ws://127.0.0.1:8787
##   --only=mp --mp=p1   --profile=mp1    --mpdir=DIR --relay=...
##   --only=mp --mp=p2   --profile=mp2    --mpdir=DIR --relay=...
## They find each other through files in DIR (the room code), then play a
## whole match pressing only what is on their own screen: lineups, toss and
## fields on the players' windows. Player 2 drops and rejoins mid-match; the
## host's game then closes without warning and is opened again from its save.
func _test_mp() -> void:
	if not _net_ready(): return
	var role := ""
	var dir := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--mp="): role = a.substr(5)
		if a.begins_with("--mpdir="): dir = a.substr(8)
	check(role in ["host", "p1", "p2"] and dir != "", "mp: role and shared folder given")
	if dir == "": return
	get_tree().root.theme = UITheme.get_theme()
	if role == "host": await _mp_host(dir)
	else: await _mp_player(dir, role)

func _mp_write(dir: String, name: String, d: Dictionary) -> void:
	var f := FileAccess.open(dir + "/" + name + ".tmp", FileAccess.WRITE)
	f.store_string(JSON.stringify(d))
	f.close()
	DirAccess.rename_absolute(dir + "/" + name + ".tmp", dir + "/" + name + ".json")

func _mp_read(dir: String, name: String) -> Dictionary:
	var p := dir + "/" + name + ".json"
	if not FileAccess.file_exists(p): return {}
	var o = JSON.parse_string(FileAccess.get_file_as_string(p))
	return o if o is Dictionary else {}

func _mp_wait(dir: String, name: String, seconds: float) -> bool:
	return await _wait_for(func(): return FileAccess.file_exists(dir + "/" + name + ".json"), seconds)

## Press the first visible, enabled button whose text contains one of these.
func _try_press(labels: Array) -> String:
	var cs := get_tree().current_scene
	if cs == null: return ""
	for t in labels:
		for b in cs.find_children("*", "BaseButton", true, false):
			if not String(b.get("text") if b.get("text") else "").contains(t): continue
			if b.disabled or not b.is_visible_in_tree() or not _on_screen(b): continue
			b.pressed.emit()
			return t
	return ""

## What a window saw of the match.
func _mp_digest(ms) -> Dictionary:
	var sim: MatchSim = ms.sim
	var lr = Game.state.get("lastResult")
	return {first = sim.first_innings_score, innings = sim.innings, finished = sim.finished,
		balls = (sim.progress.get("deliveries", []) as Array).size(), result = JSON.stringify(sim.result, "", true),
		saved = JSON.stringify(lr, "", true) if lr is Dictionary else ""}

func _mp_host(dir: String) -> void:
	SaveManager.delete_slot(SaveManager.AUTOSAVE)
	Career.wipe()
	var s := _season(3, 6)
	s.screen = "fixtures"
	var f0: Dictionary = MatchFlow.fixtures(s)[0]
	var th := int(f0.home)
	var tb := int(f0.away)
	var t3 := 3 - th - tb
	var names := {th: "Asha", tb: "Bilal", t3: "Hosty"}
	for i in 3:
		s.teams[i].participant = names[i]
		s.config.participants[i] = names[i]
	Net.host_game("Hosty")
	check(await _wait_for(func(): return Net.status == "lobby", 20), "host: room open")
	Router.go("res://scenes/lobby.tscn")
	await get_tree().create_timer(1.0).timeout
	var seats: Array = Net.lobby.seats
	Net.ask_claim(seats[t3])
	_mp_write(dir, "code", {code = Net.code, p1 = seats[th], p2 = seats[tb]})
	check(await _wait_for(func(): return Net.start_problem() == "", 120), "host: both players joined from their windows and are ready", Net.start_problem())
	await get_tree().create_timer(1.0).timeout
	await _shot("mp_host_lobby")
	Net.announce_start()
	Router.go("res://scenes/fixtures.tscn")
	check(await _wait_for(func(): return _scene_is("fixtures.tscn"), 10), "host: hub")
	await get_tree().create_timer(2.5).timeout
	_press("Play next match")
	check(await _wait_for(func(): return _scene_is("comparison.tscn"), 10), "host: match preview")
	await get_tree().create_timer(2.5).timeout
	_press("SET THE LINEUPS")
	check(await _wait_for(func(): return _scene_is("lineup.tscn"), 10), "host: lineups")
	await get_tree().create_timer(2.0).timeout
	await _shot("mp_host_lineup_wait")
	check(await _wait_for(func(): return _scene_is("toss.tscn"), 120), "host: both players sent their lineups from their own windows")
	await get_tree().create_timer(1.5).timeout
	await _shot("mp_host_toss")
	check(await _wait_for(func(): return _scene_is("field_setup.tscn"), 120), "host: the players called the toss and chose")
	check(await _wait_for(func(): return _scene_is("match.tscn"), 120), "host: the bowling side set its field")
	await get_tree().create_timer(2.0).timeout
	var ms = get_tree().current_scene
	var dropped := []
	var back := []
	Net.player_dropped.connect(func(p): dropped.append(p.name))
	Net.player_back.connect(func(p): back.append(p.name))
	_press("SPEED")
	await get_tree().create_timer(0.3).timeout
	_press("SPEED")
	check(await _wait_for(func(): return dropped.size() > 0, 180), "host: hears a player drop mid-match")
	await get_tree().create_timer(0.6).timeout
	check(Net._banner.visible and Net._banner_text.text.contains("LOST CONNECTION"), "host: the banner says so")
	await _shot("mp_host_drop_banner")
	check(await _wait_for(func(): return back.size() > 0, 60), "host: the player comes back")
	check(await _wait_for(func(): return ms._done, 400), "host: the match finishes")
	await get_tree().create_timer(1.5).timeout
	await _shot("mp_host_result")
	var digest := _mp_digest(ms)
	_mp_write(dir, "host_match", digest)
	var got1 := await _mp_wait(dir, "p1_match", 90)
	var got2 := await _mp_wait(dir, "p2_match", 90)
	check(got1 and got2, "host: both players saw the match end on their windows")
	digest = _mp_read(dir, "host_match")   # compared as the same JSON
	eq(_mp_read(dir, "p1_match"), digest, "host: player 1 saw the same match, ball for ball")
	eq(_mp_read(dir, "p2_match"), digest, "host: player 2 (who dropped and came back) saw the same match")
	# the host's game closes without a goodbye
	Net.link.close()
	Net._reset()
	Net._set_status("idle")
	Game.reset()
	Router.go("res://scenes/main_menu.tscn")
	await get_tree().create_timer(6.0).timeout
	Router.go("res://scenes/online.tscn")
	await get_tree().create_timer(2.0).timeout
	var ol = get_tree().current_scene
	ol._name.text = "Hosty"
	ol._refresh()
	await _shot("mp_host_play_together")
	_press("RESUME ONLINE")
	check(await _wait_for(func(): return _scene_is("lobby.tscn"), 20), "host: RESUME ONLINE opens the lobby")
	check(await _wait_for(func(): return Net.away_names().is_empty() and Net.lobby.get("players", []).all(func(p): return p.online), 60), "host: both players are back", str(Net.away_names()))
	await get_tree().create_timer(2.0).timeout
	await _shot("mp_host_resume_lobby")
	_press("CONTINUE THE GAME")
	check(await _wait_for(func(): return _scene_is("gazette.tscn"), 15), "host: the game carries on from the save (the Gazette)")
	var end1 := await _mp_wait(dir, "p1_end", 90)
	var end2 := await _mp_wait(dir, "p2_end", 90)
	check(end1 and end2, "host: both players finished")
	_mp_write(dir, "finish", {})
	await get_tree().create_timer(2.0).timeout
	Net.leave()

func _mp_player(dir: String, role: String) -> void:
	var me_name := "Asha" if role == "p1" else "Bilal"
	check(await _mp_wait(dir, "code", 90), role + ": the host's room code")
	var info := _mp_read(dir, "code")
	Router.go("res://scenes/online.tscn")
	await get_tree().create_timer(1.5).timeout
	var ol = get_tree().current_scene
	ol._name.text = me_name
	ol._code.text = String(info.get("code", ""))
	ol._refresh()
	_press("JOIN GAME")
	check(await _wait_for(func(): return _scene_is("lobby.tscn"), 20), role + ": joined")
	await get_tree().create_timer(1.0).timeout
	Net.ask_claim(String(info.get(role, "")))
	check(await _wait_for(func(): return Net.me() != null and Net.me().fid == info.get(role, "?"), 10), role + ": took its team")
	await get_tree().create_timer(0.6).timeout
	_press("I'M READY")
	await get_tree().create_timer(0.8).timeout
	await _shot("mp_%s_lobby" % role)
	var did := {}
	var dropped := false
	var ms = null
	var end := Time.get_ticks_msec() + 600000
	while Time.get_ticks_msec() < end:
		await get_tree().create_timer(0.7).timeout
		var cs := get_tree().current_scene
		if _scene_is("match.tscn") and cs.sim != null:
			ms = cs
			if ms._done: break
			if role == "p2" and not dropped and ms.sim.innings == 1 and int(ms.sim.progress.get("legalBalls", 0)) >= 4:
				dropped = true
				Net.link.close()
				await get_tree().create_timer(3.0).timeout
				Net.join_game(String(info.code), me_name)
				continue
		for k in ["lineup.tscn", "toss.tscn", "field_setup.tscn", "match.tscn"]:
			if _scene_is(k) and not did.has(k):
				did[k] = true
				await get_tree().create_timer(1.6).timeout
				await _shot("mp_%s_%s" % [role, k.get_basename()])
		_try_press(["CONTINUE TO BOWLING PLAN", "SAVE MATCH PREPARATION", "CONFIRM XI", "HEADS", "BAT FIRST", "CONFIRM FIELD", "SET THE SECOND-INNINGS FIELD"])
	check(ms != null and ms._done, role + ": watched the match to the end on its own window")
	if role == "p2": check(dropped, "p2: dropped and rejoined mid-match")
	if ms == null: return
	await get_tree().create_timer(1.5).timeout
	await _shot("mp_%s_result" % role)
	_mp_write(dir, role + "_match", _mp_digest(ms))
	var r1 := await _wait_for(func(): return not Net.lobby.get("hostOnline", true), 90)
	check(r1, role + ": notices the host's game closed")
	await get_tree().create_timer(0.8).timeout
	var r2: bool = Net._banner.visible and Net._banner_text.text.contains("HOST HAS DISCONNECTED")
	check(r2, role + ": a banner says the host is gone")
	await _shot("mp_%s_host_gone" % role)
	var r3 := await _wait_for(func(): return _scene_is("lobby.tscn"), 90)
	check(r3, role + ": the host is back: everyone waits in the lobby")
	await get_tree().create_timer(2.0).timeout
	await _shot("mp_%s_resume_lobby" % role)
	var r4 := await _wait_for(func(): return _scene_is("fixtures.tscn"), 60)
	check(r4, role + ": the host continues: the player is back at the hub")
	var r5: bool = Net.me() != null and Net.me().fid == info.get(role, "?")
	check(r5, role + ": still playing the same team")
	await get_tree().create_timer(1.5).timeout
	await _shot("mp_%s_hub_after" % role)
	_mp_write(dir, role + "_end", {ok = r1 and r2 and r3 and r4 and r5})
	await _mp_wait(dir, "finish", 120)
	Net.leave()

## Online Phase 3, player side: this laptop is a player (Net = client) on the
## real match screens; a test session plays host and sends crafted events.
func _test_net3_player() -> void:
	if not _net_ready(): return
	get_tree().root.theme = UITheme.get_theme()
	var base := Net.relay_url()
	Career.wipe()
	var own := _season(2, 6)
	own.tournamentName = "MY OWN SEASON"
	var mine_before := Game.state
	var hs := _season(3, 6)
	hs.tournamentName = "HOST SEASON"
	for i in 3: hs.teams[i].participant = ["Hosty", "Krish", "Bilal"][i]
	Game.state = mine_before
	var me := 1
	var h := _session("h", "tok-h9")
	h.host(base, "Hosty", "tok-h9")
	await _wait_for(func(): return h.status == "lobby")
	h.lobby.seats = hs.config.franchiseIds.slice(0, 3)
	Net.join(base, h.code, "Krish", "tok-k9")
	await _wait_for(func(): return Net.status == "lobby")
	Net.ask_claim(hs.teams[me].id)
	await _wait_for(func(): return Net.me() != null and Net.me().fid == hs.teams[me].id)
	var acts := []
	h.action.connect(func(i, d): acts.append([i, d]))
	var act := func(kind: String) -> Array:
		for x in acts:
			if x[1].get("kind") == kind: return x
		return []
	h.lobby.started = true
	h.push_lobby()
	await _wait_for(func(): return Net.lobby.get("started", false))
	var send := func(e: String, p: Dictionary, full: bool) -> void:
		h.link.send(NetSession.pack(e, p, NetSession.public_state(hs) if full else {}), 0, true)
	MatchFlow.start_match(hs, me, 2, false, "")
	send.call("goto", {path = "res://scenes/comparison.tscn", eds = []}, true)
	check(await _wait_for(func(): return _scene_is("comparison.tscn"), 8), "player is called to the match")
	await get_tree().create_timer(1.2).timeout
	eq(Game.state.tournamentName, "HOST SEASON", "showing the host's game")
	check(not get_tree().current_scene.find_children("*", "BaseButton", true, false).any(func(x): return String(x.get("text")).contains("SET THE LINEUPS")), "only the host opens the lineups")
	# --- lineup: own team only
	hs.screen = "lineup"
	send.call("goto", {path = "res://scenes/lineup.tscn"}, true)
	check(await _wait_for(func(): return _scene_is("lineup.tscn"), 8), "lineups")
	await get_tree().create_timer(1.5).timeout
	var ln = get_tree().current_scene
	eq(ln._side, 0, "the player prepares their own team")
	check(ln._tabs.get_child(1).disabled, "the other team's tab is locked")
	check(String(ln.header.get_child(0).text).contains("MENU"), "BACK becomes the online menu")
	await _shot("n3_player_lineup")
	_press("CONTINUE TO BOWLING PLAN")
	await get_tree().create_timer(0.6).timeout
	_press("SAVE MATCH PREPARATION")
	check(await _wait_for(func(): return act.call("lineup").size() > 0), "the preparation goes to the host")
	var lp: Array = act.call("lineup")
	if lp.size():
		eq(lp[0], me, "for the player's own team")
		eq(Array(lp[1].d.lineup).size(), 6, "a full side")
	check(ln._sent, "then it waits for the other team")
	hs.activeMatch.netReady = [str(me)]
	send.call("lineup_in", {team = me}, true)
	await get_tree().create_timer(0.8).timeout
	await _shot("n3_player_lineup_wait")
	hs.activeMatch.erase("netReady")
	# --- toss: the player's team is at home, so it calls
	hs.activeMatch.prepared = true
	hs.screen = "toss"
	send.call("goto", {path = "res://scenes/toss.tscn"}, true)
	check(await _wait_for(func(): return _scene_is("toss.tscn"), 8), "toss")
	await get_tree().create_timer(1.5).timeout
	await _shot("n3_player_toss")
	_press("HEADS")
	check(await _wait_for(func(): return act.call("toss").size() > 0), "the call goes to the host")
	MatchFlow.call_toss(hs, "heads", 0.1)
	hs.activeMatch.tossWinner = me
	send.call("toss", {call = "heads"}, true)
	check(await _wait_for(func(): return Game.state.activeMatch.get("coinResult") != null), "the coin result arrives")
	await get_tree().create_timer(3.0).timeout
	_press("FIELD FIRST")
	check(await _wait_for(func(): return act.call("innings").size() > 0), "the choice goes to the host")
	MatchFlow.choose_innings(hs, "field")
	# --- field: the player's team bowls first
	send.call("goto", {path = "res://scenes/field_setup.tscn"}, true)
	check(await _wait_for(func(): return _scene_is("field_setup.tscn"), 8), "field setup")
	await get_tree().create_timer(1.5).timeout
	_press("CONFIRM FIELD")
	check(await _wait_for(func(): return act.call("field").size() > 0), "the field goes to the host")
	var fp: Array = act.call("field")
	check(fp.size() and Array(fp[1].get("pos", [])).size() > 0, "with the fielders")
	await get_tree().create_timer(0.4).timeout
	await _shot("n3_player_field_sent")
	# --- the match on the player's screen
	hs.activeMatch.fieldPositionsByTeam[str(me)] = fp[1].pos if fp.size() else []
	hs.matchCheckpoint = null
	hs.screen = "match"
	var sim := MatchFlow.make_sim(hs)
	hs.matchCheckpoint = sim.to_checkpoint()
	send.call("goto", {path = "res://scenes/match.tscn"}, true)
	check(await _wait_for(func(): return _scene_is("match.tscn"), 8), "match")
	await get_tree().create_timer(1.0).timeout
	var ms = get_tree().current_scene
	eq(ms._net, "client", "the player's screen follows the host's match")
	eq(ms.sim.pitch, sim.pitch, "same pitch as the host")
	check(not ms._pause_btn.visible and not ms._sim_btn.visible and not ms._speed_btn.visible, "only the host runs the clock")
	check(ms._field_btn.visible, "the bowling side may move its fielders")
	var ball := func() -> void:
		var pr: Dictionary = sim.progress
		var bats := sim.batters()
		var st: String = bats[pr.striker].name if pr.striker < bats.size() else "Striker"
		var ns: String = bats[pr.nonStriker].name if pr.nonStriker < bats.size() else ""
		var bw: String = sim.current_bowler().name
		var pos: Array = sim.field_positions if sim.field_positions.size() else MatchFlow.field_positions(sim.bowling_team().squad.slice(0, 11), null, "Balanced")
		var ev := sim.step()
		send.call("ball", {ev = ev, st = st, ns = ns, bw = bw, pos = pos, spd = 4.0, cp = sim.to_checkpoint()}, false)
	for i in 3: ball.call()
	check(await _wait_for(func(): return ms.sim.progress.deliveries.size() == sim.progress.deliveries.size() and ms._q.is_empty() and not ms._stadium.busy(), 25), "the player's screen plays the host's balls in order")
	eq(ms.speed, 4.0, "at the host's speed")
	await _shot("n3_player_match")
	ms._pick_bowler(1)
	check(await _wait_for(func(): return act.call("bowler").size() > 0), "the next bowler goes to the host")
	var nm := String(act.call("bowler")[1].get("name", "")) if act.call("bowler").size() else ""
	check(sim.next_over_choices().any(func(p): return p.name == nm), "a legal choice", nm)
	send.call("plan", {next = nm, cur = null}, false)
	check(await _wait_for(func(): return ms.sim.progress.get("nextBowler") == nm), "the plan shows on the player's screen")
	send.call("pause", {on = true}, false)
	check(await _wait_for(func(): return ms.paused and ms._live.text.contains("PAUSED")), "the host's pause stops the player's screen")
	send.call("pause", {on = false}, false)
	await _wait_for(func(): return not ms.paused)
	while sim.innings == 1: ball.call()
	send.call("break", {}, false)
	check(await _wait_for(func(): return ms.sim.innings == 2 and ms._overlay != null and not ms._overlay.get_meta("runs_clock", false), 90), "innings break on the player's screen")
	await get_tree().create_timer(0.8).timeout
	await _shot("n3_player_break")
	check(ms._overlay.find_children("*", "", true, false).any(func(x): return x is MatchNet.Waiting), "the other side sets the chase field: the player waits")
	sim.field_positions = MatchFlow.field_positions(sim.bowling_team().squad.slice(0, 11), null, "Defensive")
	send.call("field2", {cp = sim.to_checkpoint()}, false)
	check(await _wait_for(func(): return ms._overlay == null and not ms._awaiting_field2()), "the chase begins")
	sim.simulate_to_end()
	MatchFlow.complete_match(hs, sim.result)
	send.call("over", {result = sim.result, cp = sim.to_checkpoint(), eds = Career.editions(hs.tournamentId)}, true)
	check(await _wait_for(func(): return ms._done, 15), "the player sees the result")
	await get_tree().create_timer(1.6).timeout
	await _shot("n3_player_result")
	send.call("goto", {path = "res://scenes/gazette.tscn", eds = Career.editions(hs.tournamentId)}, true)
	await get_tree().create_timer(1.0).timeout
	check(_scene_is("match.tscn"), "the result stays up when the host moves on")
	_press("READ THE GAZETTE")
	check(await _wait_for(func(): return _scene_is("gazette.tscn"), 6), "the player reads the host's Gazette")
	await get_tree().create_timer(1.6).timeout
	await _shot("n3_player_gazette")
	Router.go("res://scenes/fixtures.tscn")
	check(await _wait_for(func(): return _scene_is("fixtures.tscn"), 6), "the player browses the hub")
	await get_tree().create_timer(1.2).timeout
	var fx0: Dictionary = MatchFlow.fixtures(Game.state)[0]
	get_tree().current_scene._play(int(fx0.home), int(fx0.away), false, "league:0")
	await get_tree().create_timer(0.6).timeout
	check(_scene_is("fixtures.tscn") and Game.state.get("activeMatch") == null, "players can't start a match")
	Router.go("res://scenes/main_menu.tscn")
	check(await _wait_for(func(): return _scene_is("main_menu.tscn"), 6), "main menu")
	await get_tree().create_timer(1.0).timeout
	await _shot("n3_player_menu")
	_press("BACK TO THE GAME")
	check(await _wait_for(func(): return _scene_is("fixtures.tscn"), 6), "the main menu sends a player back to the game")
	var ended := []
	Net.ended.connect(func(r): ended.append(r), CONNECT_ONE_SHOT)
	h.leave()
	check(await _wait_for(func(): return ended.size() > 0), "player told the host closed")
	eq(Game.state.tournamentName, "MY OWN SEASON", "the player's own season is back")
	check(not Career.is_guest() and Career.editions().is_empty(), "the host's newspapers never reach this laptop's career")
	check(await _wait_for(func(): return _scene_is("online.tscn"), 6), "back on Play Together")
	h.queue_free()

func _test_net_ui() -> void:
	if not _net_ready(): return
	get_tree().root.theme = UITheme.get_theme()
	var base := Net.relay_url()
	Settings.player_name = "Krish"
	Router.go("res://scenes/online.tscn", true)
	await _wait_for(func(): return get_tree().current_scene != null and get_tree().current_scene.name == "Online", 5.0)
	await get_tree().create_timer(1.2).timeout
	await _shot("net_online")
	var scene = get_tree().current_scene
	check(not scene._host_btn.disabled, "host button enabled with a name")
	check(scene._join_btn.disabled, "join needs a 4-letter code")
	scene._code.text = "ab1c"
	scene._code.text_changed.emit("ab1c")
	eq(scene._code.text, "ABC", "code keeps letters, upper case")
	scene._host()
	check(await _wait_for(func(): return get_tree().current_scene != null and get_tree().current_scene.name == "Lobby", 10.0), "host lands in the lobby")
	_auction_setup(4, _real().slice(0, 30))
	Net.sync_from_game()
	var a := _session("a", "tok-a2")
	a.join(base, Net.code, "Asha", "tok-a2")
	var b := _session("b", "tok-b2")
	b.join(base, Net.code, "Bilal", "tok-b2")
	await _wait_for(func(): return a.status == "lobby" and b.status == "lobby")
	await get_tree().create_timer(1.5).timeout
	var seats: Array = Net.lobby.seats
	a.ask_claim(seats[0])
	b.ask_claim(seats[1])
	Net.ask_claim(seats[3])
	await _wait_for(func(): return Net.seat_owner(seats[1]) != null)
	a.ask_ready(true)
	await get_tree().create_timer(0.8).timeout
	await _shot("net_lobby_host")
	scene = get_tree().current_scene
	check(scene._start.disabled, "start disabled with an open seat")
	check(scene._problem.text.contains("1 team"), "says one team needs a player", scene._problem.text)
	b.ask_ready(true)
	Game.configure_count(3)
	Net.sync_from_game()
	Net.ask_claim(seats[2])
	check(await _wait_for(func(): return not scene._start.disabled), "start enabled when all seated and ready", scene._problem.text)
	await _shot("net_lobby_ready")
	# Badge on another screen.
	Router.go("res://scenes/setup.tscn", true)
	await get_tree().create_timer(1.0).timeout
	check(Net._badge.visible and Net._badge.text.contains(Net.code), "online badge shows the room")
	await _shot("net_badge_setup")
	Router.go("res://scenes/lobby.tscn", true)
	await get_tree().create_timer(1.0).timeout
	scene = get_tree().current_scene
	scene._start_game()
	check(await _wait_for(func(): return a.lobby.get("started", false), 5.0), "start reaches players")
	await get_tree().create_timer(1.5).timeout
	check(get_tree().current_scene.name in ["Auction", "ScoutDistribution"], "host goes to the auction", get_tree().current_scene.name)
	await _shot("net_host_auction")
	Net.leave()
	for s in [a, b]:
		s.leave()
		s.queue_free()
	# Player's view: join a fresh room as the "real" Net.
	var h := _session("h", "tok-h3")
	_auction_setup(2, _real().slice(0, 30))
	h.host(base, "Hosty", "tok-h3")
	await _wait_for(func(): return h.status == "lobby")
	h.lobby.seats = ["csk", "mi"]
	h.lobby.settings = {teams = 2, squadSize = 6, purse = 10000, overs = 5, scoutMode = false, pool = 30}
	Net.join(base, h.code, "Krish", "tok-k3")
	await _wait_for(func(): return Net.status == "lobby")
	Router.go("res://scenes/lobby.tscn", true)
	await get_tree().create_timer(1.0).timeout
	Net.ask_claim("mi")
	h.ask_claim("csk")
	await _wait_for(func(): return Net.me() != null and Net.me().fid == "mi")
	await get_tree().create_timer(0.6).timeout
	await _shot("net_lobby_player")
	Net.ask_ready(true)
	await _wait_for(func(): return Net.me().ready)
	h.announce_start()
	check(await _wait_for(func(): return get_tree().current_scene._started_panel != null, 5.0), "player sees the started notice")
	await get_tree().create_timer(0.8).timeout
	await _shot("net_player_started")
	var ended := []
	Net.ended.connect(func(r): ended.append(r), CONNECT_ONE_SHOT)
	h.leave()
	check(await _wait_for(func(): return ended.size() > 0), "player told when host closes")
	await get_tree().create_timer(2.5).timeout
	eq(get_tree().current_scene.name, "Online", "player back on Play Together")
	check(get_tree().current_scene._status.text.contains("closed"), "Play Together says why", get_tree().current_scene._status.text)
	await _shot("net_closed")
	h.queue_free()

# ------------------------------------------------------------------ app icon (--only=icon)
## Paints the app icon pixel by pixel: gold-rimmed navy tile with a red
## cricket ball and stitched seam. Writes assets/icon.png and assets/icon.ico.
func make_icon() -> void:
	var n := 256
	var img := Image.create(n, n, false, Image.FORMAT_RGBA8)
	var c := Vector2(n / 2.0, n / 2.0)
	for y in n:
		for x in n:
			var p := Vector2(x + 0.5, y + 0.5)
			# rounded-square tile
			var q := (p - c).abs() - Vector2(n * 0.5 - 40, n * 0.5 - 40)
			var d := Vector2(maxf(q.x, 0), maxf(q.y, 0)).length() + minf(maxf(q.x, q.y), 0) - 36
			if d > 0.5: continue
			var col := Color("0c1630").lerp(Color("040710"), clampf(p.y / n, 0, 1))
			if d > -7: col = Color("f3b941").lerp(Color("b07a17"), p.y / n)  # gold rim
			# ball
			var bd := p.distance_to(c)
			var r := 84.0
			if bd < r:
				var lp := (p - c) / r
				var shade := clampf(0.55 + 0.45 * (-lp.x * 0.5 - lp.y * 0.7), 0.15, 1.0)
				col = Color("c8202f").darkened(1.0 - shade)
				var spec := clampf(1.0 - (p - (c + Vector2(-28, -32))).length() / 34.0, 0, 1)
				col = col.lerp(Color(1, 0.85, 0.85), spec * spec * 0.7)
				# seam: a gentle S-curve down the middle with stitch marks
				var seam_x := c.x + sin((p.y - c.y) / r * 1.4) * 14.0
				var sd := absf(p.x - seam_x)
				if sd < 4.5: col = Color("f6efe0").darkened(1.0 - shade * 0.9)
				elif sd < 13 and int(p.y) % 12 < 5: col = Color("f6efe0").darkened(1.0 - shade * 0.8)
			if bd >= r and bd < r + 3: col = col.lerp(Color(0, 0, 0), 0.6)
			col.a = clampf(0.5 - d, 0, 1)
			img.set_pixel(x, y, col)
	img.save_png("res://assets/icon.png")
	# .ico holding PNG images at every size Windows asks for
	var sizes := [16, 32, 48, 64, 128, 256]
	var pngs := []
	for s in sizes:
		var im := img.duplicate()
		im.resize(s, s, Image.INTERPOLATE_LANCZOS)
		pngs.append(im.save_png_to_buffer())
	var ico := PackedByteArray()
	ico.resize(6 + 16 * sizes.size())
	ico.encode_u16(0, 0); ico.encode_u16(2, 1); ico.encode_u16(4, sizes.size())
	var offset := ico.size()
	for i in sizes.size():
		var e := 6 + 16 * i
		ico[e] = sizes[i] % 256; ico[e + 1] = sizes[i] % 256; ico[e + 2] = 0; ico[e + 3] = 0
		ico.encode_u16(e + 4, 1); ico.encode_u16(e + 6, 32)
		ico.encode_u32(e + 8, pngs[i].size()); ico.encode_u32(e + 12, offset)
		offset += pngs[i].size()
	for p in pngs: ico.append_array(p)
	var f := FileAccess.open("res://assets/icon.ico", FileAccess.WRITE)
	f.store_buffer(ico)
	f.close()
	_log("icon written")

# ------------------------------------------------------------------ menu + setup journey (--only=menu)
func _open(path: String) -> Node:
	get_tree().change_scene_to_file(path)
	await get_tree().process_frame
	await get_tree().process_frame
	return get_tree().current_scene

func _key(ch: String) -> InputEventKey:
	var e := InputEventKey.new()
	e.pressed = true
	e.unicode = ch.unicode_at(0)
	e.keycode = OS.find_keycode_from_string(ch.to_upper())
	return e

# ------------------------------------------------------------------ frame timing (--only=perf)
var _marker := ""
var _frames: Array = []   # [ms, marker]
var _gpu: Array = []
var _cpu: Array = []

class _FrameProbe extends Node:
	var cb: Callable
	var _last := 0
	func _ready() -> void: process_mode = Node.PROCESS_MODE_ALWAYS
	func _process(_d: float) -> void:
		var t := Time.get_ticks_usec()
		if _last > 0: cb.call((t - _last) / 1000.0)
		_last = t

func _perf_report(name: String) -> void:
	var seg := _frames.filter(func(f): return f[1] == name)
	var gs := _gpu.filter(func(f): return f[1] == name)
	var cs := _cpu.filter(func(f): return f[1] == name)
	var g := 0.0
	for f in gs: g += f[0]
	var c := 0.0
	for f in cs: c += f[0]
	if gs.size(): _log("PERF %-14s gpu=%5.1fms cpu(process)=%5.1fms" % [name, g / gs.size(), c / maxi(1, cs.size())])
	if seg.is_empty(): return
	var ms: Array = seg.map(func(f): return f[0])
	ms.sort()
	var tot := 0.0
	for v in ms: tot += v
	var slow := ms.filter(func(v): return v > 25.0).size()
	_log("PERF %-14s frames=%4d avg=%5.1fms fps=%5.1f p99=%5.1fms max=%6.1fms >25ms=%d" % [name, ms.size(), tot / ms.size(), 1000.0 * ms.size() / tot, ms[int(ms.size() * 0.99)], ms[-1], slow])

func _test_perf() -> void:
	get_tree().root.theme = UITheme.get_theme()
	var keep: String = Settings.graphics
	var probe := _FrameProbe.new()
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	probe.cb = func(ms: float):
		_frames.append([ms, _marker])
		_gpu.append([RenderingServer.viewport_get_measured_render_time_gpu(get_viewport().get_viewport_rid()), _marker])
		_cpu.append([Performance.get_monitor(Performance.TIME_PROCESS) * 1000.0, _marker])
	get_tree().root.add_child.call_deferred(probe)
	_log("GPU: " + RenderingServer.get_video_adapter_name() + " · detected preset: " + Settings.detect_graphics())
	var warm := Control.new()
	warm.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	get_tree().root.add_child(warm)
	await FX.warm_up(warm)
	warm.queue_free()
	var marks := []
	for g in ["high", "balanced", "low"]:
		Settings.graphics = g
		Settings.apply()
		_marker = "menu-" + g
		marks.append(_marker)
		await _open("res://scenes/main_menu.tscn")
		await get_tree().create_timer(4.0).timeout
		var pool := [_p("Virat Kohli"), _p("Jasprit Bumrah")] + _real().slice(0, 24)
		var s := _auction_setup(3, pool)
		AuctionEngine.launch(s)
		_marker = "auction-" + g
		marks.append(_marker)
		var sc = await _open("res://scenes/auction.tscn")
		var a: Dictionary = s.auction
		var end := Time.get_ticks_msec() + 9000
		var rng := RandomNumberGenerator.new()
		rng.seed = 3
		var spikes := []
		while Time.get_ticks_msec() < end and a.phase != "done":
			var n0 := _frames.size()
			await get_tree().process_frame
			if _frames.size() > n0 and _frames[-1][0] > 50.0: spikes.append("%.0fms@%s" % [_frames[-1][0], a.phase])
			if a.phase == "sealed":
				if sc._sealed_state == "handover": sc._sealed_panel()
				elif sc._sealed_state == "panel": sc._seal_current()
			if a.phase == "traditional" and rng.randf() < 0.03:
				sc._unhandled_input(_key(["q", "w", "e"][rng.randi() % 3]))
		_log("PERF spikes >50ms in auction-%s: %s" % [g, ", ".join(spikes.slice(0, 12))])
		if g == "low": await _shot("perf_low_auction")
		if g == "high": await _shot("perf_high_auction")
	_marker = ""
	for m in marks: _perf_report(m)
	Settings.graphics = keep
	Settings.apply()

class _Stamp extends Node:
	var first := true
	var t := 0
	static var start := 0
	static var acc := 0.0
	func _process(_d: float) -> void:
		if first: start = Time.get_ticks_usec()
		else: acc += (Time.get_ticks_usec() - start) / 1000.0

func _gpu_avg(frames: int) -> String:
	var rid := get_viewport().get_viewport_rid()
	var g := 0.0
	var c := 0.0
	_Stamp.acc = 0.0
	var t0 := Time.get_ticks_usec()
	for i in frames:
		await get_tree().process_frame
		g += RenderingServer.viewport_get_measured_render_time_gpu(rid)
		c += RenderingServer.viewport_get_measured_render_time_cpu(rid) + RenderingServer.get_frame_setup_time_cpu()
	return "frame=%5.1fms gpu=%5.1fms render-cpu=%5.1fms scripts=%5.1fms" % [(Time.get_ticks_usec() - t0) / 1000.0 / frames, g / frames, c / frames, _Stamp.acc / frames]

func _test_perfx() -> void:
	get_tree().root.theme = UITheme.get_theme()
	RenderingServer.viewport_set_measure_render_time(get_viewport().get_viewport_rid(), true)
	var s1 := _Stamp.new(); s1.process_priority = -100000; s1.process_mode = Node.PROCESS_MODE_ALWAYS
	var s2 := _Stamp.new(); s2.first = false; s2.process_priority = 100000; s2.process_mode = Node.PROCESS_MODE_ALWAYS
	get_tree().root.add_child.call_deferred(s1)
	get_tree().root.add_child.call_deferred(s2)
	Settings.graphics = "high"
	Settings.apply()
	Engine.max_fps = 0
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	var st := _auction_setup(3, _real().slice(0, 24))
	AuctionEngine.launch(st)
	var sc = await _open("res://scenes/auction.tscn")
	await get_tree().create_timer(2.5).timeout
	sc._paused = true
	var env: Environment = sc.backdrop._env
	for k in 3:
		var t0 := Time.get_ticks_usec()
		Game.autosave()
		var t1 := Time.get_ticks_usec()
		var c := PlayerCard.create(_p("Virat Kohli"))
		sc.add_child(c)
		var t2 := Time.get_ticks_usec()
		JSON.stringify(Game.state)
		var t3 := Time.get_ticks_usec()
		sc._refresh()
		var t4 := Time.get_ticks_usec()
		c.queue_free()
		_log("autosave=%.1fms (stringify %.1fms) card=%.1fms refresh=%.1fms" % [(t1 - t0) / 1000.0, (t3 - t2) / 1000.0, (t2 - t1) / 1000.0, (t4 - t3) / 1000.0])
	_log("high (0.75 live) : %s" % await _gpu_avg(150))
	Settings.graphics = "balanced"; Settings.apply(); Engine.max_fps = 0
	_log("balanced 0.5@20Hz: %s" % await _gpu_avg(150))
	env.glow_enabled = false
	_log("  ... no glow    : %s" % await _gpu_avg(150))
	env.glow_enabled = true
	sc.backdrop._hz = 0
	sc.backdrop._vp.render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_log("balanced 0.5 live: %s" % await _gpu_avg(150))
	Settings.graphics = "low"; Settings.apply(); Engine.max_fps = 0
	_log("low              : %s" % await _gpu_avg(150))
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_ENABLED)
	Settings.graphics = "balanced"
	Settings.apply()

func _test_menu() -> void:
	get_tree().root.theme = UITheme.get_theme()
	SaveManager.delete_slot(SaveManager.AUTOSAVE)
	Game.reset()
	var menu = await _open("res://scenes/main_menu.tscn")
	await get_tree().create_timer(1.3).timeout
	await _shot("p3_menu_lights")
	await get_tree().create_timer(4.5).timeout
	await _shot("p3_menu")
	check(menu._seen_intro, "menu intro completes")
	menu._how_to_play()
	await get_tree().create_timer(1.0).timeout
	await _shot("p3_how_to_play")
	# --- setup rules (original configureCount / configureSize / purse / keys)
	Game.prepare_new_season(["real"])
	var setup = await _open("res://scenes/setup.tscn")
	Game.configure_count(4)
	var c := Game.cfg()
	eq(c.squadSize, 8, "4 teams -> squad 8")
	check(Game.requirements_valid(), "preset requirements valid")
	Game.configure_size(9)
	eq(c.squadSize, 11, "stepper from 8 jumps to 11")
	Game.configure_size(10)
	eq(c.squadSize, 11, "stepper down from 11 stays 11")
	Game.configure_size(15)
	eq(c.squadSize, 15, "quick pick 15")
	Game.configure_size(14)
	eq(c.squadSize, 11, "15 down -> 11")
	Game.configure_count(4)
	Game.set_purse_crore(0)
	eq(c.purse, 100, "purse floor 1 crore")
	Game.set_purse_crore(130)
	eq(c.purse, 13000, "130 crore")
	Game.set_requirement("Batter", 9)
	check(not Game.requirements_valid(), "bad requirements detected")
	await get_tree().process_frame
	check(setup._enter.disabled, "enter disabled with bad requirements")
	Game.configure_count(4)
	await get_tree().process_frame
	check(not setup._enter.disabled, "enter enabled again")
	check(Game.assign_key(0, 0, "w") != "", "duplicate key rejected")
	check(Game.assign_key(0, 0, "tab") != "", "reserved key rejected")
	# key capture through the real input path
	var cap: Button = setup._keys_grid.get_child(0).find_children("*", "Button", true, false)[0]
	setup._listen(0, 0, cap)
	setup._input(_key("z"))
	eq(c.keyMap[0][0], "z", "captured new BID key")
	eq(setup._keys_grid.get_child_count(), 4, "4 key cards")
	await get_tree().create_timer(1.2).timeout
	await _shot("p3_setup")
	Game.reset_keys()
	# --- pool builder (catalog order + packs)
	var pool = await _open("res://scenes/pool_builder.tscn")
	eq(pool._catalog.size(), 60, "real pack 60 by default")
	pool._toggle_pack("f1")
	check(pool._catalog[0].f1, "F1 pack players come before the real pack")
	var f1_count: int = pool._catalog.filter(func(p): return p.f1).size()
	eq(f1_count, 12, "all 12 F1 stars in pool")
	var ids := {}
	for p in pool._catalog: ids[p.id] = true
	eq(ids.size(), pool._catalog.size(), "pool unique")
	var victim: Dictionary = pool._catalog[0]
	pool._toggle_player(victim)
	check(not pool._catalog_ids.has(victim.id), "remove player")
	pool._toggle_player(victim)
	check(pool._catalog_ids.has(victim.id), "re-add player")
	var size_before: int = pool._catalog.size()
	pool._preset_name.text = "Test Pool"
	pool._save_preset()
	pool._toggle_pack("f1")
	pool._load_preset(1)
	eq(pool._catalog.size(), size_before, "saved pool reloads")
	pool._search.text = "kohli"
	pool._apply_filters()
	eq(pool._shown.text, "1 SHOWN", "search filter")
	pool._search.text = ""
	pool._apply_filters()
	await get_tree().create_timer(1.2).timeout
	await _shot("p3_pool")
	pool._preview(AuctionPacks.PACKS[11])
	await get_tree().create_timer(1.2).timeout
	await _shot("p3_pool_preview")
	pool._confirm_pool()
	eq(Game.state.selectedPool.size(), size_before, "pool stored")
	eq(c.franchiseIds.size(), 4, "franchises synced to team count")
	# --- franchises
	var fr = await _open("res://scenes/franchises.tscn")
	fr._toggle("rr")
	eq(c.franchiseIds.size(), 5, "select 5th")
	for id in ["rr", "gt", "kkr"]: fr._toggle(id)
	eq(c.franchiseIds.size(), 2, "down to 2")
	fr._toggle("dc")
	eq(c.franchiseIds.size(), 2, "cannot go below 2")
	for id in ["mi", "rcb"]: fr._toggle(id)
	eq(c.participants.size(), c.franchiseIds.size(), "names paired with seats")
	await get_tree().create_timer(1.2).timeout
	await _shot("p3_franchises")
	# --- controls
	var ct = await _open("res://scenes/controls.tscn")
	await get_tree().create_timer(0.8).timeout
	ct._unhandled_input(_key("q"))
	check(ct._feedback.text.contains("BID detected"), "key test detects BID")
	await get_tree().create_timer(0.2).timeout
	await _shot("p3_controls")
	# --- settings
	await _open("res://scenes/settings.tscn")
	await get_tree().create_timer(1.0).timeout
	await _shot("p3_settings")
	# --- lobby + continue
	await _open("res://scenes/franchises.tscn")
	await get_tree().create_timer(0.3).timeout
	get_tree().current_scene._launch()
	await get_tree().create_timer(1.6).timeout
	await _shot("p3_lobby")
	eq(Game.state.screen, "auction", "screen recorded")
	var saved := SaveManager.load_state(SaveManager.AUTOSAVE)
	eq(saved.get("screen"), "auction", "autosave remembers where you were")
	var menu2 = await _open("res://scenes/main_menu.tscn")
	check(menu2._can_continue(), "CONTINUE offered")
	await get_tree().create_timer(1.2).timeout
	await _shot("p3_menu_return")
	# Return visit: the tiles sit side by side and the menu rows stack, nothing piled up.
	var xs: Array = menu2._cards.get_children().map(func(c): return roundi(c.global_position.x))
	eq(xs.size(), 2, "two season tiles")
	check(xs[0] < xs[1] and xs[1] - xs[0] > 200, "return visit: tiles side by side", xs)
	var ys: Array = menu2._menu.get_children().map(func(c): return roundi(c.global_position.y))
	var stacked := ys.size() == 6
	for i in range(1, ys.size()): stacked = stacked and ys[i] - ys[i - 1] >= 50
	check(stacked, "return visit: six menu rows stacked", ys)
	eq(menu2._menu.get_child(0).title, "CONTINUE SEASON", "CONTINUE SEASON leads the menu")
	menu2._menu.get_child(2).grab_focus()
	await get_tree().create_timer(0.5).timeout
	await _shot("p3_menu_hover")

# ------------------------------------------------------------------ parse every script (--only=parse)
func _test_parse() -> void:
	for dir in ["res://scenes", "res://ui", "res://core", "res://core/data", "res://resources"]:
		for f in DirAccess.get_files_at(dir):
			if not f.ends_with(".gd"): continue
			var s: GDScript = load(dir + "/" + f)
			check(s != null and s.can_instantiate(), "script compiles: " + dir + "/" + f)


# ------------------------------------------------------------------ auction rules (--only=auction)
## Fresh season: n teams (default franchise order), given pool.
func _auction_setup(n: int, pool: Array, scout := false) -> Dictionary:
	Game.reset()
	Game.configure_count(n)
	var c := Game.cfg()
	Game.sync_franchises_to_count()
	Game.state.selectedPool = pool.duplicate(true)
	if scout:
		c.scoutMode = true
		Game.state.scout = ScoutMode.create_state(true)
	return Game.state

func _real() -> Array: return AuctionPacks.make_balanced_pack(PlayerDB.all().filter(func(p): return not p.f1), 60, 7)
func _p(name: String) -> Dictionary: return PlayerDB.by_name(name).duplicate(true)

func _settle_by_calls(s: Dictionary) -> Dictionary:
	for st in 4:
		var r := AuctionEngine.countdown_call(s, st)
		if r.has("settled"): return r
	return {}

func _test_auction() -> void:
	Career.wipe()   # test career only (SaveManager.dir is the autotest folder): tournament numbering starts at 01
	# --- launch (original launchAuction)
	var s := _auction_setup(4, _real())
	eq(AuctionEngine.launch(s), "", "launch ok")
	var a: Dictionary = s.auction
	eq(s.screen, "auction", "screen auction")
	eq(s.teams.size(), 4, "4 teams")
	check(s.teams.all(func(t): return t.budget == 13000 and t.squad.is_empty()), "fresh purses")
	check(s.teams.all(func(t): return t.has("smartSpending")), "normal mode has Smart Spending snapshot")
	eq(s.pool.size(), 60, "pool starts with all 60")
	eq(a.phase, "intro", "intro phase")
	eq(a.current.id, s.selectedPool[0].id, "first lot is first in pool")
	eq(a.eligible, [0, 1, 2, 3], "everyone eligible")
	eq(a.price, a.current.price, "price starts at base")
	check(s.tournamentId != "" and s.tournamentName == "Cricket Clash Tournament 01", "tournament named", s.tournamentName)
	# --- intro: traditional bids ignored before bidding opens
	eq(AuctionEngine.action(s, 0, "bid", 0).result, "ignored", "no bids during intro (traditional)")
	AuctionEngine.open_bidding(s)
	eq(a.phase, "traditional", "traditional phase")
	check(String(a.status).begins_with("OPEN BIDDING"), "open bidding status", a.status)
	var base: int = a.current.price
	var r := AuctionEngine.action(s, 1, "bid", 100)
	eq(r.result, "bid", "any eligible key can bid")
	eq(a.price, base, "first bid = base price")
	eq(a.bidder, 1, "bidder 1")
	eq(a.phase, "countdown", "countdown starts")
	eq(AuctionEngine.action(s, 1, "bid", 110).result, "ignored", "cannot outbid yourself")
	eq(AuctionEngine.action(s, 1, "pass", 110).result, "ignored", "highest bidder cannot pass")
	var rev: int = a.revision
	r = AuctionEngine.action(s, 0, "bid", 200)
	eq(a.price, base + CricketRules.bid_increment_lakhs(base), "raise by increment")
	check(a.revision > rev, "raise restarts the call")
	eq(AuctionEngine.countdown_call(s, 0).get("called"), true, "GOING ONCE")
	check(String(a.status).begins_with("GOING ONCE"), "status going once", a.status)
	AuctionEngine.countdown_call(s, 1)
	check(String(a.status).begins_with("GOING TWICE"), "going twice")
	AuctionEngine.countdown_call(s, 2)
	check(String(a.status).begins_with("GOING THRICE"), "going thrice")
	var price: int = a.price
	var lot: Dictionary = a.current
	r = AuctionEngine.countdown_call(s, 3)
	check(r.get("settled", false) and r.sold and r.team == 0, "hammer: sold to team 0")
	eq(a.phase, "sold", "sold phase")
	eq(s.teams[0].budget, 13000 - price, "purse charged")
	eq(s.teams[0].squad[0].id, lot.id, "player joins squad")
	eq(s.auctionRecords.size(), 1, "one record")
	eq(s.auctionRecords[0].purseAfter, 13000 - price, "record purseAfter")
	check(String(s.history[0]).begins_with("SOLD · %s → %s" % [lot.name, s.teams[0].name]), "history line", s.history[0])
	eq(AuctionEngine.settle(s, 0, price, null), {}, "settle duplicate guard")
	eq(s.teams[0].squad.size(), 1, "no double purchase")
	eq(s.pool.size(), 59, "lot removed from pool")
	# --- next lot: everyone passes -> unsold
	eq(AuctionEngine.next_player(s), "next", "next lot")
	check(String(a.status).contains("is up for auction"), "lot intro status")
	AuctionEngine.open_bidding(s)
	var lot2: Dictionary = a.current
	for i in 3: eq(AuctionEngine.action(s, i, "pass", 0).result, "pass", "pass %d" % i)
	eq(a.eligible, [3], "one team left in the room")
	check(not AuctionEngine.uncontested(s), "no bid yet: not a closing call")
	r = AuctionEngine.action(s, 3, "pass", 0)
	eq(r.result, "pass_settled", "last pass settles")
	check(not r.sold, "unsold")
	check(s.unsold.any(func(p): return p.id == lot2.id), "in unsold list")
	eq(s.auctionRecords[-1].status, "UNSOLD", "unsold record")
	# --- passes leave only the bidder -> countdown
	AuctionEngine.next_player(s)
	AuctionEngine.open_bidding(s)
	AuctionEngine.action(s, 2, "bid", 0)
	for i in [0, 1]: AuctionEngine.action(s, i, "pass", 0)
	eq(a.phase, "countdown", "still counting down")
	check(not AuctionEngine.uncontested(s), "a rival can still bid")
	eq(AuctionEngine.call_delay(s), AuctionEngine.CALL_DELAY_MS, "normal call pace")
	AuctionEngine.action(s, 3, "pass", 0)
	eq(a.eligible, [2], "only bidder left")
	check(AuctionEngine.uncontested(s), "nobody else can bid")
	eq(AuctionEngine.call_delay(s), AuctionEngine.FAST_CALL_MS, "calls speed up")
	var rv: int = a.revision
	check(AuctionEngine.hurry_calls(s) > rv, "hurry cancels the slow call")
	r = _settle_by_calls(s)
	check(r.sold and r.team == 2, "sold to the last bidder")
	# --- blocked bid (reserve rule) on a fresh lot
	AuctionEngine.next_player(s)
	AuctionEngine.open_bidding(s)
	var t1: Dictionary = s.teams[1]
	t1.budget = int(a.current.price) + 10   # cannot keep 30 lakh per remaining slot
	r = AuctionEngine.action(s, 1, "bid", 0)
	eq(r.result, "blocked", "reserve blocks the bid")
	check(String(a.status).begins_with("BID BLOCKED — DELHI CAPITALS CAN BID UP TO"), "blocked message", a.status)
	t1.budget = 13000
	# --- star lots: sealed bids (replaced the F1 lights race in v0.6.3)
	s = _auction_setup(3, [_p("Virat Kohli"), _p("Jasprit Bumrah")] + _real().slice(0, 10))
	AuctionEngine.launch(s)
	a = s.auction
	check(a.current.f1, "star lot first")
	eq(AuctionEngine.action(s, 0, "bid", 50).result, "ignored", "BID key does nothing on a star lot")
	eq(AuctionEngine.seal_bid(s, 0, int(a.current.price)).result, "ignored", "no sealing before the round opens")
	AuctionEngine.open_bidding(s)
	eq(a.phase, "sealed", "sealed-bid phase")
	eq(a.sealed.order, [0, 1, 2], "every team that can afford him bids, in seat order")
	var star: Dictionary = a.current
	var sbase := int(star.price)
	var steps := AuctionEngine.sealed_steps(s, 0)
	eq(steps[0], sbase, "ladder starts at base price")
	check(steps.size() > 4 and steps[1] == sbase + CricketRules.bid_increment_lakhs(sbase), "ladder follows the bid increments", steps.slice(0, 5))
	check(AuctionEngine.avail(s, s.teams, star, AuctionEngine.remaining(s), steps[-1], s.auctionRecords).has(0), "top of the ladder is still a legal bid")
	var over: int = steps[-1] + CricketRules.bid_increment_lakhs(steps[-1])
	check(not AuctionEngine.avail(s, s.teams, star, AuctionEngine.remaining(s), over, s.auctionRecords).has(0), "one step more would break the reserve")
	eq(AuctionEngine.sealed_turn(s), 0, "team 1 bids first")
	eq(AuctionEngine.seal_bid(s, 2, sbase).result, "ignored", "out of turn ignored")
	eq(AuctionEngine.seal_bid(s, 0, sbase + 1).result, "blocked", "off-ladder amount blocked")
	eq(AuctionEngine.seal_bid(s, 0, over).result, "blocked", "over the limit blocked")
	eq(AuctionEngine.seal_bid(s, 0, steps[2]).result, "sealed", "team 1 seals")
	check(not String(a.status).contains(CricketRules.format_currency(steps[2])), "status never shows a sealed amount", a.status)
	check(String(a.status).contains(s.teams[1].name), "status names the next team", a.status)
	eq(AuctionEngine.seal_bid(s, 0, steps[3]).result, "ignored", "one bid per team")
	eq(AuctionEngine.seal_bid(s, 1, 0).result, "sealed", "team 2 seals no bid")
	eq(a.phase, "sealed", "waiting for the last team")
	r = AuctionEngine.seal_bid(s, 2, steps[3])
	check(r.done, "last envelope closes the round")
	eq(a.phase, "reveal", "reveal phase")
	eq(a.sealed.winner, 2, "highest sealed bid leads")
	eq(int(a.sealed.price), steps[3], "price is the winner's own bid")
	eq(AuctionEngine.action(s, 0, "bid", 99).result, "ignored", "no raising after the envelopes close")
	r = AuctionEngine.finish_sealed(s)
	eq(r.result, "sealed_won", "hammer falls")
	check(r.sold and r.team == 2, "star goes to the highest bid")
	eq(a.phase, "sold", "sold after the reveal")
	eq(int(s.teams[2].budget), 13000 - steps[3], "winner pays their own bid")
	eq(int(s.teams[0].budget), 13000, "losing bid costs nothing")
	check(s.teams[2].squad.any(func(p): return p.id == star.id), "star joins the winner")
	eq(s.auctionRecords[-1].finalPrice, steps[3], "record at the sealed price")
	eq(s.auctionRecords[-1].sealedMargin, steps[3] - steps[2], "margin over the next bid recorded")
	eq(s.auctionRecords[-1].sealedBids, {s.teams[0].name: steps[2], s.teams[1].name: 0, s.teams[2].name: steps[3]}, "every envelope recorded")
	check(String(a.status).contains("sealed bid"), "status says sealed bid", a.status)
	eq(AuctionEngine.finish_sealed(s), {}, "reveal settles only once")
	# star lot 2: no bids -> unsold
	AuctionEngine.next_player(s)
	AuctionEngine.open_bidding(s)
	eq(a.current.name, "Jasprit Bumrah", "second star")
	eq(a.sealed.order.size(), 3, "fresh envelopes for the next star")
	for i in a.sealed.order.duplicate(): AuctionEngine.seal_bid(s, int(i), 0)
	eq(a.sealed.winner, null, "no bids, no winner")
	r = AuctionEngine.finish_sealed(s)
	eq(r.result, "sealed_unsold", "no bids -> unsold")
	check(s.unsold.any(func(p): return p.name == "Jasprit Bumrah"), "Bumrah unsold")
	eq(s.auctionRecords[-1].status, "UNSOLD", "unsold record")
	# a tie goes to the reaction showdown (lights, then the first BID after green)
	s = _auction_setup(3, [_p("Virat Kohli")] + _real().slice(0, 10))
	AuctionEngine.launch(s)
	a = s.auction
	AuctionEngine.open_bidding(s)
	var lad := AuctionEngine.sealed_steps(s, 0)
	AuctionEngine.seal_bid(s, 0, lad[4])
	AuctionEngine.seal_bid(s, 1, lad[2])
	AuctionEngine.seal_bid(s, 2, lad[4], func(): return 0.99)
	check(a.sealed.tie, "tie spotted")
	eq(a.sealed.tied, [0, 2], "only the tied teams go to the showdown")
	eq(a.sealed.winner, null, "no winner before the showdown")
	r = AuctionEngine.finish_sealed(s)
	check(r.get("showdown", false), "tie starts the showdown")
	eq(a.phase, "lights", "lights phase")
	eq(s.auctionRecords.size(), 0, "nothing sold yet")
	eq(AuctionEngine.showdown_press(s, 1, 100).result, "ignored", "a team that lost the envelopes cannot press")
	AuctionEngine.light_on(s, 3)
	AuctionEngine.go_green(s, 1000)
	eq(a.phase, "green", "green light")
	r = AuctionEngine.showdown_press(s, 2, 1234)
	eq(r.result, "showdown_won", "first press after green wins")
	check(r.sold and r.team == 2, "the presser takes the player", r)
	eq(int(r.reaction), 234, "reaction time measured from green")
	eq(int(s.teams[2].budget), 13000 - lad[4], "winner pays the tied sealed bid")
	eq(int(s.teams[0].budget), 13000, "the other tied team pays nothing")
	eq(s.auctionRecords[-1].sealedMargin, 0, "a tie has no margin")
	eq(s.auctionRecords[-1].get("reactionMs"), 234, "reaction recorded on the sale")
	check(String(a.status).contains("reaction showdown"), "status mentions the showdown", a.status)
	eq(AuctionEngine.showdown_press(s, 0, 1300).result, "ignored", "the showdown settles once")
	# false start: the team that jumps is out, the other tied team wins
	s = _auction_setup(3, [_p("Virat Kohli")] + _real().slice(0, 10))
	AuctionEngine.launch(s)
	a = s.auction
	AuctionEngine.open_bidding(s)
	lad = AuctionEngine.sealed_steps(s, 0)
	AuctionEngine.seal_bid(s, 0, lad[3])
	AuctionEngine.seal_bid(s, 1, lad[3])
	AuctionEngine.seal_bid(s, 2, 0)
	AuctionEngine.finish_sealed(s)
	AuctionEngine.light_on(s, 2)
	r = AuctionEngine.showdown_press(s, 0, 500)
	eq(r.result, "showdown_won", "a false start with two tied decides it")
	check(r.sold and r.team == 1, "the team that waited wins", r)
	eq(int(s.teams[1].budget), 13000 - lad[3], "at the tied price")
	check(String(a.status).contains("jumped the start"), "status explains the false start", a.status)
	# three-way tie: one false start, the other two race on
	s = _auction_setup(3, [_p("Virat Kohli")] + _real().slice(0, 10))
	AuctionEngine.launch(s)
	a = s.auction
	AuctionEngine.open_bidding(s)
	lad = AuctionEngine.sealed_steps(s, 0)
	for i in 3: AuctionEngine.seal_bid(s, i, lad[1])
	AuctionEngine.finish_sealed(s)
	eq(AuctionEngine.showdown_press(s, 1, 200).result, "false_start", "three tied: a false start only removes that team")
	eq(AuctionEngine.showdown_left(s), [0, 2], "two still in")
	eq(AuctionEngine.showdown_press(s, 1, 300).result, "ignored", "a team that jumped cannot press again")
	# a save during the showdown restarts the lights with everyone tied
	var copy0: Dictionary = s.duplicate(true)
	AuctionEngine.resume(copy0)
	eq(copy0.auction.phase, "lights", "save mid-showdown resumes the showdown")
	eq(AuctionEngine.showdown_left(copy0), [0, 1, 2], "lights restart with every tied team")
	AuctionEngine.go_green(s, 2000)
	r = AuctionEngine.showdown_press(s, 0, 2410)
	check(r.sold and r.team == 0 and int(r.reaction) == 410, "fastest of the rest wins", r)
	# a save taken during the old lights race reopens the lot as sealed bids
	s = _auction_setup(3, [_p("Virat Kohli")] + _real().slice(0, 10))
	AuctionEngine.launch(s)
	a = s.auction
	a.phase = "green"
	a.erase("sealed")
	AuctionEngine.resume(s)
	eq(a.phase, "intro", "old lights save restarts the lot")
	AuctionEngine.open_bidding(s)
	eq(a.phase, "sealed", "and goes to sealed bids")
	# a save mid-sealing keeps the envelopes already sealed
	AuctionEngine.seal_bid(s, 0, int(a.current.price))
	var copy: Dictionary = s.duplicate(true)
	AuctionEngine.resume(copy)
	eq(copy.auction.phase, "sealed", "resume keeps the sealed round")
	eq(AuctionEngine.sealed_turn(copy), 1, "and whose turn it is")
	# --- nobody can afford anyone: launch finishes immediately
	s = _auction_setup(2, _real())
	s.config.purse = 100
	AuctionEngine.launch(s)
	eq(s.screen, "completion", "instant finish when no team can buy")
	eq(s.auction.phase, "done", "phase done")
	eq(s.unsold.size(), 60, "everyone unsold")
	# --- save mid-countdown and resume
	s = _auction_setup(2, _real().slice(0, 20))
	AuctionEngine.launch(s)
	AuctionEngine.open_bidding(s)
	AuctionEngine.action(s, 0, "bid", 0)
	SaveManager.save_state("autotest_auction", s, "t")
	check(Game.load_slot("autotest_auction"), "load mid-auction")
	s = Game.state
	AuctionEngine.resume(s)
	eq(s.auction.phase, "countdown", "resumes in countdown")
	eq(s.auction.bidder, 0, "bidder restored as int")
	r = _settle_by_calls(s)
	check(r.get("sold", false) and r.team == 0, "loaded lot settles")
	SaveManager.delete_slot("autotest_auction")
	# --- scout distribution + launch (original beginScoutDistribution)
	s = _auction_setup(3, _real(), true)
	eq(AuctionEngine.begin_scout_distribution(s, func(): return randf()), "", "deal scout cards")
	eq(s.scout.assignments.size(), 3, "one card per seat")
	eq(s.screen, "scout-distribution", "distribution screen")
	eq(AuctionEngine.launch(s), "scout", "auction waits for the deck")
	var tid: String = s.tournamentId
	for i in 3:
		AuctionEngine.reveal_scout_card(s)
		check(s.scout.cardVisible, "card visible %d" % i)
		AuctionEngine.hide_scout_card(s)
	check(s.scout.distributionComplete, "deck sealed")
	eq(AuctionEngine.launch(s), "", "scout auction launches")
	eq(s.tournamentId, tid, "tournament id kept")
	check(s.teams.all(func(t): return not t.has("smartSpending")), "no Smart Spending in Scout Mode")
	# --- filled roles are skipped (house rule v0.4.2)
	_test_role_skip()
	# --- random full auctions: invariants
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	for run in 24:
		var n := 2 + run % 5
		var scout := run % 3 == 2
		var pool := _real() if run % 2 == 0 else [_p("Virat Kohli"), _p("Rohit Sharma"), _p("Jasprit Bumrah")] + _real()
		_sim_auction(n, pool, scout, rng, run)

func _of_role(role: String, n: int) -> Array:
	return PlayerDB.all().filter(func(p): return p.role == role and not p.f1 and p.price <= 100).slice(0, n).map(func(p): return p.duplicate(true))

## Sell the current lot to `team` at base price (open bidding, then the calls).
func _sell_to(s: Dictionary, team: int) -> void:
	AuctionEngine.open_bidding(s)
	var r := AuctionEngine.action(s, team, "bid", 0)
	check(r.result == "bid", "bid accepted for %s" % s.auction.current.name, r)
	_settle_by_calls(s)

func _test_role_skip() -> void:
	var pool := _of_role("Batter", 6) + _of_role("Wicketkeeper", 2) + _of_role("All-rounder", 2) + _of_role("Bowler", 4)
	var s := _auction_setup(2, pool)
	s.config.squadSize = 6
	s.config.requirements = {"Batter": 2, "Wicketkeeper": 1, "All-rounder": 1, "Bowler": 2}
	eq(AuctionEngine.launch(s), "", "role-skip launch")
	var a: Dictionary = s.auction
	eq(a.filledRoles, [], "nothing filled at the start")
	for k in 4:
		eq(a.current.role, "Batter", "batter lot %d" % (k + 1))
		_sell_to(s, k % 2)
		check(AuctionEngine.next_player(s) == "next", "next lot after batter %d" % (k + 1))
	check(AuctionEngine.role_filled(s, "Batter"), "both teams have 2 batters")
	eq(a.current.role, "Wicketkeeper", "skips the 2 spare batters, goes to wicketkeepers")
	var notes := AuctionEngine.take_announcements(s)
	eq(notes.size(), 1, "one announcement")
	check(notes.size() == 1 and String(notes[0]).contains("BATTERS") and String(notes[0]).contains("2 SKIPPED") and String(notes[0]).contains("WICKETKEEPERS"), "announcement text", notes)
	eq(AuctionEngine.take_announcements(s), [], "announced once")
	eq(s.pool.filter(func(p): return p.role == "Batter").size(), 2, "spare batters wait in the pool")
	_sell_to(s, 0)
	AuctionEngine.next_player(s)
	eq(a.current.role, "Wicketkeeper", "team 2 still needs a keeper")
	_sell_to(s, 1)
	AuctionEngine.next_player(s)
	eq(a.current.role, "All-rounder", "then all-rounders")
	_sell_to(s, 0); AuctionEngine.next_player(s)
	_sell_to(s, 1); AuctionEngine.next_player(s)
	for k in 4:
		eq(a.current.role, "Bowler", "bowler lot %d" % (k + 1))
		_sell_to(s, k % 2)
		var r := AuctionEngine.next_player(s)
		if k == 3: eq(r, "finish", "squads full: auction ends before the spare batters")
	eq(s.screen, "completion", "completion")
	eq(s.pool.map(func(p): return p.role), ["Batter", "Batter"], "spare batters were never called")
	for t in s.teams:
		for role in ["Batter", "Wicketkeeper", "All-rounder", "Bowler"]:
			eq(AuctionEngine.role_count(t, role), s.config.requirements[role], "%s has its %s quota" % [t.abbreviation, role])
	# second pass: when nobody needs what is left, skipped players are offered
	s = _auction_setup(2, _of_role("Batter", 7))
	s.config.squadSize = 6
	s.config.requirements = {"Batter": 2, "Wicketkeeper": 1, "All-rounder": 1, "Bowler": 2}
	AuctionEngine.launch(s)
	a = s.auction
	for k in 4:
		_sell_to(s, k % 2)
		AuctionEngine.next_player(s)
	eq(a.current.role, "Batter", "no keepers/all-rounders/bowlers left: spare batters still offered")
	check(AuctionEngine.take_announcements(s).is_empty(), "no skip message when nothing is skipped")

# ------------------------------------------------------------------ match day (--only=matchflow / matchui)
## A finished auction without bidding: n teams, squads dealt from a balanced
## pack, every signing recorded at base price (so Smart Spending is valid).
func _season(n: int, squad := 6, scout := false) -> Dictionary:
	var s := _auction_setup(n, _real(), scout)
	s.config.squadSize = squad
	s.config.requirements = CricketRules.recommended_requirements(squad)
	s.config.overs = 2
	if scout:
		AuctionEngine.begin_scout_distribution(s, func(): return 0.3)
		for i in n: AuctionEngine.hide_scout_card(s)
	AuctionEngine.launch(s)
	var pool: Array = s.selectedPool.duplicate()
	var k := 0
	for p in pool:
		var t: Dictionary = s.teams[k % n]
		if s.teams.all(func(x): return x.squad.size() >= squad): break
		if t.squad.size() < squad:
			t.squad.append(p)
			t.budget = int(t.budget) - int(p.price)
			s.auctionRecords.append({transactionId = "tx-%d" % k, playerId = p.id, playerName = p.name, winningTeam = t.name, winningBidder = t.participant, finalPrice = int(p.price), purseAfter = t.budget, status = "SOLD"})
		k += 1
	AuctionEngine.refresh_all(s, true)
	s.pool = []
	s.auction.phase = "done"
	s.screen = "completion"
	return s

## Toss, choose and play the active match to the end (default lineups).
func _play_active(s: Dictionary, choice := "bat") -> Dictionary:
	MatchFlow.call_toss(s, "heads", 0.2)
	MatchFlow.choose_innings(s, choice)
	var sim := MatchFlow.make_sim(s)
	var r := sim.simulate_to_end()
	MatchFlow.complete_match(s, r)
	return r

func _test_matchflow() -> void:
	var s := _season(4)
	check(s.teams.all(func(t): return t.squad.size() == 6), "4 squads of 6")
	check(s.teams.all(func(t): return t.smartSpending.calculated), "smart spending calculated")
	var fx := MatchFlow.fixtures(s)
	eq(fx.size(), 6, "round robin: 6 league matches for 4 teams")
	eq(MatchFlow.playoff_cards(s).size(), 3, "semis + final for 4 teams")
	check(not MatchFlow.playoff_cards(s)[0].enabled, "semis locked during the league")
	check(not MatchFlow.start_match(s, fx[1].home, fx[1].away, false, "league:1"), "only the next league fixture can start")
	check(MatchFlow.start_match(s, fx[0].home, fx[0].away, false, "league:0"), "first fixture starts")
	eq(s.screen, "comparison", "pre-match comparison first")
	var m := MatchFlow.am(s)
	var h := int(m.home)
	var a := int(m.away)
	check(s.teams[h].smartSpending.firstMatchStarted, "first match marked started")
	var hb: Dictionary = MatchFlow.team_bonus(s, h)
	var ss: Dictionary = s.teams[h].smartSpending
	var expect_bonus: bool = ss.eligible and (int(ss.chemistry) + int(ss.tactical)) > 0
	eq(hb.chemistry + hb.tactical > 0, expect_bonus, "bonus follows the Smart Spending reward")
	eq(m.lineups[str(h)].size(), 6, "lineup = whole squad of 6")
	check(not MatchFlow.needs_xi_step(s), "no XI step for 6-player squads (original bug fixed)")
	var ot := MatchFlow.ordered_team(s, h)
	eq(ot.squad.size(), 6, "ordered team has the XI")
	check(ot.squad.all(func(p): return p.has("canBowl") and p.has("bowlingPriority") and p.has("isStartingWicketkeeper")), "match flags on every player")
	var rev: Array = m.lineups[str(h)].duplicate()
	rev.reverse()
	m.lineups[str(h)] = rev
	m.wicketkeepers[str(h)] = rev[2]
	ot = MatchFlow.ordered_team(s, h)
	eq(ot.squad[0].name, rev[0], "batting order honoured")
	check(ot.squad[2].isStartingWicketkeeper and not ot.squad[0].isStartingWicketkeeper, "chosen keeper flagged")
	m.bowlingOptions[str(h)] = [rev[0]]
	ot = MatchFlow.ordered_team(s, h)
	check(ot.squad[0].canBowl and not ot.squad[1].canBowl, "bowling options honoured")
	MatchFlow.call_toss(s, "heads", 0.2)
	eq(m.coinResult, "heads", "coin lands heads")
	eq(int(m.tossWinner), h, "home called heads and won")
	MatchFlow.call_toss(s, "tails", 0.2)
	eq(int(m.tossWinner), a, "wrong call: away wins")
	MatchFlow.choose_innings(s, "field")
	eq(MatchFlow.batting_first(s), h, "away chose to field, home bats")
	eq(s.screen, "field", "field setup next")
	var roster: Array = MatchFlow.ordered_team(s, a).squad
	for preset in MatchFlow.FIELD_PRESETS:
		var pos := MatchFlow.field_positions(roster, roster[1].name, preset)
		eq(pos.size(), roster.size(), "%s: one marker per fielder" % preset)
		check(MatchFlow.outside_count(pos) <= MatchFlow.MAX_OUTSIDE, "%s preset respects the powerplay" % preset)
		eq(pos.filter(func(p): return p.role == "keeper").size(), 1, "%s: one keeper" % preset)
		eq(pos[-1].role, "bowler", "%s: last marker is the bowler" % preset)
	check(MatchFlow.outside_circle(50, 95) and not MatchFlow.outside_circle(50, 50), "30-yard circle test")
	m.fieldPositionsByTeam[str(a)] = MatchFlow.field_positions(roster, null, "Attacking")
	var sim := MatchFlow.make_sim(s)
	eq(sim.field_positions.size(), roster.size(), "sim uses the set field")
	for i in 7: sim.step()
	s.matchCheckpoint = sim.to_checkpoint()
	s.screen = "match"
	var score: int = sim.progress.score
	var balls: int = sim.progress.legalBalls
	SaveManager.save_state("autotest_match", s, "t")
	check(Game.load_slot("autotest_match"), "load mid-match")
	s = Game.state
	SaveManager.delete_slot("autotest_match")
	var sim2 := MatchFlow.make_sim(s)
	eq(sim2.progress.score, score, "score restored")
	eq(sim2.progress.legalBalls, balls, "balls restored")
	eq(sim2.innings, 1, "innings restored")
	var r := sim2.simulate_to_end()
	check(sim2.finished and r.has("winner"), "resumed match finishes")
	var winner := int(r.winner)
	var loser := a if winner == h else h
	var others := [0, 1, 2, 3].filter(func(i): return i != h and i != a)
	MatchFlow.complete_match(s, r)
	eq(s.screen, "gazette", "the Gazette comes next")
	eq(int(s.fixtureIndex), 1, "fixture index advances")
	eq(int(s.standings[winner].pts), 2, "winner gets 2 points")
	eq(int(s.standings[winner].w), 1, "winner W")
	eq(int(s.standings[loser].l), 1, "loser L")
	check(others.all(func(i): return int(s.standings[i].l) == 0 and int(s.standings[i].w) == 0), "teams not playing get no loss (original bug fixed)")
	check(s.teams[h].smartSpending.firstMatchCompleted and s.teams[a].smartSpending.firstMatchCompleted, "first match completed flags")
	check(s.playerStats.size() > 0, "season player stats recorded")
	check(s.fixtureResults.has("league:0"), "fixture result stored")
	eq(s.activeMatch, null, "active match cleared")
	check(s.lastResult.fixtureId == "league:0" and s.lastResult.has("innings"), "last result kept for the scorecard")
	for i in range(1, fx.size()):
		check(MatchFlow.start_match(s, fx[i].home, fx[i].away, false, "league:%d" % i), "league %d starts" % i)
		_play_active(s)
	eq(int(s.fixtureIndex), 6, "league complete")
	var total := 0
	for row in s.standings: total += int(row.w) + int(row.l)
	eq(total, 12, "6 matches = 6 wins + 6 losses")
	var cards := MatchFlow.playoff_cards(s)
	check(cards[0].enabled and not cards[1].enabled and not cards[2].enabled, "semi 1 opens first")
	var rk := MatchFlow.ranked(s)
	eq([cards[0].home, cards[0].away], [rk[0], rk[3]], "semi 1 = seeds 1 & 4")
	check(MatchFlow.start_match(s, cards[0].home, cards[0].away, true, cards[0].id), "semi 1 starts")
	_play_active(s)
	cards = MatchFlow.playoff_cards(s)
	check(cards[1].enabled and not cards[0].enabled, "semi 2 opens after semi 1")
	check(not MatchFlow.start_match(s, cards[0].home, cards[0].away, true, "playoff:semi-1"), "a played playoff cannot be replayed")
	MatchFlow.start_match(s, cards[1].home, cards[1].away, true, cards[1].id)
	_play_active(s, "field")
	eq(s.playoffWinners.size(), 2, "two semi-final winners")
	cards = MatchFlow.playoff_cards(s)
	check(cards[2].enabled, "final opens")
	eq(MatchFlow.champion(s), -1, "no champion before the final")
	MatchFlow.start_match(s, cards[2].home, cards[2].away, false, cards[2].id)
	check(MatchFlow.am(s).fixtureId == "playoff:final", "final is active")
	var fr := _play_active(s)
	eq(MatchFlow.champion(s), int(fr.winner), "final winner is champion")
	check(not MatchFlow.playoff_cards(s)[2].enabled, "final cannot be replayed")
	s = _season(3)
	var f3 := MatchFlow.fixtures(s)
	eq(f3.size(), 3, "3 teams: 3 league matches")
	for i in f3.size():
		MatchFlow.start_match(s, f3[i].home, f3[i].away, false, "league:%d" % i)
		_play_active(s)
	var c3 := MatchFlow.playoff_cards(s)
	eq(c3.size(), 1, "3 teams: final only")
	check(c3[0].enabled, "final opens after the league")
	s = _season(2)
	eq(MatchFlow.fixtures(s).size(), 1, "2 teams: one match")
	eq(MatchFlow.playoff_cards(s).size(), 0, "2 teams: no playoffs")
	MatchFlow.start_match(s, 0, 1, false, "league:0")
	var r2 := _play_active(s)
	eq(MatchFlow.champion(s), int(r2.winner), "2 teams: the decider crowns the champion")
	s = _season(2, 15)
	MatchFlow.start_match(s, 0, 1, false, "league:0")
	check(MatchFlow.needs_xi_step(s) and MatchFlow.has_impact_step(s), "15-player squads pick an XI and an impact player")
	var xi := MatchFlow.suggested_xi(s.teams[0].squad)
	eq(xi.size(), 11, "AI XI has 11")
	var xip: Array = s.teams[0].squad.filter(func(p): return xi.has(p.name))
	check(xip.any(func(p): return p.role == "Wicketkeeper" or p.get("wicketkeeping", 0) >= 65), "AI XI includes a keeper")
	eq(MatchFlow.batting_order(xip, "aggressive").size(), 11, "aggressive order keeps all 11")
	var bo := MatchFlow.bowling_order(xip)
	check(bo.all(func(n): return MatchFlow.is_bowling_option(xip.filter(func(p): return p.name == n)[0])), "bowling order = bowling options")
	var spin := MatchFlow.tactic_plan(bo, xip, "SPIN ATTACK")
	if xip.any(func(p): return MatchFlow.is_spinner(p) and bo.has(p.name)):
		check(MatchFlow.is_spinner(xip.filter(func(p): return p.name == spin[0])[0]), "spin attack opens with a spinner")
	s = _season(2, 6, true)
	for asg in s.scout.assignments: asg.cardId = "comeback-clause"
	MatchFlow.start_match(s, 0, 1, false, "league:0")
	var rr := _play_active(s)
	var lost := 1 - int(rr.winner)
	var asg_l: Dictionary = s.scout.assignments.filter(func(x): return int(x.teamIndex) == lost)[0]
	check(asg_l.get("comebackTriggerMatchId") == "league:0", "defeat triggers the comeback clause")
	check(s.scout.get("finalResult") != null, "2-team decider finalises Scout Mode")

## A player can actually see and click this control (on screen, not scrolled away).
func _on_screen(c: Control) -> bool:
	if c == null or not c.is_visible_in_tree(): return false
	var r := c.get_global_rect()
	if not get_viewport().get_visible_rect().encloses(r): return false
	var n: Node = c.get_parent()
	while n:
		if n is ScrollContainer and not (n as Control).get_global_rect().grow(2).encloses(r): return false
		n = n.get_parent()
	return true

func _scene_is(file: String) -> bool:
	var cs := get_tree().current_scene
	return cs != null and String(cs.scene_file_path).ends_with(file)

func _test_match_ui() -> void:
	get_tree().root.theme = UITheme.get_theme()
	SaveManager.delete_slot(SaveManager.AUTOSAVE)
	var s := _season(4)
	s.config.participants = ["Asha", "Ben", "Chen", "Dev"]
	for i in 4: s.teams[i].participant = s.config.participants[i]
	var fx = await _open("res://scenes/fixtures.tscn")
	await get_tree().create_timer(1.2).timeout
	await _shot("p5_fixtures")
	fx._play(MatchFlow.fixtures(s)[0].home, MatchFlow.fixtures(s)[0].away, false, "league:0")
	check(await _wait_for(func(): return _scene_is("comparison.tscn"), 4), "fixture opens the pre-match comparison")
	await get_tree().create_timer(1.4).timeout
	await _shot("p5_prematch")
	var ln = await _open("res://scenes/lineup.tscn")
	await get_tree().create_timer(0.8).timeout
	eq(ln.stage_id, "batting", "6-player squads start at the batting order")
	await _shot("p5_lineup_batting")
	var first: String = ln.orders[0][0]
	ln._move(0, 2)
	eq(ln.orders[0][2], first, "arrow move reorders the batting order")
	ln.active = 0
	ln.stage_id = "bowling"
	ln._render()
	await get_tree().create_timer(0.6).timeout
	await _shot("p5_lineup_bowling")
	ln._finish()
	var m := MatchFlow.am(s)
	check(m.prepared and m.lineups[str(int(m.home))][2] == first, "preparation saved into the match")
	check(await _wait_for(func(): return _scene_is("toss.tscn"), 4), "toss opens after the lineup")
	await get_tree().create_timer(1.0).timeout
	var ts = get_tree().current_scene
	await _shot("p5_toss_call")
	ts._call("heads")
	check(await _wait_for(func(): return m.get("coinResult") != null and not ts._busy, 5), "coin lands")
	await get_tree().create_timer(0.5).timeout
	await _shot("p5_toss_result")
	ts._choose("bat")
	check(await _wait_for(func(): return _scene_is("field_setup.tscn"), 4), "field setup opens")
	await get_tree().create_timer(1.0).timeout
	await _shot("p5_field")
	var fs = get_tree().current_scene
	var ed: FieldEditor = fs.find_children("*", "FieldEditor", true, false)[0]
	check(_on_screen(ed.confirm_btn), "field setup: CONFIRM is on screen", ed.confirm_btn.get_global_rect())
	ed._apply_preset("Defensive")
	await get_tree().process_frame
	check(ed.move_marker(ed.positions[3].player, 50, 98), "one fielder may go to the rope")
	var bad := 0
	for i in range(4, ed.positions.size()):
		if not ed.move_marker(ed.positions[i].player, 50, 98): bad += 1
	check(bad > 0, "powerplay limit blocks a third fielder outside the circle")
	check(MatchFlow.outside_count(ed.positions) <= MatchFlow.MAX_OUTSIDE, "never more than two outside")
	ed.undo()
	ed.confirmed.emit(ed.positions.duplicate(true))
	check(await _wait_for(func(): return _scene_is("match.tscn"), 4), "match starts")
	var ms = get_tree().current_scene
	check(await _wait_for(func(): return ms._stadium.phase == "shot", 6), "first delivery played")
	await _shot("p5_match_shot")
	# a boundary or wicket on the first ball shows a replay first
	var t2 := Time.get_ticks_msec()
	check(await _wait_for(func(): return ms.sim.progress.deliveries.size() >= 2 and ms._stadium.phase == "complete", 25), "two balls")
	_log("second ball after %.1f s; first was %s" % [(Time.get_ticks_msec() - t2) / 1000.0, ms.sim.progress.deliveries[0].outcome])
	await _shot("p5_match_live")
	ms._toggle_pause()
	var balls: int = ms.sim.progress.deliveries.size()
	await get_tree().create_timer(2.5).timeout
	eq(ms.sim.progress.deliveries.size(), balls, "pause stops play")
	ms._toggle_pause()
	ms._cycle_speed()
	ms._cycle_speed()
	eq(ms.speed, 4.0, "4x speed")
	check(await _wait_for(func(): return not ms._stadium.busy() and ms._overlay == null, 6), "ball settles")
	ms._cancel_jobs()
	var fake := {event = {kind = "runs", runs = 6, batterRuns = 6, direction = 40, batter = "Batter", bowler = "Bowler", legalBalls = 3, score = 12, wickets = 0},
		kind = "six", positions = ms._positions(), striker = "A", non_striker = "B", bowler = "C", bat_color = Color.RED, bowl_color = Color.BLUE, over = "0.3", score = "12/0"}
	ms._show_replay(fake, false)
	await get_tree().create_timer(1.4).timeout
	await _shot("p5_replay_six")
	ms._end_replay(false)
	ms._cancel_jobs()
	ms._show_replay({event = {kind = "wide", runs = 1, batterRuns = 0, direction = 0, batter = "A", bowler = "C", legalBalls = 3, score = 13, wickets = 0}, kind = "wide", positions = [], striker = "", non_striker = "", bowler = "", bat_color = Color.RED, bowl_color = Color.BLUE, over = "0.3", score = "13/0"}, false)
	await get_tree().create_timer(0.9).timeout
	await _shot("p5_replay_wide")
	ms._end_replay(false)
	check(await _wait_for(func(): return not ms._stadium.busy() and ms._overlay == null, 6), "ball settles again")
	ms._cancel_jobs()
	ms._edit_field()
	await get_tree().create_timer(0.8).timeout
	await _shot("p5_edit_field")
	var ed2: FieldEditor = ms._overlay.find_children("*", "FieldEditor", true, false)[0]
	check(_on_screen(ed2.confirm_btn), "edit field: SAVE is on screen", ed2.confirm_btn.get_global_rect())
	ed2.confirmed.emit(ed2.positions.duplicate(true))
	check(not ms.paused, "resumes after editing the field")
	check(await _wait_for(func(): return ms._overlay != null and ms.sim.innings == 2 and ms.sim.progress.legalBalls == 0 and not ms._overlay.get_meta("runs_clock", false), 90), "innings break")
	await get_tree().create_timer(0.6).timeout
	await _shot("p5_innings_break")
	ms._second_innings_field()
	await get_tree().create_timer(0.6).timeout
	var ed3: FieldEditor = ms._overlay.find_children("*", "FieldEditor", true, false)[0]
	check(_on_screen(ed3.confirm_btn), "second-innings field: CONFIRM is on screen", ed3.confirm_btn.get_global_rect())
	ed3.confirmed.emit(ed3.positions.duplicate(true))
	check(await _wait_for(func(): return ms.sim.progress.legalBalls >= 2 or ms._done, 30), "chase under way")
	check(ms._done or (s.matchCheckpoint is Dictionary and int(s.matchCheckpoint.innings) == 2), "checkpoint saved in innings 2")
	if not ms._done:
		ms._sim_to_end()
		ms._sim_to_end()
	check(await _wait_for(func(): return ms._done, 4), "sim to end finishes the match")
	await get_tree().create_timer(1.2).timeout
	await _shot("p5_match_over")
	eq(int(s.fixtureIndex), 1, "result recorded")
	await _open("res://scenes/results.tscn")
	await get_tree().create_timer(1.4).timeout
	await _shot("p5_results")
	await _open("res://scenes/fixtures.tscn")
	await get_tree().create_timer(1.0).timeout
	await _shot("p5_fixtures_after")
	s = _season(2, 15)
	MatchFlow.start_match(s, 0, 1, false, "league:0")
	var l2 = await _open("res://scenes/lineup.tscn")
	await get_tree().create_timer(0.8).timeout
	eq(l2.stage_id, "xi", "15-player squads start with the XI")
	l2.lineups[0] = MatchFlow.suggested_xi(s.teams[0].squad)
	l2._render()
	await get_tree().create_timer(0.5).timeout
	await _shot("p5_lineup_xi")
	l2.lineups[1] = MatchFlow.suggested_xi(s.teams[1].squad)
	l2._after_xi()
	eq(l2.stage_id, "impact", "then the impact player")
	await get_tree().create_timer(0.5).timeout
	await _shot("p5_lineup_impact")
	# bowling plan with real bowlers: options are visibly switched on
	l2.stage_id = "bowling"
	l2._render()
	await get_tree().create_timer(0.5).timeout
	check(l2.find_children("*", "Button", true, false).any(func(b): return b.text == "✓ BOWLS"), "selected bowlers are visibly marked")
	await _shot("p5_lineup_bowling15")
	# field setup with a full XI of 11
	for k in 2: l2.impacts[k] = s.teams[l2.idx[k]].squad.filter(func(p): return not l2.lineups[k].has(p.name))[0].name
	l2._finish()
	check(await _wait_for(func(): return _scene_is("toss.tscn"), 4), "toss for the 11-a-side match")
	await get_tree().create_timer(1.0).timeout
	MatchFlow.call_toss(s, "heads", 0.2)
	MatchFlow.choose_innings(s, "bat")
	var f11 = await _open("res://scenes/field_setup.tscn")
	await get_tree().create_timer(1.0).timeout
	var ed11: FieldEditor = f11.find_children("*", "FieldEditor", true, false)[0]
	eq(ed11.positions.size(), 11, "11 fielders placed")
	check(_on_screen(ed11.confirm_btn), "11 players: CONFIRM is on screen", ed11.confirm_btn.get_global_rect())
	await _shot("p5_field11")

# ------------------------------------------------------------------ everything fits the screen (--only=fit)
## Visible controls that stick out of the window (scrolled content is fine;
## so are decorations that nobody reads or clicks).
func _overflow(root: Node) -> Array:
	var out := []
	var vr := get_viewport().get_visible_rect().grow(1.5)
	for n in root.find_children("*", "Control", true, false):
		if not (n is Label or n is BaseButton or n is PanelContainer or n is FieldEditor or n is StadiumView): continue
		if not n.is_visible_in_tree() or n.size.x < 2 or n.size.y < 2: continue
		var scrolled := false
		var clipped := false
		var q: Node = n.get_parent()
		while q and q != root.get_parent():
			if q is ScrollContainer: scrolled = true
			if q is Control and q.clip_contents: clipped = true
			q = q.get_parent()
		var r: Rect2 = n.get_global_rect()
		if scrolled:
			# may scroll up / down, never sideways
			if r.end.x > vr.end.x: out.append("%s '%s' right=%d" % [n.get_class(), n.get("text") if n.get("text") else "", r.end.x])
		elif not clipped and not vr.encloses(r):
			out.append("%s '%s' %s" % [n.get_class(), n.get("text") if n.get("text") else "", r])
	return out

func _fits(root: Node, what: String) -> void:
	var o := _overflow(root)
	check(o.is_empty(), "fits the screen: " + what, "%d off: %s" % [o.size(), " | ".join(o.slice(0, 4))])

## Press the visible button whose text contains `text`, like a player would.
## Fails if it is missing, disabled or not fully on screen.
func _press(text: String) -> bool:
	for b in get_tree().current_scene.find_children("*", "BaseButton", true, false):
		if not String(b.get("text") if b.get("text") else "").contains(text): continue
		if b.disabled or not _on_screen(b): continue
		b.pressed.emit()
		return true
	check(false, "player can see and press '%s'" % text, get_tree().current_scene.scene_file_path)
	return false

## Fixtures -> match -> scorecard -> fixtures, pressing only visible buttons.
func _test_playthrough() -> void:
	get_tree().root.theme = UITheme.get_theme()
	for cfg in [[4, 8, 0], [2, 11, 0], [2, 15, 0], [2, 15, 7]]:
		var s := _fit_season(cfg[0], cfg[1])
		if cfg[2]: s.teams[1].squad = s.teams[1].squad.slice(0, cfg[2])   # one side bought far fewer players
		s.config.overs = 2
		var tag := "%d teams, squads of %d, second side %d: " % cfg
		await _open("res://scenes/fixtures.tscn")
		await get_tree().create_timer(1.4).timeout
		_press("Play next match")
		check(await _wait_for(func(): return _scene_is("comparison.tscn"), 5), tag + "pre-match")
		await get_tree().create_timer(1.8).timeout
		if cfg[2]: await _shot("play_short_prematch")
		_press("SET THE LINEUPS")
		check(await _wait_for(func(): return _scene_is("lineup.tscn"), 5), tag + "lineup")
		await get_tree().create_timer(1.8).timeout
		var ln = get_tree().current_scene
		if ln.stage_id == "xi":
			for k in 2:
				ln.active = k
				ln._render()
				await get_tree().create_timer(0.4).timeout
				_press("AI SUGGESTED XI")
				await get_tree().create_timer(0.4).timeout
			_press("CONFIRM BOTH XIs")
			await get_tree().create_timer(0.4).timeout
		if ln.stage_id == "impact":
			for k in 2:
				if MatchFlow.has_reserves(ln._team(k)): ln.impacts[k] = ln._team(k).squad.filter(func(p): return not ln.lineups[k].has(p.name))[0].name
			ln._render()
			await get_tree().create_timer(0.4).timeout
			_press("CONTINUE TO BATTING")
			await get_tree().create_timer(0.4).timeout
		if cfg[1] == 11: await _shot("play_lineup11")
		for label in ["CONFIGURE AWAY BATTING", "CONTINUE TO BOWLING", "CONFIGURE AWAY STRATEGY", "SAVE MATCH PREPARATION"]:
			_press(label)
			await get_tree().create_timer(0.5).timeout
		check(await _wait_for(func(): return _scene_is("toss.tscn"), 5), tag + "toss")
		await get_tree().create_timer(1.8).timeout
		_press("HEADS")
		await get_tree().create_timer(3.0).timeout
		# with uneven squads the short side (team 1) fields first
		_press("FIELD FIRST" if cfg[2] and int(s.activeMatch.tossWinner) == 1 else "BAT FIRST")
		check(await _wait_for(func(): return _scene_is("field_setup.tscn"), 5), tag + "field")
		if cfg[2]: eq(MatchFlow.make_sim(s).field_gap(), 11 - cfg[2], tag + "short side is penalised")
		await get_tree().create_timer(1.8).timeout
		if cfg[2]: await _shot("play_short_field")
		_press("CONFIRM FIELD")
		check(await _wait_for(func(): return _scene_is("match.tscn"), 5), tag + "match")
		await get_tree().create_timer(1.5).timeout
		var ms = get_tree().current_scene
		if cfg[2]: await _shot("play_short_match")
		_press("SPEED")
		_press("SPEED")
		check(await _wait_for(func(): return ms.sim.innings == 2 and ms._overlay != null and not ms._overlay.get_meta("runs_clock", false), 110), tag + "first innings plays out by itself")
		await get_tree().create_timer(0.8).timeout
		_press("SECOND-INNINGS FIELD")
		await get_tree().create_timer(0.8).timeout
		_press("START THE CHASE")
		check(await _wait_for(func(): return ms._done, 110), tag + "second innings plays out by itself")
		await get_tree().create_timer(1.0).timeout
		if cfg[0] == 4:
			_press("READ THE GAZETTE")
			check(await _wait_for(func(): return _scene_is("gazette.tscn"), 5), tag + "gazette")
			await get_tree().create_timer(2.6).timeout
			_press("CONTINUE TOURNAMENT")
		else:
			_press("VIEW SCORECARD")
			check(await _wait_for(func(): return _scene_is("results.tscn"), 5), tag + "scorecard")
			await get_tree().create_timer(1.8).timeout
			# a two-team season is one match: the trophy comes next
			_press("THE CHAMPIONSHIP")
			check(await _wait_for(func(): return _scene_is("finale.tscn"), 5), tag + "finale")
			await get_tree().create_timer(2.4).timeout
			_press("SEASON AWARDS")
			await get_tree().create_timer(2.2).timeout
			_press("RETURN TO FIXTURES")
		check(await _wait_for(func(): return _scene_is("fixtures.tscn"), 5), tag + "back at fixtures")
		eq(int(s.fixtureIndex), 1, tag + "match counted")
		await get_tree().create_timer(1.0).timeout

## Worst case: longest franchise and player names on both sides.
## Franchise HQ and Player Collection (--only=stage3).
func _test_stage3() -> void:
	get_tree().root.theme = UITheme.get_theme()
	SaveManager.delete_slot(SaveManager.AUTOSAVE)
	var s := _season(4, 8)
	# the first two league fixtures with team 0 are played: team 0 wins one, loses one
	var fx := MatchFlow.fixtures(s)
	var mine: Array = []
	for k in fx.size():
		if fx[k].home == 0 or fx[k].away == 0: mine.append(k)
	var last_played: int = mine[1]
	for k in range(0, last_played + 1):
		var f: Dictionary = fx[k]
		var w: int = f.home
		if f.home == 0 or f.away == 0: w = 0 if k == mine[0] else (f.away if f.home == 0 else f.home)
		s.fixtureResults["league:%d" % k] = {winner = w, comment = ""}
		var rows := MatchFlow.standings_rows(s).map(func(r): return r.duplicate())
		rows[w].w = int(rows[w].w) + 1; rows[w].pts = int(rows[w].pts) + 2
		var l: int = f.away if w == f.home else f.home
		rows[l].l = int(rows[l].l) + 1
		s.standings = rows
	s.fixtureIndex = last_played + 1
	s.playerStats = [{name = s.teams[0].squad[0].name, runs = 64, balls = 30, fours = 6, sixes = 4, wickets = 0, overs = 0.0, conceded = 0, catches = 1, playerOfMatch = true, awards = 1}]
	var HQ = load("res://scenes/hq.gd")
	HQ.team_idx = 0
	HQ.return_to = "res://scenes/fixtures.tscn"
	var hq = await _open("res://scenes/hq.tscn")
	await get_tree().create_timer(1.8).timeout
	await _shot("s3_hq")
	_fits(hq, "franchise HQ")
	eq(hq._results(0).size(), 2, "HQ: team 0 played both league matches")
	check(hq._results(0)[0].won and not hq._results(0)[1].won, "HQ: form reads W then L", hq._results(0))
	check(not hq._next(0).is_empty(), "HQ: next fixture found")
	_press(s.teams[1].abbreviation)
	check(await _wait_for(func(): return _scene_is("hq.tscn") and HQ.team_idx == 1, 5), "HQ: team tab switches team")
	await get_tree().create_timer(1.6).timeout
	await _shot("s3_hq_team2")
	_press("TOURNAMENT HUB")
	check(await _wait_for(func(): return _scene_is("fixtures.tscn"), 5), "HQ: back to the hub")
	await get_tree().create_timer(1.2).timeout
	_press("FRANCHISE HQ")
	check(await _wait_for(func(): return _scene_is("hq.tscn"), 5), "hub opens the HQ")
	# collection
	var CO = load("res://scenes/collection.gd")
	CO.return_to = "res://scenes/main_menu.tscn"
	var co = await _open("res://scenes/collection.tscn")
	await get_tree().create_timer(1.5).timeout
	await _shot("s3_collection")
	_fits(co, "player collection")
	eq(co._visible().size(), PlayerDB.all().size(), "collection lists every player")
	co._role = 4
	co._fill()
	check(co._visible().all(func(p): return p.role == "Bowler"), "role filter: bowlers only")
	co._sort.select(1)
	co._fill()
	var v: Array = co._visible()
	check(v.size() > 1 and int(v[0].batting) >= int(v[1].batting), "sort by batting")
	co._role = 0
	co._search.text = "kohli"
	co._fill()
	eq(co._visible().size(), 1, "search finds Kohli")
	co._search.text = ""
	co._sort.select(0)
	co._fill()
	var all: Array = co._visible()
	co._pick(all[1])
	co._toggle_compare(all[0])
	co._toggle_compare(all[1])
	await get_tree().create_timer(0.8).timeout
	check(not co._cmp_btn.disabled, "compare ready with two players")
	_press("COMPARE  →")
	await get_tree().create_timer(1.4).timeout
	await _shot("s3_compare")
	check(co._overlay != null, "compare overlay open")
	co._back()
	await get_tree().create_timer(0.5).timeout
	check(co._overlay == null and _scene_is("collection.tscn"), "Esc closes compare, stays on the collection")

## Stage 6: music engine (background synthesis, crossfades, ducking, per-screen
## soundtrack) and the tournament presentation banners (--only=stage6).
func _test_stage6() -> void:
	get_tree().root.theme = UITheme.get_theme()
	SaveManager.delete_slot(SaveManager.AUTOSAVE)
	# --- audio engine
	check(await _wait_for(func(): return AudioManager.names().has("menu_theme") and AudioManager.names().has("auction_theme") and AudioManager.names().has("anthem"), 20), "music loops synthesised in the background")
	for n in ["heartbeat", "qualified", "impact"]: check(AudioManager.names().has(n), "new sound: " + n)
	var master := AudioServer.get_bus_index("Master")
	check(AudioServer.get_bus_effect_count(master) >= 1 and AudioServer.get_bus_effect(master, 0) is AudioEffectHardLimiter, "limiter on the master bus")
	check(AudioServer.get_bus_effect(AudioServer.get_bus_index("SFX"), 0) is AudioEffectReverb, "stadium reverb on effects")
	var playing := func(): return AudioManager._music.filter(func(p): return p.playing).size()
	AudioManager.play_music("auction_theme", 0.3)
	await get_tree().create_timer(0.8).timeout
	eq(AudioManager.current_music(), "auction_theme", "auction music playing")
	eq(playing.call(), 1, "crossfade leaves one music player running")
	AudioManager.play_music("anthem", 0.3)
	AudioManager.play_music("menu_theme", 0.3)
	await get_tree().create_timer(0.8).timeout
	eq(playing.call(), 1, "rapid switching still leaves one player")
	check(AudioManager._music[AudioManager._music_i].stream == AudioManager._sfx.menu_theme, "the last request wins")
	await _wait_for(func(): return AudioManager._duck_db == 0.0, 6)   # a dip left over from earlier sections
	AudioManager.play("roar")
	await get_tree().create_timer(0.3).timeout
	check(AudioManager._duck_db < -6.0, "music ducks under the crowd roar", AudioManager._duck_db)
	check(await _wait_for(func(): return AudioManager._duck_db == 0.0, 5), "music comes back after", AudioManager._duck_db)
	AudioManager.play_music("", 0.2)
	await get_tree().create_timer(0.5).timeout
	eq(playing.call(), 0, "music fades out")
	var want := {"res://scenes/auction.gd": "auction_theme", "res://scenes/match.gd": "", "res://scenes/finale.gd": "anthem", "res://scenes/fixtures.gd": "menu_theme", "res://scenes/toss.gd": ""}
	for path in want:
		var o = load(path).new()
		eq(o._music(), want[path], "soundtrack of " + String(path).get_file())
		o.free()
	var mo = load("res://scenes/match.gd").new()
	check(mo._crowd() > 4.0, "the crowd is louder during a match")
	mo.free()
	# --- hub: qualification, playoffs, final (each shown once)
	check(MatchFlow.qualification(_season(4, 6)).is_empty(), "4 teams / 4 places: nobody is announced as qualified")
	var s6 := _season(6, 6)
	var total := MatchFlow.fixtures(s6).size()
	var set_pts := func(p: Array):
		s6.standings = []
		for i in 6: s6.standings.append({name = s6.teams[i].name, w = p[i] / 2, l = 0, pts = p[i]})
	s6.fixtureIndex = total - 3
	set_pts.call([16, 12, 8, 6, 2, 0])
	var banner := func(scr: Node) -> String:
		var b := scr.find_children("*", "StageBanner", true, false)
		return b[0].title if b.size() else ""
	var fx = await _open("res://scenes/fixtures.tscn")
	await get_tree().create_timer(0.9).timeout
	await _shot("s6_qualified")
	eq(banner.call(fx), "QUALIFIED", "a team clinching a playoff place is celebrated")
	check(s6.get("hubSeen", []).has("Q:" + s6.teams[0].name), "remembered as announced")
	fx = await _open("res://scenes/fixtures.tscn")
	await get_tree().create_timer(0.6).timeout
	eq(banner.call(fx), "", "not announced twice")
	s6.fixtureIndex = total
	set_pts.call([10, 8, 6, 4, 2, 0])
	fx = await _open("res://scenes/fixtures.tscn")
	await get_tree().create_timer(0.9).timeout
	await _shot("s6_playoffs")
	eq(banner.call(fx), "PLAYOFFS", "league over: the playoff line-up")
	s6.playoffWinners = [0, 1]
	s6.playedPlayoffMatchups = ["playoff:semi-1", "playoff:semi-2"]
	fx = await _open("res://scenes/fixtures.tscn")
	await get_tree().create_timer(0.9).timeout
	await _shot("s6_final")
	eq(banner.call(fx), "THE FINAL", "both semis played: the final is presented")
	_fits(fx, "hub with the final banner")
	# --- match intro card
	var s := _season(2, 11)
	MatchFlow.start_match(s, 0, 1, false, "league:0")
	MatchFlow.call_toss(s, "heads", 0.2)
	MatchFlow.choose_innings(s, "bat")
	var ms = await _open("res://scenes/match.tscn")
	await get_tree().create_timer(0.6).timeout
	await _shot("s6_match_intro")
	eq(banner.call(ms), "MATCH 1", "broadcast intro before the first ball")
	eq(ms.sim.progress.legalBalls, 0, "no ball bowled under the intro card")
	ms._cancel_jobs()
	MatchFlow.am(s).fixtureId = "playoff:final"
	ms = await _open("res://scenes/match.tscn")
	await get_tree().create_timer(0.6).timeout
	await _shot("s6_final_intro")
	eq(banner.call(ms), "THE FINAL", "the final gets its own intro")
	ms._cancel_jobs()

## Match Centre, squad balance and Tournament Centre additions (--only=stage4).
func _test_stage4() -> void:
	get_tree().root.theme = UITheme.get_theme()
	SaveManager.delete_slot(SaveManager.AUTOSAVE)
	# --- qualification maths
	var s6 := _season(6, 6)
	var q := MatchFlow.qualification(s6)
	check(q.values().all(func(x): return x == ""), "season start: nobody decided", q)
	var total := MatchFlow.fixtures(s6).size()
	var set_pts := func(p: Array):
		s6.standings = []
		for i in 6: s6.standings.append({name = s6.teams[i].name, w = p[i] / 2, l = 0, pts = p[i]})
	set_pts.call([10, 8, 6, 4, 2, 0])
	s6.fixtureIndex = total
	q = MatchFlow.qualification(s6)
	check(q[0] == "Q" and q[3] == "Q" and q[4] == "E" and q[5] == "E", "league over: top four in, two out", q)
	s6.fixtureIndex = total - 3
	set_pts.call([16, 12, 8, 6, 2, 0])
	q = MatchFlow.qualification(s6)
	check(q[0] == "Q", "a runaway leader is through early", q)
	check(q.values().count("Q") <= 4 and q.values().count("E") <= 2, "never more than the slots", q)
	# --- tournament hub: progress track, Q/E badges, projected bracket
	var fx = await _open("res://scenes/fixtures.tscn")
	await get_tree().create_timer(1.6).timeout
	await _shot("s4_hub")
	_fits(fx, "hub with progress track")
	fx.tab = 1
	fx._show_tab()
	await get_tree().create_timer(1.0).timeout
	await _shot("s4_bracket")
	check(fx.find_children("*", "Label", true, false).any(func(l): return String(l.text).begins_with("NOW: ")), "bracket shows who would play now")
	# --- squad balance on the XI step
	var s := _season(2, 15)
	MatchFlow.start_match(s, 0, 1, false, "league:0")
	var ln = await _open("res://scenes/lineup.tscn")
	await get_tree().create_timer(1.0).timeout
	eq(ln.stage_id, "xi", "15-player squads start with the XI")
	check(ln.find_children("*", "Label", true, false).any(func(l): return l.text == "TEAM BALANCE"), "team balance strip on the XI step")
	ln.lineups[0] = MatchFlow.suggested_xi(s.teams[0].squad)
	ln._render()
	await get_tree().create_timer(0.6).timeout
	await _shot("s4_xi")
	_fits(ln, "XI with team balance")
	# --- match centre moments
	for k in 2: ln.lineups[k] = MatchFlow.suggested_xi(s.teams[k].squad)
	ln._after_xi()
	var m := MatchFlow.am(s)
	for k in 2:
		m.lineups[str(k)] = ln.orders[k].duplicate()
		m.wicketkeepers[str(k)] = ln.keepers[k]
	MatchFlow.call_toss(s, "heads", 0.2)
	MatchFlow.choose_innings(s, "bat")
	var sim := MatchFlow.make_sim(s)
	var g := 0
	while not sim.finished and sim.progress.legalBalls < 9 and g < 200:
		sim.step()
		g += 1
	if sim.field_positions.is_empty(): sim.field_positions = MatchFlow.field_positions(sim.bowling_team().squad, null, "Balanced")
	s.matchCheckpoint = sim.to_checkpoint()
	var ms = await _open("res://scenes/match.tscn")
	ms._cancel_jobs()
	await get_tree().create_timer(1.2).timeout
	ms._cancel_jobs()
	var bs: Dictionary = ms.sim.progress.battingStats[0]
	bs.runs = 52
	bs.balls = 30
	ms._last_event = {kind = "runs", runs = 4, batterRuns = 4, batter = bs.name, bowler = "Somebody", direction = 30, legalBalls = 10, score = 60, wickets = 0}
	ms._on_ball_done()
	await get_tree().create_timer(0.7).timeout
	await _shot("s4_fifty")
	check(ms.stage.find_children("*", "EventSplash", true, false).any(func(e): return e.word == "FIFTY"), "crossing 50 shows the FIFTY splash")
	ms._cancel_jobs()
	await get_tree().create_timer(2.0).timeout
	ms._cancel_jobs()
	if ms._overlay: ms._close_overlay()
	ms._show_chart(1)
	await get_tree().create_timer(0.4).timeout
	check(ms._wheel.visible and not ms._worm.visible, "wagon wheel replaces the run chart")
	check(ms._partner.text.contains("("), "partnership shown", ms._partner.text)
	await _shot("s4_wheel")
	ms._innings_break()
	await get_tree().create_timer(1.0).timeout
	await _shot("s4_break")
	check(ms._overlay != null, "innings break card")
	_fits(ms._overlay, "innings break card")
	ms._cancel_jobs()
	# --- tied sealed bid -> reaction showdown on the auction screen
	var sa := _auction_setup(3, [_p("Virat Kohli")] + _real().slice(0, 12))
	sa.config.participants = ["Asha", "Ben", "Chen"]
	AuctionEngine.launch(sa)
	AuctionEngine.open_bidding(sa)
	var tl := AuctionEngine.sealed_steps(sa, 0)
	AuctionEngine.seal_bid(sa, 0, tl[2])
	AuctionEngine.seal_bid(sa, 1, tl[2])
	AuctionEngine.seal_bid(sa, 2, tl[1])
	var sc = await _open("res://scenes/auction.tscn")
	var aa: Dictionary = sa.auction
	check(await _wait_for(func(): return aa.phase == "lights", 12), "tie on the screen goes to the lights")
	check(await _wait_for(func(): return int(aa.lights) >= 3, 6), "red lights come on")
	await _shot("s4_showdown_lights")
	check(await _wait_for(func(): return aa.phase == "green", 8), "green light")
	await get_tree().create_timer(0.15).timeout
	await _shot("s4_showdown_green")
	sc._do_action(2, "bid")
	eq(aa.phase, "green", "a team outside the tie cannot take it")
	sc._do_action(1, "bid")
	check(await _wait_for(func(): return aa.phase == "sold", 3), "first BID after green settles the lot")
	check(sa.teams[1].squad.any(func(p): return p.name == "Virat Kohli"), "the faster tied team gets Kohli")
	eq(int(sa.teams[1].budget), 13000 - tl[2], "at the tied price")
	await get_tree().create_timer(0.6).timeout
	await _shot("s4_showdown_sold")

func _fit_season(n: int, squad: int) -> Dictionary:
	var s := _season(n, squad)
	s.config.overs = 20
	for i in n:
		s.teams[i].name = ["Royal Challengers Bengaluru", "Kolkata Knight Riders", "Lucknow Super Giants", "Sunrisers Hyderabad", "Chennai Super Kings", "Rajasthan Royals"][i]
		s.teams[i].participant = "A Very Long Player Name %d" % i
	return s

func _test_fit() -> void:
	get_tree().root.theme = UITheme.get_theme()
	SaveManager.delete_slot(SaveManager.AUTOSAVE)
	var win := get_window()
	for sz in [Vector2i(1600, 900), Vector2i(1280, 720), Vector2i(1366, 705), Vector2i(1440, 900), Vector2i(1024, 768)]:
		win.mode = Window.MODE_WINDOWED
		win.size = sz
		await get_tree().create_timer(0.5).timeout
		check(win.size == sz, "test window really is %s" % sz, win.size)
		var tag := "%dx%d " % [sz.x, sz.y]
		for variant in [[11, 0], [15, 0], [15, 6]]:
			var squad: int = variant[0]
			var s := _fit_season(2, squad)
			if variant[1]:
				for i in 2: s.teams[i].squad = s.teams[i].squad.slice(0, 15 if i == 0 else variant[1])
			var t2 := tag + "squad%d v %d " % [squad, variant[1] if variant[1] else squad]
			await _open("res://scenes/fixtures.tscn")
			await get_tree().create_timer(1.3).timeout
			_fits(get_tree().current_scene, t2 + "fixtures")
			await _open("res://scenes/hq.tscn")
			await get_tree().create_timer(1.3).timeout
			_fits(get_tree().current_scene, t2 + "franchise HQ")
			if squad == 15 and not variant[1]:
				await _open("res://scenes/collection.tscn")
				await get_tree().create_timer(1.0).timeout
				_fits(get_tree().current_scene, t2 + "player collection")
			MatchFlow.start_match(s, 0, 1, false, "league:0")
			await _open("res://scenes/comparison.tscn")
			await get_tree().create_timer(1.3).timeout
			_fits(get_tree().current_scene, t2 + "pre-match")
			if variant[1]: await _shot("fit_shortpre_%d" % sz.x)
			if squad == 11: await _shot("fit_prematch_%d" % sz.x)
			var ln = await _open("res://scenes/lineup.tscn")
			await get_tree().create_timer(1.3).timeout
			for st in ln._steps():
				ln.stage_id = st
				ln._render()
				await get_tree().create_timer(0.4).timeout
				_fits(ln, t2 + "lineup " + st)
			if squad == 15:
				for k in 2: ln.lineups[k] = MatchFlow.suggested_xi(s.teams[k].squad)
				ln._after_xi()
				for k in 2:
					if MatchFlow.has_reserves(s.teams[k]): ln.impacts[k] = s.teams[k].squad.filter(func(p): return not ln.lineups[k].has(p.name))[0].name
			var m := MatchFlow.am(s)
			for k in 2:
				m.lineups[str(k)] = ln.orders[k].duplicate()
				m.wicketkeepers[str(k)] = ln.keepers[k]
			await _open("res://scenes/toss.tscn")
			await get_tree().create_timer(1.3).timeout
			_fits(get_tree().current_scene, t2 + "toss call")
			MatchFlow.call_toss(s, "heads", 0.2)
			get_tree().current_scene._render()
			await get_tree().create_timer(0.5).timeout
			_fits(get_tree().current_scene, t2 + "toss result")
			MatchFlow.choose_innings(s, "bat")
			await _open("res://scenes/field_setup.tscn")
			await get_tree().create_timer(1.3).timeout
			_fits(get_tree().current_scene, t2 + "field setup")
			# the match, late in each innings, with a full log and a free hit
			for target in [1, 2]:
				var sim := MatchFlow.make_sim(s)
				var g := 0
				while not sim.finished and (sim.innings < target or sim.progress.legalBalls < 20) and g < 600:
					sim.step()
					g += 1
				if sim.finished: continue
				if sim.field_positions.is_empty(): sim.field_positions = MatchFlow.field_positions(sim.bowling_team().squad, null, "Balanced")
				sim.progress.freeHit = true
				sim.progress.log.append("19.6 · STUMPED · A Very Long Batter Surname Indeed OUT")
				s.matchCheckpoint = sim.to_checkpoint()
				var ms = await _open("res://scenes/match.tscn")
				ms._cancel_jobs()
				await get_tree().create_timer(1.3).timeout
				ms._cancel_jobs()
				_fits(ms.stage, t2 + "match innings %d" % target)
				var on_field: Array = ms._stadium._spots().map(func(p): return p.player) + [ms._stadium.bowler]
				var uniq := {}
				for nm in on_field: uniq[nm] = true
				eq(uniq.size(), on_field.size(), t2 + "nobody is on the ground twice")
				eq(on_field.size(), mini(11, sim.bowling_team().squad.size()), t2 + "the whole fielding side is on the ground")
				check(ms._stadium.size.x > 500 and ms._stadium.size.y > 300, t2 + "ground stays a playable size", ms._stadium.size)
				if variant[1]: check(ms._short.visible == (sim.bowling_team().squad.size() < 11), t2 + "short-handed warning only for the short side")
				if variant[1] and ms._short.visible: await _shot("fit_short_%d" % sz.x)
				if target == 2 and squad == 11: await _shot("fit_match_%d" % sz.x)
				ms._edit_field()
				await get_tree().create_timer(0.8).timeout
				_fits(ms._overlay, t2 + "edit field %d" % target)
				if target == 2 and squad == 11: await _shot("fit_edit_%d" % sz.x)
				ms._close_overlay()
				ms._innings_break()
				await get_tree().create_timer(0.6).timeout
				_fits(ms._overlay, t2 + "innings break")
				ms._second_innings_field()
				await get_tree().create_timer(0.6).timeout
				_fits(ms._overlay, t2 + "second-innings field")
				ms._close_overlay()
				var rep := {event = {kind = "runs", runs = 6, batterRuns = 6, direction = 40, batter = "Batter", bowler = "Bowler", legalBalls = 3, score = 12, wickets = 0}, kind = "six", positions = ms._positions(), striker = "A", non_striker = "B", bowler = "C", bat_color = Color.RED, bowl_color = Color.BLUE, over = "0.3", score = "12/0"}
				ms._show_replay(rep, false)
				await get_tree().create_timer(0.5).timeout
				_fits(ms._overlay, t2 + "replay")
				ms._end_replay(false)
				ms._cancel_jobs()
			var fin := MatchFlow.make_sim(s)
			fin.simulate_to_end()
			var ms2 = get_tree().current_scene
			ms2.sim = fin
			ms2._match_over()
			await get_tree().create_timer(0.8).timeout
			_fits(ms2._overlay, t2 + "match over")
			await _open("res://scenes/results.tscn")
			await get_tree().create_timer(1.3).timeout
			_fits(get_tree().current_scene, t2 + "scorecard")
			if squad == 11: await _shot("fit_results_%d" % sz.x)
	win.size = Vector2i(1600, 900)

# ------------------------------------------------------------------ gazette (ports lib/cricket-gazette.test.mjs)
const G_TEAMS := [
	{"index": 0, "name": "Royal Challengers Bengaluru", "abbreviation": "RCB", "color": "#c62828", "players": ["Virat Kohli", "Batter A", "Batter B"]},
	{"index": 1, "name": "Kolkata Knight Riders", "abbreviation": "KKR", "color": "#6f3c91", "players": ["Jasprit Bumrah", "Batter C", "Batter D"]}]

func _gc(n: String, runs := 0, balls := 0, out := false) -> Dictionary:
	return {name = n, runs = runs, balls = balls, fours = 0, sixes = 0, out = out}

func _gi(bat: int, score: int, wickets: int, balls: int, extra := {}) -> Dictionary:
	var d := {battingTeamIndex = bat, bowlingTeamIndex = 1 - bat, score = score, wickets = wickets, legalBalls = balls, battingStats = [], bowlingStats = {}, extras = 0,
		extrasBreakdown = {wides = 0, noBalls = 0, byes = 0, legByes = 0}, wicketsLog = [], deliveries = []}
	d.merge(extra, true)
	return d

func _g1() -> Dictionary: return _gi(0, 140, 4, 120, {battingStats = [_gc("Batter A", 40, 30), _gc("Batter B", 20, 18)], bowlingStats = {"Jasprit Bumrah": {runs = 20, wickets = 2, balls = 24}}})
func _g2() -> Dictionary: return _gi(1, 120, 6, 120, {battingStats = [_gc("Batter C", 40, 30), _gc("Batter D", 20, 18)], bowlingStats = {"Virat Kohli": {runs = 20, wickets = 2, balls = 24}}})

func _gr(over := {}) -> Dictionary:
	var r := {playerStats = [], winner = 0, home = 0, away = 1, score = 120, wickets = 6, target = 141, balls = 120,
		comment = "Royal Challengers Bengaluru win by 20 runs · 20.0 overs", history = [], battingStats = [], extras = 0, fallOfWickets = [],
		homeScore = 140, homeWickets = 4, awayScore = 120, awayWickets = 6, innings = [_g1(), _g2()]}
	r.merge(over, true)
	return r

func _gs(n: String, runs: int, balls: int, wickets := 0, overs := 0.0, conceded := 0, potm := false) -> Dictionary:
	return {name = n, runs = runs, balls = balls, fours = 0, sixes = 0, wickets = wickets, overs = overs, conceded = conceded, catches = 0, playerOfMatch = potm}

func _ge(r: Dictionary, o := {}) -> Dictionary:
	var tid: String = o.get("tournamentId", "season-a")
	var prev: Array = o.get("previousEditions", [])
	var input := {tournamentId = tid, tournamentName = "Tournament " + tid, matchId = o.get("matchId", "league:0"),
		editionNumber = prev.filter(func(e): return e.tournamentId == tid).size() + 1, playedAt = "2026-11-26T10:00:00", oversPerInnings = o.get("overs", 20),
		matchResult = r, teams = o.get("teams", G_TEAMS), standings = G_TEAMS.map(func(t): return {name = t.name, w = 0, l = 0, pts = 0}), previousEditions = prev,
		usedPlayerHeadlineIds = o.get("usedP", []), usedHeadlineIds = o.get("used", []), auctionPriceByPlayer = o.get("prices", {}),
		upcomingFixture = "Tournament complete", tournamentProgress = "1 completed match", isTournamentFinal = o.get("final", false)}
	return Gazette.create_edition(input).edition

func _test_gazette() -> void:
	var n := 0
	for l in GazetteData.EVENT_LINES.values(): n += l.size()
	check(n >= 30, "30+ general headlines", n)
	for f in GazetteData.HUMOUR: eq(GazetteData.HUMOUR[f].size(), 15, f + " has 15 lines")
	eq(GazetteData.HUMOUR.size(), 10, "10 franchises")
	eq(GazetteData.PLAYER_LINES.size(), GazetteData.FEATURED.size(), "a line set per featured player")
	for p in GazetteData.PLAYER_LINES:
		check(GazetteData.FEATURED.has(p), "featured " + p)
		for c in GazetteData.PLAYER_LABELS: check(GazetteData.PLAYER_LINES[p].has(c), "%s has a %s line" % [p, c])
	for f in Franchises.LIST: check(GazetteData.TEAM_TO_FRANCHISE.has(f.name) and GazetteData.CHAMPIONSHIP.has(f.name), "franchise lines for " + f.name)
	for t in GazetteData.EVENT_LINES: check(GazetteData.CATEGORY_LABELS.has(t), "label for " + t)
	eq(Gazette.hash32("a"), 3826002220, "FNV hash matches the original")
	# original test file
	var r := _gr({target = 259, innings = [_gi(0, 258, 5, 120, {battingStats = [_gc("Batter A", 80, 45)]}), _gi(1, 190, 8, 120, {battingStats = [_gc("Batter C", 60, 40)]})], comment = "Royal Challengers Bengaluru win by 68 runs · 20.0 overs"})
	eq(_ge(r).eventType, "total-250-plus", "250+")
	check(_ge(r).headline.contains("258") or _ge(r).headline.contains("250") or _ge(r).headline.contains("Two-fifty"), "250+ headline", _ge(r).headline)
	var cards := range(11).map(func(i): return _gc("Batter %d" % (i + 1), 22 if i == 0 else 0, 20 if i == 0 else 0, i < 10))
	r = _gr({innings = [_gi(0, 140, 6, 120, {battingStats = [_gc("Batter A", 40, 30)]}), _gi(1, 72, 10, 96, {battingStats = cards})], comment = "Royal Challengers Bengaluru win by 68 runs · 16.0 overs"})
	eq(_ge(r).eventType, "under-75-all-out", "sub-75 all out")
	var lb := {id = "last", batter = "Batter C", bowler = "Batter A", outcome = "FOUR · DRIVEN TO THE ROPE", runs = 4, extras = 0, legal = true, legalBalls = 30, teamScore = 101, wickets = 6, dismissal = null}
	r = _gr({winner = 1, target = 101, comment = "Kolkata Knight Riders win by 4 wickets · 5.0 overs", innings = [_gi(0, 100, 7, 30, {battingStats = [_gc("Batter A", 30, 18)]}), _gi(1, 101, 6, 30, {battingStats = [_gc("Batter C", 40, 24)], deliveries = [lb]})]})
	eq(_ge(r, {overs = 5}).eventType, "final-ball", "final ball chase")
	check(_ge(r, {overs = 5}).report.turningPoint.contains("four, driven to the rope at 4.6"), "chase turning point", _ge(r, {overs = 5}).report.turningPoint)
	eq(Gazette.fow_over(20), "3.2", "fow 3.2"); eq(Gazette.fow_over(32), "5.2", "fow 5.2")
	r = _gr({playerStats = [_gs("Virat Kohli", 101, 65, 0, 0.0, 0, true)], innings = [_gi(0, 180, 4, 120, {battingStats = [_gc("Virat Kohli", 101, 65)]}), _g2()]})
	eq(_ge(r).eventType, "century", "century"); check(_ge(r).headline.contains("Kohli"), "century headline names Kohli")
	eq(_ge(r).spotlight.playerOfMatch.name, "Virat Kohli", "player of the match")
	r = _gr({winner = 1, comment = "Kolkata Knight Riders win by 4 wickets · 20.0 overs", playerStats = [_gs("Jasprit Bumrah", 0, 0, 5, 4.0, 19, true)],
		innings = [_gi(0, 140, 10, 120, {battingStats = [_gc("Batter A", 30, 21)], bowlingStats = {"Jasprit Bumrah": {runs = 19, wickets = 5, balls = 24}}}), _gi(1, 141, 6, 120, {battingStats = [_gc("Batter C", 40, 30), _gc("Batter D", 20, 18)]})]})
	eq(_ge(r).eventType, "five-wicket-haul", "five-for")
	check(_ge(r).playerHeadlines.any(func(h): return h.playerName == "Jasprit Bumrah" and h.category == "FIVE-WICKET HAUL"), "five-for player headline")
	r = _gr({playerStats = [_gs("Virat Kohli", 0, 0)]})
	check(not _ge(r).playerHeadlines.any(func(h): return h.playerName == "Virat Kohli"), "no headline for a player who did nothing")
	r = _gr({playerStats = [_gs("Virat Kohli", 0, 1)], innings = [_gi(0, 140, 4, 120, {battingStats = [_gc("Virat Kohli", 0, 1, true)]}), _g2()]})
	var h: Array = _ge(r, {prices = {"Virat Kohli": 180}}).playerHeadlines.filter(func(x): return x.playerName == "Virat Kohli")
	check(h.size() == 1 and h[0].text.contains("₹1.8 crore") and h[0].text.contains("not the batter"), "premium duck joke", h)
	var paper := _ge(_gr())
	eq(paper.id, "season-a:league:0", "edition id")
	check(not Gazette.is_unique([paper], "season-a", "league:0") and Gazette.is_unique([paper], "season-a", "league:1"), "unique editions")
	var e1 := _ge(_gr({playerStats = [_gs("Virat Kohli", 88, 54, 0, 0.0, 0, true)]}), {tournamentId = "season-one"})
	var e2 := _ge(_gr({playerStats = [_gs("Jasprit Bumrah", 5, 4, 4, 4.0, 20, true)]}), {tournamentId = "season-two"})
	eq(Gazette.tournament_leaders([e1, e2], "season-one").orangeCap[0].name, "Virat Kohli", "leaders stay apart 1")
	eq(Gazette.tournament_leaders([e1, e2], "season-two").orangeCap[0].name, "Jasprit Bumrah", "leaders stay apart 2")
	eq(Gazette.tournament_leaders([e1, e2], "season-one").purpleCap.size(), 0, "no purple cap for 0 wickets")
	r = _gr({winner = 1, target = 221, comment = "Kolkata Knight Riders win by 4 wickets · 16.0 overs", innings = [_gi(0, 220, 5, 120, {battingStats = [_gc("Batter A", 80, 45)]}), _gi(1, 221, 6, 96, {battingStats = [_gc("Batter C", 72, 40)]})]})
	eq(_ge(r).eventType, "successful-200-chase", "200 chase beats lost 200")
	r = _gr({innings = [_gi(0, 230, 4, 120, {battingStats = [_gc("Batter A", 80, 45)]}), _gi(1, 220, 8, 120, {battingStats = [_gc("Batter C", 70, 40)]})], comment = "Royal Challengers Bengaluru win by 10 runs · 20.0 overs"})
	eq(_ge(r).eventType, "lost-200-plus", "lost with 200")
	lb = {id = "last", batter = "Batter C", bowler = "Batter A", outcome = "RUN OUT · Batter C OUT", runs = 0, extras = 0, legal = true, legalBalls = 120, teamScore = 149, wickets = 10, dismissal = "run out"}
	r = _gr({comment = "Royal Challengers Bengaluru win by 1 run · 20.0 overs", innings = [_gi(0, 150, 5, 120, {battingStats = [_gc("Batter A", 40, 30)]}), _gi(1, 149, 10, 120, {battingStats = [_gc("Batter C", 40, 30)], deliveries = [lb]})]})
	eq(_ge(r).eventType, "final-ball", "final ball defended, 1 run")
	eq(_ge(_gr()).eventType, "result", "neutral result"); eq(_ge(_gr()).playerHeadlines.size(), 0, "no player lines")
	var fin := [{"index": 0, "name": "Gujarat Titans", "abbreviation": "GT", "color": "#1c75bc", "players": ["Batter A"]}, {"index": 1, "name": "Chennai Super Kings", "abbreviation": "CSK", "color": "#f4c21b", "players": ["Batter C"]}]
	var fe := _ge(_gr(), {teams = fin, final = true, matchId = "playoff:final"})
	check(fe.isTournamentFinal and fe.champion.name == "Gujarat Titans", "final crowns the winner")
	eq(fe.championshipHeadline, "THE DHOKLA TITANS WIN THE CHAMPIONSHIP", "franchise championship line")
	check(not paper.isTournamentFinal and paper.championshipHeadline == null, "league edition is no final")
	# corrections
	r = _gr({comment = "Royal Challengers Bengaluru win by 6 runs · 5.0 overs", target = 47, innings = [_gi(0, 46, 2, 30, {battingStats = [_gc("Batter A", 30, 18)]}), _gi(1, 40, 3, 30, {battingStats = [_gc("Batter C", 25, 18)]})]})
	eq(_ge(r, {overs = 5}).eventType, "result", "46 in 5 overs is not a low total")
	r = _gr({comment = "Royal Challengers Bengaluru win by 18 runs · 5.0 overs", target = 47, innings = [_gi(0, 46, 2, 30, {battingStats = [_gc("Batter A", 30, 18)]}), _gi(1, 18, 3, 30, {battingStats = [_gc("Batter C", 15, 18)]})]})
	eq(_ge(r, {overs = 5}).eventType, "low-total", "18 in 5 overs is")
	for m in 6:
		var hl: String = _ge(r, {overs = 5, matchId = "league:%d" % m}).headline
		check(not hl.contains("first innings") and not hl.contains("the chase") and not hl.contains("next side"), "low chase is not called the first innings", hl)
	r = _gr({playerStats = [_gs("Jasprit Bumrah", 3, 2, 1, 4.0, 14)]})
	h = _ge(r).playerHeadlines.filter(func(x): return x.category == "TIGHT SPELL")
	check(h.size() == 1 and h[0].text.contains("14"), "tight spell quotes runs conceded", h)
	# no headline repeats within a tournament, and no unfilled {placeholders}
	var used := []
	var seen := {}
	for m in 12:
		var made := Gazette.create_edition({tournamentId = "t", tournamentName = "T", matchId = "league:%d" % m, editionNumber = m + 1, playedAt = "2026-11-26T10:00:00", oversPerInnings = 20, matchResult = _gr(), teams = G_TEAMS,
			standings = [], previousEditions = [], usedPlayerHeadlineIds = [], usedHeadlineIds = used, upcomingFixture = "", tournamentProgress = ""})
		used += made.headlineIds
		check(not seen.has(made.edition.headline), "headline not repeated (%d)" % m, made.edition.headline)
		seen[made.edition.headline] = true
		check(not made.edition.headline.contains("{"), "headline filled in")

# ------------------------------------------------------------------ whole seasons: editions, honours, achievements
func _play_season(s: Dictionary) -> void:
	for i in MatchFlow.fixtures(s).size():
		var f: Dictionary = MatchFlow.fixtures(s)[i]
		check(MatchFlow.start_match(s, f.home, f.away, false, "league:%d" % i), "league %d starts" % i)
		_play_active(s)
	for guard in 4:
		for c in MatchFlow.playoff_cards(s):
			if c.enabled:
				check(MatchFlow.start_match(s, c.home, c.away, c.semi, c.id), c.id + " starts")
				_play_active(s)
				break

func _test_season() -> void:
	Career.wipe()
	for n in [2, 3, 4, 6]:
		for scout in [false, true]:
			var tag := "%d teams%s: " % [n, " scout" if scout else ""]
			Game.reset()
			var before := Career.editions().size()
			var num := Career.tournament_number()
			var s := _season(n, 6, scout)
			eq(s.tournamentName, "Cricket Clash Tournament %02d" % num, tag + "tournament number counts up")
			Career.record_auction(s)
			_play_season(s)
			var eds := Career.editions(s.tournamentId)
			var total: int = MatchFlow.fixtures(s).size() + MatchFlow.playoff_cards(s).size()
			eq(eds.size(), total, tag + "one edition per match")
			eq(Career.editions().size(), before + total, tag + "archive keeps older seasons")
			eq(eds.filter(func(e): return e.isTournamentFinal).size(), 1, tag + "one final edition")
			check(eds[-1].isTournamentFinal, tag + "the last edition is the final")
			eq(eds[-1].upcomingFixture, "Tournament complete", tag + "nothing after the final")
			for k in eds.size(): eq(int(eds[k].editionNumber), k + 1, tag + "edition numbers")
			for k in eds.size() - 1:
				# the announced next fixture is the one that is played
				var nx: Dictionary = eds[k + 1]
				var names: Array = nx.teams.map(func(t): return t.name)
				check(eds[k].upcomingFixture.contains(names[0]) and eds[k].upcomingFixture.contains(names[1]), tag + "upcoming fixture is right (%d)" % k, [eds[k].upcomingFixture, names])
			var heads := {}
			for e in eds:
				check(not heads.has(e.headline), tag + "fresh headline", e.headline)
				heads[e.headline] = true
				check(not e.headline.contains("{") and not e.subheadline.contains("{") and not e.playerHeadlines.any(func(x): return x.text.contains("{")), tag + "text filled in")
				check(not e.matchResult.innings[0].has("deliveries"), tag + "ball log not archived")
				check(e.spotlight.playerOfMatch != null, tag + "player of the match found")
			# leaders agree with the season stats
			var sum := {}
			for st in s.playerStats: sum[st.name] = int(st.runs)
			var orange: Array = eds[-1].leaders.orangeCap
			if orange.size(): eq(orange[0].value, sum.values().max(), tag + "orange cap agrees with the season stats")
			var champ := MatchFlow.champion(s)
			var season := Career.season(s.tournamentId)
			eq(season.champion.name, s.teams[champ].name, tag + "season record crowns the champion")
			eq(eds[-1].champion.name, s.teams[champ].name, tag + "paper crowns the champion")
			check(season.awards.all(func(a): return a.player == "" or a.team != ""), tag + "award winners have teams")
			if scout:
				var arc := Career.scout_archive(s.tournamentId)
				check(not arc.is_empty() and not arc.declassified, tag + "scout files archived, sealed")
				check(not Career.has("declassified") or n > 2, tag + "sealed files unlock nothing")
				Game.declassify(s.tournamentId)
				check(Career.scout_archive(s.tournamentId).declassified and s.scout.declassified, tag + "declassified in both places")
			else: check(Career.scout_archive(s.tournamentId).is_empty(), tag + "no scout archive")
	check(Career.has("hammer") and Career.has("opening_day") and Career.has("champions") and Career.has("declassified"), "basic achievements unlocked")
	# saved and reloaded
	var ids := Career.editions().map(func(e): return e.id)
	var tot := JSON.stringify(Career.totals().get(Career.editions()[-1].playerMatchStats[0].name, {}))
	Career._dir = ""
	eq(Career.editions().map(func(e): return e.id), ids, "career survives a restart")
	eq(JSON.stringify(Career.totals().get(Career.editions()[-1].playerMatchStats[0].name, {})), tot, "career totals identical after reload")
	# career totals against a hand count
	var runs := 0
	var wk := 0
	for e in Career.editions():
		for inn in e.matchResult.innings:
			for c in inn.battingStats: runs += int(c.runs)
			for b in inn.bowlingStats: wk += int(inn.bowlingStats[b].wickets)
	var tr := 0
	var tw := 0
	for p in Career.totals().values():
		tr += p.runs
		tw += p.wickets
	eq(tr, runs, "career runs add up"); eq(tw, wk, "career wickets add up")
	# replaying a match replaces its edition
	Game.reset()
	var s2 := _season(3)
	MatchFlow.start_match(s2, 0, 1, false, "league:0")
	_play_active(s2)
	var cnt := Career.editions().size()
	s2.fixtureIndex = 0
	MatchFlow.start_match(s2, 0, 1, false, "league:0")
	_play_active(s2, "bowl")
	eq(Career.editions().size(), cnt, "a replayed match replaces its edition")
	eq(int(Career.edition_for(s2.tournamentId, "league:0").editionNumber), 1, "and keeps its number")
	# a new season keeps everything
	Game.prepare_new_season(["real"])
	eq(Career.editions().size(), cnt, "a new season keeps the archive")
	_test_achievements()

func _test_achievements() -> void:
	var ids := {}
	for a in Achievements.LIST:
		check(not ids.has(a.id), "unique achievement " + a.id)
		ids[a.id] = true
		check(Achievements.TIERS.has(a.tier) and a.title != "" and a.desc != "", "achievement complete " + a.id)
	var ball := func(bowler: String, runs: int, dis = null, legal := true, txt := "1 RUN") -> Dictionary:
		return {bowler = bowler, runs = runs, dismissal = dis, legal = legal, outcome = txt, legalBalls = 0, teamScore = 0}
	var o := {}
	Achievements._overs({deliveries = [ball.call("A", 0, "bowled"), ball.call("A", 0, "lbw"), ball.call("A", 0, "caught")]}, o)
	eq(o.get("hat_trick", ""), "A", "hat-trick")
	o = {}
	Achievements._overs({deliveries = [ball.call("A", 0, "bowled"), ball.call("A", 0, "run out"), ball.call("A", 0, "caught"), ball.call("A", 0, "lbw")]}, o)
	check(not o.has("hat_trick"), "a run out breaks a hat-trick")
	o = {}
	var dl := []
	for k in 5: dl.append(ball.call("A", 0, "bowled" if k >= 4 else null))
	dl.append(ball.call("A", 0, "bowled"))
	for k in 6: dl.append(ball.call("B", 4))
	dl.append(ball.call("A", 0, "bowled"))
	Achievements._overs({deliveries = dl}, o)
	eq(o.get("hat_trick", ""), "A", "hat-trick across two overs")
	eq(o.get("maiden", ""), "A", "maiden"); check(o.has("big_over"), "24-run over")
	o = {}
	dl = []
	for k in 6: dl.append(ball.call("A", 1, null, true, "LEG BYE · 1 EXTRA"))
	Achievements._overs({deliveries = dl}, o)
	check(o.has("maiden"), "leg byes do not spoil a maiden")
	o = {}
	dl = [ball.call("A", 1, null, false, "WIDE · 1 EXTRA")]
	for k in 6: dl.append(ball.call("A", 0))
	Achievements._overs({deliveries = dl}, o)
	check(not o.has("maiden"), "a wide spoils a maiden")
	o = Achievements.match_done({config = {overs = 20}, teams = [{name = "X", squad = []}, {name = "Y", squad = []}]}, _gr(), [], {"K": {name = "K", runs = 1000}})
	check(o.has("thousand"), "career thousand")
	var before: int = Career.data().achievements.size()
	Career.unlock_all({"fifty": "x"})
	var mid: int = Career.data().achievements.size()
	eq(Career.unlock_all({"fifty": "y", "nonsense": "z"}), [], "never unlocked twice, unknown ids ignored")
	eq(Career.data().achievements.size(), mid, "count stays")
	check(mid >= before, "unlock stored")
	# auction
	var s := {config = {squadSize = 1}, tournamentName = "T", auctionRecords = [], teams = [{name = "X", squad = [PlayerDB.by_name("Virat Kohli")]}]}
	var kohli: Dictionary = s.teams[0].squad[0]
	s.auctionRecords = [{status = "SOLD", playerId = kohli.id, playerName = kohli.name, winningTeam = "X", finalPrice = 1500, sealedMargin = 50}]
	var a := Achievements.auction(s)
	check(Gazette.fill("A commanding {margin} victory", {margin = "10 wickets"}) == "A commanding 10-wicket victory", "10-wicket victory")
	check(a.has("blockbuster") and a.has("poker_face") and a.has("full_house") and a.has("elite_xi"), "auction achievements", a.keys())
	s.auctionRecords[0].sealedMargin = 100
	s.auctionRecords[0].finalPrice = 1499
	a = Achievements.auction(s)
	check(not a.has("blockbuster") and not a.has("poker_face") and not a.has("bargain"), "thresholds", a.keys())

# ------------------------------------------------------------------ season screens
func _scroll_top(root: Node) -> void:
	for sc in root.find_children("*", "ScrollContainer", true, false): sc.scroll_vertical = 0
	await get_tree().process_frame
	await get_tree().process_frame

func _test_season_ui() -> void:
	get_tree().root.theme = UITheme.get_theme()
	SaveManager.delete_slot(SaveManager.AUTOSAVE)
	Career.wipe()
	Game.reset()
	var s := _season(4, 11, true)
	s.config.overs = 5
	for i in 4: s.teams[i].participant = ["Asha", "Ben", "Chen", "Dev"][i]
	Career.record_auction(s)
	await get_tree().create_timer(0.5).timeout
	await _open("res://scenes/trophy_room.tscn")
	await get_tree().create_timer(1.4).timeout
	await _shot("p6_toast")
	var fx := MatchFlow.fixtures(s)
	for i in 2:
		MatchFlow.start_match(s, fx[i].home, fx[i].away, false, "league:%d" % i)
		_play_active(s)
	Settings.animation_speed = 0.25
	var gz = await _open("res://scenes/gazette.tscn")
	for k in 60:
		await get_tree().process_frame
		if gz._desk.modulate.a > 0.9 and absf(gz._desk.rotation) < 1.2: break
	await _shot("p6_gazette_spin")
	Settings.animation_speed = 1.0
	await get_tree().create_timer(4.0).timeout
	await _shot("p6_gazette_1")
	check(absf(gz._desk.rotation) < 0.01, "paper has landed straight")
	var max_v: int = int(gz._paper.size.y - gz._scroll.size.y)
	for k in [1, 2, 3]:
		gz._scroll.scroll_vertical = int(max_v * k / 3.0)
		await get_tree().create_timer(0.3).timeout
		await _shot("p6_gazette_%d" % (k + 1))
	_press("PREVIOUS EDITIONS")
	await get_tree().create_timer(0.5).timeout
	await _shot("p6_archive")
	check(gz._archive != null, "archive opens")
	var vols: Array = gz._archive.find_children("*", "Button", true, false).filter(func(b): return b.custom_minimum_size.y == 82)
	eq(vols.size(), 2, "two editions listed")
	var first_id: String = gz.e.id
	vols[1].pressed.emit()
	await get_tree().create_timer(0.6).timeout
	check(gz.e.id != first_id and gz._archive == null, "an older edition opens")
	_press("CONTINUE TOURNAMENT")
	check(await _wait_for(func(): return _scene_is("fixtures.tscn"), 5), "continue goes to the hub")
	await get_tree().create_timer(1.6).timeout
	await _shot("p6_hub_fixtures")
	await _scroll_top(get_tree().current_scene)
	_press("READ THE REPORT")
	check(await _wait_for(func(): return _scene_is("gazette.tscn"), 5), "a played fixture opens its report")
	await get_tree().create_timer(2.0).timeout
	_press("BACK")
	check(await _wait_for(func(): return _scene_is("fixtures.tscn"), 5), "and goes back to the hub")
	await get_tree().create_timer(1.6).timeout
	var hub = get_tree().current_scene
	for k in [1, 2, 3]:
		hub.tab = k
		hub._show_tab()
		await get_tree().create_timer(0.9).timeout
		await _shot("p6_hub_tab%d" % k)
	for key in ["wickets", "eco", "player", "sr"]:
		hub._sort = key
		var rows: Array = hub.stat_rows()
		check(rows.size() > 10, "stats rows for " + key)
		if key == "eco": check(rows[0].eco >= 0 and rows[-1].eco < 0, "economy: bowlers first")
		elif key == "player": check(rows[0].player < rows[-1].player, "by name")
		else: check(rows[0][key] >= rows[-1][key], "sorted by " + key)
	var star: String = hub.stat_rows()[0].player
	var ci := CardInspector.open(hub, hub._player(star))
	await get_tree().create_timer(1.6).timeout
	await _shot("p6_profile")
	ci.close()
	await get_tree().create_timer(0.5).timeout
	# finish the season
	for i in range(2, fx.size()):
		MatchFlow.start_match(s, fx[i].home, fx[i].away, false, "league:%d" % i)
		_play_active(s)
	for guard in 2:
		for c in MatchFlow.playoff_cards(s):
			if c.enabled:
				MatchFlow.start_match(s, c.home, c.away, c.semi, c.id)
				_play_active(s)
				break
	hub = await _open("res://scenes/fixtures.tscn")
	await get_tree().create_timer(1.6).timeout
	hub.tab = 1
	hub._show_tab()
	await get_tree().create_timer(0.6).timeout
	await _shot("p6_bracket_semis")
	for c in MatchFlow.playoff_cards(s):
		if c.enabled:
			MatchFlow.start_match(s, c.home, c.away, c.semi, c.id)
			_play_active(s)
	check(MatchFlow.champion(s) >= 0, "champion crowned")
	await _open("res://scenes/gazette.tscn")
	await get_tree().create_timer(2.4).timeout
	await _shot("p6_gazette_final")
	_press("THE CHAMPIONSHIP")
	check(await _wait_for(func(): return _scene_is("finale.tscn"), 5), "the final's paper leads to the trophy")
	await get_tree().create_timer(2.6).timeout
	await _shot("p6_finale_1")
	check(not s.scout.declassified, "files still sealed")
	_press("SEASON AWARDS")
	await get_tree().create_timer(2.6).timeout
	await _shot("p6_finale_2")
	_press("DECLASSIFY")
	await get_tree().create_timer(2.6).timeout
	check(s.scout.declassified, "files declassified")
	await _shot("p6_finale_3")
	_press("RETURN TO FIXTURES")
	check(await _wait_for(func(): return _scene_is("fixtures.tscn"), 5), "back to the hub")
	await get_tree().create_timer(1.6).timeout
	get_tree().current_scene.tab = 1
	get_tree().current_scene._show_tab()
	await get_tree().create_timer(0.9).timeout
	await _shot("p6_bracket_final")
	# trophy room
	get_tree().current_scene.tab = 0
	for k in 3:
		var tr = await _open("res://scenes/trophy_room.tscn")
		tr.tab = k
		tr._show_tab()
		await get_tree().create_timer(1.4).timeout
		await _shot("p6_trophy_%d" % k)
	get_tree().current_scene.tab = 0
	_press("SCOUT ARCHIVES")
	check(await _wait_for(func(): return _scene_is("scout_archives.tscn"), 5), "scout archives open")
	await get_tree().create_timer(1.4).timeout
	await _shot("p6_scout_archives")
	_press("OPEN REPORT")
	check(await _wait_for(func(): return _scene_is("finale.tscn"), 5), "archived report opens")
	await get_tree().create_timer(1.6).timeout
	_press("RETURN TO ARCHIVES")
	check(await _wait_for(func(): return _scene_is("scout_archives.tscn"), 5), "and returns")
	await get_tree().create_timer(1.4).timeout
	# resume from the autosave on the gazette / finale
	for sc in ["gazette", "finale"]:
		s.screen = sc
		Game.autosave()
		Game.reset()
		check(Game.load_slot(SaveManager.AUTOSAVE), "reload on " + sc)
		await _open(Router.SCREENS[Game.state.screen])
		await get_tree().create_timer(1.8).timeout
		check(_scene_is(sc + ".tscn"), "CONTINUE resumes on the " + sc)
		s = Game.state
	await _open("res://scenes/main_menu.tscn")
	await get_tree().create_timer(6.0).timeout
	await _shot("p6_menu")
	_press("TROPHY ROOM")
	check(await _wait_for(func(): return _scene_is("trophy_room.tscn"), 5), "menu opens the trophy room")

## Season screens at every window size (worst case: 6 teams, long names, Scout).
func _test_fit6() -> void:
	get_tree().root.theme = UITheme.get_theme()
	SaveManager.delete_slot(SaveManager.AUTOSAVE)
	Career.wipe()
	Game.reset()
	var s := _season(6, 10, true)
	s.config.overs = 20
	AuctionEngine.finish_auction(s, s.teams, [])
	for i in 6:
		s.teams[i].name = ["Royal Challengers Bengaluru", "Kolkata Knight Riders", "Lucknow Super Giants", "Sunrisers Hyderabad", "Chennai Super Kings", "Rajasthan Royals"][i]
		s.teams[i].participant = "A Very Long Player Name %d" % i
		for a in s.scout.assignments: a.participantName = "A Very Long Player Name %d" % int(a.teamIndex)
	Career.record_auction(s)
	_play_season(s)
	check(MatchFlow.champion(s) >= 0, "season finished")
	var win := get_window()
	for sz in [Vector2i(1600, 900), Vector2i(1280, 720), Vector2i(1366, 705), Vector2i(1440, 900), Vector2i(1024, 768), Vector2i(1920, 1032)]:
		win.mode = Window.MODE_WINDOWED
		win.size = sz
		await get_tree().create_timer(0.5).timeout
		check(win.size == sz, "test window really is %s" % sz, win.size)
		var tag := "%dx%d " % [sz.x, sz.y]
		var gz = await _open("res://scenes/gazette.tscn")
		await get_tree().create_timer(2.2).timeout
		_fits(gz, tag + "gazette (final)")
		for b in ["FULL SCORECARD", "PREVIOUS EDITIONS"]:
			check(gz.find_children("*", "BaseButton", true, false).any(func(x): return x.text == b and _on_screen(x)), tag + "gazette button " + b)
		await _shot("fit6_gazette_%d" % sz.x)
		gz._scroll.scroll_vertical = 99999
		await get_tree().create_timer(0.3).timeout
		_fits(gz, tag + "gazette scorecard")
		gz._toggle_archive()
		await get_tree().create_timer(0.4).timeout
		_fits(gz._archive, tag + "gazette archive")
		await _open("res://scenes/fixtures.tscn")
		await get_tree().create_timer(1.3).timeout
		var hub = get_tree().current_scene
		for k in 4:
			hub.tab = k
			hub._show_tab()
			await get_tree().create_timer(0.6).timeout
			_fits(hub, tag + "hub tab %d" % k)
			if k == 1: await _shot("fit6_bracket_%d" % sz.x)
		var ci := CardInspector.open(hub, hub._player("Vaibhav Sooryavanshi"))
		await get_tree().create_timer(1.0).timeout
		_fits(ci, tag + "player profile")
		if sz.x in [1024, 1366]: await _shot("fit6_profile_%d" % sz.x)
		ci.close()
		await get_tree().create_timer(0.5).timeout
		var fin = await _open("res://scenes/finale.tscn")
		await get_tree().create_timer(1.6).timeout
		for st in fin._stages():
			fin._stage_id = st
			fin._render()
			await get_tree().create_timer(2.4).timeout
			_fits(fin.stage, tag + "finale " + st)
			if sz.x in [1024, 1366]: await _shot("fit6_finale_%s_%d" % [st, sz.x])
		await _open("res://scenes/scout_archives.tscn")
		await get_tree().create_timer(1.2).timeout
		_fits(get_tree().current_scene, tag + "scout archives")
		for k in 3:
			var tr = await _open("res://scenes/trophy_room.tscn")
			tr.tab = k
			tr._show_tab()
			await get_tree().create_timer(1.2).timeout
			_fits(tr, tag + "trophy room %d" % k)
		get_tree().current_scene.tab = 0
		await _open("res://scenes/results.tscn")
		await get_tree().create_timer(1.2).timeout
		_fits(get_tree().current_scene, tag + "scorecard")
		await _open("res://scenes/main_menu.tscn")
		await get_tree().create_timer(5.5 if sz.x == 1600 else 1.4).timeout
		_fits(get_tree().current_scene, tag + "main menu")
	win.size = Vector2i(1600, 900)

func _test_perf6() -> void:
	get_tree().root.theme = UITheme.get_theme()
	Career.wipe()
	Game.reset()
	var s := _season(4, 11)
	_play_season(s)
	for g in Settings.GRAPHICS:
		Settings.graphics = g
		Settings.apply()
		for sc in ["gazette", "fixtures", "finale", "trophy_room"]:
			await _open("res://scenes/%s.tscn" % sc)
			await get_tree().create_timer(3.5).timeout
			_log("%s %s: %s" % [g, sc, await _gpu_avg(60)])
			var t0 := Time.get_ticks_usec()
			for i in 90: await get_tree().process_frame
			_log("%s %s: %.1f fps" % [g, sc, 90e6 / (Time.get_ticks_usec() - t0)])

## Opens a COPY of the player's own save (read only) in this version.
func _test_oldsave() -> void:
	get_tree().root.theme = UITheme.get_theme()
	Career.wipe()
	var txt := FileAccess.get_file_as_string("user://saves/autosave.json")
	check(txt != "", "there is a save to try")
	var f := FileAccess.open(SaveManager.path(SaveManager.AUTOSAVE), FileAccess.WRITE)
	f.store_string(txt)
	f.close()
	check(Game.load_slot(SaveManager.AUTOSAVE), "old save loads")
	var first: String = Game.state.screen
	for sc in [Router.SCREENS[first], "res://scenes/squads.tscn", "res://scenes/fixtures.tscn", "res://scenes/finale.tscn", "res://scenes/trophy_room.tscn"]:
		await _open(sc)
		await get_tree().create_timer(2.0).timeout
		check(_scene_is(sc.get_file()), "old save: " + sc.get_file(), get_tree().current_scene.scene_file_path)
		await _shot("old_" + sc.get_file().get_basename())

func _sim_auction(n: int, pool: Array, scout: bool, rng: RandomNumberGenerator, run: int) -> void:
	var s := _auction_setup(n, pool, scout)
	var tag := "run %d (%d teams%s)" % [run, n, ", scout" if scout else ""]
	if scout:
		AuctionEngine.begin_scout_distribution(s, func(): return rng.randf())
		for i in n: AuctionEngine.hide_scout_card(s)
	eq(AuctionEngine.launch(s), "", tag + " launch")
	var now := 0
	var guard := 0
	while s.auction.phase != "done" and guard < 20000:
		guard += 1
		now += 37
		var a: Dictionary = s.auction
		match a.phase:
			"intro":
				if a.current.f1 and rng.randf() < 0.3: eq(AuctionEngine.action(s, rng.randi() % n, "bid", now).result, "ignored", tag + " star keys ignored")
				AuctionEngine.open_bidding(s)
			"sealed":
				var who := AuctionEngine.sealed_turn(s)
				var lad := AuctionEngine.sealed_steps(s, who)
				var amt: int = 0 if lad.is_empty() or rng.randf() < 0.3 else lad[rng.randi() % mini(lad.size(), 8)]
				var sr := AuctionEngine.seal_bid(s, who, amt, func(): return rng.randf())
				if sr.result != "sealed":
					check(false, tag + " seal", sr)
					break
			"reveal":
				var sd: Dictionary = a.sealed
				var w = sd.winner
				var r := AuctionEngine.finish_sealed(s)
				if w != null:
					check(r.sold and r.team == w, tag + " top sealed bid wins")
					for i in sd.order: check(int(sd.bids[str(i)]) <= int(sd.price), tag + " nobody bid more than the winner")
			"lights", "green":
				# tie showdown: sometimes a false start, otherwise someone wins after green
				var left := AuctionEngine.showdown_left(s)
				var tied_price := int(a.sealed.price)
				var who: int = left[rng.randi() % left.size()]
				if a.phase == "lights" and rng.randf() < 0.3:
					var fr := AuctionEngine.showdown_press(s, who, now)
					if fr.result == "showdown_won": check(fr.sold and fr.team != who and left.has(fr.team), tag + " false start hands the tie to a rival", fr)
					continue
				if a.phase == "lights": AuctionEngine.go_green(s, now)
				var wr := AuctionEngine.showdown_press(s, who, now + 180)
				check(wr.result == "showdown_won" and wr.sold and wr.team == who and int(wr.price) == tied_price, tag + " showdown winner pays the tied bid", wr)
			"traditional", "countdown":
				var live: Array = a.eligible.filter(func(i): return not a.passed.has(i) and not (a.bidder == i and not a.current.f1))
				if live.is_empty() or (a.phase == "countdown" and rng.randf() < 0.3):
					if a.bidder != null: _settle_by_calls(s)
					else:
						for i in a.eligible.duplicate(): AuctionEngine.action(s, i, "pass", now)
					continue
				var i: int = live[rng.randi() % live.size()]
				var keen := 0.75 if a.bidder == null else 0.45 - minf(0.35, float(a.price) / 6000.0)
				AuctionEngine.action(s, i, "bid" if rng.randf() < keen else "pass", now)
			"sold":
				var res := "skip"
				while res == "skip": res = AuctionEngine.next_player(s)
	check(guard < 20000, tag + " finishes")
	eq(s.screen, "completion", tag + " ends on completion")
	var size := int(s.config.squadSize)
	var owners := {}
	var ok_unique := true
	for t in s.teams:
		check(t.squad.size() <= size, tag + " squad within size")
		check(t.budget >= 0, tag + " purse never negative")
		for p in t.squad:
			if owners.has(p.id): ok_unique = false
			owners[p.id] = t.name
		var spent := 0
		for r in s.auctionRecords:
			if r.status == "SOLD" and r.winningTeam == t.name: spent += int(r.finalPrice)
		var covered := 0
		if scout:
			for g in s.scout.sponsoredSignings:
				if g.teamId == t.id: covered += int(g.winningBidLakhs)
		eq(int(t.budget), int(s.config.purse) - spent + covered, tag + " purse arithmetic " + t.abbreviation)
		if not scout:
			check(t.smartSpending.calculated, tag + " smart spending calculated")
			check(CricketRules.has_valid_auction_transactions(t.name, t.squad.map(func(p): return p.id), s.auctionRecords), tag + " transactions valid")
	check(ok_unique, tag + " every player bought once at most")
	var seen := {}
	for p in s.unsold: seen[p.id] = true
	for p in s.pool: seen[p.id] = true
	for id in owners: check(not seen.has(id), tag + " sold player not unsold")
	eq(owners.size() + seen.size(), AuctionEngine.dedupe(s.selectedPool).size(), tag + " every player accounted for")
	if scout:
		for asg in s.scout.assignments:
			if asg.cardId in ["breakout-star", "pookie-sabanth-deal"]:
				check(asg.status in ["SUCCESS", "FAILED"], tag + " scout card resolved after auction", asg.status)


# ------------------------------------------------------------------ auction floor journey (--only=auctionui)
func _wait_for(cond: Callable, seconds := 10.0) -> bool:
	var end := Time.get_ticks_msec() + int(seconds * 1000 / maxf(1.0, Engine.time_scale))
	while not cond.call() and Time.get_ticks_msec() < end:
		await get_tree().process_frame
	return cond.call()

func _test_auction_ui() -> void:
	get_tree().root.theme = UITheme.get_theme()
	SaveManager.delete_slot(SaveManager.AUTOSAVE)
	var pool := [_p("Virat Kohli"), _p("Jasprit Bumrah")] + _real().slice(0, 14)
	var s := _auction_setup(3, pool)
	s.config.participants = ["Asha", "Ben", "Chen"]
	eq(AuctionEngine.launch(s), "", "ui launch")
	var sc = await _open("res://scenes/auction.tscn")
	var a: Dictionary = s.auction
	check(await _wait_for(func(): return a.phase == "sealed" and sc._sealed_state == "handover", 8), "star lot opens with team 1's handover screen")
	await get_tree().create_timer(0.5).timeout
	await _shot("p4_sealed_handover")
	sc._unhandled_input(_key("w"))
	eq(sc._sealed_state, "handover", "another team's key does nothing")
	sc._unhandled_input(_key("q"))
	eq(sc._sealed_state, "panel", "BID key opens the private panel")
	var lad: Array = sc._sealed_steps
	sc._unhandled_input(_key("q"))
	sc._unhandled_input(_key("q"))
	sc._unhandled_input(_key("a"))
	eq(sc._sealed_k, 1, "own keys raise and lower the bid")
	check(_press("+5 STEPS"), "on-screen +5")
	eq(sc._sealed_k, 6, "+5 steps")
	check(_press("BASE"), "on-screen base")
	check(_press("+"), "on-screen +")
	eq(sc._sealed_k, 1, "back to one step over base")
	sc._sealed_slider.value = 3
	eq(sc._sealed_k, 3, "slider moves the bid")
	sc._sealed_step(-2)
	eq(int(sc._sealed_slider.value), 1, "slider follows the buttons")
	await get_tree().create_timer(0.4).timeout
	await _shot("p4_sealed_panel")
	var e := InputEventKey.new()
	e.pressed = true
	e.keycode = KEY_ENTER
	sc._unhandled_input(e)
	eq(sc._sealed_state, "sealed", "ENTER seals")
	eq(int(a.sealed.bids["0"]), lad[1], "team 1's bid stored")
	check(not String(a.status).contains(CricketRules.format_currency(lad[1])), "status hides the amount", a.status)
	await get_tree().create_timer(0.3).timeout
	await _shot("p4_sealed_done")
	check(await _wait_for(func(): return AuctionEngine.sealed_turn(s) == 1 and sc._sealed_state == "handover", 3), "handover to team 2")
	check(_press("SHOW MY BID PANEL"), "team 2 opens with the button")
	check(_press("NO BID"), "team 2 seals no bid")
	check(await _wait_for(func(): return AuctionEngine.sealed_turn(s) == 2 and sc._sealed_state == "handover", 3), "handover to team 3")
	await _shot("p4_sealed_floor")
	sc._unhandled_input(_key("e"))
	for k in 3: sc._unhandled_input(_key("e"))
	check(_press("SEAL MY BID"), "team 3 seals with the button")
	check(await _wait_for(func(): return a.phase == "reveal" and sc._revealed.size() >= 2, 5), "envelopes open one by one")
	await _shot("p4_reveal")
	check(await _wait_for(func(): return a.phase == "sold", 6), "hammer after the reveal")
	await get_tree().create_timer(0.5).timeout
	await _shot("p4_sold")
	check(sc._strap != null and is_instance_valid(sc._strap), "SOLD strap on the stage")
	check(s.teams[2].squad.any(func(p): return p.name == "Virat Kohli"), "Kohli joins team 3 (highest bid)")
	eq(int(s.teams[2].budget), 13000 - int(lad[3]), "Kohli at team 3's sealed bid")
	eq(int(s.teams[0].budget), 13000, "team 1 pays nothing")
	check(sc._tile_state(0)[0] == "BID " + CricketRules.format_currency(lad[1]), "losing bids shown after the hammer", sc._tile_state(0))
	# star lot 2: nobody bids
	for k in 3:
		check(await _wait_for(func(): return a.phase == "sealed" and a.current.name == "Jasprit Bumrah" and AuctionEngine.sealed_turn(s) == k and sc._sealed_state == "handover", 10), "star 2 handover %d" % k)
		sc._sealed_panel()
		sc._seal(0)
	check(await _wait_for(func(): return a.phase == "sold", 6), "all envelopes empty")
	await get_tree().create_timer(0.45).timeout
	await _shot("p4_unsold")
	check(s.unsold.any(func(p): return p.name == "Jasprit Bumrah"), "Bumrah unsold")
	# traditional lot
	check(await _wait_for(func(): return a.phase == "traditional", 8), "traditional round opens")
	await get_tree().create_timer(0.9).timeout
	await _shot("p4_traditional")
	check(sc._tiles.all(func(t): return not t.bid.disabled), "every team's BID button is live")
	check(not sc._tile_state(2)[0].contains("TURN"), "no turn order", sc._tile_state(2)[0])
	sc._unhandled_input(_key("q"))
	eq(a.phase, "countdown", "bid starts the call")
	await get_tree().create_timer(1.7).timeout
	await _shot("p4_call")
	check(String(a.status).begins_with("GOING TWICE"), "second call after 1.4 s", a.status)
	check(await _wait_for(func(): return a.phase == "sold", 6), "sold after three calls")
	# lone bidder: the calls speed up
	check(await _wait_for(func(): return a.phase == "traditional", 8), "next lot opens")
	sc._tiles[2].bid.pressed.emit()
	eq(a.bidder, 2, "on-screen BID works for any team")
	await get_tree().create_timer(0.5).timeout
	var t0 := Time.get_ticks_msec()
	for k in ["a", "s"]: sc._unhandled_input(_key(k))
	check(AuctionEngine.uncontested(s), "rivals out")
	await get_tree().create_timer(0.3).timeout
	await _shot("p4_fast_call")
	check(await _wait_for(func(): return a.phase == "sold", 4), "fast hammer")
	var took := Time.get_ticks_msec() - t0
	check(took < 2600, "closed fast once nobody could bid", took)
	# blocked bid
	check(await _wait_for(func(): return a.phase == "traditional", 8), "next lot")
	var keep: int = s.teams[1].budget
	s.teams[1].budget = int(a.current.price) + 10
	sc._unhandled_input(_key("w"))
	check(String(a.status).begins_with("BID BLOCKED"), "blocked bid message", a.status)
	await get_tree().create_timer(0.4).timeout
	await _shot("p4_blocked")
	s.teams[1].budget = keep
	# tabs, purse details, pause
	sc._tabs.set_selected(1)
	sc._show_tab(1)
	await get_tree().create_timer(0.6).timeout
	await _shot("p4_squads_tab")
	sc._tabs.set_selected(0)
	sc._show_tab(0)
	sc._purse_details(2)
	await get_tree().create_timer(0.5).timeout
	await _shot("p4_purse_details")
	sc.get_child(sc.get_child_count() - 1).queue_free()
	sc._pause(true)
	check(sc._paused, "paused")
	var frozen: float = sc._now
	await get_tree().create_timer(0.5).timeout
	eq(sc._now, frozen, "clock stops while paused")
	await _shot("p4_pause")
	sc._pause(false)
	# play out the rest quickly
	Engine.time_scale = 4.0
	var guard := 0
	while a.phase != "done" and guard < 4000:
		guard += 1
		await get_tree().process_frame
		if a.phase == "traditional" and sc._jobs.size() == 0 or a.phase == "traditional":
			if a.eligible.size(): sc._unhandled_input(_key(["q", "w", "e"][int(a.eligible[0])]))
		elif a.phase == "sealed":
			if sc._sealed_state == "handover": sc._sealed_panel()
			elif sc._sealed_state == "panel": sc._seal_current()
	Engine.time_scale = 1.0
	eq(a.phase, "done", "auction plays to the end")
	await get_tree().create_timer(1.4).timeout
	await _shot("p4_done")
	eq(s.screen, "completion", "completion recorded")
	await _open("res://scenes/completion.tscn")
	await get_tree().create_timer(2.0).timeout
	await _shot("p4_completion")
	await _open("res://scenes/squads.tscn")
	await get_tree().create_timer(1.4).timeout
	await _shot("p4_squads")
	await _open("res://scenes/comparison.tscn")
	await get_tree().create_timer(1.6).timeout
	await _shot("p4_comparison")
	# scout deck
	s = _auction_setup(3, pool, true)
	s.config.participants = ["Asha", "Ben", "Chen"]
	AuctionEngine.begin_scout_distribution(s, func(): return randf())
	var sd = await _open("res://scenes/scout_distribution.tscn")
	await get_tree().create_timer(1.0).timeout
	await _shot("p4_scout_sealed")
	for i in 3:
		AuctionEngine.reveal_scout_card(s)
		sd._render(false)
		await get_tree().create_timer(0.6).timeout
		if i == 0: await _shot("p4_scout_card")
		sd._hide()
	check(s.scout.distributionComplete, "deck sealed in UI")
	await get_tree().create_timer(0.8).timeout
	await _shot("p4_scout_done")
	sd._begin()
	await get_tree().create_timer(1.2).timeout
	check(String(get_tree().current_scene.scene_file_path).ends_with("auction.tscn"), "scout auction floor opens", get_tree().current_scene.scene_file_path)
	await get_tree().create_timer(1.0).timeout
	await _shot("p4_scout_floor")
	# filled roles skipped, with the on-floor notice
	var rp := _of_role("Batter", 6) + _of_role("Wicketkeeper", 2) + _of_role("All-rounder", 2) + _of_role("Bowler", 4)
	s = _auction_setup(2, rp)
	s.config.squadSize = 6
	s.config.requirements = {"Batter": 2, "Wicketkeeper": 1, "All-rounder": 1, "Bowler": 2}
	AuctionEngine.launch(s)
	for k in 4:
		_sell_to(s, k % 2)
		if k < 3: AuctionEngine.next_player(s)
	sc = await _open("res://scenes/auction.tscn")
	check(await _wait_for(func(): return s.auction.phase == "intro" and s.auction.current.role == "Wicketkeeper", 5), "floor moves on to wicketkeepers")
	await get_tree().create_timer(0.9).timeout
	await _shot("p4_role_skip")
