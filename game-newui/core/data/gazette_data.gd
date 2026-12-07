class_name GazetteData
extends RefCounted
## Headline tables of the Gazette, generated from the original
## lib/cricket-gazette.ts (every line unchanged).

const CHAMPIONSHIP := {
	"Gujarat Titans": "THE DHOKLA TITANS WIN THE CHAMPIONSHIP",
	"Chennai Super Kings": "THE LIONS ASCEND THE THRONE",
	"Kolkata Knight Riders": "KOLKATA KNIGHT RIDERS RIDE TOWARD THE TITLE",
	"Delhi Capitals": "THE CAPITAL CLAIMS THE CROWN — A RARE BREATH OF FRESH AIR",
	"Mumbai Indians": "MUMBAI ADD ANOTHER TROPHY TO THE CABINET",
	"Royal Challengers Bengaluru": "BENGALURU TAKE THE CROWN; THE CELEBRATIONS CAN LAST ALL NIGHT",
	"Sunrisers Hyderabad": "HYDERABAD LIGHT UP THE FINAL AND TAKE THE CROWN",
	"Rajasthan Royals": "THE ROYALS RECLAIM THE THRONE",
	"Punjab Kings": "PUNJAB CLAIM THE PRIZE — FINALLY, A CALM FINISH",
	"Lucknow Super Giants": "THE SUPER GIANTS MAKE THE TITLE VERY REAL",
}

const FEATURED := {
	"Virat Kohli": { "slug": "virat-kohli", "signature": "the chase ledger" },
	"Rohit Sharma": { "slug": "rohit-sharma", "signature": "the pull-shot column" },
	"Shubman Gill": { "slug": "shubman-gill", "signature": "the cover-drive desk" },
	"Suryakumar Yadav": { "slug": "suryakumar-yadav", "signature": "the 360-degree press room" },
	"Shreyas Iyer": { "slug": "shreyas-iyer", "signature": "the short-ball chapter" },
	"Yashasvi Jaiswal": { "slug": "yashasvi-jaiswal", "signature": "the opening salvo" },
	"Rinku Singh": { "slug": "rinku-singh", "signature": "the closing-over office" },
	"Abhishek Sharma": { "slug": "abhishek-sharma", "signature": "the powerplay desk" },
	"Rishabh Pant": { "slug": "rishabh-pant", "signature": "the reverse-scoop column" },
	"KL Rahul": { "slug": "kl-rahul", "signature": "the timing department" },
	"Sanju Samson": { "slug": "sanju-samson", "signature": "the keeper-batter ledger" },
	"Travis Head": { "slug": "travis-head", "signature": "the opening-burst bureau" },
	"Hardik Pandya": { "slug": "hardik-pandya", "signature": "the all-round dispatch" },
	"Ravindra Jadeja": { "slug": "ravindra-jadeja", "signature": "the left-arm ledger" },
	"Axar Patel": { "slug": "axar-patel", "signature": "the economical left-arm column" },
	"Shivam Dube": { "slug": "shivam-dube", "signature": "the straight-six register" },
	"Cameron Green": { "slug": "cameron-green", "signature": "the all-round almanac" },
	"Will Jacks": { "slug": "will-jacks", "signature": "the two-skill newsroom" },
	"Wanindu Hasaranga": { "slug": "wanindu-hasaranga", "signature": "the wrist-spin notebook" },
	"Jasprit Bumrah": { "slug": "jasprit-bumrah", "signature": "the yorker bureau" },
	"Arshdeep Singh": { "slug": "arshdeep-singh", "signature": "the left-arm late-edition desk" },
	"Kuldeep Yadav": { "slug": "kuldeep-yadav", "signature": "the wrist-spin wire" },
	"Mohammed Shami": { "slug": "mohammed-shami", "signature": "the seam-movement column" },
	"Varun Chakravarthy": { "slug": "varun-chakravarthy", "signature": "the mystery-spin desk" },
	"Yuzvendra Chahal": { "slug": "yuzvendra-chahal", "signature": "the googly ledger" },
	"Mitchell Starc": { "slug": "mitchell-starc", "signature": "the left-arm express" },
	"Trent Boult": { "slug": "trent-boult", "signature": "the new-ball bureau" },
	"Matheesha Pathirana": { "slug": "matheesha-pathirana", "signature": "the sling-action dispatch" },
}

