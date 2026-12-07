extends Node
## Global game state + signals. Everything here is plain data so it can be
## saved with SaveManager and restored exactly (mid-auction or mid-match).
## Maps keyed by team use String keys ("0".."5") because JSON keys are strings.

signal state_changed
signal session_started
signal session_loaded

const RESERVED_KEYS := ["enter", "escape", "tab", "backspace", "delete", " ", "arrowup", "arrowdown", "arrowleft", "arrowright"]
const SIZE_OPTIONS := [11, 15, 20, 25]

var state: Dictionary = {}

func _ready() -> void:
	state = default_state()

## The setup values the original game exposes on its setup screen.
func default_state() -> Dictionary:
	return {
		version = 1,
		screen = "home",
		config = {
			teamCount = 6, squadSize = 6, purse = CricketRules.DEFAULT_PURSE_LAKHS, overs = 5,
			requirements = CricketRules.recommended_requirements(6), scoutMode = false,
			franchiseIds = ["csk", "dc", "gt", "kkr", "lsg", "mi"],
			participants = ["Player 1", "Player 2", "Player 3", "Player 4", "Player 5", "Player 6"],
			keyMap = Franchises.DEFAULT_KEYS.duplicate(true),
			poolInitialIds = ["real"],
		},
		tournamentId = "", tournamentName = "",
		teams = [], pool = [], unsold = [], selectedPool = [], auctionRecords = [], history = [],
		scout = ScoutMode.create_state(),
		fixtureIndex = 0, standings = [], playoffWinners = [], playedPlayoffMatchups = [],
		playerStats = [], gazetteId = "", matchCheckpoint = null, activeMatch = null, lastResult = null, fixtureResults = {},
		savedPools = [],
		auction = AuctionEngine.default_auction(),
	}

func reset() -> void:
	state = default_state()
	state_changed.emit()

func cfg() -> Dictionary:
	return state.config

func autosave() -> void:
	# A player in someone else's online game must not overwrite their own save.
	if Net.is_client(): return
	# On the home menu there is no game on screen: screens opened from it
	# (settings, collection, Play Together...) must not replace the saved season.
	if String(state.get("screen", "home")) == "home": return
	SaveManager.save_state(SaveManager.AUTOSAVE, state, state.get("tournamentName", ""))

func load_slot(slot: String) -> bool:
	var s := SaveManager.load_state(slot)
	if s.is_empty(): return false
	var merged := default_state()
	merged.merge(s, true)
	merged.config = default_state().config.merged(s.get("config", {}), true)
	state = merged
	session_loaded.emit()
	state_changed.emit()
	return true

func new_tournament_id() -> String:
	return "t-%d-%06d" % [Time.get_unix_time_from_system(), randi() % 1000000]

# ------------------------------------------------------------------ setup (original page.tsx handlers)
## Original prepareNewSeasonSetup(): archive a finished Scout tournament, clear
## the tournament, choose which packs the pool builder starts with.
func prepare_new_season(pool_ids: Array) -> void:
	archive_scout(state)
	state.config.poolInitialIds = pool_ids
	state.tournamentId = ""
	state.tournamentName = ""
	state.scout = ScoutMode.create_state(false)
	state.config.scoutMode = false
	state.screen = "setup"
	# a new season is a new game: the old online room can't be resumed into it
	state.erase("online")
	state_changed.emit()

## Keep a finished Scout tournament (it survives new seasons and restarts).
static func archive_scout(s: Dictionary) -> void:
	var sc: Dictionary = s.scout
	if not sc.enabled or sc.tournamentId == "" or not sc.get("finalResult") or not sc.get("finalTeams"): return
	Career.record_scout({tournamentId = sc.tournamentId, tournamentName = s.tournamentName if s.tournamentName != "" else "Cricket Clash Tournament",
		assignments = sc.assignments, teams = sc.finalTeams, finalResult = sc.finalResult, declassified = sc.declassified})

## Scout files are shared by the finale and the archive.
func declassify(tournament_id: String) -> void:
	if state.scout.tournamentId == tournament_id:
		state.scout.declassified = true
		archive_scout(state)
	else:
		var a := Career.scout_archive(tournament_id)
		if not a.is_empty():
			a.declassified = true
			Career.record_scout(a)
	var arc := Career.scout_archive(tournament_id)
	if not arc.is_empty(): Career.unlock_all(Achievements.scout_files_opened(arc.assignments, int(arc.finalResult.winner)))
	autosave()

static func minimum_starting_purse(squad_size: int) -> int:
	return maxi(CricketRules.DEFAULT_PURSE_LAKHS, squad_size * 30)

## configureCount(): 2..6 teams; squad size, purse floor and role requirements follow.
func configure_count(next: int) -> void:
	var c := cfg()
	var safe := clampi(next, 2, 6)
	c.teamCount = safe
	c.squadSize = Franchises.SQUAD_DEFAULT[safe]
	c.purse = maxi(c.purse, minimum_starting_purse(c.squadSize))
	c.requirements = CricketRules.recommended_requirements(c.squadSize)
	state_changed.emit()

