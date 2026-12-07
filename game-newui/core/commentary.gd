class_name Commentary
extends RefCounted
## Turns deliveries into spoken-style commentary. Nothing is random: the line
## for a ball depends only on that ball, so a resumed match reads the same.

const SIX := [
	"%B launches it over %r! That is enormous!",
	"Clean as you like from %B, high over %r and into the crowd!",
	"%B picks the length early and sends %W into the stands at %r. Six!",
	"That's out of here! %B clears %r with ease.",
	"Up, up and away! %B takes %W on and wins, six over %r.",
	"What a strike! %B dismisses %W over %r for half a dozen."]
const FOUR := [
	"%B drives through %r! No need to run for those.",
	"Cracked away past %r by %B. Four all the way!",
	"%B finds the gap at %r and it races to the rope.",
	"Too much width from %W and %B punishes it through %r.",
	"Beautiful timing from %B. It beats the dive at %r for four.",
	"%B leans into it and %r can only watch. Four more."]
const FOUR_BEHIND := [
	"%B gets it fine and it runs away past %r for four.",
	"Deft from %B, guided to %r and into the boards.",
	"Off the face and away! %B picks up four at %r."]
const DOT := [
	"%W keeps %B quiet. No run.",
	"Solid in defence from %B.",
	"Beaten! %W goes past the edge of %B.",
	"%B pushes to %r, straight to the fielder.",
	"Good length from %W, nothing on offer for %B.",
	"%B can't get %W away. Dot ball."]
const ONE := [
	"%B nudges it to %r and takes the single.",
	"Worked away to %r by %B, one run.",
	"%B drops it towards %r and sets off. They get through for one.",
	"Pushed into %r, easy single for %B."]
const TWO := [
	"%B places it in the gap at %r and they hurry back for two.",
	"Good running! %B pinches a second to %r.",
	"Chipped towards %r, %B comes back for the second."]
const THREE := [
	"Pulled back inside the rope at %r! %B takes three.",
	"%B threads it through %r, superb chase saves one. Three runs."]
const BOWLED := [
	"Bowled him! %W knocks over the stumps of %B!",
	"Through the gate! %B is bowled by %W.",
	"Timber! %W gets one past %B and the bails light up."]
const CAUGHT := [
	"In the air... and taken! %F holds on at %r. %B has to go.",
	"%B goes big and picks out %F. %W has the wicket!",
	"Caught! %F makes no mistake and %W celebrates."]
const LBW := [
	"Trapped in front! %W wins the appeal and %B is lbw.",
	"Up goes the finger! %B is struck on the pad, out lbw to %W."]
const STUMPED := [
	"Down the track and beaten! %F whips off the bails. %B is stumped.",
	"Lightning hands from %F! %B is stumped off %W."]
const RUN_OUT := [
	"Mix-up! %F gathers and throws, and %B is run out!",
	"Direct hit! %B is short of the crease. %F did the damage."]
const HIT_WICKET := ["Oh no! %B treads on the stumps. Hit wicket!"]
const WIDE := ["%W strays and the umpire signals wide.", "Too far from %B. Wide called against %W."]
const NO_BALL := ["No ball! %W has overstepped. Free hit coming up.", "The umpire's arm is out: no ball from %W."]
const BYE := ["Past %B and the keeper too. They steal a bye.", "It beats everyone and they scamper a bye."]
const LEG_BYE := ["Off the pads and away. Leg bye.", "%B misses the flick, a leg bye off the thigh pad."]

## Where the ball went, from the engine's direction angle (0 = screen right,
## 90 = back past the bowler). Mirrored for left-handers.
static func region(direction: int, left_handed := false) -> String:
	var a := posmod(direction, 360)
	if left_handed: a = posmod(180 - a, 360)
	if a < 20 or a >= 345: return "square leg"
	if a < 60: return "midwicket"
	if a < 85: return "long-on"
	if a < 97: return "straight down the ground"
	if a < 122: return "long-off"
	if a < 160: return "cover"
	if a < 202: return "point"
	if a < 268: return "third man"
	return "fine leg"

## The engine derives a ball's direction from its number, so it can be
## rebuilt for the balls of a resumed match.
static func direction(index: int, runs: int, wicket: bool) -> int:
	return (index * 137 + runs * 43 + (91 if wicket else 0)) % 360

## d: a delivery record of MatchSim.progress; index: its place in the innings.
static func line(d: Dictionary, index: int, left_handed := false) -> String:
	var out := String(d.outcome)
	var runs := int(d.runs)
	var reg := region(direction(index, runs, d.dismissal != null), left_handed)
	var pool: Array = DOT
	if d.dismissal != null:
		match String(d.dismissal):
			"caught": pool = CAUGHT
			"lbw": pool = LBW
			"stumped": pool = STUMPED
			"run out": pool = RUN_OUT
			"hit wicket": pool = HIT_WICKET
			_: pool = BOWLED
	elif out.begins_with("WIDE"): pool = WIDE
	elif out.begins_with("NO BALL"): pool = NO_BALL
	elif out.begins_with("BYE"): pool = BYE
	elif out.begins_with("LEG BYE"): pool = LEG_BYE
	elif runs == 6: pool = SIX
	elif runs == 4: pool = FOUR_BEHIND if reg in ["third man", "fine leg"] else FOUR
	elif runs == 3: pool = THREE
	elif runs == 2: pool = TWO
	elif runs == 1: pool = ONE
	var t: String = pool[absi(String("%s%s%d" % [d.batter, d.bowler, index]).hash()) % pool.size()]
	if reg == "straight down the ground":
		# "over/through/past ... " read naturally with a person, not a phrase
		reg = "the bowler"
		t = t.replace("at %r", "down the ground").replace("to %r", "back to %r").replace("into %r", "back to %r")
	t = t.replace("%B", _short(d.batter)).replace("%W", _short(d.bowler)).replace("%r", reg)
	return t.replace("%F", _short(d.fielder) if d.get("fielder") else "the fielder")

## Extra sentence for milestones after this ball ("" when there is none).
static func milestone(before: int, after: int, batter: String) -> String:
	if before < 50 and after >= 50: return "Fifty for %s!" % batter
	if before < 100 and after >= 100: return "A hundred for %s! Take a bow." % batter
	return ""

static func _short(n) -> String:
	return "" if n == null else String(n).split(" ")[-1]
