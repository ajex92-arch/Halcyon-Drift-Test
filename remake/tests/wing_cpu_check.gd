extends Node
## WHAT THIS IS: the check of the computer pilots' wingmen (wing shop slice 5, the rule variant wing_cpu): what a
## computer pilot buys at the dock, the late choice between a dearer hull and a third wingman, the replacements it calls
## in flight, the counters, and the switch off.
##
## HOW IT WORKS: it freezes the match (no physics) and uses the computer pilots of the human's team (seat 1 a lane
## pilot, seat 3 the jungle pilot, seat 4 for the launch point). Most cases start from the still scene: a computer pilot
## on a Fighter with two repair kits, its gear slots full, both Wing Command researches done. The two running totals are
## put in by hand (brain.set). Cases t13 and t17 let the match run. New members of the game are reached by get(), set()
## and call() only, so the check parses on a game without the rule and is then red on its own FAIL lines. t14 runs
## first: its "EV" lines (one for each ship lost) must be equal between two builds. Each case ends with a
## "REACHED <case> <n>" line: n is the number of answers it read.
##
## HOW TO RUN IT ("godot" is the Godot console program, started from the folder that holds remake/):
##   godot --headless --path remake --fixed-fps 60 -- --auto --role=pilot --bot=input --force-hud --no-admiral-ai --seed=7 --variant=damage_model:off --test=wing_cpu_check
##
## HOW TO READ THE OUTPUT: a "wing_cpu_check: FAIL <case> <what>" line for each difference, then
## "wing_cpu_check: N checks, K failures" (and, only when K is 0, "wing_cpu_check: 0 failures").
##
## WHO USES IT: main.gd loads it for --test=wing_cpu_check; a check list runs it. It changes the match it builds, so it
## is only for this check.

## The running match (set by setup()).
var world: World
## How many answers were checked, and how many went wrong.
var checks := 0
var failures := 0 # (of all answers)
## The case that is running, and how many answers it has read.
var _case := ""
var _reached := 0 # (of the running case)
## The human's team.
var _t := 0
## The enemy minions a case put down.
var _foes: Array[Minion] = []
## t14: the ship_lost events seen with the wing flag.
var _wing_events := 0


## main.gd calls this once, right after the World is built. Freeze the match and start the run.
func setup(w: World) -> void:
	world = w
	process_mode = Node.PROCESS_MODE_ALWAYS
	world.set_physics_process(false)
	_run.call_deferred()


## Run every case, print the verdict and quit.
func _run() -> void:
	await _frames(10)
	if world.human == null:
		print("wing_cpu_check: FAIL setup no human seat (the row needs --role=pilot)")
		get_tree().quit()
		return
	_t = world.human.team
	for p: PilotProfile in world.pilot_ai:
		_brain(p).set("shop_t", 1.0e9)
	_t14()
	_t1()
	_t2()
	_t3()
	_t4()
	_t5()
	_t6()
	_t6b()
	_t7()
	_t8()
	_t9()
	_t10()
	_t11()
	_t12()
	await _t13()
	_t15()
	_t16()
	await _t17()
	_t18()
	_t19()
	_t20()
	_t21()
	_t22()
	_t23()
	print("wing_cpu_check: %d checks, %d failures" % [checks, failures])
	if failures == 0:
		print("wing_cpu_check: 0 failures")
	get_tree().quit()


# --- the cases ---------------------------------------------------------------------------

## t1: the opening buy: a Fighter hull, two kits and one Fighter wingman.
func _t1() -> void:
	_begin("t1")
	_reset()
	var p := _lane()
	world.time = 0.0
	world.teams[_t].done.clear()
	world.teams[_t].set("wing_places", 0)
	p.hull_id = ""
	for i in p.inventory.size():
		p.inventory[i] = {}
	p.credits = 700.0
	_brain(p).shopping.shop()
	_expect(p.hull_id == "fighter", "hull %s, want fighter" % p.hull_id)
	_expect(p.kit_count() == 2, "%d kits, want 2" % p.kit_count())
	_expect(_kinds(p) == "fighter", "wingmen [%s], want [fighter]" % _kinds(p))
	_expect(_num(_brain(p).get("spent_wing")) == 150.0, "W %s, want 150" % str(_brain(p).get("spent_wing")))
	_end(4)


## t2: one f for a lane pilot and one for the jungle pilot.
func _t2() -> void:
	_begin("t2")
	for row: Array in [[1, 0], [3, 2]]:
		_reset()
		var p := _pilot(int(row[0]))
		_still(p, 1000.0, 500.0, 2000.0)
		_brain(p).shopping.shop()
		_expect(_count(p) == int(row[1]), "seat %d (%s): %d wingmen, want %d" % [p.slot, p.role, _count(p), int(row[1])])
		_expect(p.hull_id == "fighter", "seat %d: hull %s changed" % [p.slot, p.hull_id])
		if int(row[1]) == 0:
			_expect(_use("wcpu_nodock_limit", p) == 1, "wcpu_nodock_limit %d, want 1" % _use("wcpu_nodock_limit", p))
	_end(5)


## t3: the lane pilot's f goes up at 8:00.
func _t3() -> void:
	_begin("t3")
	for row: Array in [[479.0, 0], [480.0, 2]]:
		_reset()
		var p := _lane()
		world.time = float(row[0])
		_still(p, 1000.0, 500.0, 2000.0)
		_brain(p).shopping.shop()
		_expect(_count(p) == int(row[1]), "at %d s: %d wingmen, want %d" % [int(row[0]), _count(p), int(row[1])])
		_expect(p.hull_id == "fighter", "hull %s changed" % p.hull_id)
	_end(4)


## t4: 120 credits stay spare.
func _t4() -> void:
	_begin("t4")
	for row: Array in [[269.0, 0], [270.0, 1]]:
		_reset()
		var p := _lane()
		_still(p, 10000.0, 0.0, float(row[0]))
		_brain(p).shopping.shop()
		_expect(_count(p) == int(row[1]), "%d credits: %d wingmen, want %d" % [int(row[0]), _count(p), int(row[1])])
		_expect(p.hull_id == "fighter", "hull %s changed" % p.hull_id)
		if int(row[1]) == 0:
			_expect(_use("wcpu_nodock_money", p) == 1, "wcpu_nodock_money %d, want 1" % _use("wcpu_nodock_money", p))
	_end(5)


