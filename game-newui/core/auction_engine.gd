class_name AuctionEngine
extends RefCounted
## 1:1 port of the auction state machine in the original app/page.tsx
## (launchAuction, beginScoutDistribution, nextPlayer, settle, action,
## finishAuction, refreshSmartSpending and the auctioneer call).
## Everything works on the plain Game.state Dictionary so a save taken in the
## middle of a lot restores exactly. Timing is driven by the auction screen;
## the delays below are the original values.
##
## House rules on top of the original (v0.4.1):
##  * Star lots (players flagged f1) are SEALED BIDS (v0.6.3): each team that
##    can afford the player enters one secret bid in turn (or no bid); then
##    every envelope opens together. The highest bid wins and pays its own
##    bid. A tie is drawn by lot. Nobody bids = unsold. (Replaced the F1
##    lights reaction race.)
##  * Other lots are open bidding: any eligible team may bid at any moment
##    (keyboard or on-screen button); there is no turn order.
##  * When no rival can bid any more, the auctioneer's calls speed up.
##  * Lot order skips filled roles: once every team still building its squad
##    has its quota of a role (setup's role requirements), the remaining
##    players of that role go to the back of the queue and the auction moves
##    on to the roles teams still need. They are offered only if every
##    still-needed player has been called.

const CALL_DELAY_MS := 1400          # AUCTION_CALL_DELAY_MS
const INTRO_HOLD_MS := 1650          # player reveal before bidding opens
const SOLD_HOLD_MS := 1250           # SOLD / UNSOLD banner before the next lot
const UNBID_SKIP_MS := 180           # nobody can afford the player: skip quickly
const REVEAL_STEP_MS := 850         # sealed bids: one envelope opens per step
const REVEAL_HOLD_MS := 900         # pause on the top bid before the hammer
const FAST_CALL_MS := 420           # calls when nobody else can bid
# Tied sealed bids go to an F1-style reaction showdown (the old v0.6 star-lot race).
const LIGHT_FIRST_MS := 350
const LIGHT_STEP_MS := 460
const CALLS := ["GOING ONCE…", "GOING TWICE…", "GOING THRICE…"]

static func default_auction() -> Dictionary:
	return {current = {}, turn = 0, eligible = [], price = 0, bidder = null, phase = "intro", passed = [],
		status = "The auction floor is yours.", reaction = null, settledId = "", revision = 0,
		penalties = {}, startAt = 0, lights = 0, txCounter = 0, filledRoles = [], announce = [], sealed = {}}

# ------------------------------------------------------------------ helpers
static func a_of(s: Dictionary) -> Dictionary:
	if not s.has("auction") or typeof(s.auction) != TYPE_DICTIONARY: s.auction = default_auction()
	return s.auction

static func dedupe(list: Array) -> Array:
	var seen := {}
	var out := []
	for p in list:
		if seen.has(p.id): continue
		seen[p.id] = true
		out.append(p)
	return out

static func remaining(s: Dictionary) -> Array:
	return s.pool + s.unsold

static func is_real_player(s: Dictionary, p: Dictionary) -> bool:
	for x in s.selectedPool:
		if x.id == p.id and not x.f1: return true
	return false

static func team_by_index(teams: Array) -> Dictionary:
	var d := {}
	for i in teams.size(): d[i] = {id = teams[i].id, participantName = teams[i].participant}
	return d

static func avail(s: Dictionary, teams: Array, p: Dictionary, pool: Array, bid_price, records: Array, enforce := true) -> Array:
	return CricketRules.available_team_indices(teams, p, int(s.config.squadSize), pool, bid_price, records, enforce)

static func _next_tx(s: Dictionary, pid: String) -> String:
	var a := a_of(s)
	a.txCounter = int(a.txCounter) + 1
	return "tx-%s-%d-%s" % [s.tournamentId, a.txCounter, pid]

static func tournament_number(_s: Dictionary) -> int:
	return Career.tournament_number()

static func make_teams(s: Dictionary, with_smart_spending: bool) -> Array:
	var c: Dictionary = s.config
	var out := []
	for i in c.franchiseIds.size():
		var f := Franchises.get_by_id(c.franchiseIds[i])
		var name := String(c.participants[i]).strip_edges() if i < c.participants.size() else ""
		var t := {id = f.id, name = f.name, abbreviation = f.abbreviation, color = f.color,
			participant = name if name != "" else "Player %d" % (i + 1), budget = int(c.purse), squad = []}
		if with_smart_spending:
			t.smartSpending = {originalPurse = int(c.purse), totalSpent = 0, remainingPurse = int(c.purse), remainingPursePercent = 100,
				squadComplete = false, eligible = false, chemistry = 0, tactical = 0, calculated = false, applied = false,
				firstMatchStarted = false, firstMatchCompleted = false, automaticallyAssignedPlayers = false, dynamicPurseReserveFollowed = true}
		out.append(t)
	return out

