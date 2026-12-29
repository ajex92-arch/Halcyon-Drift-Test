extends Node
## WHAT THIS IS: the check of order DEPUTYMEND1: the Deputy never puts an item on hold that the person ordered (the mark
## "own", switch "deputy_own"), and the catch-up pay writes no line into the news feed.
##
## HOW IT WORKS: it runs one of four parts, by --dm-mode:
##   (none)  matches in the seat of a human Admiral with no computer pilots, stepped by hand, the treasury empty
##             o1  the person's ship item at the head of the list is never held beside the Deputy
##             o2  the same with a research, a facility and a mining drone at the head
##             o3  the Deputy's own dear item at the head is held, as before
##             o4  the person's item on their own repeat keeps the mark; on a repeat the Deputy turned on, and a Deputy's
##                 item under the person's repeat, have none and are held
##             o4r a rebuild at the dock has no mark and may be held
##             o5  an item of the Deputy's right after a refused order of the person has no mark
##             o6  with "deputy_own" off the person's item is held and no item has the mark
##             o7  the same as o1 when the Deputy takes the seat by itself
##             o8  no living miner and three drones of the Deputy waiting behind the person's dear item: the free drones
##                 still come, and no item of the list moves; with "deputy_own" off it goes as before
##             o9  when the chair passes to a computer Admiral, it holds a dear item the person had ordered like its own
##           then it counts, in two scenes without a living miner, how long a drone of the Deputy waits behind an item of
##           the person's (no check: the figures are printed)
##   feed    in a match with pilots (--all-ai --variant=bounties:on): a team falls behind, is paid and uses up its cap
##             n1  no line of the news feed speaks of the catch-up pay, the pay is as it was, the words are still kept
##             n2  the gold rings have the turrets to draw round before the cap is spent, none after; with a window, the
##                 match holds the game's own ring (without one that part is printed as owed)
##   old     (with --replay=<a recording of deputy2_check's case m1>) plays it and prints on which ticks each item is held
##   match   (with --order-log or --admiral-replay) watches a whole computer match until 90 s after a team falls behind
##
## HOW TO RUN IT ("godot" is the Godot console program, started from the folder that holds remake/):
##   godot --headless --path remake --fixed-fps 60 -- --auto --role=admiral --seed=1 --no-jungle --force-hud --test=deputymend1_check
## The first two parts print "deputymend1_check: <n> checks, <k> failures" and, only when k is 0,
## "deputymend1_check: 0 failures"; each case prints "REACHED <case> <n>".
##
## WHO USES IT: main.gd loads it for --test=deputymend1_check (it calls setup()).

## The scene a match is built from.
const WORLD_SCENE := "res://scenes/world/world.tscn"
## Thirty seconds of the match, in ticks.
const WATCH := 1800
## Seventy seconds: past the window the Deputy reads its income from.
const PAST_INCOME := 4200
## How many checks the two checking parts make.
const EXPECTED_CHECKS := {"": 15, "feed": 2}
## The longest match the "match" part watches, in match seconds, and how long it goes on after a team falls behind.
const MATCH_CAP := 2400.0
## Match seconds the "match" part goes on after a team is first behind.
const AFTER_BEHIND := 90.0

## The match main.gd built.
var world: World
## Which part runs ("", "feed", "old" or "match").
var _mode := ""
## How many checks were made.
var _checks := 0
## How many of them failed.
var _fails := 0
## The news feed's lines since the last clear.
var _feed: Array[String] = []
## The catch-up credits paid to pilots since the last payment began.
var _paid := 0.0
## The match second a team was first behind in the "match" part, or -1.
var _behind_at := -1.0
## True once the "match" part has printed its result.
var _done := false


## main.gd calls this once, right after the World is built.
func setup(w: World) -> void:
	world = w
	_mode = str(Game.opt("dm-mode", ""))
	if _mode == "match":
		Events.feed.connect(_on_feed)
		return
	w.set_physics_process(false)
	_run.call_deferred()


