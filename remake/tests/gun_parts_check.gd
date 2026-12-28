extends Node
## WHAT THIS IS: the check of the switch gun_parts (CS4a-G): with it on, a person may buy one of two paid guns, the Needle or the
## Scattergun, which replaces the fixed gun of a Scout or a Fighter, and sell it back; computer pilots never buy them. With it off
## today's shop and today's ships are unchanged. The switch counts as on only while parts_wave is on too, so the cases run with
## parts_wave on, and g17 and g14 ask what happens without it.
##
## HOW IT WORKS: cases g1 to g14 and g16 to g22 (g15 is the replay proof, tests/gun_parts_drive.gd) run on the built match with the
## world frozen, on the real hangar of the human's HUD, on bare pilot records and on real launched ships; the guns are fired by
## calling the ship's own weapon step (g18: whole ship ticks) and the rounds are flown by the match's own projectile step. g18 to
## g20 run with energy pools on (10 s of the Scattergun; a full guns' pool against every gun; the guns' cell), g21 asks the two
## reactor parts' words and g22 follows the purse with the wing shop and every parts switch on. Each case prints
## "gun_parts_check: REACHED <case> <n>" (the asks it made) and a "gun_parts_check: FAIL <case> <what>" line for each difference.
## A case that stops half way makes fewer checks than EXPECTED_CHECKS, and the run fails.
##
## HOW TO RUN IT ("godot" is the Godot console program, started from the folder that holds remake/):
##   godot --headless --path remake --fixed-fps 60 -- --auto --role=pilot --bot=input --force-hud --seed=7 --test=gun_parts_check
##
## HOW TO READ THE OUTPUT: "gun_parts_check: N checks, K failures" (and, only when K is 0, "gun_parts_check: 0 failures").
##
## WHO USES IT: main.gd loads it for --test=gun_parts_check; a check list may run it. It changes the rule switches, the human's
## hull, parts and credits, so it is only for this check.

## The two paid guns, their prices, weapon ids and card names, typed here as the check's answer.
const GUN_IDS := ["gun_needle", "gun_scatter"]
## Their list prices on a small hull, in credits.
const PRICE := {"gun_needle": 70.0, "gun_scatter": 120.0}
## The weapon id each one puts on the hull.
const WEAPON := {"gun_needle": "needle_gun", "gun_scatter": "scatter_gun"}
## The stock gun of the two hulls that may buy them.
const STOCK := {"scout": "scout_gun", "fighter": "fighter_cannon"}
## The stock gun's name on the gun line.
const STOCK_NAME := {"scout": "Pulse gun", "fighter": "Twin autocannon"}
## Where the gun sits on the hull.
const OFFSET := {"scout": Vector2(10, 0), "fighter": Vector2(12, 0)}
## The paid gun's numbers, typed here: reach (speed x life), speed, life, damage of one round, rounds a volley, energy a volley,
## volleys in 300 ticks, and the half angle of the cone the rounds leave in.
const FIRED := {
	"gun_needle": {"reach": 900.0, "speed": 1500.0, "life": 0.6, "dmg": 15.0, "pellets": 1, "energy": 12.0, "volleys": 5, "cone": 0.0},
	"gun_scatter": {"reach": 420.0, "speed": 1050.0, "life": 0.4, "dmg": 5.0, "pellets": 4, "energy": 16.0, "volleys": 10, "cone": 0.09},
}
## The shop's refusal for any other hull.
const HULL_ONLY := "Scout and Fighter only"
## The words that end each gun's card.
const COMPUTER_LINE := " The computer does not use this yet."
## Enough credits for anything.
const PURSE := 100000.0
## One tick, in seconds.
const DT := 1.0 / 60.0
## How many checks a run makes (with --seed=7: g3 asks once for each of the match's computer brains).
const EXPECTED_CHECKS := 162

## The running match.
var world: World
## How many checks were made.
var checks := 0
## How many of them failed.
var failures := 0
## The seat number of the next test record.
var _next_slot := 20
## The human's credits after g22's last step.
var _purse := 0.0


## main.gd calls this once, right after the World is built.
func setup(w: World) -> void:
	world = w
	world.set_physics_process(false)
	_run.call_deferred()