static func refresh_smart_spending(team: Dictionary, squad_size: int, starting_purse: int, records: Array, ended: bool) -> Dictionary:
	var prev = team.get("smartSpending")
	if prev != null and (prev.get("firstMatchStarted", false) or prev.get("applied", false) or prev.get("firstMatchCompleted", false)): return team
	var original: int = int(prev.originalPurse) if prev != null else starting_purse
	var rem: int = int(team.budget)
	var complete := CricketRules.is_squad_complete(team.squad.size(), squad_size)
	var valid := CricketRules.has_valid_auction_transactions(team.name, team.squad.map(func(p): return p.id), records)
	var r := CricketRules.calculate_smart_spending_reward(original, rem, complete, valid, ended)
	var t := team.duplicate()
	t.smartSpending = {originalPurse = original, totalSpent = original - rem, remainingPurse = rem,
		remainingPursePercent = r.remainingPursePercent, squadComplete = complete, validAuctionTransactions = valid,
		eligible = r.eligible, chemistry = r.chemistry, tactical = r.tactical, calculated = ended,
		applied = prev.get("applied", false) if prev != null else false,
		firstMatchStarted = prev.get("firstMatchStarted", false) if prev != null else false,
		firstMatchCompleted = prev.get("firstMatchCompleted", false) if prev != null else false,
		automaticallyAssignedPlayers = prev.get("automaticallyAssignedPlayers", false) if prev != null else false,
		dynamicPurseReserveFollowed = prev.get("dynamicPurseReserveFollowed", true) if prev != null else true}
	return t

## The original refreshes every team's snapshot whenever the records change.
static func refresh_all(s: Dictionary, ended: bool) -> void:
	if s.config.scoutMode: return
	s.teams = s.teams.map(func(t): return refresh_smart_spending(t, int(s.config.squadSize), int(s.config.purse), s.auctionRecords, ended))

# ------------------------------------------------------------------ start
## beginScoutDistribution(): deal one secret card per seat. Returns "" or an error.
static func begin_scout_distribution(s: Dictionary, rand: Callable) -> String:
	var c: Dictionary = s.config
	var sc: Dictionary = s.scout
	if not c.scoutMode: return "Scout Mode is off."
	if sc.assignments.size(): return ""
	if c.franchiseIds.size() < 2 or c.franchiseIds.size() > 6 or not Game.key_assignments_valid(c.keyMap, c.franchiseIds.size()):
		return "Choose two to six teams and resolve all auction keys before Scout Mode begins."
	var players := dedupe(s.selectedPool)
	if players.is_empty(): return "Select at least one player from the Real Auction Pack."
	var teams := make_teams(s, false)
	var first := -1
	for i in players.size():
		if avail(s, teams, players[i], players, players[i].price, [], true).size():
			first = i; break
	var active_pool := [] if first < 0 else players.slice(first).filter(func(p): return not p.f1)
	var tid := Game.new_tournament_id()
	var tname := "Cricket Clash Tournament %02d" % tournament_number(s)
	var seats := []
	for i in teams.size(): seats.append({id = teams[i].id, index = i, participantName = teams[i].participant})
	var deal := active_pool.map(func(p): return {id = p.id, name = p.name, role = p.role, overall = p.overall, price = p.price, f1 = p.f1})
	var assignments := ScoutMode.assign_cards(seats, deal, tid, rand)
	s.tournamentId = tid
	s.tournamentName = tname
	sc.enabled = true; sc.tournamentId = tid; sc.assignments = assignments
	sc.distributionIndex = 0; sc.cardVisible = false; sc.distributionComplete = false
	sc.declassified = false; sc.sponsoredSignings = []
	s.screen = "scout-distribution"
	return ""

static func reveal_scout_card(s: Dictionary) -> void:
	s.scout.cardVisible = true

static func hide_scout_card(s: Dictionary) -> void:
	var sc: Dictionary = s.scout
	sc.cardVisible = false
	sc.distributionIndex = int(sc.distributionIndex) + 1
	sc.distributionComplete = sc.distributionIndex >= sc.assignments.size()