## The "match" part only watches: the match steps by itself.
func _physics_process(_dt: float) -> void:
	if _mode != "match" or _done or world == null:
		return
	if _behind_at < 0.0 and world.has_meta("comeback_director"):
		var director := world.get_meta("comeback_director") as ComebackDirector
		if director.is_behind(0) or director.is_behind(1):
			_behind_at = world.time
	if world.phase != "play" or world.time >= MATCH_CAP or (_behind_at >= 0.0 and world.time >= _behind_at + AFTER_BEHIND):
		_finish_match()


## Close the log or the playback of the "match" part and print what it saw.
func _finish_match() -> void:
	_done = true
	var director := world.get_meta("comeback_director") as ComebackDirector
	var tick := world.tick_count
	var print_now := str(OrderLog.fingerprint_pair(world))
	world.orders.close(world)
	var lines := _feed.filter(func(t: String) -> bool: return t.contains("atch-up"))
	print("dm_match: ended at tick %d fingerprint %s; a team first behind at %.0f s; paid to the teams %s; feed lines %d, of them catch-up %d" % [tick, print_now, _behind_at, str(director.paid), _feed.size(), lines.size()])
	var r := world.orders.replay
	if r != null:
		print("dm_match: replay compared %d fingerprint lines, %d differ, %d command differences" % [r.compared, r.mismatches, r.command_diffs])
	var ok: bool = _behind_at >= 0.0 and (r == null or (r.compared > 0 and r.mismatches == 0))
	print("deputymend1_check: %d failures" % (0 if ok else 1))
	get_tree().quit()


## All cases of the part, then the closing line.
func _run() -> void:
	if _mode == "old":
		_old_recording()
		get_tree().quit()
		return
	if _mode == "feed":
		_feed_cases()
	else:
		var hold: Variant = Game.variants.get("order_hold", "")
		Game.variants["order_hold"] = "on"
		_cases()
		_drone_scene("a: the treasury held at 250", true)
		_drone_scene("b: 250 once, then the normal income", false)
		Game.variants["order_hold"] = hold
	Game.world = world
	var wanted := int(EXPECTED_CHECKS.get(_mode, 0))
	if _checks != wanted:
		_fails += 1
		print("deputymend1_check: FAIL count: %d checks ran, %d wanted" % [_checks, wanted])
	print("deputymend1_check: %d checks, %d failures" % [_checks, _fails])
	if _fails == 0:
		print("deputymend1_check: 0 failures")
	get_tree().quit()


## The cases in the Admiral's seat.
func _cases() -> void:
	_ship_case()
	_head_case("o2 a research the person ordered is never held", "o2r", OrderKinds.RESEARCH, "repairBays", true)
	_head_case("o2 a facility the person ordered is never held", "o2f", OrderKinds.MODULE, "research", false)
	_head_case("o2 a mining drone the person ordered is never held", "o2d", OrderKinds.DRONE, "", false)
	_deputys_own_case()
	_repeat_case("o4 the person's item on their own repeat comes round again and is not held", "o4a", true, false)
	_repeat_case("o4 a person's item on a repeat the Deputy turned on is held", "o4b", false, false)
	_repeat_case("o4 a Deputy's item under the person's repeat is held", "o4c", true, true)
	_refit_case()
	_refused_case()
	_switch_off_case()
	_away_case()
	_no_miner_case("o8", "on")
	_no_miner_case("o8b", "off")
	_chair_passed_case()


## Count one check and print its line.
func _check(what: String, ok: bool, detail: String = "") -> void:
	_checks += 1
	if not ok:
		_fails += 1
	print("deputymend1_check: %s %s %s" % ["PASS" if ok else "FAIL", what, detail])


## What the match did to reach a case.
func _reached(case: String, n: int, what: String) -> void:
	print("REACHED %s %d (%s)" % [case, n, what])