const PLAYER_LINES := {
	"Virat Kohli": { "duck": "The chase ledger opened and closed on the same line: Kohli, 0.", "lowScore": "Kohli made a brief entry in the chase ledger: {runs} from {balls}.", "useful": "Kohli put {runs} in the ledger; the innings had a proper balance sheet.", "halfCentury": "Fifty for Kohli: the chase ledger is taking payments in boundaries.", "century": "A Kohli hundred; the chase ledger has become the front page.", "threeWickets": "Kohli added three wickets to a ledger usually reserved for runs.", "fourWickets": "Four wickets for Kohli: the ledger has opened a bowling column.", "fiveWickets": "Five for Kohli; even the ledger needs a second page.", "economy": "Kohli kept the scoring account unusually tidy over {overs} overs." },
	"Rohit Sharma": { "duck": "The pull-shot column had no copy today: Rohit, 0.", "lowScore": "Rohit filed {runs} before the pull-shot column went to press.", "useful": "Rohit gave the innings {runs} runs and the pull-shot desk a solid paragraph.", "halfCentury": "Fifty for Rohit; the pull-shot column is running long.", "century": "Rohit reaches three figures; the pull-shot desk requests a bigger edition.", "threeWickets": "Three wickets for Rohit; the pull-shot column has found a bowling page.", "fourWickets": "Rohit takes four; the desk is checking its own headline.", "fiveWickets": "Five wickets for Rohit: today the pull-shot column swings both ways.", "economy": "Rohit kept the runs to {runs} from {overs} overs, neat work from the desk." },
	"Shubman Gill": { "duck": "The cover-drive desk received no copy: Gill, 0.", "lowScore": "Gill sent {runs} through the cover-drive desk before filing closed.", "useful": "Gill added {runs}; the cover-drive desk has usable copy.", "halfCentury": "Gill makes fifty; the cover-drive desk gets its full column width.", "century": "A Gill hundred: the cover-drive desk has the whole front page.", "threeWickets": "Three wickets for Gill; the cover-drive desk is now a bowling office.", "fourWickets": "Gill claims four; the desk has updated its job description.", "fiveWickets": "Five for Gill; a cover-drive column has become a bowling special.", "economy": "Gill conceded {runs} in {overs} overs; the desk likes the tidy figures." },
	"Suryakumar Yadav": { "duck": "The 360-degree press room found no angle on the board: SKY, 0.", "lowScore": "SKY found {runs} runs; even the 360-degree desk ran out of angles.", "useful": "SKY gave the 360-degree press room {runs} reasons to keep rotating.", "halfCentury": "Fifty for SKY; the press room needs another wall for the angles.", "century": "A SKY hundred: every angle leads back to the front page.", "threeWickets": "Three wickets for SKY; a new angle has opened in the press room.", "fourWickets": "SKY takes four; the press room is rotating into the bowling section.", "fiveWickets": "Five for SKY; the 360-degree desk has covered every department.", "economy": "SKY gave away {runs} in {overs} overs; not an angle wasted." },
	"Shreyas Iyer": { "duck": "The short-ball chapter ended on page one: Iyer, 0.", "lowScore": "Iyer left {runs} in the short-ball chapter before the next edition.", "useful": "Iyer contributed {runs}; the chapter has enough substance for print.", "halfCentury": "Iyer reaches fifty; the short-ball chapter has a sequel.", "century": "A hundred for Iyer; the chapter has become the whole book.", "threeWickets": "Iyer finds three wickets; the short-ball chapter has a bowling appendix.", "fourWickets": "Four for Iyer; the chapter now needs a fielding map.", "fiveWickets": "Iyer takes five; the short-ball chapter has changed genres.", "economy": "Iyer allowed {runs} in {overs} overs; a disciplined chapter." },
	"Yashasvi Jaiswal": { "duck": "The opening salvo was a blank: Jaiswal, 0.", "lowScore": "Jaiswal sent {runs} from the opening salvo; the innings wanted more.", "useful": "Jaiswal added {runs}; the opening salvo had a useful second paragraph.", "halfCentury": "Fifty for Jaiswal; the opening salvo has reached the middle overs.", "century": "Jaiswal makes a hundred; the opening salvo lasted the whole innings.", "threeWickets": "Three wickets for Jaiswal; the opening salvo has found a new target.", "fourWickets": "Jaiswal takes four; the opening desk has a bowling edition.", "fiveWickets": "Five for Jaiswal; this opening salvo has turned into a full campaign.", "economy": "Jaiswal gave up {runs} in {overs} overs; a measured opening dispatch." },
	"Rinku Singh": { "duck": "The closing-over office had nothing to close: Rinku, 0.", "lowScore": "Rinku filed {runs}; the closing-over office was still waiting for its shift.", "useful": "Rinku added {runs}; the closing-over office has some late copy.", "halfCentury": "Fifty for Rinku; the closing-over office is working overtime.", "century": "Rinku reaches a hundred; the closing-over desk has printed an extra edition.", "threeWickets": "Three wickets for Rinku; the closing-over office has a bowling shift.", "fourWickets": "Rinku claims four; the late edition is now a bowling special.", "fiveWickets": "Five for Rinku; the closing-over office has taken the whole newsroom.", "economy": "Rinku kept it to {runs} in {overs} overs; the late desk stayed composed." },
	"Abhishek Sharma": { "duck": "The powerplay desk filed a blank: Abhishek, 0.", "lowScore": "Abhishek put {runs} on the board before the powerplay desk shut.", "useful": "Abhishek gave the powerplay desk {runs} of useful copy.", "halfCentury": "Fifty for Abhishek; the powerplay desk has gone into extra time.", "century": "A hundred for Abhishek; the powerplay desk is still on deadline.", "threeWickets": "Three wickets for Abhishek; the powerplay desk has a second department.", "fourWickets": "Abhishek takes four; the desk has changed its masthead.", "fiveWickets": "Five for Abhishek; the powerplay desk has a full bowling edition.", "economy": "Abhishek conceded {runs} in {overs} overs; the desk kept the column compact." },
	"Rishabh Pant": { "duck": "The reverse-scoop column has no entry: Pant, 0.", "lowScore": "Pant found {runs}; the reverse-scoop column wanted a longer edition.", "useful": "Pant produced {runs}; the reverse-scoop column has a useful paragraph.", "halfCentury": "Fifty for Pant; the reverse-scoop column has taken the centre spread.", "century": "Pant makes a hundred; the reverse-scoop column needs a pull-out section.", "threeWickets": "Pant takes three; the reverse-scoop column has discovered a bowling page.", "fourWickets": "Four wickets for Pant; the column has expanded beyond its brief.", "fiveWickets": "Pant claims five; the reverse-scoop column has a new beat.", "economy": "Pant conceded {runs} from {overs} overs; the column stayed economical." },
	"KL Rahul": { "duck": "The timing department recorded a clean zero: Rahul, 0.", "lowScore": "Rahul logged {runs}; the timing department has filed a short report.", "useful": "Rahul added {runs}; the timing department found its rhythm.", "halfCentury": "Fifty for Rahul; the timing department has a full-page spread.", "century": "Rahul reaches a hundred; the timing department is printing late.", "threeWickets": "Three wickets for Rahul; the timing department has a bowling desk.", "fourWickets": "Rahul takes four; the department has moved to a larger office.", "fiveWickets": "Five for Rahul; the timing department has taken over the paper.", "economy": "Rahul gave away {runs} in {overs} overs; the department kept its figures neat." },
	"Sanju Samson": { "duck": "The keeper-batter ledger is empty: Samson, 0.", "lowScore": "Samson added {runs}; the ledger has a brief entry and no sequel.", "useful": "Samson put {runs} in the keeper-batter ledger; sensible business.", "halfCentury": "Fifty for Samson; the keeper-batter ledger has a centre-page story.", "century": "A Samson hundred; the ledger has reached its annual report.", "threeWickets": "Three wickets for Samson; the keeper-batter ledger has a bowling column.", "fourWickets": "Samson takes four; the ledger has opened a new account.", "fiveWickets": "Five for Samson; the keeper-batter desk has a complete portfolio.", "economy": "Samson conceded {runs} in {overs} overs; the ledger stayed balanced." },
	"Travis Head": { "duck": "The opening-burst bureau had no burst to report: Head, 0.", "lowScore": "Head sent {runs} to the opening-burst bureau before copy closed.", "useful": "Head provided {runs}; the opening-burst bureau has a proper dispatch.", "halfCentury": "Fifty for Head; the opening-burst bureau is asking for more paper.", "century": "Head makes a hundred; the opening-burst bureau has occupied the front page.", "threeWickets": "Three wickets for Head; the opening-burst bureau has found a bowling beat.", "fourWickets": "Head claims four; the bureau has expanded its coverage.", "fiveWickets": "Five for Head; the opening-burst bureau now runs the whole edition.", "economy": "Head gave up {runs} in {overs} overs; a restrained bulletin." },
	"Hardik Pandya": { "duck": "The all-round dispatch carried no batting copy: Hardik, 0.", "lowScore": "Hardik filed {runs}; the all-round dispatch is holding the second column open.", "useful": "Hardik put {runs} in the all-round dispatch; a useful double-entry.", "halfCentury": "Fifty for Hardik; the all-round dispatch needs a broader masthead.", "century": "Hardik reaches a hundred; the all-round dispatch is now a special edition.", "threeWickets": "Three wickets for Hardik; the all-round dispatch has balanced its books.", "fourWickets": "Hardik takes four; the all-round desk has added a bowling supplement.", "fiveWickets": "Five for Hardik; the all-round dispatch has become a one-player paper.", "economy": "Hardik conceded {runs} in {overs} overs; the all-round ledger stayed orderly." },
	"Ravindra Jadeja": { "duck": "The left-arm ledger has no runs entered for Jadeja: 0.", "lowScore": "Jadeja added {runs}; the left-arm ledger has a concise entry.", "useful": "Jadeja posted {runs}; the left-arm ledger has balanced its columns.", "halfCentury": "Fifty for Jadeja; the left-arm ledger now needs two columns.", "century": "A Jadeja hundred; the left-arm ledger has run out of margins.", "threeWickets": "Three wickets for Jadeja; the left-arm ledger is ticking over.", "fourWickets": "Jadeja claims four; the ledger has added a wicket column.", "fiveWickets": "Five for Jadeja; the left-arm ledger has closed the accounts.", "economy": "Jadeja allowed {runs} in {overs} overs; the left-arm ledger reads neatly." },
	"Axar Patel": { "duck": "The economical left-arm column printed a zero for Axar.", "lowScore": "Axar filed {runs}; the left-arm column has kept the report brief.", "useful": "Axar contributed {runs}; a tidy entry in the left-arm column.", "halfCentury": "Fifty for Axar; even the economical column has filled a page.", "century": "Axar reaches a hundred; the left-arm column needs a special insert.", "threeWickets": "Three wickets for Axar; the economical column has a sharp headline.", "fourWickets": "Axar takes four; the left-arm column has found extra space.", "fiveWickets": "Five for Axar; the economical column has closed the case.", "economy": "Axar conceded {runs} in {overs} overs; the column approves." },
	"Shivam Dube": { "duck": "The straight-six register has no entry for Dube today: 0.", "lowScore": "Dube recorded {runs}; the straight-six register is keeping its powder dry.", "useful": "Dube put {runs} in the register; a useful entry before the big strokes.", "halfCentury": "Fifty for Dube; the straight-six register needs a wider page.", "century": "A Dube hundred; the straight-six register has gone to a second volume.", "threeWickets": "Three wickets for Dube; the register now has a bowling column.", "fourWickets": "Dube claims four; the straight-six register has found another route.", "fiveWickets": "Five for Dube; this register covers every department.", "economy": "Dube gave away {runs} in {overs} overs; a restrained line in the register." },
	"Cameron Green": { "duck": "The all-round almanac opened to a blank for Green: 0.", "lowScore": "Green added {runs}; the almanac has a short but accurate entry.", "useful": "Green posted {runs}; the all-round almanac has both columns in view.", "halfCentury": "Fifty for Green; the almanac has added a full-page feature.", "century": "Green makes a hundred; the almanac has reached a new volume.", "threeWickets": "Three wickets for Green; the almanac is balancing its pages.", "fourWickets": "Green takes four; the all-round almanac has a new chapter.", "fiveWickets": "Five for Green; the almanac has become a complete cricket yearbook.", "economy": "Green conceded {runs} in {overs} overs; a clean almanac entry." },
	"Will Jacks": { "duck": "The two-skill newsroom had no batting copy for Jacks: 0.", "lowScore": "Jacks sent {runs} to the two-skill newsroom; one column remains open.", "useful": "Jacks supplied {runs}; the two-skill newsroom has useful copy.", "halfCentury": "Fifty for Jacks; the newsroom has filled its first column.", "century": "A Jacks hundred; the two-skill newsroom is going to a special print run.", "threeWickets": "Three wickets for Jacks; both newsroom desks are now busy.", "fourWickets": "Jacks claims four; the two-skill newsroom has equal billing.", "fiveWickets": "Five for Jacks; the newsroom has produced a full match edition alone.", "economy": "Jacks allowed {runs} in {overs} overs; a brief note from the second desk." },
	"Wanindu Hasaranga": { "duck": "The wrist-spin notebook has no batting entry for Hasaranga: 0.", "lowScore": "Hasaranga recorded {runs}; the notebook has a small margin note.", "useful": "Hasaranga added {runs}; the wrist-spin notebook has a second column.", "halfCentury": "Fifty for Hasaranga; the wrist-spin notebook needs a new binding.", "century": "Hasaranga reaches a hundred; the notebook is now a full volume.", "threeWickets": "Three wickets for Hasaranga; the wrist-spin notebook is open for business.", "fourWickets": "Hasaranga takes four; the notebook has found its sharpest line.", "fiveWickets": "Five for Hasaranga; the wrist-spin notebook has closed the opposition file.", "economy": "Hasaranga conceded {runs} in {overs} overs; a neat turn of the page." },
	"Jasprit Bumrah": { "duck": "The yorker bureau has no batting line for Bumrah: 0.", "lowScore": "Bumrah added {runs}; the yorker bureau has filed a compact note.", "useful": "Bumrah made {runs}; the yorker bureau has copy from both ends.", "halfCentury": "Fifty for Bumrah; the yorker bureau has gone beyond its usual brief.", "century": "A Bumrah hundred; the yorker bureau is issuing a collector edition.", "threeWickets": "Three wickets for Bumrah; the yorker bureau has delivered its lead story.", "fourWickets": "Bumrah takes four; the yorker bureau has made the stumps its printer.", "fiveWickets": "Five for Bumrah; the yorker bureau has delivered a complete edition.", "economy": "Bumrah gave away {runs} in {overs} overs; the yorker bureau calls that concise." },
	"Arshdeep Singh": { "duck": "The late-edition desk has no batting copy for Arshdeep: 0.", "lowScore": "Arshdeep filed {runs}; the late desk kept the report short.", "useful": "Arshdeep supplied {runs}; the late edition has a useful paragraph.", "halfCentury": "Fifty for Arshdeep; the late desk has a surprising front-page lead.", "century": "A hundred for Arshdeep; the late edition has become the whole newspaper.", "threeWickets": "Three wickets for Arshdeep; the left-arm late desk is on deadline.", "fourWickets": "Arshdeep takes four; the late edition has found its headline.", "fiveWickets": "Five for Arshdeep; the late desk has finished the opposition copy.", "economy": "Arshdeep conceded {runs} in {overs} overs; the late desk approves." },
	"Kuldeep Yadav": { "duck": "The wrist-spin wire has no batting dispatch for Kuldeep: 0.", "lowScore": "Kuldeep sent {runs}; the wrist-spin wire has a brief bulletin.", "useful": "Kuldeep added {runs}; the wrist-spin wire has a useful extra column.", "halfCentury": "Fifty for Kuldeep; the wire needs a longer transmission.", "century": "Kuldeep makes a hundred; the wrist-spin wire has taken over the edition.", "threeWickets": "Three wickets for Kuldeep; the wrist-spin wire has the lead bulletin.", "fourWickets": "Kuldeep claims four; the wire is running a second print.", "fiveWickets": "Five for Kuldeep; the wrist-spin wire has filed a full special report.", "economy": "Kuldeep conceded {runs} in {overs} overs; a clean transmission." },
	"Mohammed Shami": { "duck": "The seam-movement column has no batting report for Shami: 0.", "lowScore": "Shami managed {runs}; the seam column has filed a short note.", "useful": "Shami gave the innings {runs}; the seam column has useful copy.", "halfCentury": "Fifty for Shami; the seam-movement desk has expanded its page.", "century": "A Shami hundred; the seam column is requesting a new edition.", "threeWickets": "Three wickets for Shami; the seam column has found its line.", "fourWickets": "Shami takes four; the movement desk has the whole story.", "fiveWickets": "Five for Shami; the seam column has ended the opposition edition.", "economy": "Shami gave away {runs} in {overs} overs; movement without excess." },
	"Varun Chakravarthy": { "duck": "The mystery-spin desk cannot decode a run for Varun: 0.", "lowScore": "Varun left {runs} on the board; the mystery desk has a short puzzle.", "useful": "Varun added {runs}; the mystery-spin desk has another clue.", "halfCentury": "Fifty for Varun; the mystery desk has a long-form puzzle.", "century": "A Varun hundred; the mystery desk has no room left for questions.", "threeWickets": "Three wickets for Varun; the mystery desk has its first answer.", "fourWickets": "Varun takes four; the puzzle has become a full case file.", "fiveWickets": "Five for Varun; the mystery desk has solved the innings completely.", "economy": "Varun conceded {runs} in {overs} overs; the mystery remains economical." },
	"Yuzvendra Chahal": { "duck": "The googly ledger has no batting entry for Chahal: 0.", "lowScore": "Chahal registered {runs}; the googly ledger has a short turn.", "useful": "Chahal put {runs} in the ledger; the googly column has a second line.", "halfCentury": "Fifty for Chahal; the googly ledger has turned into a long read.", "century": "A Chahal hundred; the googly ledger needs a new binding.", "threeWickets": "Three wickets for Chahal; the googly ledger has its twist.", "fourWickets": "Chahal claims four; the ledger has turned the page on the innings.", "fiveWickets": "Five for Chahal; the googly ledger has closed every account.", "economy": "Chahal conceded {runs} in {overs} overs; the ledger took a neat turn." },
	"Mitchell Starc": { "duck": "The left-arm express has no batting passenger today: Starc, 0.", "lowScore": "Starc made {runs}; the express filed a short stop.", "useful": "Starc added {runs}; the left-arm express has a useful connection.", "halfCentury": "Fifty for Starc; the express is running an extended service.", "century": "Starc reaches a hundred; the express has crossed into a special edition.", "threeWickets": "Three wickets for Starc; the left-arm express is running on schedule.", "fourWickets": "Starc takes four; the express has cleared the platform.", "fiveWickets": "Five for Starc; the left-arm express has shut the station.", "economy": "Starc conceded {runs} in {overs} overs; the express kept its timetable." },
	"Trent Boult": { "duck": "The new-ball bureau has no batting copy for Boult: 0.", "lowScore": "Boult recorded {runs}; the new-ball bureau sent a short telegram.", "useful": "Boult added {runs}; the bureau has copy beyond the opening spell.", "halfCentury": "Fifty for Boult; the new-ball bureau is still on the front page.", "century": "A Boult hundred; the new-ball bureau has printed a collector issue.", "threeWickets": "Three wickets for Boult; the new-ball bureau has early editions ready.", "fourWickets": "Boult claims four; the bureau has struck before the ink dried.", "fiveWickets": "Five for Boult; the new-ball bureau has ended the print run early.", "economy": "Boult conceded {runs} in {overs} overs; a tidy first edition." },
	"Matheesha Pathirana": { "duck": "The sling-action dispatch has no batting line for Pathirana: 0.", "lowScore": "Pathirana sent {runs}; the sling-action desk has a brief dispatch.", "useful": "Pathirana put {runs} on the board; the dispatch has extra copy.", "halfCentury": "Fifty for Pathirana; the sling-action desk needs a longer scroll.", "century": "A Pathirana hundred; the dispatch is going to a special print.", "threeWickets": "Three wickets for Pathirana; the sling-action dispatch is on target.", "fourWickets": "Pathirana takes four; the dispatch has found its line and length.", "fiveWickets": "Five for Pathirana; the sling-action desk has closed the file.", "economy": "Pathirana conceded {runs} in {overs} overs; a compact dispatch." },
}