## t5: which kind is bought.
func _t5() -> void:
	_begin("t5")
	# [seat, hull, temperament, Lance researched, wanted kinds by place]
	for row: Array in [[3, "fighter", "dog", true, "fighter,lance,lance"], [1, "fighter", "dog", true, "fighter,lance,lance"],
			[1, "destroyer", "heavy", true, "fighter,bomber,fighter"], [1, "support", "support", true, "fighter,fighter,fighter"],
			[1, "fighter", "dog", false, "fighter,fighter,fighter"]]:
		_reset()
		var p := _pilot(int(row[0]))
		world.teams[_t].done["fusionBombs"] = true
		if bool(row[3]):
			world.teams[_t].done["lanceBeams"] = true
		_still(p, 10000.0, 0.0, 5000.0)
		p.hull_id = str(row[1])
		_brain(p).temperament = str(row[2])
		_brain(p).shopping.shop()
		_expect(_kinds(p) == str(row[4]), "%s on %s: [%s], want [%s]" % [p.role, row[1], _kinds(p), row[4]])
		_expect(p.hull_id == str(row[1]), "hull %s, was %s" % [p.hull_id, row[1]])
	_end(10)


## t6: a docked free Scout is sold and a paid wingman bought in its place; a flying one and a paid wingman stay.
func _t6() -> void:
	_begin("t6")
	for scene: String in ["docked", "flying", "poor"]:
		_reset()
		var p := _lane()
		Game.variants["wing_cpu_places"] = "2"
		world.teams[_t].done["lanceBeams"] = true
		_still(p, 10000.0, 0.0, 5000.0)
		_buy(p, "lance")
		_buy(p, "fighter")
		world.launch(p)
		_shoot(p, 1)
		_dock_all()
		world.launch(p)
		# Only the leader docks, and in two scenes the free Scout; the Lance flies on, as a wingman does.
		world.try_dock(p.ship, true)
		if scene != "flying":
			world.try_dock(Squads.crew_of(world, _rec(p, 1)).ship, true)
		var lance_paid: int = _rec(p, 0).paid
		p.credits = 269.0 if scene == "poor" else 5000.0
		_brain(p).shopping.shop()
		var want := "lance,lance" if scene == "docked" else "lance,scout"
		_expect(_kinds(p) == want, "%s scout: [%s], want [%s]" % [scene, _kinds(p), want])
		_expect(_rec(p, 0).paid == lance_paid and lance_paid > 0, "%s scout: the paid Lance's record says %d, was %d" % [scene, _rec(p, 0).paid, lance_paid])
		if scene == "docked":
			_expect(_rec(p, 1) != null and _rec(p, 1).paid == Squads.wing_price(p, "lance"), "place 1 paid %d" % (_rec(p, 1).paid if _rec(p, 1) != null else -9))
		elif scene == "flying":
			_expect(_use("wcpu_nodock_scout", p) == 1, "a flying Scout blocks the rebuy: wcpu_nodock_scout %d, want 1" % _use("wcpu_nodock_scout", p))
	_end(8)


## t6b: die and refit: S rises by the hull and the kits only. The scene turns kept_parts on (a later rule: parts a pilot
## paid for come back free with a new hull); without that rule the word changes nothing. A Support Corvette flies with
## a Point Defense; cpu_templates is off, so the dock itself buys no part.
func _t6b() -> void:
	_begin("t6b")
	_reset()
	var p := _lane()
	var brain := _brain(p)
	var kept_rule := Rules.VARIANT_DEFAULTS.has("kept_parts")
	var was := Game.variants.duplicate()
	Game.variants["cpu_templates"] = "off"
	Game.variants["kept_parts"] = "on"
	# (The Support Corvette needs its research and the Corvette Facility.)
	world.teams[_t].done["commandSystems"] = true
	world.teams[_t].facilities["corvette"] = true
	_still(p, 1000.0, 0.0, 5000.0)
	p.hull_id = "support"
	brain.temperament = "support"
	var fitted := p.toggle_module("pd_module")
	world.launch(p)
	world.combat.kill(p.ship, DamageInfo.from_unit(null, 100000.0, Rules.W_PURE, p.ship.global_position))
	p.state = "docked"
	p.respawn_t = 0.0
	p.inventory[0] = {}
	p.gear_changed()
	p.credits = 5000.0
	brain.shopping.shop()
	var want := float(Ships.HULLS["support"]["price"]) + 2.0 * float(Items.KIT["price"])
	_expect(fitted == "" and p.hull_id == "support" and p.kit_count() == 2, "refit: fitting said [%s], hull %s, %d kits" % [fitted, p.hull_id, p.kit_count()])
	_expect(_num(brain.get("spent_own")) - 1000.0 == want, "S rose by %.1f, want %.1f (the hull and two kits)" % [_num(brain.get("spent_own")) - 1000.0, want])
	_expect(p.modules.has("pd_module") == kept_rule, "the part is back %s, kept_parts in this game %s" % [str(p.modules.has("pd_module")), str(kept_rule)])
	Game.variants = was
	world.teams[_t].facilities.erase("corvette")
	_end(3)


## t7: the two test options: places, and the percent (which does not hold the opening Fighter).
func _t7() -> void:
	_begin("t7")
	# [wing_cpu_places, wing_cpu_f, S, W, wanted wingmen]
	for row: Array in [["1", "table", 10000.0, 0.0, 1], ["3", "40", 270.0, 0.0, 1], ["3", "40", 1000.0, 300.0, 0], ["3", "table", 1000.0, 300.0, 2]]:
		_reset()
		var p := _lane()
		Game.variants["wing_cpu_places"] = str(row[0])
		Game.variants["wing_cpu_f"] = str(row[1])
		_still(p, float(row[2]), float(row[3]), 5000.0)
		_brain(p).shopping.shop()
		_expect(_count(p) == int(row[4]), "places %s, f %s, S %d, W %d: %d wingmen, want %d" % [row[0], row[1], int(row[2]), int(row[3]), _count(p), int(row[4])])
		_expect(p.hull_id == "fighter", "hull %s changed" % p.hull_id)
	_end(8)