## launchAuction(). Returns "" when the floor opened (or finished at once),
## "scout" when the scout deck must be dealt first, or an error message.
static func launch(s: Dictionary) -> String:
	var c: Dictionary = s.config
	var sc: Dictionary = s.scout
	if c.scoutMode and sc.assignments.is_empty(): return "scout"
	if c.scoutMode and not sc.distributionComplete:
		s.screen = "scout-distribution"
		return "scout"
	var ids: Array = c.franchiseIds
	if ids.size() < 2 or ids.size() > 6: return "Choose between two and six IPL franchises."
	if not Game.key_assignments_valid(c.keyMap, ids.size()): return "Resolve duplicate or unusable keys before starting."
	var players := dedupe(s.selectedPool)
	if players.is_empty(): return "Select at least one player for the auction pool."
	var size := int(c.squadSize)
	var warning := "" if players.size() >= ids.size() * size else "Warning: %d players for %d squad slots; some squads may remain incomplete." % [players.size(), ids.size() * size]
	var teams := make_teams(s, not c.scoutMode)
	var first_index := -1
	for i in players.size():
		if avail(s, teams, players[i], players, players[i].price, [], true).size():
			first_index = i; break
	var start := players.size() if first_index < 0 else first_index
	var skipped := players.slice(0, start)
	var first: Dictionary = players[start] if start < players.size() else players[0]
	var pool_start := players.slice(start)
	var active := [] if first_index < 0 else avail(s, teams, first, players, first.price, [], false)
	if c.scoutMode: s.scout = ScoutMode.reconcile_targets(s.scout, pool_start)
	c.teamCount = ids.size()
	s.teams = teams
	s.pool = pool_start
	s.unsold = skipped
	s.auctionRecords = []
	var tid: String = s.tournamentId if c.scoutMode and s.tournamentId != "" else Game.new_tournament_id()
	s.tournamentName = s.tournamentName if c.scoutMode and s.tournamentName != "" else "Cricket Clash Tournament %02d" % tournament_number(s)
	s.tournamentId = tid
	if c.scoutMode: s.scout.tournamentId = tid
	else: s.scout = ScoutMode.create_state(false, tid)
	s.fixtureIndex = 0; s.playoffWinners = []; s.playedPlayoffMatchups = []; s.standings = []; s.playerStats = []
	s.matchCheckpoint = null; s.activeMatch = null
	s.lastResult = null; s.fixtureResults = {}; s.gazetteId = ""
	s.history = skipped.map(func(p): return "UNSOLD · %s" % p.name)
	var a := default_auction()
	s.auction = a
	a.eligible = active
	a.turn = active[0] if active.size() else 0
	a.price = first.price
	a.current = first
	if warning != "": a.status = warning
	s.screen = "auction"
	if first_index < 0: finish_auction(s, teams, players)
	return ""

# ------------------------------------------------------------------ lots
## True when every team that still has open slots already has its required
## number of `role` (teams with a full squad count as done).
static func role_filled(s: Dictionary, role: String) -> bool:
	var size := int(s.config.squadSize)
	var need := int(s.config.requirements.get(role, 0))
	for t in s.teams:
		if t.squad.size() >= size: continue
		if role_count(t, role) < need: return false
	return true

## Move the first player whose role is still needed to the front of the
## pool. Returns the roles that were jumped over (empty when no skip).
static func _promote_needed(s: Dictionary) -> Array:
	var rem: Array = s.pool
	var filled := {}
	for r in CricketRules.ROLES: filled[r] = role_filled(s, r)
	var k := -1
	for i in rem.size():
		if not filled.get(rem[i].role, false):
			k = i
			break
	if k <= 0: return []
	var skipped := {}
	for i in k: skipped[rem[i].role] = true
	var p: Dictionary = rem[k]
	var rest := rem.duplicate()
	rest.remove_at(k)
	s.pool = [p] + rest
	return skipped.keys()

## nextPlayer(). Returns "finish", "skip" (nobody can buy him: call again
## after UNBID_SKIP_MS) or "next" (new lot in the intro phase).
static func next_player(s: Dictionary) -> String:
	var size := int(s.config.squadSize)
	var rem: Array = s.pool
	var teams: Array = s.teams
	if teams.all(func(t): return t.squad.size() >= size) or rem.is_empty():
		finish_auction(s, teams, s.unsold, rem)
		return "finish"
	var a0 := a_of(s)
	# announce each role the first time its players are actually jumped over
	var noted: Array = a0.get("filledRoles", [])
	for r in _promote_needed(s):
		if not noted.has(r):
			noted.append(r)
			a0.announce = a0.get("announce", []) + [r]
	a0.filledRoles = noted
	rem = s.pool
	var p: Dictionary = rem[0]
	var active := avail(s, teams, p, rem, p.price, s.auctionRecords)
	var a := a_of(s)
	if active.is_empty():
		s.scout = ScoutMode.resolve_auction_player(s.scout, {playerId = p.id, playerName = p.name, originalOverall = p.overall,
			isF1 = p.f1, isRealAuctionPlayer = is_real_player(s, p), winnerTeamIndex = null, winningBidLakhs = p.price,
			transactionId = "unbid:" + p.id, teamByIndex = team_by_index(teams)}).state
		if not s.unsold.any(func(x): return x.id == p.id): s.unsold.append(p)
		s.pool = rem.slice(1)
		return "skip"
	a.settledId = ""
	a.current = p
	a.price = p.price
	a.bidder = null
	a.passed = []
	a.eligible = active
	a.turn = active[0]
	a.phase = "intro"
	a.reaction = null
	a.penalties = {}
	a.lights = 0
	a.sealed = {}
	a.status = "%s PLAYER · %s is up for auction." % [PlayerDB.category(p), p.name]
	return "next"