## A new match in the seat of a human Admiral with no computer pilots, stepped by the check.
func _new_world() -> World:
	Game.options["no-pilots"] = true
	seed(7)
	var w := (load(WORLD_SCENE) as PackedScene).instantiate() as World
	add_child(w)
	w.set_physics_process(false)
	Game.world = w
	w.setup("admiral")
	Game.options.erase("no-pilots")
	return w


## Free a match the check built.
func _drop(w: World) -> void:
	remove_child(w)
	w.free()
	Game.world = world


## `n` ticks of `w`; with `money` 0 or more the team's treasury is set to it before every tick.
func _steps(w: World, n: int, money: float = -1.0) -> void:
	for i in n:
		if money >= 0.0:
			w.teams[w.human_team].treasury = money
		Game.world = w
		w._physics_process(1.0 / 60.0)


## An order of the person in the Admiral's seat, from the screen's door; returns the queue's answer.
func _person(w: World, kind: String, settings: Dictionary, target_kind: String = "none", target = null) -> String:
	return w.orders.submit(Order.make(kind, w.human_team, Rules.ADMIRAL_SEAT, true, settings, [], target_kind, target))


## An order of the Deputy's, carried out at once, through the door its own buying uses.
func _deputys(w: World, kind: String, settings: Dictionary, target_kind: String = "none", target = null) -> String:
	return w.orders.apply_now(Order.make(kind, w.human_team, OrderKinds.DEPUTY_SEAT, false, settings, [], target_kind, target))


## The person orders one Fighter squadron.
func _buy(w: World) -> String:
	return _person(w, OrderKinds.PRODUCE, {"hull": Ships.DEFAULT_HULL, "count": 3, "rally": "lane"})


## The build list of the person's team.
func _list(w: World) -> Production:
	return w.teams[w.human_team].production


## The id of the item at place `n` of the list, or "".
func _id(w: World, n: int) -> String:
	var items := _list(w).items
	return str(items[n]["id"]) if items.size() > n else ""


## `n` ticks with the treasury empty, watching item `id`: on how many it was held, on how many it waited (held, or for ore)
## beside a working Deputy, and whether it carries the mark "own".
func _watch(w: World, id: String, n: int) -> Dictionary:
	var out := {"held": 0, "waited": 0, "own": false, "listed": false}
	for i in n:
		_steps(w, 1, 0.0)
		var it := _list(w).find(id)
		if it.is_empty():
			continue
		out["listed"] = true
		out["own"] = bool(it.get("own", false))
		if bool(it["held"]):
			out["held"] += 1
		if (bool(it["held"]) or it["why"] == "ore") and w.admiral_ai[w.human_team] != null:
			out["waited"] += 1
	return out


## The words of a watch for a check's line.
func _seen(s: Dictionary) -> String:
	return "held %d ticks, waited %d, mark %s" % [s["held"], s["waited"], s["own"]]


## o1: three squadrons, the treasury empty, the Deputy on for thirty seconds.
func _ship_case() -> void:
	var w := _new_world()
	var said := ""
	for i in 3:
		said += _buy(w)
	_steps(w, 10, 0.0)
	var first := _id(w, 0)
	said += _person(w, OrderKinds.DEPUTY, {"preset": "balanced"})
	var s := _watch(w, first, WATCH)
	_reached("o1", s["waited"], "ticks the first squadron waited beside the Deputy")
	_check("o1 the person's first squadron is never held", said == "" and first != "" and s["waited"] > 0 and s["held"] == 0 and s["own"],
		"(answers '%s', %s)" % [said, _seen(s)])
	_drop(w)