## t8: the late choice at the dock: the hull is kept and the third wingman bought, from 18:00 and below half of S.
func _t8() -> void:
	_begin("t8")
	# [time, W, hull after, wingmen after or -1]
	for row: Array in [[1080.0, 400.0, "fighter", 3], [1079.0, 400.0, "lance", -1], [1080.0, 500.0, "lance", -1]]:
		_reset()
		var p := _hold_scene(float(row[0]), float(row[1]))
		_brain(p).shopping.shop()
		_expect(p.hull_id == str(row[2]), "at %d s, W %d: hull %s, want %s" % [int(row[0]), int(row[1]), p.hull_id, row[2]])
		if int(row[3]) >= 0:
			_expect(_count(p) == int(row[3]), "%d wingmen, want %d" % [_count(p), int(row[3])])
			_expect(_use("wcpu_third", p) == 1 and _use("wcpu_hold", p) == 1 and _use("wcpu_hull_late", p) == 0, "third %d, hold %d, hull_late %d, want 1, 1, 0" % [_use("wcpu_third", p), _use("wcpu_hold", p), _use("wcpu_hull_late", p)])
		elif float(row[0]) >= 1080.0:
			_expect(_use("wcpu_hull_late", p) == 1, "wcpu_hull_late %d, want 1" % _use("wcpu_hull_late", p))
	_end(6)


## t9: in flight the hold asks for the third wingman, never for a hull.
func _t9() -> void:
	_begin("t9")
	_reset()
	var p := _hold_scene(1080.0, 400.0)
	_fly_late(p)
	var a := _brain(p).shopping.wants_shopping(p.ship)
	_expect(a == "wing:third", "under the hold: [%s], want [wing:third]" % a)
	_brain(p).set("spent_wing", 500.0)
	a = _brain(p).shopping.wants_shopping(p.ship)
	_expect(a == "hull:lance", "W 500: [%s], want [hull:lance]" % a)
	_end(2)


## t10: a paid wingman lost 11 s ago is called back, to a place on the middle lane 12,000 from home.
func _t10() -> void:
	_begin("t10")
	_reset()
	var p := _lane()
	_sortie(p, ["fighter"], 1000.0, 150.0, 450.0, [0], 660, 4000.0)
	p.ship.global_position = _lane_place(12000.0)
	_think(p)
	_expect(_count(p) == 1 and _kinds(p) == "fighter", "wingmen [%s], want [fighter]" % _kinds(p))
	var crew := Squads.crew_of(world, _rec(p, 0))
	_expect(crew != null and crew.state == "flying", "the called wingman flies")
	_expect(p.credits == 270.0, "credits %.1f, want 270" % p.credits)
	_expect(_num(_brain(p).get("spent_wing")) == 330.0, "W %s, want 330" % str(_brain(p).get("spent_wing")))
	_expect(_rec(p, 0).paid == 150, "record paid %d, want 150" % _rec(p, 0).paid)
	_end(5)


## t11: one thing wrong each: no call, and the refusal's counter. Only an enemy PILOT the team sees counts as near: an
## unseen one and a seen minion do not stop the call.
func _t11() -> void:
	_begin("t11")
	for scene: String in ["hurt", "far", "near", "homenear", "retreat", "trip", "wait30", "limit", "money", "unseen", "minion"]:
		_reset()
		var p := _lane()
		var w := 450.0 if scene == "limit" else 150.0
		var credits := 449.0 if scene == "money" else 450.0
		var wait := 540 if scene == "wait30" else 660
		_sortie(p, ["fighter"], 1000.0, w, credits, [0], wait, 16001.0 if scene == "far" else 4000.0)
		var ms := world.mothership(_t)
		var ahead := Vector2.from_angle(ms.rotation)
		var side := Util.starboard_of(ms.rotation)
		var home := ms.launch_point(Squads.CREW_SLOT_BASE + p.slot * 10, float(Ships.get_def("fighter")["radius"]))
		match scene:
			"hurt":
				p.ship.hull = p.ship.hull_max * 0.69
			"near", "unseen":
				_foe_pilot(p.ship.global_position + ahead * 2400.0, scene == "near")
			"minion":
				_foe(p.ship.global_position + ahead * 2400.0, true)
			"homenear":
				_foe_pilot(home + side * 2400.0, true)
			"retreat":
				_brain(p).state = "retreat"
				_brain(p).soft_retreat = false
				p.ship.hull = p.ship.hull_max * 0.8
			"trip":
				_brain(p).state = "home"
		_think(p)
		if scene == "unseen" or scene == "minion":
			_expect(_count(p) == 1, "%s at 2,400: %d wingmen, want the call" % [scene, _count(p)])
			continue
		var why := "state" if scene == "retreat" or scene == "trip" else scene
		_expect(_count(p) == 0, "%s: %d wingmen, want no call" % [scene, _count(p)])
		_expect(_use("wcpu_no_" + why, p) == 1, "%s: wcpu_no_%s %d, want 1" % [scene, why, _use("wcpu_no_" + why, p)])
	_end(20)


## t12: one call a sortie.
func _t12() -> void:
	_begin("t12")
	_reset()
	var p := _lane()
	_sortie(p, ["fighter", "fighter"], 2000.0, 300.0, 1000.0, [0, 1], 1860, 4000.0)
	_think(p)
	_expect(_count(p) == 1, "first think: %d wingmen, want 1" % _count(p))
	world.tick_count += 2400
	_think(p)
	_expect(_count(p) == 1 and _use("wcpu_no_once", p) == 1, "40 s later: %d wingmen, wcpu_no_once %d, want 1 and 1" % [_count(p), _use("wcpu_no_once", p)])
	world.time += 200.0
	_dock_all()
	world.launch(p)
	_brain(p).call("_reset_after_launch")
	p.ship.global_position = _out(4000.0)
	for rec: Squad in Squads.wingmen_of(world, p):
		if rec.paid > 0:
			_shoot(p, rec.slot_index)
	world.tick_count += 1860
	_think(p)
	_expect(_use("wcpu_called", p) == 2, "a new sortie: wcpu_called %d, want 2" % _use("wcpu_called", p))
	_end(3)


