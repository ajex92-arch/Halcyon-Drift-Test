extends Node
## WHAT THIS IS: the check of the switch "hangar_mends" and of the one-kit sale: a mining drone order on hold counts as no
## drone, one click on a kit stack sells one kit, a person whose jump site is gone stays docked, and a jump goes only where
## the ship fits.
##
## HOW IT WORKS: setup() takes every computer pilot out of the match (so nothing else jumps or dies), then drives the real
## game: the drone factory, the hangar's cards and row, the jump and its end, the respawn at a forward site. New names are
## reached by get() or call(), and new words are written out here, so the check parses on a game without them and is then
## red on its own FAIL lines. It finds the places with no free landing spot by itself, with its own copy of the nine
## directions a landing spot is looked for in, and fails when the map holds none. EXPECTED_CHECKS is the number of checks
## a pilot's run must make, EXPECTED_ADMIRAL the Admiral's run.
##
## HOW TO RUN IT ("godot" is the Godot console program, started from the folder that holds remake/; the default map):
##   godot --headless --path remake --fixed-fps 60 -- --auto --role=pilot --bot=input --force-hud --no-admiral-ai --seed=7 --test=hangarjump_check
## and the same with --role=admiral (the deputy's case alone).
##
## HOW TO READ THE OUTPUT: a "hangarjump_check: REACHED <case> <n>" line for each case that got as far as its own
## assertions, a "hangarjump_check: FAIL <what>" line for each difference, then "hangarjump_check: N checks, K failures"
## (and, only when K is 0, "hangarjump_check: 0 failures").
##
## WHO USES IT: main.gd loads it for --test=hangarjump_check; a check list may run it. It changes the match freely, so it
## is only for this check.

## How many checks a pilot's run must make, and the Admiral's run.
const EXPECTED_CHECKS := 39
const EXPECTED_ADMIRAL := 3 # the Admiral's run makes the check of j8 and the two of j6
const WINDOW := Vector2i(1280, 720) # the window the hangar is laid out in
const SWITCH := "hangar_mends" # the rule variant this check is about
## The words the game should show (drafts).
const S1 := "Your jump site was destroyed: you are still docked. Pick another."
const S2_BANNER := "The jump site is gone: you'll stay docked." # the banner during the spool
const S2_HANGAR := "the jump site is gone, you will stay docked: " # part of the hangar's status line
const S3 := "Not in an open lane: your ship cannot go there." # a site outside the lanes
const S4 := "No room there to land your ship." # a site with no free spot
const S5 := "Sell one: +%d" # a kit stack's card
const S6 := "No room to land there now: you are still docked. Pick another." # the room went during the spool
## The words of the old rule.
const OLD_LOST := "Your jump site was destroyed: you launched at the mothership."
## The part a case buys and the hull that takes it.
const PART := "pd_module"
const PART_HULL := "logistics" # a hull that takes PART
## The turn between two tried landing directions and how many are tried (LandingSpot's numbers).
const STEP := 0.698
const TRIES := 9 # LandingSpot.TRIES
const LANDING := 300.0 # RedeployFeature.LANDING_DIST
## How far apart the points are that the search for a place looks at, and how far from the map's edge they start (world
## units).
const GRID := 100.0
const EDGE := 700.0 # the margin that keeps all nine spots inside the map

## The running match (set by setup()).
var world: World
var hud: Hud # the match's HUD
var hg: Hangar # its hangar, once shown
var lib: Script # the hangar's launch script
## The human's team.
var team := 0
var toasts: Array = [] # every pop-up shown since setup()
var checks := 0 # checks made
var failures := 0 # checks that went wrong
## Where the two motherships stood at the start.
var _homes: Array[Vector2] = []
## A repair bay's radius (read from a bay spawned for it).
var _bay_r := 0.0


## main.gd calls this once, right after the World is built.
func setup(w: World) -> void:
	world = w
	world.minion_director.next_wave = INF
	lib = load("res://scripts/ui/hangar_launch.gd") as Script
	get_tree().root.size = WINDOW
	await _frames(30)
	hud = get_tree().root.find_child("Hud", true, false) as Hud
	var want := EXPECTED_ADMIRAL if world.human_role == "admiral" else EXPECTED_CHECKS
	if hud == null or world.human == null:
		_expect(false, "seat: no HUD or no human seat")
	else:
		team = world.human.team
		Events.toast.connect(func(text: String) -> void: toasts.append(text))
		Game.variants["parts_wave"] = "off"
		Game.variants["hangar_ledger"] = "on"
		_mends(true)
		_still()
		for t in 2:
			world.teams[t].facilities["hyperspace"] = true
			_homes.append(world.mothership(t).global_position)
		var probe := _bay(team, _homes[team])
		_bay_r = probe.radius
		world.combat.kill_silently(probe)
		await _physics(3)
		if world.human_role == "admiral":
			await _case_j8()
			await _case_j6()
		else:
			_case_h1()
			_case_h2()
			await _case_h3()
			_case_h4()
			await _case_j1()
			await _case_j2()
			_case_j3()
			await _case_j4()
			await _case_j5()
			await _case_j7()
			await _case_f1_f7()
			_case_f2()
			_case_f3()
			await _case_f4()
			_case_f4b()
			_case_f4c()
			_case_f5()
			_case_f8()
			_case_f6()
	if checks != want:
		failures += 1
		print("hangarjump_check: FAIL count: %d checks, %d expected" % [checks, want])
	print("hangarjump_check: %d checks, %d failures" % [checks, failures])
	if failures == 0:
		print("hangarjump_check: 0 failures")
	get_tree().quit()