## After the intro hold: star lots go to sealed bids, others open the floor.
static func open_bidding(s: Dictionary) -> void:
	var a := a_of(s)
	if a.phase != "intro": return
	if a.current.f1:
		a.phase = "sealed"
		a.sealed = {order = a.eligible.duplicate(), at = 0, bids = {}}
		_sealed_status(s)
	else:
		a.phase = "traditional"
		a.status = "OPEN BIDDING · ANY TEAM CAN BID OR PASS"
		a.turn = a.eligible[0] if a.eligible.size() else 0

# ------------------------------------------------------------------ sealed bids
## The team whose turn it is to seal a bid, or -1.
static func sealed_turn(s: Dictionary) -> int:
	var a := a_of(s)
	if a.phase != "sealed": return -1
	var sd: Dictionary = a.get("sealed", {})
	var order: Array = sd.get("order", [])
	var at := int(sd.get("at", 0))
	return int(order[at]) if at < order.size() else -1

## Every bid this team may seal: base price, then the normal increments, up
## to the most it can pay while keeping its reserve.
static func sealed_steps(s: Dictionary, index: int) -> Array:
	var a := a_of(s)
	var cur: Dictionary = a.current
	var out := []
	if cur.is_empty() or index < 0 or index >= s.teams.size(): return out
	var pool := remaining(s)
	var price := int(cur.price)
	while out.size() < 400 and avail(s, s.teams, cur, pool, price, s.auctionRecords).has(index):
		out.append(price)
		price += CricketRules.bid_increment_lakhs(price)
	return out

static func _sealed_status(s: Dictionary) -> void:
	var a := a_of(s)
	var sd: Dictionary = a.sealed
	var turn := sealed_turn(s)
	if turn < 0: return
	a.status = "SEALED BIDS · %s to bid (%d of %d sealed)" % [s.teams[turn].name, int(sd.at), sd.order.size()]

## The team on turn seals `amount` lakhs (0 = no bid). Amounts must be on
## that team's ladder (sealed_steps). Returns {result = ignored | blocked |
## sealed, done}. `rand` (0..1) draws a tie; defaults to randf().
## any_order (online play): every team seals on its own laptop at the same
## time, so any team that has not sealed yet may seal now.
static func seal_bid(s: Dictionary, index: int, amount: int, rand := Callable(), any_order := false) -> Dictionary:
	var a := a_of(s)
	if a.phase != "sealed": return {result = "ignored"}
	if any_order:
		var sdo: Dictionary = a.sealed
		if not sdo.order.has(index) and not sdo.order.has(float(index)): return {result = "ignored"}
		if sdo.bids.has(str(index)): return {result = "ignored"}
	elif sealed_turn(s) != index: return {result = "ignored"}
	if amount < 0: return {result = "blocked"}
	if amount > 0 and not sealed_steps(s, index).has(amount): return {result = "blocked"}
	var sd: Dictionary = a.sealed
	sd.bids[str(index)] = amount
	sd.at = int(sd.at) + 1
	if int(sd.at) >= sd.order.size():
		var best := 0
		for k in sd.bids: best = maxi(best, int(sd.bids[k]))
		var tied := []
		for i in sd.order:
			if best > 0 and int(sd.bids.get(str(i), 0)) == best: tied.append(int(i))
		var second := 0
		for i in sd.order:
			var v := int(sd.bids.get(str(i), 0))
			if v < best: second = maxi(second, v)
		var pick: float = rand.call() if rand.is_valid() else randf()
		sd.winner = null if tied.is_empty() else tied[mini(tied.size() - 1, int(pick * tied.size()))]
		sd.price = best
		sd.tie = tied.size() > 1
		# a tie is settled by the reaction showdown; the draw is only a fallback
		sd.tied = tied if tied.size() > 1 else []
		sd.out = []
		sd.reports = {}
		if tied.size() > 1:
			sd.drawWinner = sd.winner
			sd.winner = null
		sd.margin = 0 if tied.size() > 1 else (best - second if best > 0 and second > 0 else -1)
		a.phase = "reveal"
		a.status = "ALL BIDS ARE IN · OPENING THE ENVELOPES"
	elif any_order:
		a.status = "SEALED BIDS · %d of %d sealed" % [int(sd.at), sd.order.size()]
	else:
		_sealed_status(s)
	return {result = "sealed", done = a.phase == "reveal"}