## o2: an item of another kind at the head, two squadrons behind it.
func _head_case(what: String, case: String, kind: String, target: String, needs_module: bool) -> void:
	var w := _new_world()
	if needs_module:
		(w.teams[w.human_team] as TeamState).facilities["research"] = true
	_steps(w, 2, 0.0)
	var said := ""
	if kind == OrderKinds.DRONE:
		said += _person(w, kind, {"node": ""})
	else:
		said += _person(w, kind, {}, "id", target)
	_steps(w, 5, 0.0)
	var first := _id(w, 0)
	said += _buy(w) + _buy(w)
	_steps(w, 5, 0.0)
	said += _person(w, OrderKinds.DEPUTY, {"preset": "balanced"})
	var s := _watch(w, first, WATCH)
	_reached(case, s["waited"], "ticks the item of kind %s at the head waited beside the Deputy" % str(_list(w).find(first).get("kind", "")))
	_check(what, said == "" and first != "" and s["waited"] > 0 and s["held"] == 0 and s["own"], "(answers '%s', %s)" % [said, _seen(s)])
	_drop(w)


## o3: the Deputy's own squadron first, the person's behind it.
func _deputys_own_case() -> void:
	var w := _new_world()
	_steps(w, 2, 0.0)
	var said := _person(w, OrderKinds.DEPUTY, {"preset": "balanced"})
	_steps(w, 5, 0.0)
	said += _deputys(w, OrderKinds.PRODUCE, {"hull": Ships.DEFAULT_HULL, "count": 3, "rally": "lane"})
	var first := _id(w, 0)
	said += _buy(w)
	var s := _watch(w, first, WATCH)
	_reached("o3", s["held"], "ticks the Deputy's own squadron was held")
	_check("o3 the Deputy's own dear item is held, as before", said == "" and first != "" and s["held"] > 0 and not s["own"],
		"(answers '%s', %s)" % [said, _seen(s)])
	_drop(w)


## o4: a squadron on repeat is paid, built and comes round again; then it waits at the head beside the Deputy. `persons`:
## the person turned the repeat on (else the Deputy's seat did); `deputys`: the first squadron is the Deputy's order.
func _repeat_case(what: String, case: String, persons: bool, deputys: bool) -> void:
	var w := _new_world()
	var ts := w.teams[w.human_team] as TeamState
	_steps(w, 2, 0.0)
	var said := ""
	if persons:
		said += _person(w, OrderKinds.SET_REPEAT, {"repeat": 1}, "id", Ships.DEFAULT_HULL)
		_steps(w, 5, 0.0)
	if deputys:
		said += _deputys(w, OrderKinds.PRODUCE, {"hull": Ships.DEFAULT_HULL, "count": 3, "rally": "lane"})
	else:
		said += _buy(w)
	_steps(w, 5, 0.0)
	var old := _id(w, 0)
	if not persons:
		said += _deputys(w, OrderKinds.SET_REPEAT, {"repeat": 1}, "id", Ships.DEFAULT_HULL)
	ts.treasury = float(RtsHulls.price_of(Ships.DEFAULT_HULL, 3))
	var again := ""
	for i in 7200:
		_steps(w, 1)
		if _list(w).find(old).is_empty():
			again = _id(w, 0)
			break
	ts.treasury = 0.0
	_steps(w, 2, 0.0)
	said += _buy(w)
	_steps(w, 5, 0.0)
	said += _person(w, OrderKinds.DEPUTY, {"preset": "balanced"})
	var s := _watch(w, again, WATCH)
	_reached(case, s["waited"], "ticks the repeated squadron waited beside the Deputy")
	var want: bool = persons and not deputys
	var ok: bool = said == "" and old != "" and again != "" and again != old and s["waited"] > 0 and (s["held"] == 0) == want and s["own"] == want
	_check(what, ok, "(answers '%s', item %s came round as %s, %s)" % [said, old, again, _seen(s)])
	_drop(w)