const EVENT_LINES := {
	"five-wicket-haul": [
		"{player} takes five; the innings has received its final notice.",
		"Five wickets for {player}. The batting order has been asked to leave quietly.",
		"{player} turns the scorecard into a five-part exit interview.",
		"A five-for from {player}; the tail was not the only thing wagging.",
	],
	"century": [
		"{player} reaches three figures; the rest of the innings gets a supporting role.",
		"A hundred for {player}. The bowling plan has been reduced to footnotes.",
		"{player} writes the match report before the press box can.",
		"Century on the board, blank spaces in the opposition field plan.",
	],
	"under-75-all-out": [
		"ALL OUT FOR {score}: THE INNINGS WAS A SHORT STORY WITH A HARD STOP.",
		"{team} fold for {score}; even the scoreboard has finished early.",
		"A total of {score}, all out. The innings required fewer pages than the team sheet.",
		"{team} dismissed for {score}; the batting order made a group exit.",
	],
	"under-100-all-out": [
		"ALL OUT FOR {score}: THE HUNDRED REMAINS A DISTANT LANDMARK.",
		"{team} stop at {score}; the innings did not reach its century of errors.",
		"A sub-100 total and ten wickets down: the scorecard needs no editorial.",
		"{team} dismissed for {score}; the innings folded before the paper did.",
	],
	"final-ball": [
		"ONE BALL LEFT IN THE BOOK: {winner} TAKE THE LAST LINE.",
		"{winner} win on the final ball; the finish needed no second edition.",
		"The last legal ball settles it. {winner} keep the copy, {loser} keep the receipt.",
		"Final ball, final verdict: {winner} leave the press box with the result.",
	],
	"lost-200-plus": [
		"{team} pass 200 and still lose; a generous total, an ungenerous ending.",
		"Two hundred on the board, defeat in the headline: {team} get both columns.",
		"{team} score {score}; the result column declines to be impressed.",
		"A 200-plus effort ends in defeat; the scoreboard has a dry sense of timing.",
	],
	"total-250-plus": [
		"{team} pile up {score}; the boundary rope has had a long evening.",
		"A {score}-run innings: the fielding side may request a larger ground.",
		"{team} reach 250; the scorebook has run out of modest adjectives.",
		"Two-fifty on the board and not a quiet over in sight.",
	],
	"successful-200-chase": [
		"{team} chase {target}; apparently the target was only a suggestion.",
		"A {target}-run chase completed; {team} have declined to admire the total.",
		"{team} run down {target}; the asking rate has been formally ignored.",
		"Target {target}. Result: chased. The arithmetic was not consulted.",
	],
	"final-over": [
		"LAST-OVER BUSINESS: {winner} get home with the deadline approaching.",
		"The final over kept the press room standing; {winner} got the final word.",
		"{winner} finish in the last over. The scoreboard left the copy desk no time.",
		"Six balls from the finish, one winner: {winner} make the final paragraph count.",
	],
	"total-200-plus": [
		"{team} cross 200; the bowlers have inherited a long assignment.",
		"Two hundred up for {team}; the boundary count has editorial approval.",
		"{team} put {score} on the board. The chase starts with a serious number.",
		"A 200-plus total: the innings has exceeded its allotted column inches.",
	],
	"collapse": [
		"A strong start, a sudden queue at the pavilion: {team} finish on {score}.",
		"{team} lose {wickets} wickets for {score}; the innings changes direction without warning.",
		"The early runs stayed; the batting order did not. {team}: {score}/{wickets}.",
		"{team} begin with promise, end with a full fall-of-wickets column.",
	],
	"huge-win": [
		"{winner} win by {margin}; the closing overs were mostly administrative.",
		"A margin of {margin} for {winner}; the result arrived with room to spare.",
		"{winner} make the gap {margin}; the scoreboard has left no close-reading required.",
		"A commanding {margin} victory: {winner} kept the final paragraph brief.",
	],
	"close-finish": [
		"{winner} take it by {margin}; the margin is doing all the talking.",
		"A finish measured in {margin}; {winner} have the last line.",
		"{winner} edge a close one by {margin}. The scorebook may now exhale.",
		"One narrow margin, two full innings: {winner} finish the argument.",
	],
	"exceptional-opposition": [
		"{player} brought a match-sized performance; {winner} still took the team result.",
		"{player} filled the individual column, but {winner} kept the points.",
		"A standout from {loser}, a team result for {winner}; {player} did the heavy lifting alone.",
		"{player} gave {loser} the headline; {winner} kept the result.",
	],
	"low-total": [
		"{team} finish on {score}; the innings left the next side a modest assignment.",
		"A low total of {score}; the chase begins with little arithmetic required.",
		"{team} post {score}/{wickets}; the scoreboard has kept the target compact.",
		"The first innings ends at {score}; the second needs no heroic calculator.",
	],
	"result": [
		"{winner} take the result; the scorecard has the complete account.",
		"Two innings, one result: {winner} finish on the right side of the ledger.",
		"{winner} win. The figures below are the full story, without embellishment.",
		"The match is decided: {winner} get the headline, the scorecard gets the details.",
	],
}