## Count one check of case `tag` and say what went wrong when `ok` is false.
func _expect(tag: String, ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("gun_parts_check: FAIL %s %s" % [tag, what])


## Print how many asks case `tag` made.
func _reached(tag: String, n: int) -> void:
	print("gun_parts_check: REACHED %s %d" % [tag, n])


## Set the match's switch gun_parts.
func _switch(on: bool) -> void:
	Game.variants["gun_parts"] = "on" if on else "off"


## Run every case, print the verdict and quit.
func _run() -> void:
	for _i in 5:
		await get_tree().process_frame
	_switch(true)
	Game.variants["parts_wave"] = "on"
	_case_g1()
	_case_g2()
	_case_g3()
	_case_g4()
	_case_g5()
	_case_g6()
	_case_g7()
	_case_g8()
	_case_g9()
	_case_g10()
	_case_g11()
	_case_g12()
	_case_g13()
	_case_g14()
	_case_g16()
	_case_g17()
	_case_g18()
	_case_g19()
	_case_g20()
	_case_g21()
	_case_g22()
	_switch(false)
	Game.variants["parts_wave"] = "off"
	if checks != EXPECTED_CHECKS:
		failures += 1
		print("gun_parts_check: FAIL check count %d, expected %d" % [checks, EXPECTED_CHECKS])
	print("gun_parts_check: %d checks, %d failures" % [checks, failures])
	if failures == 0:
		print("gun_parts_check: 0 failures")
	get_tree().quit()


# --- helpers ------------------------------------------------------------------------------

## A record of a person (or of a computer pilot when `person` is false) on hull `hid` with no parts.
func _record(hid: String, person: bool = true, team: int = -1) -> PilotProfile:
	_next_slot += 1
	var p := PilotProfile.new("guns %s" % hid, world.human.team if team < 0 else team, _next_slot, person)
	p.hull_id = hid
	p.modules.clear()
	p.credits = PURSE
	return p


## Launch the record's ship through World.launch, with no driver.
func _launch(p: PilotProfile) -> Ship:
	if not world.profiles.has(p):
		world.profiles.append(p)
	p.state = "docked"
	var s := world.launch(p)
	if s != null:
		s.controller = null
	return s


## Put ship `s` away and make it dead.
func _retire(s: Ship) -> void:
	if s == null or not is_instance_valid(s):
		return
	s.global_position = Vector2(-5000.0, -5000.0)
	s.alive = false


## A new launched ship of hull `hid` carrying `mods`, the record a person's.
func _ship(hid: String, mods: Array) -> Ship:
	var p := _record(hid)
	p.modules.assign(mods)
	return _launch(p)


## The one mount of ship `s`, or "" when it has none.
func _gun_id(s: Ship) -> String:
	return "" if s == null or s.mounts.is_empty() else String(s.mounts[0].weapon_id)


## Put the human at the mothership.
func _dock() -> void:
	var h := world.human
	if h.ship != null and is_instance_valid(h.ship):
		world.try_dock(h.ship, true)
	h.state = "docked"


## A fresh start for a case that uses the human: docked on `hid` with no part, a full purse and an empty ledger.
func _human(hid: String, ledger_on: bool) -> PilotProfile:
	_dock()
	var h := world.human
	h.hull_id = hid
	h.modules.clear()
	h.credits = PURSE
	h.ledger.clear()
	Game.variants["hangar_ledger"] = "on" if ledger_on else "off"
	return h


## The hangar's command door, for the human.
func _cmd(kind: String, args: Array = []) -> String:
	return HumanCmd.run(world, kind, args)


## Open the Parts tab on the human docked on `hid` with the parts `mods`.
func _tab(hid: String, mods: Array) -> Hangar:
	var h := world.human
	_dock()
	h.hull_id = hid
	h.modules.assign(mods)
	h.credits = PURSE
	var hud := get_tree().root.find_child("Hud", true, false) as Hud
	var hg: Hangar = hud.hangar
	hg._set_tab("Parts")
	hg._refresh()
	return hg


## The card of part `id` on the hangar `hg`, or null.
func _card(hg: Hangar, id: String) -> CardButton:
	return hg._cards.get("part:" + id) as CardButton


## The words of the slot line `sid` on the hangar `hg`, "" when there is none.
func _line(hg: Hangar, sid: String) -> String:
	var l := hg._cards.get("slot:" + sid) as Label
	return "" if l == null else l.text


## Say what a card shows, for a FAIL line.
func _said(c: CardButton) -> String:
	return "no card" if c == null else "dim %s, '%s'" % [str(c.disabled), c.foot.text]


## Hold fire for `ticks` ticks on a still ship (its own weapon step, with a full battery before each tick) and say what was fired:
## the number of volleys, the rounds of each, the energy each took, and for every round its speed, life, damage and angle from the nose.
func _fire(s: Ship, ticks: int) -> Dictionary:
	var out := {"volleys": 0, "per": [], "spent": [], "speed": [], "life": [], "dmg": [], "angle": []}
	var pr := world.projectiles
	s.velocity = Vector2.ZERO
	s.controls.fire = true
	for _t in ticks:
		s.energy.value = s.energy.max_value
		var before := pr.active.size()
		s._weapons(DT)
		var made := pr.active.size() - before
		if made <= 0:
			continue
		out["volleys"] += 1
		out["per"].append(made)
		out["spent"].append(s.energy.max_value - s.energy.value)
		for k in range(before, pr.active.size()):
			var i: int = pr.active[k]
			out["speed"].append(pr.vel[i].length())
			out["life"].append(pr.life[i])
			out["dmg"].append(pr.dmg[i])
			out["angle"].append(Util.ang_diff(s.rotation, pr.vel[i].angle()))
	s.controls.fire = false
	return out


## Fly every round in flight until it is gone.
func _fly_out() -> void:
	world.registry.rebuild_hashes()
	for _t in 90:
		world.projectiles.tick(DT)


## True when every number of `list` is within `tol` of `want`, and there is at least one.
func _all(list: Array, want: float, tol: float) -> bool:
	for v: Variant in list:
		if absf(float(v) - want) > tol:
			return false
	return not list.is_empty()


## A spot with a clear line of 800 units to the east of it (no rock within 40 of it).
func _clear_spot() -> Vector2:
	for k in 40:
		var at := Vector2(MapLayout.CX - 400.0, MapLayout.CY - 1400.0 + float(k) * 70.0)
		if world.asteroids.segment_hit(at, at + Vector2(800.0, 0.0), 40.0).is_empty():
			return at
	return Vector2(MapLayout.CX - 400.0, MapLayout.CY - 1400.0)


# --- the cases ----------------------------------------------------------------------------

## g1: a person on a Scout and on a Fighter buys each gun.
func _case_g1() -> void:
	_switch(true)
	var n := 0
	for hid: String in ["scout", "fighter"]:
		for id: String in GUN_IDS:
			var p := _record(hid)
			var err := p.toggle_module(id)
			_expect("g1", err == "" and p.modules == [id] and p.credits == PURSE - float(PRICE[id]), "buying %s on %s: '%s', %s, %.1f credits (price %.0f)" % [id, hid, err, str(p.modules), p.credits, PRICE[id]])
			n += 1
	_reached("g1", n)


## g2: each gun is refused on the other ten hulls.
func _case_g2() -> void:
	_switch(true)
	var n := 0
	for hid: String in Ships.HANGAR_LIST:
		if STOCK.has(hid):
			continue
		for id: String in GUN_IDS:
			var p := _record(hid)
			var err := p.toggle_module(id)
			_expect("g2", err == HULL_ONLY and p.modules.is_empty() and p.credits == PURSE, "buying %s on %s: '%s', %s" % [id, hid, err, str(p.modules)])
			n += 1
	_reached("g2", n)


## g3 (guard): a computer record is refused on every hull, and no computer buying list holds a paid gun.
func _case_g3() -> void:
	_switch(true)
	var refused := 0
	for hid: String in Ships.HANGAR_LIST:
		for id: String in GUN_IDS:
			var q := _record(hid, false)
			var err := q.toggle_module(id)
			_expect("g3", err != "" and q.modules.is_empty() and q.credits == PURSE, "a computer buys %s on %s: '%s', %s" % [id, hid, err, str(q.modules)])
			refused += 1
	var asked := 0
	var brains := 0
	for p: PilotProfile in world.pilot_ai:
		var brain := world.pilot_ai[p] as PilotAI
		brains += 1
		var deaths := p.deaths
		var leaks: Array = []
		for hid: String in Ships.HANGAR_LIST:
			for life in 6:
				p.deaths = life
				var lists := [brain.shopping.cpu_order(hid), PilotShopping.sale_order(hid, brain.temperament)]
				for list: Array in lists:
					for id: String in GUN_IDS:
						if list.has(id):
							leaks.append("%s on %s life %d" % [id, hid, life])
				asked += 1
		p.deaths = deaths
		_expect("g3", leaks.is_empty(), "seat %d's buying lists hold a paid gun: %s" % [p.slot, str(leaks)])
	_expect("g3", brains > 0, "no computer brain in the match")
	print("gun_parts_check: REACHED g3 refusals %d, brains %d, list asks %d" % [refused, brains, asked])


## g4: the switch. Off: a person is refused. On for the match, off for the person's team: refused. Off for the match, on for the
## team: allowed.
func _case_g4() -> void:
	var team := world.human.team
	var n := 0
	_switch(false)
	for id: String in GUN_IDS:
		var p := _record("fighter")
		var err := p.toggle_module(id)
		_expect("g4", err != "" and p.modules.is_empty() and p.credits == PURSE, "switch off, buying %s: '%s', %s" % [id, err, str(p.modules)])
		n += 1
	_switch(true)
	Game.team_variants[team]["gun_parts"] = "off"
	for id: String in GUN_IDS:
		var p := _record("fighter")
		var err := p.toggle_module(id)
		_expect("g4", err != "" and p.modules.is_empty() and p.credits == PURSE, "on for the match, off for the team, buying %s: '%s', %s" % [id, err, str(p.modules)])
		n += 1
	_switch(false)
	Game.team_variants[team]["gun_parts"] = "on"
	for id: String in GUN_IDS:
		var p := _record("fighter")
		var err := p.toggle_module(id)
		_expect("g4", err == "" and p.modules == [id], "off for the match, on for the team, buying %s: '%s', %s" % [id, err, str(p.modules)])
		n += 1
	Game.team_variants[team].erase("gun_parts")
	_switch(true)
	_reached("g4", n)


## g5: one gun only, and a gun counts as one of the two parts.
func _case_g5() -> void:
	_switch(true)
	var p := _record("fighter")
	p.modules.append("gun_needle")
	var err := p.toggle_module("gun_scatter")
	_expect("g5", err == "Only one gun fits. Sell your Needle first." and p.modules == ["gun_needle"] and p.credits == PURSE, "a second gun: '%s', %s" % [err, str(p.modules)])
	var q := _record("fighter")
	q.modules.assign(["gun_needle", "sensor_mast"])
	var full := q.toggle_module("interceptor_drive")
	_expect("g5", full == "Ships hold 2 parts; sell one first" and q.modules.size() == 2 and q.credits == PURSE, "a third part with a gun and a part: '%s', %s" % [full, str(q.modules)])
	# Bought together, in either order: both are held and both are paid for.
	var mast := Parts.price_for("sensor_mast", "fighter")
	var r := _record("fighter")
	var r1 := r.toggle_module("gun_needle")
	var r2 := r.toggle_module("sensor_mast")
	_expect("g5", r1 == "" and r2 == "" and r.modules == ["gun_needle", "sensor_mast"] and r.credits == PURSE - float(PRICE["gun_needle"]) - mast, "a gun, then a part: '%s', '%s', %s, %.1f credits" % [r1, r2, str(r.modules), r.credits])
	var t := _record("fighter")
	var t1 := t.toggle_module("sensor_mast")
	var t2 := t.toggle_module("gun_scatter")
	_expect("g5", t1 == "" and t2 == "" and t.modules == ["sensor_mast", "gun_scatter"] and t.credits == PURSE - float(PRICE["gun_scatter"]) - mast, "a part, then a gun: '%s', '%s', %s, %.1f credits" % [t1, t2, str(t.modules), t.credits])
	_reached("g5", 4)


## g6 (guard): a held gun sells for the trade-in share.
func _case_g6() -> void:
	_switch(true)
	var back := {"gun_needle": 28.0, "gun_scatter": 48.0}
	var n := 0
	for id: String in GUN_IDS:
		var p := _record("fighter")
		p.modules.append(id)
		var err := p.toggle_module(id)
		_expect("g6", err == "" and p.modules.is_empty() and p.credits == PURSE + float(back[id]), "selling a held %s: '%s', %s, %.1f credits (wanted +%.0f)" % [id, err, str(p.modules), p.credits, back[id]])
		n += 1
	_reached("g6", n)


## g7: with the ledger in the hangar a gun bought and undone leaves the credits, the parts and the launched gun as before.
func _case_g7() -> void:
	_switch(true)
	var n := 0
	for id: String in GUN_IDS:
		var h := _human("fighter", true)
		var buy := _cmd("toggle_module", [id])
		var undo := _cmd("undo")
		var clean := h.modules.is_empty() and is_equal_approx(h.credits, PURSE)
		var launched := _cmd("launch")
		var gun := _gun_id(h.ship)
		_expect("g7", buy == "" and undo == "" and clean and launched == "" and gun == STOCK["fighter"], "%s: buy '%s', undo '%s', clean %s, launch '%s', the gun %s" % [id, buy, undo, str(clean), launched, gun])
		_dock()
		n += 1
	Game.variants["hangar_ledger"] = "off"
	_reached("g7", n)


## g8: ledger on: sold before the launch, the full price back; sold after a launch, the flown share.
func _case_g8() -> void:
	_switch(true)
	var n := 0
	for id: String in GUN_IDS:
		var h := _human("fighter", true)
		var buy := _cmd("toggle_module", [id])
		var sell := _cmd("toggle_module", [id])
		_expect("g8", buy == "" and sell == "" and h.modules.is_empty() and is_equal_approx(h.credits, PURSE), "%s sold before the launch: '%s', '%s', %s, %.1f credits" % [id, buy, sell, str(h.modules), h.credits])
		h = _human("fighter", true)
		var again := _cmd("toggle_module", [id])
		var launched := _cmd("launch")
		_dock()
		var before := h.credits
		var flown := _cmd("toggle_module", [id])
		var want := floorf(float(PRICE[id]) * Rules.SELL_BACK)
		_expect("g8", again == "" and launched == "" and flown == "" and h.modules.is_empty() and is_equal_approx(h.credits - before, want), "%s sold after a flight: buy '%s', launch '%s', sell '%s', +%.1f, wanted +%.0f" % [id, again, launched, flown, h.credits - before, want])
		n += 2
	Game.variants["hangar_ledger"] = "off"
	_reached("g8", n)


## g9: a new hull trades the gun in, and a death loses it.
func _case_g9() -> void:
	_switch(true)
	var team := world.human.team
	var p := _record("fighter")
	var buy := p.toggle_module("gun_scatter")
	var held := p.modules.duplicate()
	var before := p.credits
	var err := p.buy_hull("scout", world.teams[team])
	var back := float(Ships.HULLS["fighter"]["price"]) * Rules.HULL_TRADE_IN + 120.0 * Rules.MODULE_TRADE_IN
	var want := before + back - float(Ships.HULLS["scout"]["price"])
	_expect("g9", buy == "" and held == ["gun_scatter"] and err == "" and p.modules.is_empty() and is_equal_approx(p.credits, want), "Fighter with the Scattergun to a Scout: buy '%s', swap '%s', %s, %.1f credits (wanted %.1f)" % [buy, err, str(p.modules), p.credits, want])
	var s := _launch(p)
	_expect("g9", _gun_id(s) == STOCK["scout"], "the Scout after the swap launches with %s" % _gun_id(s))
	_retire(s)
	# The ledger: a gun bought, then a new hull: nothing left to undo.
	var h := _human("fighter", true)
	var bought := _cmd("toggle_module", ["gun_needle"])
	var swap := _cmd("buy_hull", ["scout"])
	var undo := _cmd("undo")
	_expect("g9", bought == "" and swap == "" and undo == "Nothing to undo" and h.modules.is_empty(), "ledger: buy '%s', new hull '%s', undo '%s', %s" % [bought, swap, undo, str(h.modules)])
	Game.variants["hangar_ledger"] = "off"
	# A flying ship with a gun is destroyed: the gun is gone at once, before anything is bought.
	var d := _record("fighter")
	var got := d.toggle_module("gun_scatter")
	var flying := _launch(d)
	var carried := _gun_id(flying)
	if flying != null:
		world.combat.kill(flying, DamageInfo.new())
	_expect("g9", got == "" and carried == WEAPON["gun_scatter"] and d.state == "dead" and d.modules.is_empty(), "a death: buy '%s', flying with %s, state %s, parts after the death %s" % [got, carried, d.state, str(d.modules)])
	d.state = "docked"
	d.buy_hull("scout", world.teams[team])
	var after := _launch(d)
	_expect("g9", _gun_id(after) == STOCK["scout"], "after the death the next launch flies %s" % _gun_id(after))
	_retire(after)
	_reached("g9", 5)


## g10: a launched ship carries the paid gun where the stock gun sat; sold and launched again it is the stock gun. A Lance keeps its
## bolt, and the validity check names the wrong hull.
func _case_g10() -> void:
	_switch(true)
	var n := 0
	for hid: String in ["scout", "fighter"]:
		for id: String in GUN_IDS:
			var p := _record(hid)
			p.modules.append(id)
			var s := _launch(p)
			var ok := s != null and s.mounts.size() == 1
			if ok:
				var m: WeaponMount = s.mounts[0]
				ok = m.weapon_id == WEAPON[id] and m.offset == OFFSET[hid] and m.mount_type == WeaponMount.FIXED and is_zero_approx(m.arc)
			var at := "-"
			if s != null and not s.mounts.is_empty():
				at = str((s.mounts[0] as WeaponMount).offset)
			_expect("g10", ok, "%s with %s launches %d guns, the first %s at %s" % [hid, id, 0 if s == null else s.mounts.size(), _gun_id(s), at])
			_retire(s)
			p.toggle_module(id)
			var back := _launch(p)
			_expect("g10", _gun_id(back) == STOCK[hid], "%s after selling %s launches with %s" % [hid, id, _gun_id(back)])
			_retire(back)
			n += 2
	var lp := _record("lance")
	lp.modules.append("gun_needle")
	var ls := _launch(lp)
	_expect("g10", _gun_id(ls) == "lance_beam", "a Lance holding the Needle launches with %s" % _gun_id(ls))
	_retire(ls)
	var codes: Array = []
	for e: Dictionary in Fit.validate(Fit.build_from_modules("lance", ["gun_needle"]))["errors"]:
		codes.append(String(e["code"]))
	_expect("g10", codes.has("wrong_hull"), "Fit.validate of a Lance with the Needle says %s" % str(codes))
	# On the two hulls that may buy them the validity check says nothing.
	for hid: String in ["scout", "fighter"]:
		for id: String in GUN_IDS:
			var errs: Array = Fit.validate(Fit.build_from_modules(hid, [id]))["errors"]
			_expect("g10", errs.is_empty(), "Fit.validate of %s with %s has errors: %s" % [hid, id, str(errs)])
			n += 1
	_reached("g10", n + 2)


## g11: hold fire for 300 ticks: the volleys, the rounds of each, and each round's own speed, life, damage and energy.
func _case_g11() -> void:
	_switch(true)
	var n := 0
	for id: String in GUN_IDS:
		var w: Dictionary = FIRED[id]
		var s := _ship("scout" if id == "gun_needle" else "fighter", [id])
		var f := _fire(s, 300)
		var volleys: int = f["volleys"]
		_expect("g11", absi(volleys - int(w["volleys"])) <= 1, "%s: %d volleys in 300 ticks, wanted %d" % [id, volleys, w["volleys"]])
		_expect("g11", _all(f["per"], float(w["pellets"]), 0.0), "%s: rounds a volley %s, wanted %d" % [id, str(f["per"]), w["pellets"]])
		_expect("g11", _all(f["spent"], float(w["energy"]), 0.01), "%s: energy a volley %s, wanted %.0f" % [id, str(f["spent"]), w["energy"]])
		_expect("g11", _all(f["dmg"], float(w["dmg"]), 0.01), "%s: damage a round %s, wanted %.0f" % [id, str(f["dmg"]), w["dmg"]])
		_expect("g11", _all(f["speed"], float(w["speed"]), 0.5), "%s: speed a round %s, wanted %.0f" % [id, str(f["speed"]), w["speed"]])
		_expect("g11", _all(f["life"], float(w["life"]), 0.001), "%s: life a round %s, wanted %.2f" % [id, str(f["life"]), w["life"]])
		_fly_out()
		_retire(s)
		n += 6
	_reached("g11", n)


## g12: the rounds leave along the nose; the reach the brain and the hit test use is the paid gun's; a computer brain aims ahead
## with the paid gun's speed.
func _case_g12() -> void:
	_switch(true)
	var n := 0
	var spot := _clear_spot()
	var enemy := 1 - world.human.team
	for id: String in GUN_IDS:
		var w: Dictionary = FIRED[id]
		var hid := "scout" if id == "gun_needle" else "fighter"
		var s := _ship(hid, [id])
		s.global_position = spot
		s.rotation = 0.0
		s.controls.aim_point = spot + Vector2(0.0, 600.0)
		var f := _fire(s, 120)
		var widest := 0.0
		for a: Variant in f["angle"]:
			widest = maxf(widest, absf(float(a)))
		_expect("g12", not (f["angle"] as Array).is_empty() and widest <= float(w["cone"]) + 0.001, "%s: the aim is 90 degrees off and the widest round left %.4f rad from the nose, at most %.2f" % [id, widest, w["cone"]])
		# The Scattergun's spread has a lower bound too (16 or more rounds: chance cannot keep them all this near the nose).
		if id == "gun_scatter":
			_expect("g12", widest > 0.045, "%s: the widest round left only %.4f rad from the nose, wanted more than 0.045" % [id, widest])
			n += 1
		_fly_out()
		var reach := PilotTargeting.main_reach(s)
		_expect("g12", is_equal_approx(reach, float(w["reach"]) * s.range_mult), "%s: main_reach %.1f, wanted %.1f" % [id, reach, float(w["reach"]) * s.range_mult])
		# A still target 600 ahead: one volley, then the rounds fly.
		var tp := _record("scout", false, enemy)
		var target := _launch(tp)
		var fresh := _ship(hid, [id])
		fresh.global_position = spot
		fresh.rotation = 0.0
		target.global_position = spot + Vector2(600.0, 0.0)
		target.velocity = Vector2.ZERO
		var whole := target.total_frac()
		world.registry.rebuild_hashes()
		var shot := _fire(fresh, 1)
		_fly_out()
		var hit := target.total_frac() < whole - 0.0001
		_expect("g12", int(shot["volleys"]) == 1 and hit == (id == "gun_needle"), "%s: a still target 600 ahead: %d volleys fired, hit %s" % [id, shot["volleys"], str(hit)])
		# A computer brain of skill 1 flies this ship at a moving target.
		var brain := world.pilot_ai.values()[0] as PilotAI
		var was_target := brain.target
		var was_skill := brain.skill
		target.global_position = spot + Vector2(400.0, 0.0)
		target.velocity = Vector2(0.0, 200.0)
		brain.target = target
		brain.skill = 1.0
		brain.combat.fight(fresh)
		var want := Util.lead_point(fresh.global_position, fresh.velocity * 0.35, target.global_position, target.velocity, float(w["speed"]))
		_expect("g12", fresh.controls.aim_point.distance_to(want) < 0.5, "%s: the brain aims at %s, the lead with the gun's speed is %s" % [id, str(fresh.controls.aim_point), str(want)])
		brain.target = was_target
		brain.skill = was_skill
		_retire(target)
		_retire(fresh)
		_retire(s)
		n += 4
	_reached("g12", n)


## g13: the hangar: the two cards and the gun line, and nothing of either when the switch is off for this person.
func _case_g13() -> void:
	var team := world.human.team
	Game.variants["parts_wave"] = "on"
	Game.variants["hangar_ledger"] = "off"
	_switch(true)
	var n := 0
	var hg := _tab("fighter", [])
	for id: String in GUN_IDS:
		var c := _card(hg, id)
		_expect("g13", c != null and not c.disabled and c.sub.text.ends_with(COMPUTER_LINE), "the card of %s on an empty Fighter: %s" % [id, _said(c)])
		n += 1
	_expect("g13", _line(hg, "gun") == "Gun slot, size 1: %s" % STOCK_NAME["fighter"], "the gun line before the buy reads '%s'" % _line(hg, "gun"))
	HangarParts.toggle(hg, "gun_needle")
	_expect("g13", world.human.modules.has("gun_needle") and _line(hg, "gun") == "Gun slot, size 1: Needle", "after the buy: parts %s, gun line '%s'" % [str(world.human.modules), _line(hg, "gun")])
	_expect("g13", not _line(hg, "util1").contains("Needle") and not _line(hg, "util2").contains("Needle"), "a utility line names the gun: '%s', '%s'" % [_line(hg, "util1"), _line(hg, "util2")])
	HangarParts.toggle(hg, "gun_needle")
	_expect("g13", world.human.modules.is_empty() and _line(hg, "gun") == "Gun slot, size 1: %s" % STOCK_NAME["fighter"], "after the sale: parts %s, gun line '%s'" % [str(world.human.modules), _line(hg, "gun")])
	n += 4
	for hid: String in ["lance", "bomber_light"]:
		var other := _tab(hid, [])
		for id: String in GUN_IDS:
			var c := _card(other, id)
			_expect("g13", c != null and c.disabled and c.foot.text == HULL_ONLY, "the card of %s on a %s: %s" % [id, hid, _said(c)])
			n += 1
	# Off for the match, or on for the match and off for this person's team: no card, no line.
	_switch(false)
	n += _gun_absent("g13", "switch off")
	_switch(true)
	Game.team_variants[team]["gun_parts"] = "off"
	n += _gun_absent("g13", "on for the match, off for the team")
	_switch(false)
	Game.team_variants[team]["gun_parts"] = "on"
	var on := _tab("fighter", [])
	_expect("g13", _card(on, "gun_needle") != null and _card(on, "gun_scatter") != null and _line(on, "gun") != "", "off for the match, on for the team: cards %s/%s, gun line '%s'" % [_said(_card(on, "gun_needle")), _said(_card(on, "gun_scatter")), _line(on, "gun")])
	n += 1
	Game.team_variants[team].erase("gun_parts")
	_switch(true)
	_reached("g13", n)


## The part of a case (`tag`) for a tab with no gun: no card of either gun and no gun line. Answers the asks made.
func _gun_absent(tag: String, when: String) -> int:
	var hg := _tab("fighter", [])
	_expect(tag, _card(hg, "gun_needle") == null and _card(hg, "gun_scatter") == null and _line(hg, "gun") == "", "%s: cards %s/%s, gun line '%s'" % [when, _said(_card(hg, "gun_needle")), _said(_card(hg, "gun_scatter")), _line(hg, "gun")])
	return 1


## g14: the help page's parts sentence. gun_parts without parts_wave counts no gun, so the one true sentence stays, match-wide
## and for the person's team only; with both on it says two parts.
func _case_g14() -> void:
	var one := " One part is on sale: Point defense, for corvettes and larger."
	var two := " Fit up to %d parts." % Fit.MODULE_SLOTS.size()
	var team := Game.human_team
	Game.variants["parts_wave"] = "off"
	_switch(true)
	_expect("g14", _help_has(one), "gun_parts alone, match-wide: the parts sentence is '%s'" % str(HelpPanel.marks()["parts"]))
	_switch(false)
	Game.team_variants[team]["gun_parts"] = "on"
	_expect("g14", _help_has(one), "gun_parts alone, the person's team only: the parts sentence is '%s'" % str(HelpPanel.marks()["parts"]))
	Game.team_variants[team].erase("gun_parts")
	_switch(true)
	Game.variants["parts_wave"] = "on"
	_expect("g14", _help_has(two), "both on: the parts sentence is '%s'" % str(HelpPanel.marks()["parts"]))
	_reached("g14", 3)


## g16: both paid guns have a kick row: without one the nose gun of a ship carrying it stops kicking and flashing.
func _case_g16() -> void:
	var n := 0
	for id: String in GUN_IDS:
		_expect("g16", GunKick.FIXED.has(WEAPON[id]), "no kick row for %s" % WEAPON[id])
		n += 1
	_reached("g16", n)


## g17: gun_parts counts as on only while parts_wave is on for the same team: without it a person is refused both guns and the
## tab shows none; a team's own parts_wave decides for that team.
func _case_g17() -> void:
	var team := world.human.team
	var n := 0
	Game.variants["hangar_ledger"] = "off"
	_switch(true)
	Game.variants["parts_wave"] = "off"
	for id: String in GUN_IDS:
		var p := _record("fighter")
		var err := p.toggle_module(id)
		_expect("g17", err != "" and p.modules.is_empty() and p.credits == PURSE, "parts_wave off, buying %s: '%s', %s" % [id, err, str(p.modules)])
		n += 1
	n += _gun_absent("g17", "parts_wave off")
	Game.variants["parts_wave"] = "on"
	Game.team_variants[team]["parts_wave"] = "off"
	var q := _record("fighter")
	var off := q.toggle_module("gun_needle")
	_expect("g17", off != "" and q.modules.is_empty(), "parts_wave on for the match, off for the team: '%s', %s" % [off, str(q.modules)])
	Game.variants["parts_wave"] = "off"
	Game.team_variants[team]["parts_wave"] = "on"
	var r := _record("fighter")
	var on := r.toggle_module("gun_needle")
	_expect("g17", on == "" and r.modules == ["gun_needle"], "parts_wave off for the match, on for the team: '%s', %s" % [on, str(r.modules)])
	Game.team_variants[team].erase("parts_wave")
	Game.variants["parts_wave"] = "on"
	_reached("g17", n + 2)


## Hold fire for `ticks` whole ticks of a still ship (Ship.sim_update: its pools or battery fill as in a match) and say how
## many volleys left.
func _hold_fire(s: Ship, ticks: int) -> int:
	var pr := world.projectiles
	var volleys := 0
	s.global_position = _clear_spot()
	s.rotation = 0.0
	s.velocity = Vector2.ZERO
	s.controls.aim_point = s.global_position + Vector2(2000.0, 0.0)
	s.controls.face_point = s.controls.aim_point
	s.controls.fire = true
	world.registry.rebuild_hashes()
	for _t in ticks:
		var before := pr.active.size()
		s.sim_update(DT)
		if pr.active.size() > before:
			volleys += 1
	s.controls.fire = false
	return volleys


## g18: with the energy pools, 10 s of held fire from full pools at the starting priorities is 20 volleys of the Scattergun,
## on a Scout and on a Fighter. The count without the pools is printed beside it.
func _case_g18() -> void:
	_switch(true)
	for hid: String in ["scout", "fighter"]:
		var got := {}
		for on: bool in [true, false]:
			Game.variants["energy_pools"] = "on" if on else "off"
			var s := _ship(hid, ["gun_scatter"])
			got[on] = _hold_fire(s, 600)
			_fly_out()
			_retire(s)
		print("gun_parts_check: REACHED g18 %s: %d volleys with pools, %d without" % [hid, got[true], got[false]])
		_expect("g18", got[true] == 20, "%s with pools: %d volleys in 600 ticks, wanted 20 (without pools %d)" % [hid, got[true], got[false]])
	Game.variants["energy_pools"] = "off"


## g19: every hull with every reactor part (and none) and every gun that pays energy, its own and the paid ones: the guns'
## pool, full, holds at least one shot.
func _case_g19() -> void:
	_switch(true)
	Game.variants["energy_pools"] = "on"
	var reactors: Array = [""]
	for id: String in Parts.ROWS:
		if String(Parts.ROWS[id]["kind"]) == "reactor" and id != "standard_reactor":
			reactors.append(id)
	var asked := 0
	var tightest := INF
	var bad: Array = []
	for hid: String in Ships.HANGAR_LIST:
		var guns: Array = [""]
		for id: String in GUN_IDS:
			if Parts.fit_blocker(id, hid) == "":
				guns.append(id)
		for r: String in reactors:
			for g: String in guns:
				var s := _ship(hid, [r, g].filter(func(x: String) -> bool: return x != ""))
				for m: WeaponMount in s.mounts:
					var cost := float(m.def.get("energy", 0.0))
					if cost <= 0.0:
						continue
					if m.is_beam and not m.is_bolt:
						cost /= 60.0
					asked += 1
					tightest = minf(tightest, s.pools.guns.cap_mp / (cost * 1000.0))
					if s.pools.guns.cap_mp < roundi(cost * 1000.0):
						bad.append("%s %s %s: pool %d, shot %d" % [hid, r, m.weapon_id, s.pools.guns.cap_mp, roundi(cost * 1000.0)])
				_retire(s)
	Game.variants["energy_pools"] = "off"
	print("gun_parts_check: REACHED g19 %d shots asked, %d reactors, the tightest pool holds %.3f shots" % [asked, reactors.size(), tightest])
	_expect("g19", asked > 0 and bad.is_empty(), "a full guns' pool cannot pay one shot: %s" % str(bad))


## g20: the guns' cell of a Fighter with the Scattergun (a 16-point shot) and 10 points in the main pool: "low" while the
## pool holds a point or more but less than a shot, "empty" under a point, no mark from 16 points on.
func _case_g20() -> void:
	_switch(true)
	Game.variants["energy_pools"] = "on"
	var s := _ship("fighter", ["gun_scatter"])
	var seen := {}
	for held: int in [15000, 1000, 999, 0, 16000]:
		s.pools.main.take(s.pools.main.mp)
		s.pools.main.put(10000)
		s.pools.guns.take(s.pools.guns.mp)
		s.pools.guns.put(held)
		seen[held] = PoolPanel.cell_word(s, EnergyPoolRules.GUNS) if PoolPanel.empty_now(s, EnergyPoolRules.GUNS) else "ready"
	_retire(s)
	Game.variants["energy_pools"] = "off"
	print("gun_parts_check: REACHED g20 %s" % str(seen))
	_expect("g20", seen[15000] == "low", "15 of 25 reads '%s', wanted 'low'" % seen[15000])
	_expect("g20", seen[1000] == "low" and seen[999] == "empty" and seen[0] == "empty", "1 point reads '%s', 0.999 '%s', 0 '%s', wanted low, empty, empty" % [seen[1000], seen[999], seen[0]])
	_expect("g20", seen[16000] == "ready", "16 of 25 reads '%s', wanted ready" % seen[16000])


## g21: the cards of the two reactor parts: their own words, and in a world with energy pools "all energy pools".
func _case_g21() -> void:
	_switch(true)
	Game.variants["parts_wave"] = "on"
	var words := {
		"deep_cells": ["+40% energy pool, -15% energy recharge.", "+40% all energy pools, -15% energy recharge."],
		"hot_core": ["+30% energy recharge, -20% energy pool.", "+30% energy recharge, -20% all energy pools."],
	}
	var was := KeyMap.pools
	for pooled: bool in [false, true]:
		KeyMap.pools = pooled
		var hg := _tab("fighter", [])
		for id: String in words:
			var c := _card(hg, id)
			var want: String = words[id][1 if pooled else 0] + COMPUTER_LINE
			_expect("g21", c != null and c.sub.text == want, "%s, pools %s: the card says '%s', wanted '%s'" % [id, pooled, "no card" if c == null else c.sub.text, want])
	KeyMap.pools = was
	_reached("g21", 4)


## One step of g22: the command said nothing and the purse moved by `delta`.
func _step(what: String, said: String, delta: float) -> void:
	var h := world.human
	_expect("g22", said == "" and is_equal_approx(h.credits - _purse, delta), "%s: '%s', the purse moved %.1f, wanted %.1f" % [what, said, h.credits - _purse, delta])
	print("gun_parts_check: REACHED g22 %s: purse %.1f (%+.1f)" % [what, h.credits, h.credits - _purse])
	_purse = h.credits


## g22: the purse with wing_shop, parts_wave, gun_parts, hangar_ledger and energy_pools all on: a gun, a part and a wingman
## bought; undo (the newest part, never the wingman); the part again; launch and dock; all sold; a new hull.
func _case_g22() -> void:
	_switch(true)
	for key: String in ["parts_wave", "wing_shop", "energy_pools"]:
		Game.variants[key] = "on"
	var h := _human("fighter", true)
	_purse = h.credits
	var mast := Parts.price_for("sensor_mast", "fighter")
	var wing := float(Squads.wing_price(h, "fighter"))
	_step("buy the gun", _cmd("toggle_module", ["gun_scatter"]), -float(PRICE["gun_scatter"]))
	_step("buy the part", _cmd("toggle_module", ["sensor_mast"]), -mast)
	_step("buy the wingman", _cmd("buy_wing", ["fighter"]), -wing)
	var undone := _cmd("undo")
	var lead := Squads.lead_record(world, h.team, h.slot)
	var stays := lead != null and Squads.crew_of(world, lead) != null and h.modules == ["gun_scatter"]
	_step("undo takes the part and leaves the wingman", undone if stays else "the wingman or the parts: %s" % str(h.modules), mast)
	_step("the part again", _cmd("toggle_module", ["sensor_mast"]), -mast)
	_step("launch", _cmd("launch"), 0.0)
	var crew: PilotProfile = null if lead == null else Squads.crew_of(world, lead)
	_dock()
	if crew != null and crew.ship != null and is_instance_valid(crew.ship):
		world.try_dock(crew.ship, true)
	_step("dock both", "" if crew != null and crew.state == "docked" else "the wingman is not docked", 0.0)
	_step("sell the gun", _cmd("toggle_module", ["gun_scatter"]), floorf(float(PRICE["gun_scatter"]) * Rules.SELL_BACK))
	_step("sell the part", _cmd("toggle_module", ["sensor_mast"]), floorf(mast * Rules.SELL_BACK))
	_step("sell the wingman", _cmd("sell_wing", [0 if lead == null else lead.slot_index]), floorf(wing * Rules.SELL_BACK))
	_step("a new hull", _cmd("buy_hull", ["scout"]), float(Ships.HULLS["fighter"]["price"]) * Rules.HULL_TRADE_IN - float(Ships.HULLS["scout"]["price"]))
	for key: String in ["wing_shop", "energy_pools", "hangar_ledger"]:
		Game.variants[key] = "off"


## True when the sentence of the help marks is `want` and a help page shows it.
func _help_has(want: String) -> bool:
	if str(HelpPanel.marks()["parts"]) != want:
		return false
	for page: String in HelpPanel.PAGES.keys():
		for e: Array in HelpPanel.page_entries(page):
			if str(e[1]).contains(want):
				return true
	return false