## After the reveal: the hammer falls for the highest sealed bid. A tie
## starts the reaction showdown instead ({showdown = true}); the hammer falls
## once the showdown has a winner.
static func finish_sealed(s: Dictionary) -> Dictionary:
	var a := a_of(s)
	if a.phase != "reveal": return {}
	var sd: Dictionary = a.sealed
	if sd.get("tie", false) and sd.get("winner") == null:
		a.phase = "lights"
		a.lights = 0
		sd.out = []
		a.status = "TIE AT %s · REACTION SHOWDOWN · %s" % [CricketRules.format_currency(int(sd.price)), " v ".join(sd.tied.map(func(i): return String(s.teams[int(i)].abbreviation)))]
		return {showdown = true, tied = sd.tied.duplicate()}
	var winner = sd.get("winner")
	var price := int(sd.get("price", 0))
	if winner != null:
		a.bidder = int(winner)
		a.price = price
	var r := settle(s, winner, price if winner != null else int(a.current.price), sd.get("reaction"))
	if r.is_empty(): return {}
	var rec: Dictionary = s.auctionRecords[-1]
	var bids := {}
	for i in sd.order: bids[s.teams[int(i)].name] = int(sd.bids.get(str(i), 0))
	rec.sealedBids = bids
	rec.sealedMargin = int(sd.margin) if r.sold and int(sd.get("margin", -1)) >= 0 else null
	if r.sold:
		var how := ""
		if sd.get("tie", false):
			if sd.get("reaction") != null: how = " · tie won in the reaction showdown"
			elif sd.get("by") == "false_start": how = " · tie won: the rival jumped the start"
			else: how = " · tie won on the draw"
		a.status += " · sealed bid" + how
	else:
		a.status = "%s goes unsold · no sealed bids." % a.current.name
	r.tie = sd.get("tie", false)
	r.result = "sealed_won" if r.sold else "sealed_unsold"
	return r

# ------------------------------------------------------------------ tie showdown
static func light_on(s: Dictionary, n: int) -> void:
	var a := a_of(s)
	if a.phase != "lights": return
	a.lights = n
	a.status = "RED LIGHT %d / 5 · WAIT FOR GREEN" % n

static func go_green(s: Dictionary, now_ms: int) -> void:
	var a := a_of(s)
	if a.phase != "lights": return
	a.phase = "green"
	a.startAt = now_ms
	a.status = "GREEN LIGHT · FASTEST BID WINS"

## Teams still in the showdown.
static func showdown_left(s: Dictionary) -> Array:
	var sd: Dictionary = a_of(s).get("sealed", {})
	var out: Array = sd.get("out", [])
	return sd.get("tied", []).filter(func(i): return not out.has(i))

## A tied team hits BID. Before green: false start, that team is out (if one
## team is left it wins). After green: the first press wins at the tied price.
## Returns {result = ignored | false_start} or the hammer result
## (result = showdown_won, with sold/team/price and reaction).
static func showdown_press(s: Dictionary, index: int, now_ms: int) -> Dictionary:
	var a := a_of(s)
	if not a.phase in ["lights", "green"]: return {result = "ignored"}
	var sd: Dictionary = a.sealed
	if not showdown_left(s).has(index): return {result = "ignored"}
	if a.phase == "lights":
		sd.out.append(index)
		var left := showdown_left(s)
		a.status = "FALSE START · %s is out of the showdown." % s.teams[index].name
		if left.size() == 1: return _showdown_win(s, int(left[0]), null, "false_start")
		if left.is_empty(): return _showdown_win(s, int(sd.drawWinner), null, "draw")
		return {result = "false_start"}
	return _showdown_win(s, index, maxi(1, now_ms - int(a.startAt)), "reaction")

## Online showdown: every laptop times its own reaction from the moment its
## own screen turned green, so a slower connection is no handicap. ms < 0 =
## pressed before green on that screen (false start, out). The fastest time
## wins once every team still in has reported, or at showdown_resolve().
## Returns {result = ignored | false_start | reported | showdown_won ...}.
static func showdown_report(s: Dictionary, index: int, ms: int) -> Dictionary:
	var a := a_of(s)
	if not a.phase in ["lights", "green"]: return {result = "ignored"}
	var sd: Dictionary = a.sealed
	if not showdown_left(s).has(index): return {result = "ignored"}
	if not sd.has("reports"): sd.reports = {}
	var rep: Dictionary = sd.reports
	if rep.has(str(index)): return {result = "ignored"}
	if ms < 0:
		sd.out.append(index)
		a.status = "FALSE START · %s is out of the showdown." % s.teams[index].name
		var left := showdown_left(s)
		if left.is_empty(): return _showdown_win(s, int(sd.drawWinner), null, "draw")
		if left.size() == 1 and not rep.has(str(int(left[0]))): return _showdown_win(s, int(left[0]), null, "false_start")
		if left.all(func(i): return rep.has(str(int(i)))): return showdown_resolve(s)
		return {result = "false_start"}
	if a.phase != "green": return {result = "ignored"}
	rep[str(index)] = maxi(1, ms)
	if showdown_left(s).all(func(i): return rep.has(str(int(i)))): return showdown_resolve(s)
	return {result = "reported"}