## t13: a called wingman that joins is counted; one whose leader dies first is not. It has 45 s to join.
func _t13() -> void:
	_begin("t13")
	for row: Array in [[44, 1], [46, 0]]:
		_reset()
		var q := _lane()
		_sortie(q, ["fighter"], 1000.0, 150.0, 450.0, [0], 1860, 4000.0)
		_think(q)
		world.tick_count += int(row[0]) * 60
		for rec: Squad in Squads.wingmen_of(world, q):
			Squads.crew_of(world, rec).ship.global_position = q.ship.global_position + Vector2(500.0, 0.0)
		_think(q)
		_expect(_use("wcpu_called", q) == 1 and _use("wcpu_joined", q) == int(row[1]), "beside its leader %d s after the call: called %d, joined %d, want 1 and %d" % [int(row[0]), _use("wcpu_called", q), _use("wcpu_joined", q), int(row[1])])
	for scene: String in ["joins", "leader dies"]:
		_reset()
		var p := _lane()
		_sortie(p, ["fighter"], 1000.0, 150.0, 450.0, [0], 1860, 4000.0)
		_think(p)
		if scene == "leader dies":
			world.combat.kill(p.ship, DamageInfo.from_unit(null, 100000.0, Rules.W_PURE, p.ship.global_position))
		var at := _out(4000.0)
		var frames := 0
		world.set_physics_process(true)
		while frames < (1900 if scene == "joins" else 600) and not (scene == "joins" and _use("wcpu_joined", p) > 0):
			if p.state == "flying" and p.ship != null and is_instance_valid(p.ship):
				p.ship.global_position = at
				p.ship.velocity = Vector2.ZERO
				p.ship.hull = p.ship.hull_max
			await get_tree().physics_frame
			frames += 1
		world.set_physics_process(false)
		var want := 1 if scene == "joins" else 0
		_expect(_use("wcpu_called", p) == 1 and _use("wcpu_joined", p) == want, "%s: called %d, joined %d, want 1 and %d (%d frames)" % [scene, _use("wcpu_called", p), _use("wcpu_joined", p), want, frames])
	_end(4)


## t14 (a guard): a person's record, the Admiral and the two switches: nothing bought, sold or called, no wcpu key.
## First the wing losses with the switch off, printed as "EV tick kind team uid squad wing".
func _t14() -> void:
	_begin("t14")
	Game.variants["wing_shop"] = "on"
	Game.variants["wing_cpu"] = "off"
	Events.rts_event.connect(_on_event)
	for team in 2:
		var q := _pilot(1, team)
		q.hull_id = "fighter"
		Squads.make_wing(world, q, PackedStringArray(["fighter", "fighter"]))
		world.launch(q)
		_shoot(q, 1)
		_shoot(q, 0)
	Events.rts_event.disconnect(_on_event)
	_expect(_wing_events == 4, "%d wing ship_lost events, want 4" % _wing_events)
	for scene: String in ["switch off", "shop off"]:
		_reset()
		var p := _lane()
		_still(p, 10000.0, 0.0, 5000.0)
		_buy(p, "fighter")
		world.launch(p)
		_shoot(p, 0)
		_dock_all()
		world.launch(p)
		_dock_all()
		if scene == "switch off":
			Game.variants["wing_cpu"] = "off"
		else:
			Game.variants["wing_shop"] = "off"
		Game.usage.clear() # (the loss above was counted with the switch still on)
		p.credits = 5000.0
		_brain(p).shopping.shop()
		_expect(_kinds(p) == "scout" and _keys() == 0, "%s, at the dock: [%s], %d wcpu keys, want [scout] and 0" % [scene, _kinds(p), _keys()])
		_reset()
		p = _lane()
		_sortie(p, ["fighter"], 10000.0, 0.0, 5000.0, [0], 1860, 4000.0)
		if scene == "switch off":
			Game.variants["wing_cpu"] = "off"
		else:
			Game.variants["wing_shop"] = "off"
		Game.usage.clear()
		_think(p)
		_expect(_count(p) == 0 and _keys() == 0 and p.credits == 5000.0, "%s, in flight: %d wingmen, %d wcpu keys, credits %.1f" % [scene, _count(p), _keys(), p.credits])
	# A person's record, flown by a computer brain.
	_reset()
	var h := world.human
	var brain := PilotAI.new(world, h)
	brain.set("spent_own", 10000.0)
	brain.opening_done = true
	h.hull_id = "fighter"
	h.credits = 5000.0
	brain.shopping.shop()
	_expect(_count(h) == 0 and _keys() == 0, "a person's record at the dock: %d wingmen, %d wcpu keys" % [_count(h), _keys()])
	h.hull_id = "fighter"
	h.credits = 5000.0
	_buy(h, "fighter")
	world.launch(h)
	_shoot(h, 0)
	world.tick_count += 1860
	brain.launched_at = world.time
	brain.state = "lane"
	h.ship.global_position = _out(4000.0)
	var had := h.credits
	brain.call("_think", h.ship)
	_expect(_count(h) == 0 and _keys() == 0 and h.credits == had, "a person's record in flight: %d wingmen, %d wcpu keys" % [_count(h), _keys()])
	# The Admiral's seat (a computer pilot given the Admiral's role for this: the run has no such seat of its own).
	_reset()
	var adm := _pilot(2)
	var role_was := adm.role
	adm.role = "admiral"
	_still(adm, 10000.0, 0.0, 5000.0)
	_brain(adm).shopping.shop()
	_expect(_count(adm) == 0 and _keys() == 0, "the Admiral: %d wingmen, %d wcpu keys" % [_count(adm), _keys()])
	adm.role = role_was
	_end(8)


## t15: the switch is read by team.
func _t15() -> void:
	_begin("t15")
	_reset()
	Game.variants["wing_cpu"] = "off"
	Game.team_variants = [{}, {"wing_cpu": "on"}]
	for team in 2:
		var q := _pilot(1, team)
		_still(q, 10000.0, 0.0, 5000.0)
		_brain(q).shopping.shop()
	_expect(_count(_pilot(1, 1)) > 0, "on for team 1: its computer pilot has %d wingmen" % _count(_pilot(1, 1)))
	_expect(_count(_pilot(1, 0)) == 0, "on for team 1: team 0's computer pilot has %d wingmen, want 0" % _count(_pilot(1, 0)))
	_reset()
	var p := _lane()
	_still(p, 10000.0, 0.0, 5000.0)
	_brain(p).shopping.shop()
	_expect(_count(p) > 0, "on for the match: the computer on the person's team has %d wingmen" % _count(p))
	_end(3)