const HUMOUR := {
	"CSK": ["The Yellow Army files another note under “experience”.", "The yellow ledger remains open; the fans have brought spare pages.", "A Thala-sized calm settles over the Yellow Army’s imaginary press box.", "CSK supporters have seen enough seasons to wait for the final over.", "The Yellow Army treats a scoreboard like a long-term investment.", "Chennai’s experience department would like the credit line.", "The yellow shirts are already discussing the next chapter.", "A familiar shade of yellow; a fresh set of fictional receipts.", "The Yellow Army keeps the faith and the scorebook in equal measure.", "CSK’s imaginary old hands have another story for the pavilion.", "The yellow column has room for one more match-day anecdote.", "Chennai brings patience; the result supplies the punchline.", "The Yellow Army has circled the score, then asked for tea.", "A calm yellow dispatch, whatever the scoreboard says.", "The CSK press desk has filed this under “one more season”."],
	"MI": ["Mumbai’s five-star expectations have found fresh copy.", "The blue press room has left space for a comeback paragraph.", "MI fans keep a spare headline ready for the next turn.", "Mumbai’s standards arrive early; the result is expected to follow.", "The blue column has a five-time-sized margin for expectation.", "A Mumbai story, with the comeback chapter still available.", "The MI desk is already checking the next edition date.", "Blue shirts, big expectations, and one more scorecard to discuss.", "Mumbai’s imaginary press box keeps the trophy shelf in view.", "The comeback file is always within reach in the blue office.", "MI’s headline writers have never lacked confidence in the next match.", "A blue dispatch; the expectations remain in full colour.", "Mumbai has placed the next chapter on the desk, just in case.", "The MI column is measuring this result against a high bar.", "Five-star expectations meet one very specific scorecard."],
	"RCB": ["Ee Sala Cup Namdu remains in the fans’ future tense.", "The loyal red-and-black press corps has another scorecard to frame.", "RCB supporters celebrate the possibility of the next celebration.", "The red column keeps its optimism laminated.", "Bengaluru’s faithful have already saved room for another headline.", "RCB’s expectation desk has not run out of stationery.", "The fans remain loyal; the scoreboard remains legally binding.", "Red shirts, full hearts, and a result with its own punctuation.", "Ee Sala Cup Namdu: the slogan survives every comma.", "The RCB press box has reserved a seat for next time.", "Bengaluru’s confidence does not require a run rate.", "The red-and-black faithful have opened the next-match tab already.", "RCB optimism is a season-long subscription, never a single issue.", "The supporters keep the faith; the figures keep the receipts.", "A fresh RCB edition, with the loyal readership intact."],
	"KKR": ["The Purple Army has another chapter for the Knight Riders’ scrapbook.", "Kolkata’s purple press room has kept the ink dramatic.", "The Knight Riders have left room for one more twist in the tale.", "Purple shirts, sharp pencils, and a scorecard that will be debated.", "KKR’s editorial desk is never short of dramatic punctuation.", "The Purple Army has marked the margins in gold and violet.", "Kolkata brings the drama; the scorecard brings the evidence.", "The Knight Riders’ notebook has one more page turned.", "Purple ink suits both a victory lap and a post-match audit.", "KKR’s fans have enough plot for another full edition.", "The Purple Army is already workshopping the next headline.", "A Knight Riders dispatch; the margins are anything but quiet.", "Kolkata’s purple file has room for an unexpected ending.", "The KKR press desk has underlined the result twice.", "Purple and gold: a colour scheme built for a dramatic footnote."],
	"GT": ["The Titans’ calm desk has filed the numbers without fuss.", "Gujarat’s clinical column is letting the figures speak first.", "The Titans keep a straight face; the scoreboard may not.", "A cool-headed GT dispatch, with no extra adjectives required.", "The Titans’ press room has put the result in a neat folder.", "Gujarat prefers the clean line; the scorecard supplies it.", "The Titans have kept the headline tidy and the arithmetic exact.", "A calm blue note from a team that likes its plans in order.", "GT’s desk has checked the figures, then checked them again.", "The Titans’ editorial style: fewer flourishes, clear totals.", "Gujarat lets the scoreline do the loud talking.", "A measured Titans report; the scoreboard has the dramatic part.", "The GT column has made room for one useful exclamation mark.", "Clinical cricket, neatly filed under the correct result.", "The Titans’ press desk has declined to overstate the case."],
	"SRH": ["Hyderabad’s boundary desk has requested extra column width.", "The orange press room has a habit of thinking in big totals.", "SRH’s bat-first imagination has arrived before the scorecard.", "The Sunrisers’ boundary counter needs a fresh sheet.", "Orange ink, big swings, and a bowling column under review.", "The Hyderabad desk is saving space for another boundary.", "SRH’s headline team has moved the boundary rope into the copy.", "The orange file is thick; the figures are thicker.", "Hyderabad’s press room brought a calculator and a spare battery.", "Sunrisers cricket has left the boundary desk unusually busy.", "A bright orange dispatch; the bowling notes stay factual.", "SRH’s scoreboard column has asked for a second page.", "The orange army loves a big number; this edition supplies the context.", "A boundary-heavy reputation meets today’s actual figures.", "Hyderabad’s desk has underlined the total, not rewritten it."],
	"RR": ["The Royals’ desk is comfortable with an unexpected chapter.", "Pink ink, unpredictable turns, and the scorecard as witness.", "Rajasthan’s press room has left room for the surprise ending.", "The Royals have delivered another entry for the “well, then” file.", "RR’s editorial team keeps a spare plot twist in the drawer.", "A pink dispatch where the scoreline gets the final word.", "The Royals’ notebook has a fresh and slightly improbable page.", "Rajasthan keeps the margins open for another change of direction.", "The RR desk has checked the result twice, just to be sure.", "Royal unpredictability, recorded in black and pink.", "The Jaipur press box has a new anecdote for the next edition.", "A surprise may be royal; the numbers remain strictly official.", "The Royals have given the copy desk a turn to explain.", "Pink pages, a new result, and no need to invent a twist.", "Rajasthan’s latest chapter has been filed under “unexpected”."],
	"DC": ["Delhi’s desk has circled the missed opportunity in red ink.", "The Capitals’ press room is checking the next page for consistency.", "DC brings another scorecard for Delhi to debate over chai.", "The capital’s editorial desk has left room for the next correction.", "Delhi’s result column has its own traffic pattern.", "The Capitals keep the copy desk busy with another close reading.", "A Delhi dispatch; the missed chances are only the ones on the card.", "DC’s press room has opened a fresh file marked “next time”.", "The capital has another cricket conversation for the commute.", "Delhi’s headline team has found the result, eventually.", "The Capitals’ notebook is better at keeping records than predictions.", "One more DC edition for the city’s sporting roundtable.", "The Delhi desk has left the rhetoric at the door.", "A capital-city report with the scorecard in charge.", "The Capitals’ editorial board has requested a clearer second draft."],
	"PBKS": ["Punjab’s unpredictable file has another page that refuses to sit still.", "The Kings’ press room has prepared for every ending except the obvious one.", "PBKS has given the copy desk a dramatic final paragraph to file.", "The Punjab ledger keeps the suspense and the score together.", "A Kings dispatch: the result arrived by its own route.", "Punjab’s fans have enough plot for a three-match serial.", "The PBKS desk has checked the finish, then checked the finish again.", "Unpredictability is not a statistic; today’s scorecard is.", "The Kings have sent the press box another turn to explain.", "Punjab’s editorial staff has not yet found the predictable column.", "A fresh PBKS edition, with the drama left in the figures.", "The Kings keep the copy desk alert until the last over.", "Punjab’s match-day notes come with a question mark and a total.", "A dramatic finish suits the Kings’ famously restless notebook.", "The PBKS press room has filed the result under “read twice”."],
	"LSG": ["The Super Giants’ expectations have arrived in a premium folder.", "Lucknow’s press desk is measuring the result against the invoice.", "LSG brings big ambitions; the scorecard handles the review.", "The Super Giants’ editorial board has convened for the second paragraph.", "Lucknow’s blue file is expensive-looking; the numbers stay exact.", "A Super Giants dispatch, with the expectations still in the room.", "The LSG desk has marked the difference between promise and result.", "Lucknow’s headline writers are already revising the next forecast.", "The Super Giants bring ambition; the match brings its own verdict.", "LSG’s press office has requested one more look at the figures.", "A glossy expectation meets a thoroughly unglossy scorecard.", "Lucknow’s notebook has room for a consistency chapter.", "The Super Giants have sent the copy desk back to the calculations.", "A high-expectation dispatch, filed without rounding up the result.", "LSG’s editorial desk has circled the next opportunity in blue."],
}