## Online showdown: decide on the times reported so far (fastest wins).
static func showdown_resolve(s: Dictionary) -> Dictionary:
	var a := a_of(s)
	if not a.phase in ["lights", "green"]: return {result = "ignored"}
	var rep: Dictionary = a.sealed.get("reports", {})
	var best := -1
	for i in showdown_left(s):
		if rep.has(str(int(i))) and (best < 0 or int(rep[str(int(i))]) < int(rep[str(best)])): best = int(i)
	if best < 0: return {result = "waiting"}
	return _showdown_win(s, best, int(rep[str(best)]), "reaction")

static func _showdown_win(s: Dictionary, index: int, react, how: String) -> Dictionary:
	var a := a_of(s)
	var sd: Dictionary = a.sealed
	sd.winner = index
	sd.reaction = react
	sd.by = how
	a.reaction = react
	a.phase = "reveal"
	var r := finish_sealed(s)
	r.result = "showdown_won"
	r.reaction = react
	r.by = how
	return r

## One auctioneer call (stage 0..2 = GOING ONCE / TWICE / THRICE, 3 = hammer).
## Returns {} when nothing happened, {called = true} for a call, or the
## settle() result (with settled = true) when the hammer falls.
static func countdown_call(s: Dictionary, stage: int) -> Dictionary:
	var a := a_of(s)
	if a.phase != "countdown" or a.bidder == null: return {}
	if stage >= CALLS.size():
		var r := settle(s, a.bidder, int(a.price), a.reaction if a.current.f1 else null)
		if r.is_empty(): return {}
		r.settled = true
		return r
	var t: Dictionary = s.teams[a.bidder] if a.bidder < s.teams.size() else {}
	a.status = "%s · %s at %s" % [CALLS[stage], t.get("name", "Highest bidder"), CricketRules.format_currency(a.price)]
	return {called = true}

## settle(): SOLD / UNSOLD with the original duplicate guard and the
## reserve re-check. Returns {} when ignored.
static func settle(s: Dictionary, winner, final_price: int, react) -> Dictionary:
	var a := a_of(s)
	var cur: Dictionary = a.current
	if a.settledId == cur.id: return {}
	a.settledId = cur.id
	a.phase = "sold"
	a.reaction = react
	var teams: Array = s.teams
	var old_pool: Array = s.pool
	s.pool = old_pool.filter(func(p): return p.id != cur.id)
	var safe = null
	if winner != null and winner >= 0 and winner < teams.size() and avail(s, teams, cur, old_pool + s.unsold, final_price, s.auctionRecords).has(winner):
		safe = winner
	var tx := _next_tx(s, cur.id)
	var res := ScoutMode.resolve_auction_player(s.scout, {playerId = cur.id, playerName = cur.name, originalOverall = cur.overall,
		isF1 = cur.f1, isRealAuctionPlayer = is_real_player(s, cur), winnerTeamIndex = safe, winningBidLakhs = final_price,
		transactionId = tx, teamByIndex = team_by_index(teams)})
	s.scout = res.state
	var boost = res.breakoutBoost
	var bought := cur.duplicate()
	if boost != null and boost.teamIndex == safe and boost.playerId == cur.id:
		bought.scoutBoost = {attribute = boost.attribute, amount = boost.amount}
	var wt = null if safe == null else teams[safe]
	var charge := int(res.purseChargeLakhs)
	s.auctionRecords.append({transactionId = tx, playerId = cur.id, playerName = cur.name,
		winningTeam = wt.name if wt != null else null, winningBidder = wt.participant if wt != null else null,
		finalPrice = final_price if safe != null else null, purseAfter = int(wt.budget) - charge if wt != null else null,
		status = "SOLD" if safe != null else "UNSOLD", reactionMs = react if safe != null else null})
	if safe != null:
		var t: Dictionary = teams[safe]
		t.budget = maxi(0, int(t.budget) - charge)
		if not t.squad.any(func(p): return p.id == cur.id): t.squad.append(bought)
		s.history.push_front("SOLD · %s → %s for %s" % [cur.name, t.name, CricketRules.format_currency(final_price)])
		a.status = "%s SOLD to %s for %s%s" % [cur.name, t.name, CricketRules.format_currency(final_price), (" · %d ms" % react) if react != null else ""]
	else:
		s.unsold.append(cur)
		s.history.push_front("UNSOLD · %s" % cur.name)
		a.status = "%s goes unsold." % cur.name
	s.history = s.history.slice(0, 12)
	refresh_all(s, false)
	return {sold = safe != null, team = safe, price = final_price, covered = res.purseCovered, charge = charge, boost = boost}