## t16: the counters after a buy, a call and a loss.
func _t16() -> void:
	_begin("t16")
	_reset()
	var p := _lane()
	Game.variants["wing_cpu_places"] = "1"
	_still(p, 0.0, 0.0, 1000.0)
	p.hull_id = ""
	for i in p.inventory.size():
		if i == 0 or (p.inventory[i] as Dictionary).get("id", "") == Items.KIT["id"]:
			p.inventory[i] = {}
	p.gear_changed()
	_brain(p).shopping.shop()
	var own := int(1000.0 - p.credits) - 150
	_expect(own > 0 and _use("wcpu_s", p) == own, "wcpu_s %d, want %d" % [_use("wcpu_s", p), own])
	_expect(_use("wcpu_w", p) == 150 and _use("wcpu_bought", p) == 1, "w %d, bought %d, want 150 and 1" % [_use("wcpu_w", p), _use("wcpu_bought", p)])
	var fk := "wcpu_f:team%d" % _t
	_expect(Game.usage.has(fk) and int(Game.usage.get(fk, -1)) == 0, "%s %s, want 0" % [fk, str(Game.usage.get(fk))])
	_expect(int(Game.usage.get("wcpu_places:team%d" % _t, -1)) == 1, "wcpu_places %s, want 1" % str(Game.usage.get("wcpu_places:team%d" % _t)))
	world.launch(p)
	_brain(p).call("_reset_after_launch")
	p.ship.global_position = _out(4000.0)
	_shoot(p, 0)
	world.tick_count += 1860
	_brain(p).set("spent_own", 1000.0)
	p.credits = 1000.0
	for i in 3:
		_think(p)
	_expect(_use("wcpu_called", p) == 1 and _use("wcpu_lost", p) == 1, "called %d, lost %d, want 1 and 1" % [_use("wcpu_called", p), _use("wcpu_lost", p)])
	_expect(_use("wcpu_w", p) == 330 and _use("wcpu_s", p) == own, "after the call: w %d, s %d, want 330 and %d" % [_use("wcpu_w", p), _use("wcpu_s", p), own])
	_reset()
	Game.variants["wing_cpu_f"] = "40"
	_still(p, 10000.0, 0.0, 5000.0)
	_brain(p).shopping.shop()
	_expect(int(Game.usage.get(fk, -1)) == 40, "%s %s, want 40" % [fk, str(Game.usage.get(fk))])
	_end(7)


## t17: the one trip under the hold.
func _t17() -> void:
	_begin("t17")
	# a: the trip, the dock and the seconds.
	_reset()
	var p := _hold_scene(1080.0, 400.0)
	var brain := _brain(p)
	_fly_late(p)
	p.ship.global_position = _out(4000.0)
	brain.set("shop_t", 0.5)
	var seen := ""
	var first := -1.0
	var last := -1.0
	var think_was: float = brain.think_t
	var frames := 0
	world.set_physics_process(true)
	while frames < 3600 and _count(p) < 3:
		await get_tree().physics_frame
		frames += 1
		if brain.state == "home" and seen == "":
			seen = brain.home_reason
		# (A think sets its timer up again; the last one is the think that docks.)
		if brain.think_t > think_was + 0.001 and _count(p) < 3:
			if first < 0.0:
				first = world.time
			last = world.time
		think_was = brain.think_t
	world.set_physics_process(false)
	brain.set("shop_t", 1.0e9)
	_expect(seen == "wing:third", "the trip's reason [%s], want [wing:third]" % seen)
	_expect(_count(p) == 3 and p.hull_id == "fighter", "after the dock: %d wingmen, hull %s, want 3 and fighter (%d frames)" % [_count(p), p.hull_id, frames])
	var flown := last - first
	_expect(flown > 1.0 and absf(float(_use("wcpu_hold_s", p)) - flown) <= 1.0, "wcpu_hold_s %d, flown under the hold %.2f" % [_use("wcpu_hold_s", p), flown])
	# b: the trip broken by a retreat is not asked twice.
	_reset()
	p = _hold_scene(1080.0, 400.0)
	brain = _brain(p)
	_fly_late(p)
	p.ship.global_position = _out(4000.0)
	_think(p)
	_expect(brain.state == "home" and brain.home_reason == "wing:third", "state %s, reason [%s]" % [brain.state, brain.home_reason])
	p.ship.hull = p.ship.hull_max * 0.3
	_think(p)
	p.ship.hull = p.ship.hull_max
	brain.home_reason = ""
	_think(p)
	_think(p)
	_expect(brain.state == "lane" and brain.home_reason == "", "after the retreat: state %s, reason [%s], want lane and no trip" % [brain.state, brain.home_reason])
	# c: a paid wingman lost and bought again: the hold ends and returns, one more trip.
	brain.launched_at = world.time
	_shoot(p, 0)
	_think(p)
	_dock_all()
	p.credits = 5000.0
	_buy(p, "fighter")
	_fly_late(p)
	p.ship.global_position = _out(4000.0)
	_think(p)
	_expect(brain.state == "home" and brain.home_reason == "wing:third", "the hold back: state %s, reason [%s], want home and wing:third" % [brain.state, brain.home_reason])
	# d: no dearer hull to pay for: no trip.
	_reset()
	p = _hold_scene(1080.0, 400.0)
	brain = _brain(p)
	brain.temperament = "dog"
	_fly_late(p)
	_think(p)
	_expect(brain.state == "lane" and brain.home_reason == "", "nothing dearer: state %s, reason [%s]" % [brain.state, brain.home_reason])
	# e: a free Scout flying in the third place: no hold, the hull trip as ever.
	_reset()
	p = _hold_scene(1080.0, 400.0)
	brain = _brain(p)
	p.credits = 5000.0
	_buy(p, "fighter")
	world.launch(p)
	_shoot(p, 2)
	_dock_all()
	brain.set("spent_wing", 400.0)
	p.credits = 5000.0
	_fly_late(p)
	_think(p)
	_expect(brain.state == "home" and brain.home_reason == "hull:lance", "a flying Scout: state %s, reason [%s], want home and hull:lance" % [brain.state, brain.home_reason])
	world.try_dock(p.ship, true)
	brain.shopping.shop()
	_expect(p.hull_id == "lance" and _rec(p, 2) != null and _rec(p, 2).hull_id == "scout", "the dock: hull %s, place 2 [%s]" % [p.hull_id, _kinds(p)])
	_end(9)