## o4r: a squadron docks with a ship missing; its rebuild stands first, the person's squadron behind it.
func _refit_case() -> void:
	var w := _new_world()
	var made: Dictionary = _list(w).spawn_now(Ships.DEFAULT_HULL, 3)
	var rec := w.squads.get(int(made.get("squad", 0))) as Squad
	_steps(w, 2, 0.0)
	var ships := SquadronThink.live_ships(w, rec)
	w.combat.kill(ships[0], DamageInfo.new())
	_steps(w, 2, 0.0)
	for ship: Ship in SquadronThink.live_ships(w, rec):
		DockRefit.dock_ship(w, rec, ship)
	DockRefit.complete_dock(w, rec)
	var first := _id(w, 0)
	var refit := bool(_list(w).find(first).get("refit", false))
	var said := _buy(w)
	_steps(w, 5, 0.0)
	said += _person(w, OrderKinds.DEPUTY, {"preset": "balanced"})
	var s := _watch(w, first, WATCH)
	_reached("o4r", s["held"], "ticks the rebuild was held")
	_check("o4r a rebuild at the dock has no mark and the Deputy may hold it", said == "" and refit and s["held"] > 0 and not s["own"],
		"(answers '%s', a rebuild %s, %s)" % [said, refit, _seen(s)])
	_drop(w)


## o5: the person sends one research twice in one tick: both are queued, and the second is refused only as it is carried
## out, while `pending` holds it. On that tick the Deputy buys a drone and a squadron.
func _refused_case() -> void:
	var w := _new_world()
	(w.teams[w.human_team] as TeamState).facilities["research"] = true
	_steps(w, 2, 0.0)
	var said := _person(w, OrderKinds.DEPUTY, {"preset": "balanced"})
	_steps(w, 5, 0.0)
	var waiting := _list(w).items.size()
	var refusals := _refused_count(w, OrderKinds.RESEARCH)
	said += _person(w, OrderKinds.RESEARCH, {}, "id", "repairBays") + _person(w, OrderKinds.RESEARCH, {}, "id", "repairBays")
	for i in 10:
		_steps(w, 1, 0.0)
		if _list(w).items.size() > waiting:
			break
	refusals = _refused_count(w, OrderKinds.RESEARCH) - refusals
	var before := _list(w).items.size()
	var bought := before - waiting
	said += w.command.build_drone(w.human_team)
	said += _deputys(w, OrderKinds.PRODUCE, {"hull": Ships.DEFAULT_HULL, "count": 3, "rally": "lane"})
	var added := _list(w).items.slice(before)
	var marked := added.filter(func(it: Dictionary) -> bool: return it.has("own")).size()
	_reached("o5", added.size(), "items of the Deputy's added after the person's refused order")
	_check("o5 an item of the Deputy's after a refused order of the person has no mark", said == "" and bought == 1 and refusals == 1 and added.size() == 2 and marked == 0,
		"(answers '%s', %d research listed, %d refused, %d added, %d with the mark)" % [said, bought, refusals, added.size(), marked])
	_drop(w)


## How many orders of `kind` of the person's team were refused so far.
func _refused_count(w: World, kind: String) -> int:
	var row: Dictionary = w.orders.call("_row", {"team": w.human_team, "kind": kind})
	var n := 0
	for code in (row["refused"] as Dictionary):
		n += int((row["refused"] as Dictionary)[code])
	return n


## o6: the switch off: o1 again, and the item is held.
func _switch_off_case() -> void:
	var had := Game.variants.has("deputy_own")
	var was: Variant = Game.variants.get("deputy_own")
	Game.variants["deputy_own"] = "off"
	var w := _new_world()
	var said := ""
	for i in 3:
		said += _buy(w)
	_steps(w, 10, 0.0)
	var first := _id(w, 0)
	said += _person(w, OrderKinds.DEPUTY, {"preset": "balanced"})
	var s := _watch(w, first, WATCH)
	var marked := _list(w).items.filter(func(it: Dictionary) -> bool: return it.has("own")).size()
	_reached("o6", s["held"], "ticks the person's first squadron was held with the switch off")
	_check("o6 with the switch off the person's item is held and no item has the mark", said == "" and first != "" and s["held"] > 0 and marked == 0,
		"(answers '%s', %s, %d with the mark)" % [said, _seen(s), marked])
	_drop(w)
	if had:
		Game.variants["deputy_own"] = was
	else:
		Game.variants.erase("deputy_own")


