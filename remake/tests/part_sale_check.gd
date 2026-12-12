extends Node
## WHAT THIS IS: the check of the part sale rule (stage D of the parts rework): seven of the
## eight old ship modules (plating, engines, weapons, shield_booster, capacitor, boost_cell,
## sensor_suite) are dimmed ("Being redesigned") and cannot be bought, by a human or a
## computer pilot, and only the PD Module is for sale, on corvettes and larger. A ship that
## already carries one of the seven keeps it, and may sell it, but cannot buy it back.
## The seven ids are typed in this file as the check's answer; it never reads them from
## Parts.RETURNING, so a wrong list there is caught.
##
## HOW IT WORKS: the groups use data and bare pilot profiles (PilotProfile with no hangar); the
## last check launches two ships the way ship_fit_check does. Groups:
##   (a) the list: Parts.for_sale, Parts.RETURNING and the percent keys of the rows;
##   (b) a human profile cannot buy any of the seven, on any hull;
##   (c) it can buy the PD Module on corvettes and larger only;
##   (d) the computer's order (PilotShopping.sale_order) holds none of the seven;
##   (e) PilotShopping.buy_list buys the PD Module on corvettes and larger only, never the seven;
##   (f) PilotShopping.buy_modules (the real step 4) leaves none of the seven;
##   (g) a fitted part of the seven is kept, can be sold for 40 percent, and cannot be bought back.
## EXPECTED_CHECKS is the number of checks the run must make: 17 (a) + 70 (b) + 10 (c) + 20 (d)
## + 10 (e) + 10 (f) + 7 (g) = 144. A different count is itself a failure.
##
## HOW TO RUN IT ("godot" is the Godot console program, started from the folder that holds remake/):
##   godot --headless --path remake -- --auto --all-ai --no-pilots --no-jungle --no-admiral-ai --test=part_sale_check
##
## HOW TO READ THE OUTPUT: a "part_sale_check: FAIL <what>" line for each difference, then
## "part_sale_check: N checks, K failures" (and, only when K is 0, "part_sale_check: 0 failures").
##
## WHO USES IT: main.gd loads it for --test=part_sale_check; a check list may run it. It launches
## two extra ships into the match it builds, so it is only for this check.

## How many checks one run must make (counted from this file: 17 + 70 + 10 + 20 + 10 + 10 + 7).
const EXPECTED_CHECKS := 144
## The seven parts that are not for sale, typed here as the check's answer.
const SEVEN := ["plating", "engines", "weapons", "shield_booster", "capacitor", "boost_cell", "sensor_suite"]
## The credits of every bare profile: enough for anything.
const PURSE := 100000.0

## The running match (set by setup()).
var world: World
## Where the launched ships stand (set by setup()).
var _home := Vector2.ZERO
## How many checks were made.
var checks := 0
## How many went wrong.
var failures := 0


## main.gd calls this once, right after the World is built. Freeze the match and start the run
## on the next frame.
func setup(w: World) -> void:
	world = w
	world.set_physics_process(false)
	_home = Vector2(MapLayout.CX, MapLayout.CY - 1400.0)
	_run.call_deferred()