## t18: the launch point is the called crew's, not the pilot's seat's.
func _t18() -> void:
	_begin("t18")
	for scene: String in ["slot point", "seat point"]:
		_reset()
		var p := _pilot(4)
		_sortie(p, ["fighter"], 1000.0, 150.0, 450.0, [0], 1860, 4000.0)
		var ms := world.mothership(_t)
		var side := Util.starboard_of(ms.rotation)
		var radius := float(Ships.get_def("fighter")["radius"])
		if scene == "slot point":
			_foe_pilot(ms.launch_point(Squads.CREW_SLOT_BASE + p.slot * 10, radius) - side * 2450.0, true)
		else:
			_foe_pilot(ms.launch_point(p.slot, radius) + side * 2450.0, true)
		_think(p)
		if scene == "slot point":
			_expect(_count(p) == 0 and _use("wcpu_no_homenear", p) == 1, "an enemy 2,450 from the slot's point: %d wingmen, homenear %d" % [_count(p), _use("wcpu_no_homenear", p)])
		else:
			_expect(_count(p) == 1, "an enemy 2,810 from the slot's point: %d wingmen, want the call" % _count(p))
	_end(2)


## t20: a dock that cannot pay the third wingman does not freeze the pilot: the trip is asked again when it can be paid.
func _t20() -> void:
	_begin("t20")
	_reset()
	var p := _hold_scene(1080.0, 400.0)
	var brain := _brain(p)
	_fly_late(p)
	p.ship.global_position = _out(4000.0)
	_think(p)
	_expect(brain.state == "home" and brain.home_reason == "wing:third", "the trip: state %s, reason [%s]" % [brain.state, brain.home_reason])
	# The two kits are used on the way, and the dock finds 270 credits: the kits come first.
	p.inventory[0] = {}
	p.gear_changed()
	world.try_dock(p.ship, true)
	p.credits = 270.0
	brain.shopping.shop()
	_expect(p.kit_count() == 2 and _count(p) == 2, "270 credits at the dock: %d kits, %d wingmen, want 2 and 2" % [p.kit_count(), _count(p)])
	p.credits = 5000.0
	_fly_late(p)
	p.ship.global_position = _out(4000.0)
	_think(p)
	_expect(brain.state == "home" and brain.home_reason == "wing:third", "when it can pay: state %s, reason [%s], want home and wing:third" % [brain.state, brain.home_reason])
	_end(3)


## t21: "wing:third" is asked only when the third place is empty: a docked free Scout relaunches by itself near home.
func _t21() -> void:
	_begin("t21")
	_reset()
	var p := _hold_scene(1080.0, 400.0)
	var brain := _brain(p)
	_buy(p, "fighter")
	world.launch(p)
	_shoot(p, 2)
	_dock_all()
	brain.set("spent_wing", 400.0)
	p.credits = 5000.0
	_fly_late(p)
	p.ship.global_position = _out(4000.0)
	world.try_dock(Squads.crew_of(world, _rec(p, 2)).ship, true)
	_expect(_rec(p, 2).hull_id == "scout" and Squads.crew_of(world, _rec(p, 2)).state == "docked", "setup: place 2 [%s]" % _rec(p, 2).hull_id)
	_think(p)
	_expect(brain.state == "lane" and brain.home_reason == "", "a docked free Scout third: state %s, reason [%s], want lane and no trip" % [brain.state, brain.home_reason])
	_end(2)


## t22: a dead pilot who buys the same hull again, or a smaller one, is not a hull that won the late choice.
func _t22() -> void:
	_begin("t22")
	# [temperament before the death, wanted wcpu_hull_late]: a Lance again after a Lance, and a Lance after a Fighter.
	for row: Array in [["lancer", "lance", 0], ["dog", "fighter", 1]]:
		_reset()
		var p := _hold_scene(1080.0, 500.0)
		var brain := _brain(p)
		p.hull_id = str(row[1])
		brain.temperament = str(row[0])
		brain.shopping.shop()
		world.launch(p)
		world.combat.kill(p.ship, DamageInfo.from_unit(null, 100000.0, Rules.W_PURE, p.ship.global_position))
		p.state = "docked"
		p.respawn_t = 0.0
		brain.temperament = "lancer"
		p.credits = 5000.0
		Game.usage.clear()
		brain.shopping.shop()
		_expect(p.hull_id == "lance" and _use("wcpu_hull_late", p) == int(row[2]), "a %s, death, then a %s: wcpu_hull_late %d, want %d" % [row[1], p.hull_id, _use("wcpu_hull_late", p), int(row[2])])
	_end(2)


## t23: what holds a call at the first think after the 10 s (wcpu_after_), or how the sortie ended before it.
func _t23() -> void:
	_begin("t23")
	for scene: String in ["held", "clear", "dead", "docked", "retreat"]:
		_reset()
		var p := _lane()
		var brain := _brain(p)
		# 300 ticks after the loss: too early to count.
		_sortie(p, ["fighter"], 1000.0, 150.0, 449.0 if scene == "held" else 450.0, [0], 300, 4000.0)
		if scene == "held":
			p.ship.hull = p.ship.hull_max * 0.69
		_think(p)
		_expect(_use("wcpu_after_n", p) == 1 and _after(p) == "", "%s, 5 s after the loss: after_n %d, counted [%s]" % [scene, _use("wcpu_after_n", p), _after(p)])
		if scene == "dead":
			world.combat.kill(p.ship, DamageInfo.from_unit(null, 100000.0, Rules.W_PURE, p.ship.global_position))
		elif scene == "docked":
			world.try_dock(p.ship, true)
			brain.shopping.shop()
		else:
			if scene == "retreat":
				brain.state = "retreat"
				brain.soft_retreat = false
				p.ship.hull = p.ship.hull_max * 0.8
			world.tick_count += 300
			_think(p)
			_think(p)
		var want: String = {"held": "hurt money", "clear": "clear", "dead": "gone_dead", "docked": "gone_docked", "retreat": "gone_retreat"}[scene]
		_expect(_after(p) == want, "%s: counted [%s], want [%s]" % [scene, _after(p), want])
	_end(10)


## The wcpu_after_ counters of `p`'s team and role, but for after_n: the names that count 1, in a fixed order.
func _after(p: PilotProfile) -> String:
	var out := PackedStringArray()
	for why: String in ["state", "once", "wait30", "hurt", "far", "near", "homenear", "shop", "limit", "money", "clear", "gone_dead", "gone_docked", "gone_retreat"]:
		var n := _use("wcpu_after_" + why, p)
		if n != 0:
			out.append(why if n == 1 else "%s=%d" % [why, n])
	return " ".join(out)