## o7: no press: the Deputy takes the seat after the quiet.
func _away_case() -> void:
	var w := _new_world()
	var deputy := w.orders.deputy
	var said := ""
	for i in 3:
		said += _buy(w)
	_steps(w, 10, 0.0)
	var first := _id(w, 0)
	for i in Absence.AWAY_TICKS + 600:
		_steps(w, 1, 0.0)
		if deputy.away:
			break
	var s := _watch(w, first, WATCH)
	_reached("o7", s["waited"], "ticks the first squadron waited beside the Deputy that took the seat")
	_check("o7 the Deputy that took the seat by itself never holds it", said == "" and deputy.away and s["waited"] > 0 and s["held"] == 0,
		"(answers '%s', away %s, %s)" % [said, deputy.away, _seen(s)])
	_drop(w)


## o9: the person's three squadrons, then the chair passes to a computer Admiral (as a passed mutiny does it).
func _chair_passed_case() -> void:
	var w := _new_world()
	var said := ""
	for i in 3:
		said += _buy(w)
	_steps(w, 10, 0.0)
	var first := _id(w, 0)
	(w.teams[w.human_team] as TeamState).admiral = "ai"
	w.admiral_ai[w.human_team] = AdmiralAI.new(w, w.human_team)
	var s := _watch(w, first, WATCH)
	_reached("o9", s["held"], "ticks the person's first squadron was held by the computer Admiral")
	_check("o9 a computer Admiral holds a dear item the person had ordered", said == "" and first != "" and s["held"] > 0 and s["own"],
		"(answers '%s', %s)" % [said, _seen(s)])
	_drop(w)


## o8: the team's miners are gone, the treasury stays at 250 (a drone is paid for, the squadron is not), the person's
## squadron stands first and the Deputy has three drones behind it. With the switch on a free drone comes within the free
## drones' own time and nothing in the list moves; with it off the Deputy holds the squadron and its own drone is built.
func _no_miner_case(case: String, rule: String) -> void:
	var had := Game.variants.has("deputy_own")
	var was: Variant = Game.variants.get("deputy_own")
	if rule == "off":
		Game.variants["deputy_own"] = "off"
	var w := _new_world()
	var team := w.human_team
	var ts := w.teams[team] as TeamState
	_steps(w, 2, 0.0)
	var said := _buy(w)
	_steps(w, 5, 0.0)
	var first := _id(w, 0)
	said += _person(w, OrderKinds.DEPUTY, {"preset": "balanced"})
	_steps(w, PAST_INCOME, 0.0)
	for u in w.units.duplicate():
		if u is MiningDrone and u.team == team and u.alive:
			w.combat.kill_silently(u)
	ts.treasury = 250.0
	for i in 3:
		said += _deputys(w, OrderKinds.DRONE, {"node": ""})
	var queued := ts.drones_queued()
	var free_before := ts.drones_free
	var free_time := float(Structures.MINING_DRONE["free_every"])
	var after := -1.0
	for i in int(free_time * 60.0) + 600:
		_steps(w, 1, 250.0)
		if w.mining_drone_count(team) > 0:
			after = (i + 1) / 60.0
			break
	var it := _list(w).find(first)
	var still := _id(w, 0) == first and not it.is_empty() and not bool(it.get("started", true))
	var held := bool(it.get("held", false))
	var free := ts.drones_free - free_before
	var seen := "answers '%s', %d drones queued, the first new miner after %.2f s (the free drones' time %.0f s), free ones %d; the person's item first %s, held %s" % [said, queued, after, free_time, free, still, held]
	_reached(case, queued, "drones queued with no living miner")
	if rule == "off":
		_check("o8b with the switch off it goes as before: the squadron is held and a drone of the Deputy is built", said == "" and queued >= 3 and still and held and after >= 0.0 and after < 10.0 and free == 0, "(%s)" % seen)
	else:
		_check("o8 a free drone comes within its own time while the Deputy's drones wait, and no drone jumps the queue", said == "" and queued >= 3 and still and not held and after >= 0.0 and after <= free_time + 1.0 and free == 1, "(%s)" % seen)
	_drop(w)
	if had:
		Game.variants["deputy_own"] = was
	else:
		Game.variants.erase("deputy_own")