## finishAuction()
static func finish_auction(s: Dictionary, final_teams: Array, remaining_unsold: Array, unauctioned: Array = []) -> void:
	var owned := {}
	for t in final_teams:
		for p in t.squad: owned[p.id] = true
	var unique := dedupe(remaining_unsold.filter(func(p): return not owned.has(p.id)))
	s.teams = final_teams
	refresh_all(s, true)
	s.scout = ScoutMode.finalize_auction(s.scout)
	s.unsold = unique
	s.pool = unauctioned.filter(func(p): return not owned.has(p.id))
	var a := a_of(s)
	a.phase = "done"
	var size := int(s.config.squadSize)
	var full: bool = s.teams.all(func(t): return CricketRules.is_squad_complete(t.squad.size(), size))
	a.status = "Auction complete. Every squad is full." if full else ("Auction pool exhausted. Secret objectives remain in play." if s.config.scoutMode else "Auction pool exhausted. Incomplete squads receive no Smart Spending Bonus.")
	s.screen = "completion"

# ------------------------------------------------------------------ bidding
## action(index, 'bid'|'pass'). Returns {result, ...} where result is one of
## ignored, pass, pass_settled, false_start, penalty, blocked, bid.
static func action(s: Dictionary, index: int, kind: String, now_ms: int) -> Dictionary:
	var a := a_of(s)
	var cur: Dictionary = a.current
	var f1: bool = cur.get("f1", false)
	if f1: return {result = "ignored"}      # star lots are sealed bids
	var phase: String = a.phase
	var bidder = a.bidder
	if (not f1 and phase == "intro") or phase == "sold" or phase == "done" or not a.eligible.has(index) or a.passed.has(index) or (not f1 and bidder == index and kind == "bid"):
		return {result = "ignored"}
	var teams: Array = s.teams
	var team: Dictionary = teams[index]
	var size := int(s.config.squadSize)
	if kind == "pass":
		if not f1 and bidder == index: return {result = "ignored"}
		var was: Array = a.eligible
		var left := was.filter(func(i): return i != index)
		a.passed.append(index)
		a.eligible = left
		a.status = "%s has passed." % team.name
		if left.is_empty():
			if bidder != null and was.has(bidder) and bidder != index: a.phase = "countdown"
			else:
				var r2 := settle(s, null, int(a.price), null)
				r2.result = "pass_settled"
				return r2
		elif left.size() == 1 and bidder != null and left.has(bidder): a.phase = "countdown"
		else: a.turn = left[0]
		return {result = "pass"}
	var price := int(a.price)
	var next_price: int = int(cur.price) if bidder == null else price + CricketRules.bid_increment_lakhs(price)
	var pool := remaining(s)
	var expected := CricketRules.average_expected_player_price(s.auctionRecords, pool.filter(func(p): return p.id != cur.id))
	var affordable := CricketRules.affordability_adjusted_expected_price(team.budget, size - team.squad.size(), expected)
	var slots_after := maxi(0, size - team.squad.size() - 1)
	var reserve := CricketRules.required_purse_reserve(slots_after)
	var max_bid := CricketRules.maximum_allowed_bid(team, size, expected)
	if not avail(s, teams, cur, pool, next_price, s.auctionRecords).has(index):
		if team.squad.size() < size and team.budget >= next_price and next_price > max_bid:
			a.status = "BID BLOCKED — %s CAN BID UP TO %s. POOL AVERAGE: %s; RESERVE FOR %d REMAINING SLOTS: %s." % [team.name.to_upper(), CricketRules.format_currency(max_bid), CricketRules.format_currency(affordable), slots_after, CricketRules.format_currency(reserve)]
		else:
			a.status = "BID BLOCKED — %s CANNOT PLACE THIS BID. MAXIMUM ALLOWED BID: %s." % [team.name.to_upper(), CricketRules.format_currency(max_bid)]
		return {result = "blocked", max_bid = max_bid}
	s.scout = ScoutMode.note_pursuit(s.scout, index, cur.id, f1, is_real_player(s, cur), cur.price)
	var raise := next_price + CricketRules.bid_increment_lakhs(next_price)
	var can_raise := avail(s, teams, cur, pool, raise, s.auctionRecords)
	var opponents: Array = a.eligible.filter(func(c): return c != index and can_raise.has(c))
	a.revision = int(a.revision) + 1
	a.price = next_price
	a.bidder = index
	a.reaction = null
	a.status = "%s bids %s." % [team.name, CricketRules.format_currency(next_price)]
	a.eligible = [index] + opponents
	if opponents.size():
		var after := opponents.filter(func(c): return c > index)
		a.turn = after[0] if after.size() else opponents[0]
	a.phase = "countdown"
	return {result = "bid", price = next_price, first = bidder == null}