const TEAM_TO_FRANCHISE := {
	"Chennai Super Kings": "CSK", "Mumbai Indians": "MI", "Royal Challengers Bengaluru": "RCB",
	"Kolkata Knight Riders": "KKR", "Gujarat Titans": "GT", "Sunrisers Hyderabad": "SRH",
	"Rajasthan Royals": "RR", "Delhi Capitals": "DC", "Punjab Kings": "PBKS", "Lucknow Super Giants": "LSG",
}

const EVENT_FITS := {
	"CSK": ["result", "huge-win", "close-finish", "five-wicket-haul"],
	"MI": ["result", "huge-win", "close-finish", "successful-200-chase"],
	"RCB": ["result", "final-ball", "final-over", "close-finish"],
	"KKR": ["result", "under-75-all-out", "under-100-all-out", "collapse", "final-ball"],
	"GT": ["result", "huge-win", "close-finish", "successful-200-chase"],
	"SRH": ["result", "total-200-plus", "total-250-plus", "lost-200-plus"],
	"RR": ["result", "collapse", "low-total", "close-finish"],
	"DC": ["result", "lost-200-plus", "close-finish", "huge-win"],
	"PBKS": ["result", "final-ball", "final-over", "close-finish"],
	"LSG": ["result", "huge-win", "lost-200-plus", "close-finish"],
}