## The count of the waiting drones: the scene of freeze3_check's a6 (the person's squadron with a first order after 70
## seconds with nothing coming in), then the team's miners are taken away. With `pinned` the treasury stays at 250 (a drone
## is paid for, the squadron is not); else it is 250 once and the team earns what it earns. No check: figures only.
func _drone_scene(scene: String, pinned: bool) -> void:
	var w := _new_world()
	var team := w.human_team
	var said := _person(w, OrderKinds.DEPUTY, {"preset": "balanced"})
	_steps(w, 2, 0.0)
	said += _buy(w)
	_steps(w, 2, 0.0)
	var id := _id(w, 0)
	var at := w.mothership(team).global_position + Vector2(0.0, 2000.0)
	said += _person(w, OrderKinds.FIRST_ORDER, {"order": OrderKinds.MOVE, "at": "point", "x": int(at.x), "y": int(at.y)}, "item", id)
	_steps(w, PAST_INCOME, 0.0)
	var had := w.mining_drone_count(team)
	for u in w.units.duplicate():
		if u is MiningDrone and u.team == team and u.alive:
			w.combat.kill_silently(u)
	var left := w.mining_drone_count(team)
	var key := "own_drone_wait:team%d" % team
	var from := int(Game.usage.get(key, 0))
	(w.teams[team] as TeamState).treasury = 250.0
	var first_miner := -1
	var started := -1
	var most := 0
	for i in 24000:
		_steps(w, 1, 250.0 if pinned else -1.0)
		most = maxi(most, _list(w).items.filter(func(d: Dictionary) -> bool: return d["kind"] == Production.DRONE and not d.has("own") and not d["started"]).size())
		if started < 0 and bool(_list(w).find(id).get("started", true)):
			started = i
		if first_miner < 0 and w.mining_drone_count(team) > 0:
			first_miner = i
			break
	print("deputymend1_check: DRONE scene %s: answers '%s', miners before they were taken %d, after %d; a drone of the Deputy waited behind the person's item without a miner %d s; the first new miner %s; the squadron started %s; most drones of the Deputy waiting %d" % [scene, said, had, left,
		int(Game.usage.get(key, 0)) - from,
		"after %.0f s" % (first_miner / 60.0) if first_miner >= 0 else "none in 400 s",
		"after %.0f s" % (started / 60.0) if started >= 0 else "not in that time", most])
	_drop(w)


## The news feed's line.
func _on_feed(text: String, _tone: String = "", _team: int = -1) -> void:
	_feed.append(text)


## A catch-up payment to a pilot.
func _on_paid(_p: RefCounted, amount: float, reason: String) -> void:
	if reason == "comeback":
		_paid += amount


## Team 0 destroys `u` as the feature sees it: [credits to its pilots, rise of its treasury].
func _pay(feature: ComebackBountiesFeature, u: Unit) -> Array:
	_paid = 0.0
	var before: float = world.teams[0].treasury
	feature._on_unit_killed(u, null)
	return [_paid, float(world.teams[0].treasury) - before]