## Count one check and say what went wrong when `ok` is false.
func _expect(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("part_sale_check: FAIL %s" % what)


## Run every group, print the verdict and quit.
func _run() -> void:
	for _i in 5:
		await get_tree().process_frame
	_group_list()
	_group_human_seven()
	_group_human_pd()
	_group_order()
	_group_buy_list()
	_group_buy_modules()
	_group_kept()
	if checks != EXPECTED_CHECKS:
		failures += 1
		print("part_sale_check: FAIL check count %d, expected %d" % [checks, EXPECTED_CHECKS])
	print("part_sale_check: %d checks, %d failures" % [checks, failures])
	if failures == 0:
		print("part_sale_check: 0 failures")
	get_tree().quit()


## A bare profile on hull `hid` with no parts and PURSE credits.
func _profile(hid: String) -> PilotProfile:
	var p := PilotProfile.new("Part sale %s" % hid, 1, 40, false)
	p.hull_id = hid
	p.modules.clear()
	p.credits = PURSE
	return p


## True when the part `id` has a stats key that ends in "_pct".
func _has_pct(id: String) -> bool:
	for k: String in Parts.ROWS[id]["stats"]:
		if k.ends_with("_pct"):
			return true
	return false


## Group (a): 8 + 1 + 8 = 17 checks.
func _group_list() -> void:
	for id: String in SEVEN:
		_expect(not Parts.for_sale(id), "for_sale %s is true" % id)
	_expect(Parts.for_sale("pd_module"), "for_sale pd_module is false")
	_expect(Parts.RETURNING.size() == 7, "RETURNING holds %d ids, not 7" % Parts.RETURNING.size())
	for id: String in SEVEN:
		_expect(_has_pct(id), "%s has no percent stat" % id)
	_expect(not _has_pct("pd_module"), "pd_module has a percent stat")


## Group (b): 10 hulls x 7 ids = 70 checks. The human door is PilotProfile.toggle_module.
func _group_human_seven() -> void:
	for hid: String in Ships.ORDER:
		for id: String in SEVEN:
			var p := _profile(hid)
			var err := p.toggle_module(id)
			_expect(err != "" and p.modules.is_empty() and p.credits == PURSE, "human buys %s on %s: '%s', %d parts, %.1f credits" % [id, hid, err, p.modules.size(), p.credits])


## Group (c): 10 checks. The PD Module fits corvettes and larger (Ships.size_of >= 1).
func _group_human_pd() -> void:
	for hid: String in Ships.ORDER:
		var p := _profile(hid)
		var err := p.toggle_module("pd_module")
		if Ships.size_of(hid) >= 1:
			var cost := Parts.price_for("pd_module", hid)
			_expect(err == "" and p.modules == ["pd_module"] and p.credits == PURSE - cost, "human buys the PD Module on %s: '%s', %s, %.1f credits" % [hid, err, str(p.modules), p.credits])
		else:
			_expect(err != "" and p.modules.is_empty() and p.credits == PURSE, "human buys the PD Module on small %s: '%s', %s, %.1f credits" % [hid, err, str(p.modules), p.credits])


## Group (d): 10 + 10 = 20 checks. The computer's order never holds the seven, and is the
## template's order with the seven removed, in the same order.
func _group_order() -> void:
	for hid: String in Ships.ORDER:
		var got: Array = PilotShopping.sale_order(hid)
		var clean := true
		for id: String in got:
			if SEVEN.has(id):
				clean = false
		_expect(clean, "sale_order %s holds one of the seven: %s" % [hid, str(got)])
		var want: Array = []
		for id: String in PilotShopping.template_order(hid):
			if not SEVEN.has(id):
				want.append(id)
		_expect(got == want, "sale_order %s is %s, wanted %s" % [hid, str(got), str(want)])


## Group (e): 10 checks. buy_list with the four ids in an order that offers the seven first.
func _group_buy_list() -> void:
	for hid: String in Ships.ORDER:
		var p := _profile(hid)
		PilotShopping.buy_list(p, 120.0, ["plating", "pd_module", "weapons", "engines"])
		if Ships.size_of(hid) >= 1:
			var cost := Parts.price_for("pd_module", hid)
			_expect(p.modules == ["pd_module"] and p.credits == PURSE - cost, "buy_list on %s: %s, %.1f credits" % [hid, str(p.modules), p.credits])
		else:
			_expect(p.modules.is_empty() and p.credits == PURSE, "buy_list on small %s: %s, %.1f credits" % [hid, str(p.modules), p.credits])


## Group (f): 10 checks. The real step 4 buys none of the seven.
func _group_buy_modules() -> void:
	for hid: String in Ships.ORDER:
		var p := _profile(hid)
		PilotShopping.buy_modules(p, 120.0)
		var clean := true
		for id: String in p.modules:
			if SEVEN.has(id):
				clean = false
		_expect(clean, "buy_modules on %s bought one of the seven: %s" % [hid, str(p.modules)])


## Group (g): 2 x (1 + 1 + 1) + 1 = 7 checks. A fitted plating is kept, sells for 40 percent,
## and cannot be bought back; a launched ship still has its stats.
func _group_kept() -> void:
	for hid: String in ["fighter", "destroyer"]:
		var p := _profile(hid)
		p.modules.append("plating")
		_expect(p.module_blocker("plating") == "", "module_blocker of a fitted plating on %s is '%s'" % [hid, p.module_blocker("plating")])
		var before := p.credits
		var err := p.toggle_module("plating")
		var back := floorf(Parts.price_for("plating", hid) * Rules.MODULE_TRADE_IN)
		_expect(err == "" and p.modules.is_empty() and p.credits == before + back, "selling a fitted plating on %s: '%s', %.1f credits, wanted +%.1f" % [hid, err, p.credits, back])
		var after := p.credits
		err = p.toggle_module("plating")
		_expect(err != "" and p.modules.is_empty() and p.credits == after, "buying plating back on %s: '%s', %s, %.1f credits" % [hid, err, str(p.modules), p.credits])
	var bare := _ship("destroyer", [])
	var plated := _ship("destroyer", ["plating"])
	_expect(absf(plated.hull_max - bare.hull_max * 1.25) <= 0.01, "a plated destroyer's hull is %.2f, wanted %.2f" % [plated.hull_max, bare.hull_max * 1.25])
	_retire(bare)
	_retire(plated)


## Launch a ship of hull `hid` with the parts `mods` for team 1, the way WorldHangar.launch()
## makes it up to the spawn call: a fresh docked pilot with no gear, no driver.
func _ship(hid: String, mods: Array) -> Ship:
	var p := PilotProfile.new(str(Ships.HULLS[hid]["label"]), 1, 20 + world.profiles.size(), false)
	p.hull_id = hid
	p.modules.assign(mods)
	world.profiles.append(p)
	var s := world.spawner.spawn_pilot_ship(p, _home, 0.0)
	s.controller = null
	return s


## Put ship `s` away and make it dead.
func _retire(s: Ship) -> void:
	s.global_position = Vector2(-5000.0, -5000.0)
	s.alive = false