## configureSize(): steps through 11/15/20/25 (any other value jumps to the nearest option).
func configure_size(next: int) -> void:
	var c := cfg()
	var size: int = c.squadSize
	var safe: int
	if SIZE_OPTIONS.has(next): safe = next
	else:
		var idx := SIZE_OPTIONS.find(size)
		safe = SIZE_OPTIONS[clampi(idx + (1 if next > size else -1), 0, SIZE_OPTIONS.size() - 1)]
	c.squadSize = safe
	c.purse = maxi(c.purse, minimum_starting_purse(safe))
	c.requirements = CricketRules.recommended_requirements(safe)
	state_changed.emit()

## Purse input is in crore: setBudget(max(100, round((value || 1) * 100))).
func set_purse_crore(value: float) -> void:
	cfg().purse = maxi(100, roundi((value if value != 0 else 1.0) * 100))
	state_changed.emit()

func set_requirement(role: String, value: int) -> void:
	cfg().requirements[role] = maxi(0, value)
	state_changed.emit()

func requirements_total() -> int:
	var t := 0
	for r in CricketRules.ROLES: t += int(cfg().requirements[r])
	return t

func requirements_valid() -> bool:
	return CricketRules.requirements_are_valid(cfg().squadSize, cfg().requirements)

## Returns "" on success or the original error message.
func assign_key(team: int, kind: int, key: String) -> String:
	var k := key.to_lower()
	if k.length() != 1 or RESERVED_KEYS.has(k):
		return "Choose one printable letter or number. Enter, Escape, Tab, and browser keys are unavailable."
	var km: Array = cfg().keyMap
	for i in km.size():
		for slot in 2:
			if (i != team or slot != kind) and km[i][slot] == k:
				return "%s is already assigned. Every BID and PASS key must be unique." % key.to_upper()
	km[team][kind] = k
	state_changed.emit()
	return ""

func reset_keys() -> void:
	cfg().keyMap = Franchises.DEFAULT_KEYS.duplicate(true)
	state_changed.emit()

static func key_assignments_valid(km: Array, count: int) -> bool:
	var active := []
	for pair in km.slice(0, count): active.append_array(pair)
	var seen := {}
	for k in active:
		if String(k).length() != 1 or RESERVED_KEYS.has(k) or seen.has(k): return false
		seen[k] = true
	return true

## toggleFranchise(): 2..6 selected; participant names stay paired with their seat.
func toggle_franchise(id: String) -> void:
	var c := cfg()
	var ids: Array = c.franchiseIds
	var names: Array = c.participants
	var i := ids.find(id)
	if i >= 0:
		if ids.size() <= 2: return
		ids.remove_at(i)
		names.remove_at(i)
	else:
		if ids.size() >= 6: return
		ids.append(id)
		names.append("Player %d" % (names.size() + 1))
	state_changed.emit()

## New: the franchise screen starts with as many seats as the setup's team count.
func sync_franchises_to_count() -> void:
	var c := cfg()
	var ids: Array = c.franchiseIds
	var names: Array = c.participants
	while ids.size() > c.teamCount:
		ids.pop_back(); names.pop_back()
	for f in Franchises.LIST:
		if ids.size() >= c.teamCount: break
		if not ids.has(f.id):
			ids.append(f.id)
			names.append("Player %d" % (names.size() + 1))
	while names.size() < ids.size(): names.append("Player %d" % (names.size() + 1))
	state_changed.emit()

## Scout Mode can't be changed once a tournament exists (original rule).
func toggle_scout_mode() -> bool:
	if state.tournamentId != "": return false
	cfg().scoutMode = not cfg().scoutMode
	state.scout = ScoutMode.create_state(cfg().scoutMode, state.scout.tournamentId)
	state_changed.emit()
	return true

## Leaves the franchise draft for the auction (or Scout Mode's card deal).
## Returns {error, path}: on success error is "" and path is the next screen.
func launch_season() -> Dictionary:
	var c := cfg()
	if state.selectedPool.is_empty():
		return {error = "Select at least one player for the auction pool.", path = ""}
	# Names: blank falls back to "Player N" (original rule).
	for i in c.participants.size():
		if String(c.participants[i]).strip_edges() == "": c.participants[i] = "Player %d" % (i + 1)
	c.teamCount = c.franchiseIds.size()
	if c.scoutMode:
		# beginScoutDistribution(): deal once, then reuse the same deck.
		var sc: Dictionary = state.scout
		if sc.assignments.size() and not sc.distributionComplete:
			return {error = "", path = "res://scenes/scout_distribution.tscn"}
		if sc.assignments.is_empty():
			var err := AuctionEngine.begin_scout_distribution(state, func(): return randf())
			if err != "": return {error = err, path = ""}
			AudioManager.play("card_reveal")
			return {error = "", path = "res://scenes/scout_distribution.tscn"}
	var res := AuctionEngine.launch(state)
	if res == "scout": return {error = "", path = "res://scenes/scout_distribution.tscn"}
	if res != "": return {error = res, path = ""}
	AudioManager.play("hammer")
	return {error = "", path = Router.SCREENS.get(state.screen, "res://scenes/auction.tscn")}

## Franchise shown for seat i: the one picked in the draft if there is one,
## otherwise the default order (what the original setup screen showed).
func seat_franchise(i: int) -> Dictionary:
	var ids: Array = cfg().franchiseIds
	if i < ids.size(): return Franchises.get_by_id(ids[i])
	var free := Franchises.LIST.filter(func(f): return not ids.has(f.id))
	return free[(i - ids.size()) % free.size()]