## n1 and n2: team 0 falls behind, is paid for a turret, then has 200 of its cap left and is paid for another.
func _feed_cases() -> void:
	world.minion_director.next_wave = INF
	var feature := world.features.get("bounties") as ComebackBountiesFeature
	if feature == null:
		_check("n1 the match has the catch-up pay", false)
		return
	var director := feature.director
	Events.feed.connect(_on_feed)
	Events.credits_earned.connect(_on_paid)
	var turrets: Array = world.turrets.filter(func(t: Turret) -> bool: return t.alive and t.team == 1)
	var kills: Array = []
	for i in 12:
		kills.append(1000.0)
	world.time = 1000.0
	director.behind_until = [-1.0, -1.0]
	director.d_since = [900.0, -1.0]
	director.kill_log = [[], kills]
	director.paid = [0.0, 0.0]
	director.update()
	var behind := director.is_behind(0)
	var words := [director.banner_line]
	var ring := BountyRing.new()
	ring.director = director
	world.add_child(ring)
	var round_before := ring.director.bounty_structures(0).size()
	var first := _pay(feature, turrets[0])
	words.append(director.banner_line)
	director.paid = [3800.0, 0.0]
	var second := _pay(feature, turrets[1])
	words.append(director.banner_line)
	var round_after := ring.director.bounty_structures(0).size()
	var said := _feed.filter(func(t: String) -> bool: return t.contains("atch-up"))
	var money: bool = absf(first[0] - 166.667) < 0.01 and absf(first[1] - 83.333) < 0.01 and absf(second[0] - 133.333) < 0.01 and absf(second[1] - 66.667) < 0.01 and director.left(0) <= 0.0
	var kept: bool = words.all(func(t: String) -> bool: return t.begins_with("CATCH-UP PAY: ")) and str(words[2]).contains("used up")
	_reached("n1", (1 if behind else 0) + (1 if first[0] > 0.0 else 0) + (1 if second[0] > 0.0 else 0), "fallen behind %s, two payments; lines heard %d" % [behind, _feed.size()])
	_check("n1 no news line speaks of the catch-up pay, the pay is as it was and the words are kept", behind and said.is_empty() and money and kept,
		"(catch-up lines %s; paid %.3f and %.3f, then %.3f and %.3f; words %s)" % [str(said), first[0], first[1], second[0], second[1], str(words)])
	_reached("n2", round_before, "structures the rings go round before the cap is spent, %d after" % round_after)
	# The game's own ring is made only with a window (ComebackDirector.enable_banner()): with one it is looked for in the
	# match, without one that part is owed.
	var real_ring := true
	if DisplayServer.get_name() == "headless":
		print("deputymend1_check: OWED n2 the game's own ring: a run without a window makes none")
	else:
		var made := world.get_children().filter(func(c: Node) -> bool: return c is BountyRing and c != ring)
		real_ring = made.size() == 1 and (made[0] as BountyRing).director == director
	_check("n2 the gold rings have the turrets to draw round until the cap is spent", real_ring and director.banner and round_before > 0 and round_after == 0,
		"(the banner %s, round %d before, %d after)" % [director.banner, round_before, round_after])


## The "old" part: the recording of deputy2_check's m1, played by the command line's --replay, the treasury emptied every
## tick as when it was made. Prints, for each item, the ticks it was held on.
func _old_recording() -> void:
	var w := _new_world()
	var held := {}
	for tick in range(1, 2001):
		_steps(w, 1, 0.0)
		for it: Dictionary in _list(w).items:
			if not bool(it["held"]):
				continue
			var spans: Array = held.get(str(it["id"]), [])
			if not spans.is_empty() and int(spans[-1][1]) == tick - 1:
				spans[-1][1] = tick
			else:
				spans.append([tick, tick])
			held[str(it["id"])] = spans
	var rule := str(Game.variant("deputy_own"))
	var r := w.orders.replay
	w.orders.close(w)
	for id: String in held:
		print("dm_old: held %s ticks %s" % [id, str(held[id])])
	print("dm_old: items held %d, deputy_own '%s'" % [held.size(), rule])
	if r != null:
		print("dm_old: replay compared %d fingerprint lines, %d differ, %d command differences" % [r.compared, r.mismatches, r.command_diffs])
	if r != null and r.compared > 0 and r.mismatches == 0 and not held.is_empty():
		print("dm_old: done")
	_drop(w)