## t19: the first refusal of a sortie counts every condition that fails, not only the first; later ones count nothing.
func _t19() -> void:
	_begin("t19")
	_reset()
	var p := _lane()
	_sortie(p, ["fighter"], 1000.0, 450.0, 449.0, [0], 540, 4000.0)
	p.ship.hull = p.ship.hull_max * 0.69
	_think(p)
	_expect(_count(p) == 0, "%d wingmen, want no call" % _count(p))
	var said := "hurt %d, wait30 %d, limit %d, money %d, far %d, state %d" % [_use("wcpu_no_hurt", p), _use("wcpu_no_wait30", p), _use("wcpu_no_limit", p), _use("wcpu_no_money", p), _use("wcpu_no_far", p), _use("wcpu_no_state", p)]
	_expect(said == "hurt 1, wait30 1, limit 1, money 1, far 0, state 0", "four things wrong at once: %s" % said)
	_brain(p).state = "retreat"
	_brain(p).soft_retreat = false
	p.ship.hull = p.ship.hull_max * 0.8
	_think(p)
	_expect(_use("wcpu_no_state", p) == 0 and _use("wcpu_no_money", p) == 1, "a later refusal of the sortie: state %d, money %d, want 0 and 1" % [_use("wcpu_no_state", p), _use("wcpu_no_money", p)])
	_end(3)


# --- helpers -----------------------------------------------------------------------------

## Start case `case_name`.
func _begin(case_name: String) -> void:
	_case = case_name
	_reached = 0


## End the running case: it must have read `want` answers.
func _end(want: int) -> void:
	print("wing_cpu_check: REACHED %s %d" % [_case, _reached])
	if _reached != want:
		failures += 1
		print("wing_cpu_check: FAIL %s read %d answers, expected %d" % [_case, _reached, want])


## Count one answer and say what went wrong when `ok` is false.
func _expect(ok: bool, what: String) -> void:
	checks += 1
	_reached += 1
	if not ok:
		failures += 1
		print("wing_cpu_check: FAIL %s %s" % [_case, what])


## Wait `n` frames.
func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## The state every scene starts from: both switches on, the options at default, 5:00, no wing, no minion of ours, both
## Wing Command researches done, every computer pilot docked on a Fighter with nothing remembered.
func _reset() -> void:
	for m: Minion in _foes:
		if is_instance_valid(m) and m.alive:
			world.combat.kill_silently(m)
	_foes.clear()
	_dock_all()
	for rec: Squad in world.squads.values():
		if rec.kind == "wing":
			var crew := Squads.crew_of(world, rec)
			if crew != null:
				world.profiles.erase(crew)
			world.squads.erase(rec.id)
	world.squad_changes += 1
	world.registry.rebuild_hashes()
	Game.variants["wing_shop"] = "on"
	Game.variants["wing_cpu"] = "on"
	Game.variants["wing_cpu_f"] = "table"
	Game.variants["wing_cpu_places"] = "3"
	Game.team_variants = [{}, {}]
	Game.usage.clear()
	world.time = 300.0
	world.tick_count += 10000
	for team in 2:
		var ts: TeamState = world.teams[team]
		ts.done.clear()
		ts.set("wing_places", 0)
		ts.research.clear()
		ts.facilities["fighter"] = true
		ts.facilities["research"] = true
		for id: String in ["wingCommand1", "wingCommand2"]:
			ts.research.append({"id": id, "left": 0.0, "total": 1.0})
			ts.tech.tick(0.1, world.mothership(team))
	for p: PilotProfile in world.pilot_ai:
		if not p.is_ai_pilot():
			continue
		var b := _brain(p)
		for row: Array in [["spent_own", 0.0], ["spent_wing", 0.0], ["hold_trip", false], ["hold_flight", -1.0], ["hold_s", 0.0], ["call_flight", -1.0], ["join_rec", null], ["why_flight", {}], ["why_sortie", -1.0], ["hull_last", ""], ["after_flight", -1.0], ["after_open", false]]:
			b.set(str(row[0]), row[1])
		b.state = "jungle" if p.role == "jungle" else "lane"
		b.temperament = "dog"
		b.recalled = false
		b.soft_retreat = false
		b.doomed = false
		b.home_reason = ""
		b.opening_done = true
		b.evade_t = 0.0
		b.fallback_t = 0.0
		p.monster_kills = 0
		_still(p, 0.0, 0.0, 0.0)


## The still scene for `p`: a Fighter, two kits, five pieces of gear already Mk II (the six slots full), so that the dock
## has nothing but wingmen to buy; the totals S `own` and W `wing`, and `credits`.
func _still(p: PilotProfile, own: float, wing: float, credits: float) -> void:
	p.hull_id = "fighter"
	p.modules.clear()
	p.inventory[0] = {"id": Items.KIT["id"], "count": 2}
	var gear := ["stick_precision", "helm_target", "cockpit_capacitor", "impl_reflex", "chair_racing"]
	for i in gear.size():
		p.inventory[i + 1] = {"id": gear[i], "count": 1, "mk": 2}
	p.gear_changed()
	p.credits = credits
	_brain(p).set("spent_own", own)
	_brain(p).set("spent_wing", wing)


## t8's scene: the lane pilot, a Lancer's wish list with the Lance open, two paid Fighters, S 1000, W `wing`, 5,000
## credits at `time`.
func _hold_scene(time: float, wing: float) -> PilotProfile:
	var p := _lane()
	world.teams[_t].done["lanceBeams"] = true
	_still(p, 1000.0, wing, 5000.0)
	_brain(p).temperament = "lancer"
	_buy(p, "fighter")
	_buy(p, "fighter")
	p.credits = 5000.0
	world.time = time
	return p


## Launch `p` and say it was launched 150 s ago.
func _fly_late(p: PilotProfile) -> void:
	world.launch(p)
	_brain(p).call("_reset_after_launch")
	_brain(p).launched_at = world.time - 150.0


## A fresh sortie: buy `hulls`, launch, put the leader `far` from home, shoot down the wingmen in `dead`, pass `wait`
## ticks, then set S, W and the credits.
func _sortie(p: PilotProfile, hulls: Array, own: float, wing: float, credits: float, dead: Array, wait: int, far: float) -> void:
	p.credits = 100000.0
	for h: String in hulls:
		_buy(p, h)
	world.launch(p)
	_brain(p).call("_reset_after_launch")
	p.ship.global_position = _out(far)
	p.ship.velocity = Vector2.ZERO
	for place: int in dead:
		_shoot(p, place)
	world.tick_count += wait
	_brain(p).set("spent_own", own)
	_brain(p).set("spent_wing", wing)
	p.credits = credits
	world.registry.rebuild_hashes()