## One check: count it and print `what` when it is not `ok`.
func _expect(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("hangarjump_check: FAIL ", what)


## Case `name_of` got to its assertions, with `n` of what it works on.
func _reached(name_of: String, n: int) -> void:
	print("hangarjump_check: REACHED %s %d" % [name_of, n])


## Wait `n` drawn frames.
func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## Wait `n` ticks of the match.
func _physics(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


## The switch for the whole match; no team has its own.
func _mends(on: bool) -> void:
	Game.variants[SWITCH] = "on" if on else "off"
	for t in 2:
		(Game.team_variants[t] as Dictionary).erase(SWITCH)


## The count of usage counter `key`.
func _usage(key: String) -> int:
	return int(Game.usage.get(key, 0))


## The jumps of team `t` counted as having found no room.
func _no_room(t: int) -> int:
	return _usage("jump_no_room:team%d" % t)


## Every computer pilot leaves the field and waits out the whole check.
func _still() -> void:
	for p: PilotProfile in world.profiles:
		if p == world.human:
			continue
		var s := p.ship
		p.ship = null
		p.state = "dead"
		p.respawn_t = 1.0e9
		if s != null and is_instance_valid(s):
			world.combat.kill_silently(s)


## Put pilot `q` back in the dock without a death.
func _take(q: PilotProfile) -> void:
	var s := q.ship
	q.ship = null
	q.state = "docked"
	q.respawn_t = 0.0
	q.spool_bay = null
	q.spool_site = null
	if s != null and is_instance_valid(s):
		world.combat.kill_silently(s)
	if q.role == "admiral":
		world.teams[q.team].admiral_docked = true


## A computer pilot for one case. The world drives a docked one on its next tick, so start its jump before any await.
func _pilot(label: String, t: int, slot: int, hull: String = "fighter") -> PilotProfile:
	var q := PilotProfile.new(label, t, slot, false)
	q.hull_id = hull
	q.role = "mid"
	world.profiles.append(q)
	world.pilot_ai[q] = PilotAI.new(world, q)
	return q


## A case's computer pilot leaves the match.
func _drop(q: PilotProfile) -> void:
	_take(q)
	world.pilot_ai.erase(q)
	world.profiles.erase(q)


## The match's jump feature.
func _redeploy() -> RedeployFeature:
	return world.features["redeploy"] as RedeployFeature


## Pilot `q`'s jump finishes now, as MatchRules does it at the end of the spool.
func _land(q: PilotProfile) -> void:
	q.state = "docked"
	q.respawn_t = 0.0
	_redeploy().finish(q)


## Team `t`'s mothership systems fail for `secs` seconds (0: they work).
func _fail(t: int, secs: float) -> void:
	world.mothership(t).failure_t = secs


## An anchored repair bay of team `t` at `at`.
func _bay(t: int, at: Vector2) -> RepairBay:
	var b := world.spawn_bay(t, at)
	_move_bay(b, at)
	return b


## Put bay `b` at `at`, arrived and set up.
func _move_bay(b: RepairBay, at: Vector2) -> void:
	b.global_position = at
	b.anchor = at
	b.state = "anchored"


## Team `t` loses every repair bay.
func _no_bays(t: int) -> void:
	for b: RepairBay in world.bays.duplicate():
		if b.team == t:
			world.combat.kill_silently(b)


## A finished turret of ours on every free site we may build on.
func _fill_sites() -> void:
	for n: ResourceNode in world.nodes:
		if n.free_slot() >= 0 and n.build_blocker(team, "pd") == "":
			world.spawn_turret(team, n, n.free_slot(), "pd", true)


## A finished turret of ours in an open lane with a free spot for a ship of radius `r`.
func _lane_turret(r: float) -> Turret:
	_fill_sites()
	for t: Turret in world.turrets:
		if t.alive and t.team == team and t.is_built() and world.map.in_open_lane(t.global_position) \
				and _free(t.global_position, _homes[team], _dist(t.radius, r), r + 30.0) != Vector2.INF:
			return t
	return null


## The radius of a ship of hull `hull`.
func _radius(hull: String) -> float:
	return float(Ships.HULLS[hull]["radius"])


## How far from a site of radius `site_r` a ship of radius `r` lands.
func _dist(site_r: float, r: float) -> float:
	return maxf(LANDING, site_r + r + 60.0)


## May a ship's circle of `radius` stand at `p`: inside the map and clear of rock.
func _spot_ok(p: Vector2, radius: float) -> bool:
	if p.x < 200.0 or p.y < 200.0 or p.x > MapLayout.W - 200.0 or p.y > MapLayout.H - 200.0:
		return false
	return not world.asteroids.blocked(p, radius)


## The first free one of the nine spots round `site`, starting toward the angle `base`; Vector2.INF when all are taken.
func _free_at(site: Vector2, base: float, dist: float, radius: float) -> Vector2:
	for i in TRIES:
		var turn := STEP * float((i + 1) >> 1) * (1.0 if i % 2 == 1 else -1.0)
		var p := site + Vector2.from_angle(base + turn) * dist
		if _spot_ok(p, radius):
			return p
	return Vector2.INF


## _free_at(), starting toward the point `toward`.
func _free(site: Vector2, toward: Vector2, dist: float, radius: float) -> Vector2:
	return _free_at(site, (toward - site).angle(), dist, radius)


## The first grid point for which `good` says yes, or Vector2.INF. The points stand far enough from the map's edge that
## all nine spots round them are inside the map: a place is blocked by rock, not by the edge.
func _find(good: Callable) -> Vector2:
	var y := EDGE
	while y < MapLayout.H - EDGE:
		var x := EDGE
		while x < MapLayout.W - EDGE:
			var s := Vector2(x, y)
			if good.call(s):
				return s
			x += GRID
		y += GRID
	return Vector2.INF


## A place where team `t`'s ship of `hull` finds no free spot, at least `far` from the team's mothership.
func _blocked_place(t: int, hull: String, far: float = 0.0) -> Vector2:
	var r := _radius(hull)
	var home := _homes[t]
	return _find(func(s: Vector2) -> bool:
		return s.distance_to(home) >= far and _free(s, home, _dist(_bay_r, r), r + 30.0) == Vector2.INF)


## The place with a free spot nearest to `near` among those at least `least` from it (and at least `out` from the
## mothership), or Vector2.INF.
func _open_place(t: int, hull: String, near: Vector2, least: float, out: float = 0.0) -> Vector2:
	var r := _radius(hull)
	var home := _homes[t]
	var best := {"at": Vector2.INF, "d": INF}
	_find(func(s: Vector2) -> bool:
		var d := s.distance_to(near)
		if d >= least and s.distance_to(home) >= out and d < float(best["d"]) and not world.asteroids.blocked(s, _bay_r) \
				and _free(s, home, _dist(_bay_r, r), r + 30.0) != Vector2.INF:
			best["at"] = s
			best["d"] = d
		return false)
	return best["at"]


## A place with a free spot now and none once the mothership stands elsewhere: {"site", "home"}, or {} when none is found.
func _turning_place(hull: String) -> Dictionary:
	var r := _radius(hull)
	var home := _homes[team]
	var d := _dist(_bay_r, r)
	var found := {}
	_find(func(s: Vector2) -> bool:
		var base := (home - s).angle()
		if _free_at(s, base, d, r + 30.0) == Vector2.INF:
			return false
		for k in [10.0, 20.0, 30.0]:
			var other: float = base + deg_to_rad(k)
			if _free_at(s, other, d, r + 30.0) != Vector2.INF:
				continue
			for far in [3000.0, 1500.0, 5000.0, 800.0]:
				var at: Vector2 = s + Vector2.from_angle(other) * far
				if _spot_ok(at, 400.0) and _free(s, at, d, r + 30.0) == Vector2.INF:
					found["site"] = s
					found["home"] = at
					return true
		return false)
	return found


## Open the hangar, bring it up to date and let it lay out.
func _show() -> void:
	hud._open_hangar()
	hg = hud.hangar
	hg._refresh()
	await _frames(4)


## The buttons of the hangar's row of sites.
func _row_buttons() -> Array[Button]:
	var out: Array[Button] = []
	for c in (hg.get("_bay_row") as Container).get_children():
		if c is Button and not c.is_queued_for_deletion():
			out.append(c as Button)
	return out


## Does the row hold a line that reads `text`?
func _row_label(text: String) -> bool:
	for c in (hg.get("_bay_row") as Container).get_children():
		if c is Label and not c.is_queued_for_deletion() and (c as Label).text == text:
			return true
	return false


## The row's button of bay `b`, or null.
func _bay_button(b: RepairBay) -> Button:
	var want := "Repair bay at %s" % Rules.display_label(world.place_name(b.global_position))
	for button: Button in _row_buttons():
		if button.text == want:
			return button
	return null


## The parts the human can still undo.
func _part_lines() -> int:
	var n := 0
	for ln: Dictionary in world.human.ledger.lines:
		if String(ln["kind"]) == "part":
			n += 1
	return n


# --- the drones ------------------------------------------------------------------------------

## No living drone and an empty list; returns our team.
func _no_drones() -> TeamState:
	var ts: TeamState = world.teams[team]
	for d: MiningDrone in world.mining_drones.duplicate():
		if d.team == team:
			world.combat.kill_silently(d)
	ts.production.items.clear()
	ts.drone_queue.clear()
	return ts


## Three held drone orders and no drone; the drone line runs 1,201 ticks. Returns how many free drones it built.
func _held_scene() -> int:
	var ts := _no_drones()
	for i in 3:
		var it: Dictionary = ts.production.add_drone("")
		ts.production.hold(str(it["id"]), true)
	ts.free_drone_t = float(Structures.MINING_DRONE["free_every"])
	var before := ts.drones_free
	for i in 1201:
		ts.drone_line.tick(1.0 / 60.0)
	return ts.drones_free - before


## h1, h1b: held orders are no drones with the switch on, and are with it off.
func _case_h1() -> void:
	_mends(true)
	var got := _held_scene()
	_reached("h1", world.teams[team].production.count_kind("drone"))
	_expect(got == 1 and world.mining_drone_count(team) == 1, "h1 held orders are no drones: %d free drones, %d alive" % [got, world.mining_drone_count(team)])
	_mends(false)
	got = _held_scene()
	_reached("h1b", world.teams[team].production.count_kind("drone"))
	_expect(got == 0 and world.mining_drone_count(team) == 0, "h1b switch off: %d free drones, %d alive" % [got, world.mining_drone_count(team)])
	_mends(true)


## h2: the order being built and the ones waiting still count.
func _case_h2() -> void:
	var ts := _no_drones()
	for i in 3:
		ts.production.add_drone("")
	ts.treasury = 10000.0
	ts.production.tick(1.0 / 60.0)
	var building := ts.drone_queue.size()
	ts.free_drone_t = 0.5
	var before := ts.drones_free
	for i in 180:
		ts.drone_line.tick(1.0 / 60.0)
	_reached("h2", ts.production.count_kind("drone"))
	_expect(building == 1 and ts.drones_free == before and world.mining_drone_count(team) == 0,
			"h2 one building, two waiting: %d building, %d free drones, %d alive" % [building, ts.drones_free - before, world.mining_drone_count(team)])


# --- the kits -------------------------------------------------------------------------------

## The human with all gear slots empty.
func _empty_slots() -> PilotProfile:
	var p := world.human
	for i in p.inventory.size():
		p.inventory[i] = {}
	return p


## h3: one click on the card of a stack of kits.
func _case_h3() -> void:
	var p := world.human
	_take(p)
	p.hull_id = "fighter"
	_empty_slots()
	p.inventory[0] = {"id": Items.KIT["id"], "count": 3}
	await _show()
	var card: CardButton = (hg.get("_slots") as Array)[0]
	var foot := card.foot.text
	var before := p.credits
	card.pressed.emit()
	var s: Dictionary = p.inventory[0]
	var left := int(s.get("count", 0))
	_reached("h3", 3)
	_expect(left == 2 and is_equal_approx(p.credits - before, 30.0) and foot == S5 % 30,
			"h3 one click sells one kit: %d left, +%.1f, the card read '%s'" % [left, p.credits - before, foot])
	p.inventory[0] = {"id": Items.KIT["id"], "count": 1}
	hg._refresh()
	before = p.credits
	card.pressed.emit()
	_expect((p.inventory[0] as Dictionary).is_empty() and is_equal_approx(p.credits - before, 30.0),
			"h3 a click sells the last kit: %s, +%.1f" % [str(p.inventory[0]), p.credits - before])


## h4: the old command, and gear with the new argument.
func _case_h4() -> void:
	var p := _empty_slots()
	p.inventory[0] = {"id": Items.KIT["id"], "count": 3}
	var before := p.credits
	var why := HumanCmd.run(world, "sell_slot", [0])
	_reached("h4", 3)
	_expect(why == "" and (p.inventory[0] as Dictionary).is_empty() and is_equal_approx(p.credits - before, 90.0),
			"h4 the old command sells the stack: '%s' %s, +%.1f" % [why, str(p.inventory[0]), p.credits - before])
	var gear: String = Items.ITEMS.keys()[0]
	p.inventory[1] = {"id": gear}
	before = p.credits
	why = HumanCmd.run(world, "sell_slot", [1, 1])
	var want := float(Items.ITEMS[gear]["price"]) * Rules.SELL_BACK
	_expect(why == "" and (p.inventory[1] as Dictionary).is_empty() and is_equal_approx(p.credits - before, want),
			"h4 gear with one: '%s' %s, +%.1f of %.1f" % [why, str(p.inventory[1]), p.credits - before, want])
	p.inventory[0] = {"id": Items.KIT["id"], "count": 1}
	before = p.credits
	why = HumanCmd.run(world, "sell_slot", [0, 1])
	_expect(why == "" and (p.inventory[0] as Dictionary).is_empty() and is_equal_approx(p.credits - before, 30.0),
			"h4 the last kit with one: '%s' %s, +%.1f" % [why, str(p.inventory[0]), p.credits - before])


# --- a jump whose site is gone ----------------------------------------------------------------

## The person buys a part and jumps to a turret of an open lane by the hangar's own launch. Returns {"site", "paid", "ok"}.
func _scene() -> Dictionary:
	var p := world.human
	_take(p)
	_fail(team, 0.0)
	if hud.help != null and hud.help.visible:
		hud._toggle_help()
	p.hull_id = PART_HULL
	p.modules.clear()
	p.ledger.clear()
	p.credits = 5000.0
	var before := p.credits
	var said := HumanCmd.run(world, "toggle_module", [PART])
	var paid := before - p.credits
	var site := _lane_turret(_radius(PART_HULL))
	await _show()
	if site != null:
		lib.call("launch_at", hg, site.uid)
	var ok := said == "" and site != null and p.state == "spooling" and p.spool_site == site and not hg.visible and _part_lines() == 1
	return {"site": site, "paid": paid, "ok": ok}


## The site dies and the spool ends. Returns the number of part lines before it.
func _site_dies(site: Turret) -> int:
	var lines := _part_lines()
	if site != null:
		world.combat.kill_silently(site)
	await _physics(3)
	world.human.respawn_t = 0.05
	await _physics(8)
	return lines


## j1: the site dies, the person stays docked and can undo.
func _case_j1() -> void:
	_mends(true)
	var p := world.human
	var sc: Dictionary = await _scene()
	var said := toasts.count(S1)
	var lines: int = await _site_dies(sc["site"])
	_reached("j1", lines)
	var state := p.state
	var flew := p.ship != null
	var held := _part_lines()
	var before := p.credits
	var why := HumanCmd.run(world, "undo")
	_expect(sc["ok"] and state == "docked" and not flew and held == 1 and why == "" and is_equal_approx(p.credits - before, float(sc["paid"])),
			"j1 stays docked: ready %s, %s, ship %s, %d part lines, undo '%s' gave %.1f of %.1f" % [str(sc["ok"]), state, str(flew), held, why, p.credits - before, float(sc["paid"])])
	_expect(toasts.count(S1) - said == 1, "j1 told once: %d times" % (toasts.count(S1) - said))


## j2: the same while the mothership's systems fail.
func _case_j2() -> void:
	var p := world.human
	var sc: Dictionary = await _scene()
	_no_bays(team)
	_fail(team, 30.0)
	var lines: int = await _site_dies(sc["site"])
	_reached("j2", lines)
	_expect(sc["ok"] and p.state == "docked" and p.ship == null and _part_lines() == 1,
			"j2 systems failed, docked at once: ready %s, %s, ship %s, %d part lines" % [str(sc["ok"]), p.state, str(p.ship != null), _part_lines()])
	_fail(team, 0.0)


## j3: a computer pilot's jump is as before.
func _case_j3() -> void:
	_mends(true)
	_no_bays(team)
	_fail(team, 0.0)
	var q := _pilot("hj-j3", team, 8)
	var site := _lane_turret(_radius("fighter"))
	var why := _redeploy().start(q, site)
	var lost := _usage("redeploy_site_lost")
	world.combat.kill_silently(site)
	_land(q)
	var near := INF if q.ship == null else q.ship.global_position.distance_to(world.mothership(team).launch_point(q.slot, _radius("fighter")))
	_reached("j3", _usage("redeploy_site_lost") - lost)
	_expect(why == "" and q.state == "flying" and near < 50.0, "j3 computer flies at the mothership: '%s' %s, %.0f from its launch point" % [why, q.state, near])
	_take(q)
	site = _lane_turret(_radius("fighter"))
	why = _redeploy().start(q, site)
	world.combat.kill_silently(site)
	_fail(team, 30.0)
	_land(q)
	var mid := q.state
	_fail(team, 0.0)
	_land(q)
	_expect(why == "" and mid == "spooling" and q.state == "flying", "j3 computer waits for the systems: '%s' %s, then %s" % [why, mid, q.state])
	_drop(q)


## j4: the words while the drive still spools.
func _case_j4() -> void:
	var p := world.human
	var sc: Dictionary = await _scene()
	if sc["site"] != null:
		world.combat.kill_silently(sc["site"])
	p.respawn_t = 100.0
	_no_bays(team)
	_fail(team, 30.0)
	await _physics(3)
	await _show()
	hud.banner.refresh()
	var title := (hud.banner.get("_title") as Label).text
	var line := (hud.banner.get("_sub") as Label).text
	var status := (hg.get("_sub") as Label).text
	_reached("j4", 1 if p.state == "spooling" else 0)
	_expect(sc["ok"] and line == S2_BANNER and status.contains(S2_HANGAR) and title.begins_with("Hyperspace jump in "),
			"j4 words during the spool: title '%s', banner '%s', hangar '%s'" % [title, line, status])
	_fail(team, 0.0)
	_take(p)


## j5: with the switch off the ship is launched as before.
func _case_j5() -> void:
	_mends(false)
	var p := world.human
	var sc: Dictionary = await _scene()
	var said := toasts.count(OLD_LOST)
	var lines: int = await _site_dies(sc["site"])
	_reached("j5", lines)
	_expect(sc["ok"] and p.state == "flying" and toasts.count(OLD_LOST) - said == 1 and _part_lines() == 0,
			"j5 switch off, launched: ready %s, %s, %d old messages, %d part lines" % [str(sc["ok"]), p.state, toasts.count(OLD_LOST) - said, _part_lines()])
	_mends(true)


## j7: the hangar opens again, also beside the death card, but not over Help.
func _case_j7() -> void:
	var p := world.human
	var sc: Dictionary = await _scene()
	await _site_dies(sc["site"])
	_reached("j7", 1 if sc["ok"] else 0)
	_expect(sc["ok"] and hud.hangar.visible and p.state == "docked", "j7 the hangar opens again: open %s, %s" % [str(hud.hangar.visible), p.state])
	sc = await _scene()
	hud._toggle_help()
	await _site_dies(sc["site"])
	var help_on := hud.help != null and hud.help.visible
	_expect(sc["ok"] and not hud.hangar.visible and help_on and p.state == "docked",
			"j7 not over Help: hangar %s, Help %s, %s" % [str(hud.hangar.visible), str(help_on), p.state])
	if help_on:
		hud._toggle_help()
	# After a death the card stays until the next launch: a jump made then and called off reopens the hangar beside it.
	_take(p)
	p.hull_id = "fighter"
	world.launch(p)
	var flew := p.state == "flying"
	if p.ship != null:
		world.combat.kill(p.ship, DamageInfo.new())
	await _physics(3)
	var died := p.state == "dead"
	p.respawn_t = 0.05
	await _physics(8)
	await _frames(30)
	sc = await _scene()
	var card_then := hud.death_card.visible
	await _site_dies(sc["site"])
	await _frames(30)
	_reached("j7d", 1 if flew and died and card_then else 0)
	_expect(flew and died and card_then and sc["ok"] and hud.hangar.visible and hud.death_card.visible and p.state == "docked",
			"j7 beside the death card: flew %s, died %s, card %s, ready %s, hangar %s, card after %s, %s" % [str(flew), str(died), str(card_then), str(sc["ok"]), str(hud.hangar.visible), str(hud.death_card.visible), p.state])


## j8, the Admiral's seat: a called-off jump opens nothing. An armed map tool and a picked build row both stay.
func _case_j8() -> void:
	var p := world.human
	var ts: TeamState = world.teams[team]
	_take(p)
	p.hull_id = "fighter"
	await _physics(3)
	await _frames(30)
	var ov := hud.overlay
	ts.production.items.clear()
	ts.treasury = 0.0
	var item := str(ts.production.add_ship("fighter", 1)["id"])
	var site := _lane_turret(_radius("fighter"))
	var why := "no site" if site == null else HumanCmd.run(world, "hyperspace", [site.uid])
	ov.pick_build(item)
	ov.arm("turret")
	await _frames(10)
	var ready := why == "" and p.state == "spooling" and ov.build_pick == item and ov.tool == "turret"
	var said := toasts.count(S1)
	if site != null:
		world.combat.kill_silently(site)
	await _physics(3)
	p.respawn_t = 0.05
	await _physics(8)
	await _frames(10)
	var shut := hud.hangar == null or not hud.hangar.visible
	_reached("j8", 1 if ready else 0)
	_expect(ready and p.state == "docked" and shut and ov.tool == "turret" and ov.build_pick == item and toasts.count(S1) - said == 1,
			"j8 the Admiral's tool and row stay: ready %s ('%s'), %s, hangar shut %s, tool '%s', row '%s', %d messages" % [str(ready), why, p.state, str(shut), ov.tool, ov.build_pick, toasts.count(S1) - said])
	ov.disarm()
	ov.drop_pick()
	ts.production.items.clear()
	if not shut:
		hud.hangar.closed.emit()


## The person in the Admiral's seat (its own run).
func _case_j6() -> void:
	var p := world.human
	var ts: TeamState = world.teams[team]
	var dep: Deputy = world.orders.deputy
	_take(p)
	p.hull_id = PART_HULL
	p.modules.clear()
	p.ledger.clear()
	p.credits = 5000.0
	var said := HumanCmd.run(world, "toggle_module", [PART])
	var preset := "" if dep == null else dep.apply_order({"settings": {"preset": "balanced"}})
	var site := _lane_turret(_radius(PART_HULL))
	var why := "no site" if site == null else HumanCmd.run(world, "hyperspace", [site.uid])
	var ready := dep != null and said == "" and preset == "" and why == "" and p.state == "spooling"
	if dep != null:
		dep.absence.last_input = world.tick_count
	ts.defend_point = world.mothership(team).global_position
	ts.defend_until = world.time + 600.0
	if site != null:
		world.combat.kill_silently(site)
	p.respawn_t = 0.05
	await _physics(600)
	_reached("j6", _part_lines())
	_expect(ready and p.state == "docked" and p.ship == null and _part_lines() == 1,
			"j6 ten seconds on still docked: ready %s ('%s' '%s' '%s'), %s, %d part lines" % [str(ready), said, preset, why, p.state, _part_lines()])
	# The 90 seconds without a flying key: the stopwatch is set back to one second short of them.
	if dep != null:
		dep.absence.last_input = world.tick_count - Absence.away_ticks() + 60
	ts.defend_point = world.mothership(team).global_position
	ts.defend_until = world.time + 600.0
	var waited := 0
	while p.state != "flying" and waited < 900:
		await _physics(1)
		waited += 1
	_expect(ready and p.state == "flying" and dep.away and waited >= 50 and _part_lines() == 0,
			"j6 the deputy launches it: %s after %d ticks, away %s, %d part lines" % [p.state, waited, str(dep != null and dep.away), _part_lines()])


# --- the room -------------------------------------------------------------------------------

## A Destroyer's row and jump to a bay outside the lanes, with the switch on and then off.
func _case_f1_f7() -> void:
	_mends(true)
	var p := world.human
	_take(p)
	_no_bays(team)
	p.hull_id = "destroyer"
	var r := _radius("destroyer")
	var home := _homes[team]
	var at := _find(func(s: Vector2) -> bool:
		return not world.map.in_open_lane(s) and not world.asteroids.blocked(s, _bay_r) \
				and _free(s, home, _dist(_bay_r, r), r + 30.0) != Vector2.INF)
	var b := _bay(team, at)
	await _show()
	var button := _bay_button(b)
	_reached("f1", _row_buttons().size())
	_expect(at != Vector2.INF and button != null and button.disabled and button.tooltip_text == S3 and _row_label(S3),
			"f1 row: place %s, button %s, disabled %s, tip '%s', label %s" % [str(at), str(button != null), str(button != null and button.disabled), "" if button == null else button.tooltip_text, str(_row_label(S3))])
	var why := HumanCmd.run(world, "hyperspace", [b.uid])
	_expect(at != Vector2.INF and why == S3 and p.state == "docked", "f1 start: '%s' %s" % [why, p.state])
	_take(p)
	_mends(false)
	await _show()
	button = _bay_button(b)
	_reached("f7", _row_buttons().size())
	_expect(button != null and not button.disabled, "f7 switch off, the button: there %s, disabled %s" % [str(button != null), str(button != null and button.disabled)])
	p.hull_id = "bomber"
	_no_bays(team)
	b = _bay(team, _blocked_place(team, "bomber"))
	why = HumanCmd.run(world, "hyperspace", [b.uid])
	_expect(why == "" and p.state == "spooling", "f7 switch off, the jump with no room starts: '%s' %s" % [why, p.state])
	_take(p)
	_mends(true)


## f2: a small ship's jump to a bay with no free spot is refused.
func _case_f2() -> void:
	_no_bays(team)
	var at := _blocked_place(team, "bomber")
	var p := world.human
	_take(p)
	p.hull_id = "bomber"
	var b := _bay(team, at)
	var why := HumanCmd.run(world, "hyperspace", [b.uid])
	_reached("f2", TRIES if at != Vector2.INF else 0)
	_expect(at != Vector2.INF and why == S4 and p.state == "docked", "f2 no free spot: place %s, '%s' %s" % [str(at), why, p.state])
	_take(p)


## f3: the computer's choice passes a bay with no free spot over.
func _case_f3() -> void:
	_no_bays(team)
	var q := PilotProfile.new("hj-f3", team, 8, false)
	q.hull_id = "bomber"
	q.role = "mid"
	var brain := PilotAI.new(world, q)
	var at := _blocked_place(team, "bomber", 11000.0)
	var other := _open_place(team, "bomber", at, 1500.0)
	var near := _bay(team, at)
	var far := _bay(team, other)
	var launch := world.mothership(team).launch_point(q.slot)
	var saves := launch.distance_to(at) - other.distance_to(at)
	var pick := _redeploy().pick_site(brain, at)
	_reached("f3", int(saves))
	var picked_free := pick != null and _free(pick.global_position, _homes[team], _dist(pick.radius, _radius("bomber")), _radius("bomber") + 30.0) != Vector2.INF
	_expect(at != Vector2.INF and other != Vector2.INF and saves >= RedeployFeature.MIN_GAIN and pick != null and pick != near and picked_free,
			"f3 the computer passes it over: places %s %s, saves %.0f, picked %s (the blocked %s, the free %s)" % [str(at), str(other), saves, str(pick), str(near), str(far)])
	# The same with a turret: one of ours stands, for this case, where the ship finds no free spot.
	_no_bays(team)
	var r := _radius("bomber")
	var home := _homes[team]
	var turret := _lane_turret(r)
	var was := turret.global_position
	var taken := _find(func(s: Vector2) -> bool:
		return s.distance_to(home) >= 11000.0 and _free(s, home, _dist(turret.radius, r), r + 30.0) == Vector2.INF)
	var beyond := _open_place(team, "bomber", taken, 1500.0)
	turret.global_position = taken
	_bay(team, beyond)
	pick = _redeploy().pick_site(brain, taken)
	_reached("f3t", int(turret.radius))
	_expect(taken != Vector2.INF and beyond != Vector2.INF and pick != null and pick != turret,
			"f3 a turret with no free spot is passed over: places %s %s, picked %s (the turret %s)" % [str(taken), str(beyond), str(pick), str(turret)])
	turret.global_position = was


## The jump starts with a free spot; the mothership stands elsewhere when the spool ends.
func _case_f4() -> void:
	_no_bays(team)
	var found := _turning_place("bomber")
	var at: Vector2 = found.get("site", Vector2.INF)
	var moved: Vector2 = found.get("home", _homes[team])
	var ms := world.mothership(team)
	var p := world.human
	_take(p)
	p.hull_id = "bomber"
	var b := _bay(team, at)
	var why := _redeploy().start(p, b)
	ms.global_position = moved
	var said := toasts.count(S6)
	var before := _no_room(team)
	_land(p)
	_reached("f4", TRIES if at != Vector2.INF else 0)
	_expect(at != Vector2.INF and why == "" and p.state == "docked" and p.ship == null and toasts.count(S6) - said == 1 and _no_room(team) - before == 1,
			"f4 person: place %s, '%s' %s, ship %s, %d messages, %d counted" % [str(at), why, p.state, str(p.ship != null), toasts.count(S6) - said, _no_room(team) - before])
	_take(p)
	ms.global_position = _homes[team]
	var q := _pilot("hj-f4", team, 8, "bomber")
	why = _redeploy().start(q, b)
	ms.global_position = moved
	before = _no_room(team)
	_land(q)
	var near := INF if q.ship == null else q.ship.global_position.distance_to(ms.launch_point(q.slot, _radius("bomber")))
	_expect(at != Vector2.INF and why == "" and q.state == "flying" and near < 50.0, "f4 computer at the mothership: '%s' %s, %.0f from its launch point" % [why, q.state, near])
	_reached("f9", _no_room(team) - before)
	_expect(_no_room(team) - before == 1, "f9 counted: %d" % (_no_room(team) - before))
	_drop(q)
	ms.global_position = _homes[team]
	q = _pilot("hj-f4w", team, 8, "bomber")
	why = _redeploy().start(q, b)
	ms.global_position = moved
	before = _no_room(team)
	_fail(team, 30.0)
	q.respawn_t = 0.05
	var asks := 0
	var last := q.respawn_t
	var stayed := true
	for i in 300:
		await _physics(1)
		if q.respawn_t > last + 0.5:
			asks += 1
		last = q.respawn_t
		if q.state != "spooling" or q.ship != null:
			stayed = false
	_fail(team, 0.0)
	var waited := 0
	while q.state != "flying" and waited < 120:
		await _physics(1)
		waited += 1
	var off := INF if q.ship == null else q.ship.global_position.distance_to(at)
	var home := INF if q.ship == null else q.ship.global_position.distance_to(ms.launch_point(q.slot, _radius("bomber")))
	_reached("f4w", asks)
	_expect(why == "" and stayed and asks >= 4 and asks <= 7 and q.state == "flying" and home < 200.0 and off > 100.0 and _no_room(team) - before == 1,
			"f4 computer waits: '%s' stayed %s, %d asks in 5 s, then %s, %.0f from the launch point, %.0f from the site's middle, %d counted" % [why, str(stayed), asks, q.state, home, off, _no_room(team) - before])
	_drop(q)
	ms.global_position = _homes[team]


## The site is dead and the systems fail: a bay stands in only where the ship fits beside it.
func _case_f4b() -> void:
	_no_bays(team)
	_fail(team, 0.0)
	var at := _blocked_place(team, "bomber")
	var open := _open_place(team, "bomber", at, 1500.0)
	var b := _bay(team, at)
	var q := _pilot("hj-f4b", team, 8, "bomber")
	var site := _lane_turret(_radius("bomber"))
	var why := _redeploy().start(q, site)
	world.combat.kill_silently(site)
	_fail(team, 30.0)
	_land(q)
	_reached("f4b", TRIES if at != Vector2.INF else 0)
	_expect(at != Vector2.INF and why == "" and q.state == "spooling" and q.ship == null, "f4b no spot by the bay: '%s' %s, ship %s" % [why, q.state, str(q.ship != null)])
	if q.ship != null:
		_take(q)
	_move_bay(b, open)
	_land(q)
	var near := INF if q.ship == null else q.ship.global_position.distance_to(open)
	var clear := q.ship != null and not world.asteroids.blocked(q.ship.global_position, q.ship.radius)
	_expect(open != Vector2.INF and q.state == "flying" and near < 450.0 and near > 250.0 and clear, "f4b a free spot by the bay: %s, %.0f from the bay, clear %s" % [q.state, near, str(clear)])
	_drop(q)
	_fail(team, 0.0)
	_case_f4b_wing()


## f4b with a wing: the bay that stands in has a free spot, but the wingman's slot beside it is in rock.
func _case_f4b_wing() -> void:
	_no_bays(team)
	_fail(team, 0.0)
	var q := _pilot("hj-f4bw", team, 9, "bomber")
	var recs: Array[Squad] = Squads.make_wing(world, q, PackedStringArray(["scout"]))
	var r := _radius("bomber")
	var home := _homes[team]
	var enemy: Vector2 = world.map.mothership_pos[1 - team]
	var at := _find(func(s: Vector2) -> bool:
		if world.asteroids.blocked(s, _bay_r):
			return false
		var spot := _free(s, home, _dist(_bay_r, r), r + 30.0)
		if spot == Vector2.INF:
			return false
		var h := (enemy - spot).angle()
		var slot := SquadEngine.slot_target(spot, Vector2.ZERO, h, recs[0].formation, recs[0].slot_index, SquadEngine.spacing(r))
		return world.asteroids.blocked(slot, _radius("scout")))
	_bay(team, at)
	var site := _lane_turret(r)
	var why := _redeploy().start(q, site)
	world.combat.kill_silently(site)
	_fail(team, 30.0)
	_land(q)
	var crew := Squads.crew_of(world, recs[0])
	var off := INF if q.ship == null or crew == null or crew.ship == null else crew.ship.global_position.distance_to(q.ship.global_position)
	_reached("f4bw", 1 if at != Vector2.INF and crew != null and crew.state == "flying" else 0)
	_expect(at != Vector2.INF and why == "" and q.state == "flying" and off < 1.0, "f4b the stand-in wing out of rock: place %s, '%s' %s, the wingman %.0f from the leader" % [str(at), why, q.state, off])
	if crew != null:
		_take(crew)
		world.profiles.erase(crew)
	_drop(q)
	_fail(team, 0.0)


## f4c: the site is dead and the systems fail: the nearest bay has no free spot, a farther one does.
func _case_f4c() -> void:
	_no_bays(team)
	_fail(team, 0.0)
	var home := _homes[team]
	var at := _blocked_place(team, "bomber")
	var beyond := _open_place(team, "bomber", at, 1500.0, home.distance_to(at) + 500.0)
	_bay(team, at)
	_bay(team, beyond)
	var q := _pilot("hj-f4c", team, 8, "bomber")
	var site := _lane_turret(_radius("bomber"))
	var why := _redeploy().start(q, site)
	world.combat.kill_silently(site)
	_fail(team, 30.0)
	_land(q)
	var near := INF if q.ship == null else q.ship.global_position.distance_to(beyond)
	var first := world.best_bay(team, home)
	_reached("f4c", 2 if at != Vector2.INF and beyond != Vector2.INF and first != null and first.global_position == at else 0)
	_expect(at != Vector2.INF and beyond != Vector2.INF and first != null and first.global_position == at and why == "" and q.state == "flying" and near < 450.0,
			"f4c another bay stands in: places %s %s, '%s' %s, %.0f from the farther bay" % [str(at), str(beyond), why, q.state, near])
	_drop(q)
	_fail(team, 0.0)


## f5: the respawn at a forward site with no free spot.
func _case_f5() -> void:
	_no_bays(team)
	var ms := world.mothership(team)
	var q := _pilot("hj-f5", team, 8)
	q.credits = 10000.0
	var brain: PilotAI = world.pilot_ai[q]
	var feat: RefCounted = (load("res://scripts/features/respawn_site.gd") as Script).new()
	feat.set("world", world)
	feat.set("mode", "bay")
	(feat.get("_last_hull") as Dictionary)[q] = "fighter"
	var station: Vector2 = brain.goals.lane_front(brain.goals.lane_id(), team)
	var r := _radius("fighter")
	var at := Vector2.INF
	var gain := 0.0
	for corner: Vector2 in [Vector2(600, 600), Vector2(MapLayout.W - 600.0, 600), Vector2(600, MapLayout.H - 600.0), Vector2(MapLayout.W - 600.0, MapLayout.H - 600.0)]:
		ms.global_position = corner
		var gap := ms.launch_point(q.slot).distance_to(station)
		at = _find(func(s: Vector2) -> bool:
			return gap - s.distance_to(station) >= 3100.0 and _free(s, corner, _dist(_bay_r, r), r + 30.0) == Vector2.INF)
		if at != Vector2.INF:
			gain = gap - at.distance_to(station)
			break
	_bay(team, at)
	brain.state = "home"
	brain.recalled = true
	var before := _no_room(team)
	var forward := _usage("forward_respawns")
	print("hangarjump_check: f5 the bay saves %.0f over the launch point (MIN_GAIN 3000), place %s" % [gain, str(at)])
	feat.call("_on_respawned", q)
	var near := INF if q.ship == null else q.ship.global_position.distance_to(ms.launch_point(q.slot, r))
	_reached("f5", int(gain))
	_expect(at != Vector2.INF and q.state == "flying" and near < 50.0 and not brain.recalled and brain.state != "home" and _no_room(team) - before == 1 and _usage("forward_respawns") == forward,
			"f5 the respawn with no spot: %s, %.0f from the launch point, plan '%s' recalled %s, %d counted, %d forward" % [q.state, near, brain.state, str(brain.recalled), _no_room(team) - before, _usage("forward_respawns") - forward])
	_drop(q)
	ms.global_position = _homes[team]


## f8: the switch is read by team.
func _case_f8() -> void:
	_mends(false)
	(Game.team_variants[1 - team] as Dictionary)[SWITCH] = "on"
	_no_bays(team)
	_no_bays(1 - team)
	var theirs := _blocked_place(1 - team, "bomber")
	var ours := _blocked_place(team, "bomber")
	var b1 := _bay(1 - team, theirs)
	var b0 := _bay(team, ours)
	var q1 := _pilot("hj-f8b", 1 - team, 8, "bomber")
	var q0 := _pilot("hj-f8a", team, 8, "bomber")
	var why1 := _redeploy().start(q1, b1)
	var why0 := _redeploy().start(q0, b0)
	_reached("f8", 2 if theirs != Vector2.INF and ours != Vector2.INF else 0)
	_expect(theirs != Vector2.INF and why1 == S4 and q1.state == "docked", "f8 the team with the switch is refused: '%s' %s" % [why1, q1.state])
	_expect(ours != Vector2.INF and why0 == "" and q0.state == "spooling", "f8 the team without it jumps: '%s' %s" % [why0, q0.state])
	_drop(q1)
	_drop(q0)
	_mends(true)


## The wing of a real finish(): no room in a slot, a lost wingman's free Scout, a wingman already out.
func _case_f6() -> void:
	_mends(true)
	Game.variants["wing_shop"] = "on"
	_no_bays(team)
	_fail(team, 0.0)
	var p := world.human
	_take(p)
	p.hull_id = "fighter"
	var recs: Array[Squad] = Squads.make_wing(world, p, PackedStringArray(["scout", "scout", "scout"]))
	world.launch(p)
	var first := Squads.crew_of(world, recs[0])
	var second := Squads.crew_of(world, recs[1])
	var third := Squads.crew_of(world, recs[2])
	var made := first != null and second != null and third != null and first.state == "flying" and third.state == "flying"
	if made:
		_take(first)
		_take(second)
		world.profiles.erase(second)
		recs[1].paid = 0
		_take(p)
	var r := _radius("fighter")
	var home := _homes[team]
	var enemy: Vector2 = world.map.mothership_pos[1 - team]
	var lead := Squads.lead_record(world, team, p.slot)
	var at := _find(func(s: Vector2) -> bool:
		if world.asteroids.blocked(s, _bay_r):
			return false
		var spot := _free(s, home, _dist(_bay_r, r), r + 30.0)
		if spot == Vector2.INF:
			return false
		var h := (enemy - spot).angle()
		var shape := SquadEngine.effective_formation(lead.formation, SquadEngine.in_jungle(world, spot))
		var slot := SquadEngine.slot_target(spot, Vector2.from_angle(h) * 120.0, h, shape, recs[0].slot_index, SquadEngine.spacing(r))
		return world.asteroids.blocked(slot, _radius("scout")))
	var b := _bay(team, at)
	var was := Vector2.INF if not made else third.ship.global_position
	var why := _redeploy().start(p, b)
	_land(p)
	var lead_at := Vector2.INF if p.ship == null else p.ship.global_position
	var one := INF if not made or first.ship == null else first.ship.global_position.distance_to(lead_at)
	var again := Squads.crew_of(world, recs[1])
	var two := INF if again == null or again.ship == null else again.ship.global_position.distance_to(lead_at)
	var moved := INF if not made or third.ship == null else third.ship.global_position.distance_to(was)
	_reached("f6", 3 if made and at != Vector2.INF else 0)
	_expect(made and at != Vector2.INF and why == "" and p.state == "flying" and one < 1.0, "f6 a slot in rock: place %s, '%s' %s, wingman 1 %.0f from the leader" % [str(at), why, p.state, one])
	_expect(made and two < 800.0, "f6 the lost wingman's free Scout comes along: %.0f from the leader" % two)
	_expect(made and moved < 0.01, "f6 the wingman already out stays: moved %.1f" % moved)