const CATEGORY_LABELS := {
	"five-wicket-haul": "BOWLING MASTERCLASS", "century": "RECORD BREAKER", "under-75-all-out": "TOTAL COLLAPSE",
	"under-100-all-out": "BATTING COLLAPSE", "final-ball": "LAST-BALL DRAMA", "lost-200-plus": "200-PLUS HEARTBREAK",
	"total-250-plus": "RECORD TOTAL", "successful-200-chase": "TITANIC CHASE", "final-over": "LAST-OVER DRAMA",
	"total-200-plus": "BATTING MASTERCLASS", "collapse": "MIDDLE-ORDER COLLAPSE", "huge-win": "DOMINANT DISPLAY",
	"close-finish": "DOWN TO THE MARGIN", "exceptional-opposition": "INDIVIDUAL BRILLIANCE", "low-total": "LOW-SCORING AFFAIR",
	"result": "MATCH REPORT",
}

const PLAYER_LABELS := {
	"duck": "DUCK", "lowScore": "SHORT STAY", "useful": "USEFUL CONTRIBUTION", "halfCentury": "HALF-CENTURY", "century": "CENTURY",
	"threeWickets": "THREE-WICKET HAUL", "fourWickets": "FOUR-WICKET HAUL", "fiveWickets": "FIVE-WICKET HAUL", "economy": "TIGHT SPELL",
}