## One think of `p`'s brain.
func _think(p: PilotProfile) -> void:
	world.registry.rebuild_hashes()
	_brain(p).call("_think", p.ship)


## The point straight ahead of our mothership that is `d` from its hull.
func _out(d: float) -> Vector2:
	var ms := world.mothership(_t)
	var ahead := Vector2.from_angle(ms.rotation)
	var lo := 0.0
	var hi := d + 5000.0
	for i in 60:
		var mid := (lo + hi) * 0.5
		if ms.hull_dist(ms.global_position + ahead * mid) < d:
			lo = mid
		else:
			hi = mid
	return ms.global_position + ahead * hi


## The point on our middle lane that is `d` from our mothership's hull.
func _lane_place(d: float) -> Vector2:
	var ms := world.mothership(_t)
	var pts := MapLayout.lane_points("mid", _t)
	for i in range(1, pts.size()):
		var a: Vector2 = pts[i - 1]
		var b: Vector2 = pts[i]
		if ms.hull_dist(b) < d:
			continue
		var lo := 0.0
		var hi := 1.0
		for k in 40:
			var mid := (lo + hi) * 0.5
			if ms.hull_dist(a.lerp(b, mid)) < d:
				lo = mid
			else:
				hi = mid
		return a.lerp(b, hi)
	return pts[pts.size() - 1]


## An enemy pilot's Fighter at `at`, seen by our team or not (the next dock takes it in again).
func _foe_pilot(at: Vector2, seen: bool) -> void:
	var q := _pilot(1, 1 - _t)
	world.launch(q)
	q.ship.global_position = at
	q.ship.velocity = Vector2.ZERO
	q.ship.visible_mask = (q.ship.visible_mask | (1 << _t)) if seen else (q.ship.visible_mask & ~(1 << _t))
	world.registry.rebuild_hashes()


## An enemy minion at `at`, seen by our team or not.
func _foe(at: Vector2, seen: bool) -> void:
	var m := world.spawn_minion(1 - _t, "fighter", "mid", at)
	m.visible_mask = (m.visible_mask | (1 << _t)) if seen else (m.visible_mask & ~(1 << _t))
	_foes.append(m)
	world.registry.rebuild_hashes()


## Buy a wingman of hull `hull` for `p` (at the dock); a refusal is a failure of the scene.
func _buy(p: PilotProfile, hull: String) -> void:
	var why := Squads.buy_wingman(world, p, hull)
	if why != "":
		failures += 1
		print("wing_cpu_check: FAIL %s setup: buy %s: %s" % [_case, hull, why])


## Shoot down `p`'s wingman in place `place`, as a fight does.
func _shoot(p: PilotProfile, place: int) -> void:
	var rec := _rec(p, place)
	var crew: PilotProfile = Squads.crew_of(world, rec) if rec != null else null
	if crew == null or crew.ship == null or not is_instance_valid(crew.ship):
		failures += 1
		print("wing_cpu_check: FAIL %s setup: no flying wingman in place %d" % [_case, place])
		return
	var s: Ship = crew.ship
	world.combat.kill(s, DamageInfo.from_unit(null, 100000.0, Rules.W_PURE, s.global_position))


## Dock every flying pilot and crew; a dead pilot waits no longer.
func _dock_all() -> void:
	for p: PilotProfile in world.profiles.duplicate():
		if p.state == "flying" and p.ship != null and is_instance_valid(p.ship):
			world.try_dock(p.ship, true)
		if not Squads.is_crew(p):
			p.state = "docked"
			p.ship = null
			p.respawn_t = 0.0


## The computer pilot of seat `seat` of team `team` (our own with -1).
func _pilot(seat: int, team: int = -1) -> PilotProfile:
	for p: PilotProfile in world.profiles:
		if p.team == (_t if team < 0 else team) and p.slot == seat and not Squads.is_crew(p):
			return p
	return null


## The lane pilot of the still scene (seat 1).
func _lane() -> PilotProfile:
	return _pilot(1)


## The brain of computer pilot `p`.
func _brain(p: PilotProfile) -> PilotAI:
	return world.pilot_ai.get(p) as PilotAI


## The record of `p`'s wing in place `place`, or null.
func _rec(p: PilotProfile, place: int) -> Squad:
	var lead := Squads.lead_record(world, p.team, p.slot)
	if lead == null:
		return null
	for rec: Squad in Squads.wing_records(world, lead.wing_id):
		if rec.slot_index == place:
			return rec
	return null


## How many live wingmen `p` has.
func _count(p: PilotProfile) -> int:
	return Squads.wingmen_of(world, p).size()


## The hulls of `p`'s live wingmen by place, "fighter,lance".
func _kinds(p: PilotProfile) -> String:
	var out := PackedStringArray()
	for place in Squads.WING_MAX:
		var rec := _rec(p, place)
		if rec != null and Squads.crew_of(world, rec) != null:
			out.append(rec.hull_id)
	return ",".join(out)


## The counter `name` of `p`'s team and role (0 when it is not there).
func _use(name_value: String, p: PilotProfile) -> int:
	return int(Game.usage.get("%s:team%d:%s" % [name_value, p.team, "jungle" if p.role == "jungle" else "lane"], 0))


## How many counters of the rule are there.
func _keys() -> int:
	var n := 0
	for key: String in Game.usage:
		if key.begins_with("wcpu"):
			n += 1
	return n


## A number read with get(): -999 for a member the game does not have.
func _num(v: Variant) -> float:
	return -999.0 if v == null else float(v)


## t14: print each lost ship.
func _on_event(ev: Dictionary) -> void:
	if str(ev.get("kind", "")) != "ship_lost":
		return
	var data: Dictionary = ev.get("data", {})
	_wing_events += int(data.get("wing", 0))
	print("EV %d %s %d %d %d %d" % [int(ev.get("tick", -1)), ev.get("kind"), int(ev.get("team", -1)), int(ev.get("uid", 0)), int(data.get("squad", 0)), int(data.get("wing", 0))])