## True while a bid stands and no other team is able to raise it.
static func uncontested(s: Dictionary) -> bool:
	var a := a_of(s)
	if a.phase != "countdown" or a.bidder == null: return false
	return a.eligible.all(func(i): return int(i) == int(a.bidder))

## Milliseconds until the next auctioneer call.
static func call_delay(s: Dictionary) -> int:
	return FAST_CALL_MS if uncontested(s) else CALL_DELAY_MS

## The last rival just dropped out mid-call: cancel the slow pending call.
## Returns the new revision for the rescheduled (fast) call.
static func hurry_calls(s: Dictionary) -> int:
	var a := a_of(s)
	a.revision = int(a.revision) + 1
	return int(a.revision)

## After loading a save mid-lot: restart anything that was timer-driven.
static func resume(s: Dictionary) -> void:
	var a := a_of(s)
	a.penalties = {}
	match a.phase:
		"lights", "green":
			var sd: Dictionary = a.get("sealed", {})
			if sd.get("tied", []).size() > 1:
				# a tie showdown was running: the lights start again from zero
				a.phase = "lights"; a.lights = 0; sd.out = []; sd.reports = {}
			else:   # a save from the old v0.6 star-lot race: restart the lot as a sealed bid
				a.phase = "intro"; a.passed = []; a.lights = 0; a.sealed = {}
		"countdown":
			a.revision = int(a.revision) + 1

# ------------------------------------------------------------------ views
## Numbers for the live purse tracker (TeamPurseTracker).
static func purse_rows(s: Dictionary) -> Array:
	var a := a_of(s)
	var size := int(s.config.squadSize)
	var records: Array = s.auctionRecords
	if s.config.scoutMode:
		var sponsored := {}
		for g in s.scout.sponsoredSignings: sponsored[g.auctionTransactionId] = true
		records = records.filter(func(r): return not sponsored.has(r.get("transactionId", "")))
	var cur: Dictionary = a.current
	var expected := CricketRules.average_expected_player_price(records, remaining(s).filter(func(p): return p.id != cur.get("id", "")))
	var price := int(a.price)
	var next_bid: int = int(cur.get("price", 0)) if a.bidder == null else price + CricketRules.bid_increment_lakhs(price)
	var out := []
	for t in s.teams:
		var sales := {}
		for r in records:
			if r.status == "SOLD" and r.winningTeam == t.name: sales[r.playerId] = int(r.finalPrice if r.finalPrice != null else 0)
		var spent := 0
		for v in sales.values(): spent += v
		var total := int(t.budget) + spent
		var slots := maxi(0, size - t.squad.size())
		var max_bid := CricketRules.maximum_allowed_bid(t, size, expected)
		out.append({total = total, spent = spent, remaining = int(t.budget), percent = (t.budget * 100.0 / total) if total > 0 else 0.0,
			squad = t.squad.size(), slots = slots, reserve = CricketRules.required_purse_reserve(slots), max_bid = max_bid,
			low = slots > 0 and max_bid < next_bid})
	return out

const ROLE_PLURAL := {"Batter": "BATTERS", "Wicketkeeper": "WICKETKEEPERS", "All-rounder": "ALL-ROUNDERS", "Bowler": "BOWLERS"}

## Messages for roles that just became filled while players of that role are
## still waiting in the pool (they are now skipped). Clears the queue.
static func take_announcements(s: Dictionary) -> Array:
	var a := a_of(s)
	var out := []
	for r in a.get("announce", []):
		var waiting: int = s.pool.filter(func(p): return p.role == r).size()
		if waiting > 0:
			var next_role: String = a.current.get("role", "")
			out.append("ALL TEAMS HAVE THEIR %s · %d SKIPPED%s" % [ROLE_PLURAL.get(r, r.to_upper()), waiting,
				(" · NEXT: %s" % ROLE_PLURAL.get(next_role, next_role.to_upper())) if next_role != r and next_role != "" else ""])
	a.announce = []
	return out

static func role_count(team: Dictionary, role: String) -> int:
	return team.squad.filter(func(p): return p.role == role).size()

static func lot_number(s: Dictionary) -> int:
	return s.selectedPool.size() - s.pool.size() + 1
