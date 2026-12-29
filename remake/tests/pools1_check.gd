extends Node
## WHAT THIS IS: the check of the energy pools (rule variant energy_pools "on"): a reactor fills one main pool, and the
## guns, the shields and the engines each have a pool of their own that the main pool feeds; full thrust costs energy
## (build 1B: the a cases are build 1's with build 1B's sizes, the b cases are the price of thrust). With the switch off
## nothing changes. It prints one PASS or FAIL line for each case, a table of how long each hull lasts and
## "pools1_check: N failures (M checks)".
##
## HOW IT WORKS: it builds the normal match, freezes it and launches real ships, switching the variant on for one team
## before a launch and putting it back after. Ships are flown by hand (Ship.sim_update, Ship._weapons, ShipFlight). The
## new classes are reached only by load(), get() and call(), so on a build without them every case fails on its own line.
## The table is a SYNTHETIC demand (steady costs worked out from the guns, not a fight); the "flight" lines beside it are
## twenty seconds of a real ship.
##
## HOW TO RUN IT ("godot" is the Godot console program, started from the folder that holds remake/):
##   godot --headless --path remake --fixed-fps 60 -- --auto --all-ai --no-pilots --no-jungle --no-admiral-ai --test=pools1_check
##
## WHO USES IT: main.gd loads it for --test=pools1_check (it calls setup()).

## Where the new classes live.
const POOLS_PATH := "res://scripts/entities/energy_pools.gd"
## One tick in seconds.
const DT := 1.0 / 60.0
## In the table: no such time (the thing never ran dry in 300 s), and no booster.
const NEVER := -1.0
const NONE := -2.0
## The page's table (version 3 of the sizes): hull -> [cost of steady fire a second, boost alone, boost and fire: boost,
## guns, empty to full: the three systems, all four; then, with full thrust held: seconds until the engines first get
## less than they ask (thrust alone), until a gun first waits (guns and thrust), until the main pool is empty and until
## the engines get less (guns, thrust and a shield refilling from nothing), and empty to full with the key held].
## The last column is the calculation played tick by tick. The page worked that one out as if the thrust were paid in full
## from the first tick (21.2 for the Bomber up to 38.9 for the Battlecruiser); played in the order of a tick, the empty
## engine pool first gets a third of the reactor, pays less than the price for 4 to 8 s, and the eight hulls without a
## booster are full sooner.
const TABLE := {
	"scout": [10.00, 83.0, 10.8, NEVER, 2.6, 6.1, NEVER, NEVER, NEVER, NEVER, 8.3],
	"fighter": [13.00, 17.1, 6.2, NEVER, 3.0, 7.1, NEVER, NEVER, NEVER, NEVER, 9.6],
	"lance": [13.75, 94.6, 9.8, NEVER, 3.0, 6.9, NEVER, NEVER, NEVER, NEVER, 9.4],
	"bomber": [6.00, NONE, NONE, NONE, 4.3, 10.0, NEVER, NEVER, 6.8, 17.6, 19.7],
	"bomber_light": [6.32, 13.6, 9.1, NEVER, 3.6, 8.4, NEVER, NEVER, 8.6, NEVER, 11.5],
	"bomber_heavy": [6.58, NONE, NONE, NONE, 5.0, 11.7, NEVER, NEVER, 7.4, 21.0, 23.0],
	"logistics": [9.00, NONE, NONE, NONE, 5.4, 12.6, NEVER, NEVER, 7.0, 17.3, 24.6],
	"support": [9.00, NONE, NONE, NONE, 4.7, 11.0, NEVER, NEVER, 7.0, 17.1, 21.7],
	"flak": [7.80, NONE, NONE, NONE, 6.3, 14.7, NEVER, NEVER, 9.2, 22.1, 28.9],
	"ion": [5.00, NONE, NONE, NONE, 5.8, 13.5, NEVER, NEVER, 9.7, 32.0, 26.5],
	"destroyer": [22.40, NONE, NONE, NONE, 6.8, 15.8, NEVER, 52.9, 11.9, 24.9, 30.9],
	"battlecruiser": [30.97, NONE, NONE, NONE, 7.9, 18.4, NEVER, 35.7, 14.5, 29.5, 36.1],
}
## What a second of full thrust takes from the engines' pool, in thousandths.
const THRUST := {"scout": 7500, "fighter": 6500, "lance": 8000, "bomber_light": 6000, "bomber": 11000, "bomber_heavy": 11000,
	"logistics": 11000, "support": 15000, "flak": 12500, "ion": 15000, "destroyer": 17500, "battlecruiser": 20000}

## The running match (set by setup()).
var world: World
## How many checks ran, and how many failed.
var checks := 0
var failures := 0
## An open spot the ships stand at.
var _mid := Vector2.ZERO


## main.gd calls this once, right after the World is built: freeze the match and start on the next frame.
func setup(w: World) -> void:
	world = w
	world.set_physics_process(false)
	_mid = Vector2(MapLayout.CX, MapLayout.CY - 1400.0)
	_run.call_deferred()


## Run the cases, print the verdict and quit.
func _run() -> void:
	for _i in 5:
		await get_tree().process_frame
	world.asteroids.alive.fill(0)
	world.asteroids.queries.reset_clear()
	_case_off()
	_case_one_team()
	_case_sizes()
	_case_pipe()
	_case_share()
	_case_second()
	_case_table()
	_case_priority()
	_case_refill_table()
	_case_shield_refill()
	_case_gun_shot()
	_case_runs()
	_case_bolt_and_beam()
	_case_key_boost()
	_case_auto_boost()
	_case_escape_reserve()
	_case_ping()
	_case_refit_sizes()
	_case_no_overload()
	_case_lives()
	_case_two_alike()
	_case_ring_speed()
	_case_old_header()
	_case_routing_count()
	_case_books()
	_case_rows()
	_case_price()
	_case_who_pays()
	_case_floor()
	_case_let_go()
	_case_held_dry()
	_case_share_stands()
	_case_boost_after_short()
	_case_part_prices()
	_case_one_team_flight()
	_case_drawn_path()
	_flight_lines()
	_thrust_lines()
	print("pools1_check: %d failures (%d checks)" % [failures, checks])
	get_tree().quit()


## Count one check: print PASS or FAIL.
func _check(name: String, ok: bool, detail: String = "") -> void:
	checks += 1
	if not ok:
		failures += 1
	print("%s %s %s" % ["PASS" if ok else "FAIL", name, detail])


## On a build without the switch or the pools a case fails here, on its own name; true then.
func _no_switch(name: String) -> bool:
	if Rules.VARIANT_DEFAULTS.has("energy_pools") and ResourceLoader.exists(POOLS_PATH):
		return false
	_check(name, false, "this build has no switch energy_pools")
	return true


## A launched ship of hull `hid` for `team`, with the pools on or off, standing at `at` facing east.
func _launch(hid: String, on: bool, team: int = 1, at: Vector2 = Vector2.INF) -> Ship:
	Game.team_variants[team] = {"energy_pools": "on"} if on else {}
	var p := PilotProfile.new("P%d" % world.profiles.size(), team, 20 + world.profiles.size(), false)
	p.hull_id = hid
	world.profiles.append(p)
	var s := world.launch(p)
	Game.team_variants[team] = {}
	s.controller = null
	_hold(s, _mid if at == Vector2.INF else at)
	world.registry.rebuild_hashes()
	return s


## Put ship `s` back on `at`, facing east and at rest, its aim dead ahead.
func _hold(s: Ship, at: Vector2) -> void:
	s.global_position = at
	s.rotation = 0.0
	s.velocity = Vector2.ZERO
	s.controls.aim_point = at + Vector2(2000.0, 0.0)
	s.controls.face_point = s.controls.aim_point


## Put ship `s` away and make it dead so nothing looks at it again.
func _retire(s: Ship) -> void:
	s.global_position = Vector2(-50000.0, -50000.0)
	s.alive = false
	world.registry.rebuild_hashes()


## A fresh set of pools for hull `hid`, from the hull's own battery and recharge (build 1B also hands over the id).
func _make(hid: String) -> Object:
	var def: Dictionary = Ships.HULLS[hid]
	var script := load(POOLS_PATH) as GDScript
	for m: Dictionary in script.get_script_method_list():
		if m["name"] == "make" and (m["args"] as Array).size() == 3:
			return script.call("make", float(def["energy"]), float(def["energy_regen"]), hid)
	return script.call("make", float(def["energy"]), float(def["energy_regen"]))


## On a build whose pools know no thrust a case fails here, on its own name; true then.
func _no_thrust(name: String) -> bool:
	if _no_switch(name):
		return true
	if _make("fighter").has_method("pay_thrust"):
		return false
	_check(name, false, "this build's pools have no price of thrust")
	return true


## One pool of `p` by its name: "main", "guns", "shields" or "engines".
func _cell(p: Object, which: String) -> Object:
	return p.get(which)


## What pool `which` of `p` holds, in thousandths.
func _mp(p: Object, which: String) -> int:
	return int(_cell(p, which).get("mp"))


## The size of pool `which` of `p`, in thousandths.
func _cap(p: Object, which: String) -> int:
	return int(_cell(p, which).get("cap_mp"))


## Make pool `which` of `p` hold `n` thousandths.
func _set_mp(p: Object, which: String, n: int) -> void:
	var c := _cell(p, which)
	c.call("take", int(c.get("mp")))
	c.call("put", n)


## Empty the named pools of `p`.
func _empty(p: Object, which: Array = ["main", "guns", "shields", "engines"]) -> void:
	for w: String in which:
		_set_mp(p, w, 0)


## The four pools' contents as one list.
func _four(p: Object) -> Array:
	return [_mp(p, "main"), _mp(p, "guns"), _mp(p, "shields"), _mp(p, "engines")]


## Is every pool of `p` full?
func _all_full(p: Object) -> bool:
	for w: String in ["main", "guns", "shields", "engines"]:
		if _mp(p, w) != _cap(p, w):
			return false
	return true


## Everything that has left the four pools, in thousandths.
func _spent(p: Object) -> int:
	var n := 0
	for w: String in ["main", "guns", "shields", "engines"]:
		n += int(_cell(p, w).get("out_mp"))
	return n


func _case_off() -> void:
	var name := "a1 off: a Fighter has no pools and every system takes its battery"
	if _no_switch(name):
		return
	var s := _launch("fighter", false)
	var ok: bool = s.get("pools") == null and s.has_method("gun_energy")
	ok = ok and s.call("gun_energy") == s.energy and s.call("engine_energy") == s.energy and s.call("main_energy") == s.energy
	_check(name, ok, str(s.get("pools")))
	_retire(s)


func _case_one_team() -> void:
	var name := "a2 one team on: that team's Fighter has pools, the other team's none"
	if _no_switch(name):
		return
	Game.team_variants[1] = {"energy_pools": "on"}
	var got: Array = []
	for team in 2:
		var p := PilotProfile.new("Q%d" % world.profiles.size(), team, 20 + world.profiles.size(), false)
		p.hull_id = "fighter"
		world.profiles.append(p)
		var s := world.launch(p)
		got.append(s.get("pools") != null)
		_retire(s)
	Game.team_variants[1] = {}
	_check(name, got == [false, true], str(got))


func _case_sizes() -> void:
	var name := "a3 all twelve hulls: main pool the size of the battery, each system pool a quarter, full, priorities 0"
	if _no_switch(name):
		return
	var bad: Array = []
	for hid: String in Ships.HULLS:
		var b := float(Ships.HULLS[hid]["energy"])
		var s := _launch(hid, true)
		for p: Object in [_make(hid), s.get("pools")]:
			var ok := p != null
			if ok:
				ok = _cap(p, "main") == roundi(b * 1000.0) and _all_full(p) and Array(p.get("prio")) == [0, 0, 0]
				for w: String in ["guns", "shields", "engines"]:
					ok = ok and _cap(p, w) == roundi(b * 250.0)
			if not ok and not bad.has(hid):
				bad.append(hid)
		_retire(s)
	_check(name, bad.is_empty() and Ships.HULLS.size() == 12, "wrong: %s of %d" % [bad, Ships.HULLS.size()])


func _case_pipe() -> void:
	var name := "a4 an emptied gun pool takes 541 in a tick, 866 at priority 3"
	if _no_switch(name):
		return
	var got: Array = []
	for level in [0, 3]:
		var p := _make("fighter")
		p.call("set_priority", 0, level)
		_empty(p, ["guns"])
		p.call("tick", false, false)
		got.append(_mp(p, "guns"))
	_check(name, got == [541, 866], str(got))


func _case_share() -> void:
	var name := "a5 all empty at priorities 0, 1, 3: the reactor's tick is shared 1 : 2 : 4"
	if not _no_switch(name):
		var p := _make("fighter")
		p.call("set_priority", 1, 1)
		p.call("set_priority", 2, 3)
		_empty(p)
		p.call("tick", false, false)
		_check(name, _four(p) == [2, 61, 123, 247], str(_four(p)))
	name = "a6 guns full, the two others empty: each takes half, the main pool keeps the odd one"
	if not _no_switch(name):
		var p := _make("fighter")
		_empty(p, ["main", "shields", "engines"])
		p.call("tick", false, false)
		_check(name, _four(p) == [1, 25000, 216, 216], str(_four(p)))


func _case_second() -> void:
	var name := "a7 sixty ticks give exactly one second of the reactor"
	if _no_switch(name):
		return
	var p := _make("fighter")
	_empty(p)
	for _i in 60:
		p.call("tick", false, false)
	var sum := 0
	for n: int in _four(p):
		sum += n
	_check(name, sum == 26000, str(sum))


## The steady fire a ship of `s`'s guns costs a second: a ship with battery guns counts those of both sides only.
func _cost(s: Ship) -> float:
	var battery := false
	for m: WeaponMount in s.mounts:
		battery = battery or m.battery
	var total := 0.0
	for m: WeaponMount in s.mounts:
		var e := float(m.def.get("energy", 0.0))
		if e <= 0.0 or (battery and not m.battery):
			continue
		if m.def.has("windup"):
			total += e / (float(m.def["windup"]) + float(m.def["reload"]))
		elif m.is_bolt:
			total += e / (float(m.def["delay"]) + float(m.def["recharge"]))
		elif m.is_beam:
			var on := float(m.def.get("on", 0.0))
			total += e if on <= 0.0 else e * on / (on + float(m.def.get("off", 0.0)))
		else:
			total += float(m.def.get("rate", 0.0)) * e
	return total


## The steady fire cost of hull `hid`, from a launched ship's own guns.
func _cost_of(hid: String) -> float:
	var s := _launch(hid, true)
	var c := _cost(s)
	_retire(s)
	return c


## Drive fresh pools of `hid` for 300 s from full: each tick the pools' own step, then the boost (boost_drain a second
## from the engines, asked for on and on), then the guns (`gun_cost` a second). Returns the seconds at which the boost
## and the guns first could not pay and the main pool first stood empty (NEVER if none did).
func _drive(hid: String, boost: bool, gun_cost: float, prio_engines: int = 0, prio_guns: int = 0, refilling: bool = false) -> Dictionary:
	var p := _make(hid)
	p.call("set_priority", 0, prio_guns)
	p.call("set_priority", 2, prio_engines)
	var drain := float(Handling.row(hid)["boost_drain"]) / 60.0
	var per := roundi(gun_cost * 1000.0)
	var rest := 0
	var out := {"boost": NEVER, "guns": NEVER, "main": NEVER}
	for n in range(1, 18001):
		p.call("tick", refilling, true)
		if boost and not bool(_cell(p, "engines").call("spend", drain)) and out["boost"] == NEVER:
			out["boost"] = (n - 1) / 60.0
		rest += per
		@warning_ignore("integer_division")
		var due: int = rest / 60
		rest -= due * 60
		if due > 0 and not bool(_cell(p, "guns").call("spend", due / 1000.0)) and out["guns"] == NEVER:
			out["guns"] = (n - 1) / 60.0
		if out["main"] == NEVER and _mp(p, "main") == 0:
			out["main"] = (n - 1) / 60.0
	return out


## The seconds from empty until the three system pools, and until all four, are within 0.05 points of full.
func _fill_times(hid: String) -> Array:
	var p := _make(hid)
	_empty(p)
	var systems := NEVER
	for n in range(1, 18001):
		p.call("tick", false, true)
		var near := func(w: String) -> bool: return _mp(p, w) >= _cap(p, w) - 50
		if systems == NEVER and near.call("guns") and near.call("shields") and near.call("engines"):
			systems = n / 60.0
		if systems != NEVER and near.call("main"):
			return [systems, n / 60.0]
	return [systems, NEVER]


## The guns of hull `hid` that a battery pays for, from a launched ship's own mounts (those of both sides only, where
## a ship has them), each as [kind, energy, seconds, seconds]: "shot" (a period), "beam" (on, off; on 0 = always on),
## "run" (hold, reload).
func _guns_of(hid: String) -> Array:
	var s := _launch(hid, true)
	var battery := false
	for m: WeaponMount in s.mounts:
		battery = battery or m.battery
	var out: Array = []
	for m: WeaponMount in s.mounts:
		var e := float(m.def.get("energy", 0.0))
		if e <= 0.0 or (battery and not m.battery):
			continue
		if m.def.has("windup"):
			out.append(["run", e, float(m.def["windup"]), float(m.def["reload"])])
		elif m.is_bolt:
			out.append(["shot", e, float(m.def["delay"]) + float(m.def["recharge"]), 0.0])
		elif m.is_beam:
			out.append(["beam", e, float(m.def.get("on", 0.0)), float(m.def.get("off", 0.0))])
		else:
			out.append(["shot", e, 1.0 / float(m.def["rate"]), 0.0])
	_retire(s)
	return out


## One tick of every gun of `guns` held on its trigger, each paying its real shots from the guns' pool of `p`. `state`
## holds [wait, hold] for each. False when one could not pay.
func _shoot(p: Object, guns: Array, state: Array) -> bool:
	var ok := true
	var cell := _cell(p, "guns")
	for i in guns.size():
		var g: Array = guns[i]
		var st: Array = state[i]
		if g[0] == "beam":
			var on := float(g[2]) * 60.0 if float(g[2]) > 0.0 else 1.0e9
			if float(st[0]) < on:
				ok = bool(cell.call("spend", roundi(float(g[1]) * 1000.0 / 60.0) / 1000.0)) and ok
			st[0] = float(st[0]) + 1.0
			if float(st[0]) >= on + float(g[3]) * 60.0 - 0.001:
				st[0] = 0.0
		elif g[0] == "run":
			if int(st[1]) > 0:
				st[1] = int(st[1]) - 1
				if int(st[1]) == 0:
					cell.call("spend", float(g[1]))
					st[0] = float(g[3]) * 60.0
			elif float(st[0]) > 0.0:
				st[0] = float(st[0]) - 1.0
			elif _mp(p, "guns") >= roundi(float(g[1]) * 1000.0):
				st[1] = roundi(float(g[2]) * 60.0)
			else:
				ok = false
		elif float(st[0]) >= 1.0:
			st[0] = float(st[0]) - 1.0
		elif bool(cell.call("spend", float(g[1]))):
			st[0] = float(st[0]) + float(g[2]) * 60.0 - 1.0
		else:
			ok = false
	return ok


## Drive fresh pools of `hid` for 300 s from full, in the game's order: the pools' own step, then the boost (asked for
## until it first cannot pay) or else full thrust, then the `guns`. With `refill` the hull's shield refills from nothing
## at its own rate, as far as it is paid for. Returns the seconds at which the boost, a gun, the engines' thrust first
## fell short and the main pool first stood empty (NEVER if none did).
func _drive2(hid: String, guns: Array, boost: bool, push: bool, refill: bool) -> Dictionary:
	var p := _make(hid)
	var def: Dictionary = Ships.HULLS[hid]
	var state: Array = []
	for _g in guns:
		state.append([0.0, 0])
	var drain := float(Handling.row(hid)["boost_drain"]) / 60.0
	@warning_ignore("integer_division")
	var tick_made: int = roundi(float(def["energy_regen"]) * 1000.0) / 60
	var shield := 0.0
	var out := {"boost": NEVER, "guns": NEVER, "main": NEVER, "push": NEVER}
	for n in range(1, 18001):
		var filling := refill and shield < float(def["shield"])
		var share := float(p.call("tick", filling, true))
		if filling:
			shield = minf(float(def["shield"]), shield + float(def["shield_regen"]) * share / 60.0)
		var t := (n - 1) / 60.0
		if boost and out["boost"] == NEVER:
			if not bool(_cell(p, "engines").call("spend", drain)):
				out["boost"] = t
		elif push:
			if int(p.call("pay_thrust", 1.0)) < 980 and out["push"] == NEVER:
				out["push"] = t
		if not _shoot(p, guns, state) and out["guns"] == NEVER:
			out["guns"] = t
		if out["main"] == NEVER and _mp(p, "main") <= tick_made:
			out["main"] = t
	return out


## The seconds from empty until the main pool is full with full thrust held all the way (the system pools fill first).
func _key_fill(hid: String) -> float:
	var p := _make(hid)
	_empty(p)
	for n in range(1, 18001):
		p.call("tick", false, true)
		p.call("pay_thrust", 1.0)
		if _mp(p, "main") >= _cap(p, "main") - 50:
			return n / 60.0
	return NEVER


## A time of the table as text.
func _secs(v: float) -> String:
	return "-" if v == NONE else ("never" if v == NEVER else "%.1f" % v)


func _case_table() -> void:
	var name := "a8 the table"
	if _no_thrust(name):
		return
	print("pools1 table (SYNTHETIC demand, real shots, stock hulls, priorities 0): hull | cost of fire a second | boost alone | boost and fire (boost, guns) | empty to full (systems, all) | thrust alone: engines short | guns and thrust: guns wait | and a refilling shield: main empty, engines short | empty to full, W held")
	for hid: String in Ships.HULLS:
		var cost := _cost_of(hid)
		var guns := _guns_of(hid)
		var booster := bool(Handling.row(hid)["has_boost"])
		var alone := float(_drive2(hid, [], true, false, false)["boost"]) if booster else NONE
		var both := _drive2(hid, guns, true, false, false) if booster else {"boost": NONE, "guns": NONE}
		var fills := _fill_times(hid)
		var hard := _drive2(hid, guns, false, true, true)
		var got: Array = [cost, alone, both["boost"], both["guns"], fills[0], fills[1],
			_drive2(hid, [], false, true, false)["push"], _drive2(hid, guns, false, true, false)["guns"], hard["main"], hard["push"], _key_fill(hid)]
		var t: Array = got.map(func(v: Variant) -> String: return _secs(float(v)))
		print("pools1 table: %s | %.2f | %s | %s, %s | %s, %s | %s | %s | %s, %s | %s" % [hid, cost, t[1], t[2], t[3], t[4], t[5], t[6], t[7], t[8], t[9], t[10]])
		var want: Array = TABLE[hid]
		var off: Array = []
		if absf(cost - float(want[0])) > 0.05:
			off.append(0)
		# Half a second or 3 percent, the larger.
		for i in range(1, want.size()):
			var w := float(want[i])
			if not (float(got[i]) == w if w < 0.0 else absf(float(got[i]) - w) <= maxf(0.5, 0.03 * w)):
				off.append(i)
		_check("a8 %s matches the page" % hid, off.is_empty(), "columns off %s: got %s, page %s" % [off, t, str(want)])
		var dry: float = _drive2(hid, guns, false, false, false)["guns"]
		_check("a8 %s: fire alone never runs the guns dry" % hid, dry == NEVER, _secs(dry))


func _case_priority() -> void:
	var name := "a9 a Fighter that boosts and fires: engines at 3 give boost 7.0 and guns 8.0; guns at 3 give boost 6.2 and guns never"
	if _no_switch(name):
		return
	var cost := _cost_of("fighter")
	var e := _drive("fighter", true, cost, 3, 0)
	var g := _drive("fighter", true, cost, 0, 3)
	var ok := absf(float(e["boost"]) - 6.95) <= 0.2 and absf(float(e["guns"]) - 8.0) <= 0.2
	ok = ok and absf(float(g["boost"]) - 6.15) <= 0.2 and float(g["guns"]) == NEVER
	_check(name, ok, "engines at 3: %s, %s; guns at 3: %s, %s" % [_secs(e["boost"]), _secs(e["guns"]), _secs(g["boost"]), _secs(g["guns"])])


func _case_refill_table() -> void:
	var name := "a10 a Battlecruiser that fires while its shield refills from nothing, without thrust: neither its main pool nor its guns run dry"
	if _no_thrust(name):
		return
	var r := _drive2("battlecruiser", _guns_of("battlecruiser"), false, false, true)
	_check(name, float(r["main"]) == NEVER and float(r["guns"]) == NEVER, "main %s, guns %s" % [_secs(r["main"]), _secs(r["guns"])])


## Set every zone of ship `s`'s shield `gap` points under its cap, long past the wait after a hit.
func _hurt_shield(s: Ship, zones: Array, gap: float) -> void:
	for z in 4:
		s.shields.values[z] = s.shields.cap(z) - (gap if zones.has(z) else 0.0)
	s.shields.since_hit = 100.0


## Sixty ticks of ship `s` at its spot, or `n`; with `starved` the main, guns' and engines' pools are emptied before each
## (with their priorities at 3 the shields' share of the reactor is then one ninth). Returns [shield points gained,
## thousandths taken from the shields' pool].
func _shield_ticks(s: Ship, starved: bool, n: int) -> Array:
	var p: Object = s.get("pools")
	var before := s.shields.total()
	var taken := 0
	for _i in n:
		if starved:
			_empty(p)
		var out0 := int(_cell(p, "shields").get("out_mp"))
		_hold(s, _mid)
		s.sim_update(DT)
		taken += int(_cell(p, "shields").get("out_mp")) - out0
	return [s.shields.total() - before, taken]


func _case_shield_refill() -> void:
	var name := "a11 a hurt Fighter shield: 18 a second and 7.8 paid with full pools"
	if _no_switch(name):
		return
	var s := _launch("fighter", true)
	var p: Object = s.get("pools")
	var all := [0, 1, 2, 3]
	_hurt_shield(s, all, 8.0)
	var full := _shield_ticks(s, false, 60)
	_check(name, absf(float(full[0]) - 18.0) <= 0.5 and absi(int(full[1]) - 7800) <= 100, "gain %.2f, paid %d" % [full[0], full[1]])
	name = "a11 starved (one ninth of the reactor reaches the shields' pool) it gains only what that pays for"
	p.call("set_priority", 0, 3)
	p.call("set_priority", 2, 3)
	s.recompute_stats()
	_hurt_shield(s, all, 8.0)
	var lean := _shield_ticks(s, true, 60)
	_check(name, float(lean[0]) > 3.0 and float(lean[0]) < 6.0 and absi(int(lean[1]) - 2880) <= 120, "gain %.2f, paid %d" % [lean[0], lean[1]])
	p.call("set_priority", 0, 0)
	p.call("set_priority", 2, 0)
	# What is refilled is paid for, however small the gap; with nothing to fill only the upkeep is taken.
	for gap: float in [0.0, 0.1, s.shields.cap(0) * 0.5]:
		s.recompute_stats()
		p.call("fill")
		_hurt_shield(s, [0], gap)
		if gap <= 0.0:
			# The zones are 32-bit: a filled shield may be a millionth short until one refill has found that out.
			_shield_ticks(s, false, 1)
		var one := _shield_ticks(s, false, 1)
		var ok: bool = float(one[0]) > 0.01 and int(one[1]) >= 100 if gap > 0.0 else absf(float(one[0])) < 0.001 and int(one[1]) <= 23
		_check("a11 a gap of %.1f: refilled and paid together, or neither" % gap, ok, "refilled %.4f, taken %d" % [one[0], one[1]])
	_retire(s)


func _case_gun_shot() -> void:
	var name := "a12 a Fighter with 1.999 in its guns fires nothing; with 2.000 one round, and only the guns pay"
	if _no_switch(name):
		return
	var s := _launch("fighter", true)
	var p: Object = s.get("pools")
	var m: WeaponMount = s.mounts[0]
	s.controls.fire = true
	_set_mp(p, "guns", 1999)
	var shots := world.projectiles.count()
	m.cd = 0.0
	s._weapons(DT)
	var none := world.projectiles.count() == shots and _mp(p, "guns") == 1999
	_set_mp(p, "guns", 2000)
	m.cd = 0.0
	s._weapons(DT)
	var one := world.projectiles.count() > shots and _mp(p, "guns") == 0
	var others := _mp(p, "engines") == _cap(p, "engines") and _mp(p, "main") == _cap(p, "main")
	_check(name, none and one and others, "none %s, one %s, guns %d, others untouched %s" % [none, one, _mp(p, "guns"), others])
	_retire(s)


func _case_runs() -> void:
	var name := "a13 the three Bombers: no hold one thousandth under a run's cost; at it the hold starts and the launch takes 15, 12, 25"
	if _no_switch(name):
		return
	var want := {"bomber": 15000, "bomber_light": 12000, "bomber_heavy": 25000}
	var bad: Array = []
	for hid: String in want:
		var s := _launch(hid, true)
		var p: Object = s.get("pools")
		var run: RunGun = s.run_mount.run
		s.controls.fire = true
		_set_mp(p, "guns", int(want[hid]) - 1)
		s._requests()
		var held := run.on
		_set_mp(p, "guns", int(want[hid]))
		s._requests()
		var started := run.on
		_set_mp(p, "guns", _cap(p, "guns"))
		run.wind = run.wind_ticks
		s.controls.fire = false
		s._requests()
		s._weapons(DT)
		var took := _cap(p, "guns") - _mp(p, "guns")
		if held or not started or took != int(want[hid]):
			bad.append("%s: held early %s, started %s, took %d" % [hid, held, started, took])
		_retire(s)
	_check(name, bad.is_empty(), str(bad))


func _case_bolt_and_beam() -> void:
	var name := "a14 a Lance bolt takes 22.000 from the guns, a tick of the Ion cannon 0.250"
	if _no_switch(name):
		return
	var s := _launch("lance", true)
	var p: Object = s.get("pools")
	s.controls.fire = true
	for _i in 10:
		s._weapons(DT)
	var bolt := _cap(p, "guns") - _mp(p, "guns")
	_retire(s)
	s = _launch("ion", true)
	p = s.get("pools")
	s.controls.fire = true
	s._weapons(DT)
	var beam := _cap(p, "guns") - _mp(p, "guns")
	_retire(s)
	_check(name, bolt == 22000 and beam == 250, "bolt %d, beam %d" % [bolt, beam])


func _case_key_boost() -> void:
	var name := "a15 the boost key: a tick of boost takes 533 from the engines (500 on the Scout) and no price of thrust, nothing from the guns; with 2.0 left no boost, only the thrust; a Bomber pays its thrust (183)"
	if _no_thrust(name):
		return
	var want := {"fighter": 533, "lance": 533, "bomber_light": 533, "scout": 500, "bomber": 183}
	var bad: Array = []
	for hid: String in want:
		var s := _launch(hid, true)
		var p: Object = s.get("pools")
		s.controls.boost = true
		s.controls.forward = 1.0
		ShipFlight.fly(s, DT)
		var took := _cap(p, "engines") - _mp(p, "engines")
		var guns_ok := _mp(p, "guns") == _cap(p, "guns")
		var low_ok := true
		if hid != "bomber":
			_set_mp(p, "engines", 2000)
			ShipFlight.fly(s, DT)
			low_ok = not s.boosting and _mp(p, "engines") < 2000 and _mp(p, "engines") >= 1800
		if took != int(want[hid]) or not guns_ok or not low_ok:
			bad.append("%s took %d, guns untouched %s, at 2.0 stays %s" % [hid, took, guns_ok, low_ok])
		_retire(s)
	_check(name, bad.is_empty(), str(bad))
	# The whole tick: the pools' own step runs first, so what the boost takes is short at the end of the tick.
	var f := _launch("fighter", true)
	var fp: Object = f.get("pools")
	f.controls.boost = true
	f.controls.forward = 1.0
	var start := 0
	for n: int in _four(fp):
		start += n
	var books := true
	var engines: Array = []
	for _i in 2:
		_hold(f, _mid)
		f.sim_update(DT)
		var stored := 0
		for n: int in _four(fp):
			stored += n
		books = books and int(fp.get("made_mp")) == _spent(fp) + (stored - start) + int(fp.get("overflow_mp"))
		engines.append(_cap(fp, "engines") - _mp(fp, "engines"))
	_check("a15 two whole ticks of boost: the engines end each 533 short and the books balance", engines == [533, 533] and books, "short %s, books %s, main %d" % [engines, books, _mp(fp, "main")])
	_retire(f)


## Ask whether ship `s`, on a long straight run, boosts by itself this tick.
func _auto(s: Ship) -> bool:
	s.straight_t = 10.0
	s.boost_rot = s.rotation
	s.velocity = Vector2.from_angle(s.rotation) * s.f_max
	s.flown_by_computer = false
	s.controls.boost = false
	s.controls.forward = 1.0
	return ShipFlight.boost_asked(s, s.controls, DT)


## The engines' charge a 2.0 s boost by the key needs while the main pool feeds, in points: the 2 points a boosting tick
## asks for, and 2 s of what the boost takes above what the pipe brings (priority 0: 1.25 of the reactor).
func _escape_reserve(s: Ship, p: Object) -> float:
	return 2.0 + 2.0 * maxf(0.0, s.f_boost_drain - int(p.get("reactor_ms")) * 1.25 / 1000.0)


## A Fighter with Deep cells, whose pipe brings less than its boost takes.
func _deep_fighter() -> Ship:
	var s := _launch("fighter", true)
	s.modules.append("deep_cells")
	s.recompute_stats()
	return s


## a16b and a16c: the reserve's two edges for the boost that starts by itself and for a computer's, and 30 s of a straight
## run followed by the escape.
func _case_escape_reserve() -> void:
	var edges := "a16b Deep cells: the boost by itself, and a computer's, start above the engines' escape reserve and not under it"
	var run := "a16c Deep cells, 30 s straight: the boost by itself runs, never goes under the reserve, and a 2.0 s boost by the key follows where it stops"
	if _no_thrust(edges):
		_no_thrust(run)
		return
	var s := _deep_fighter()
	var p: Object = s.get("pools")
	var reserve := _escape_reserve(s, p)
	var got: Array = []
	var bot: Array = []
	for v: float in [reserve + 0.6, reserve + 0.4]:
		_set_mp(p, "main", _cap(p, "main"))
		_set_mp(p, "engines", roundi(v * 1000.0))
		got.append(_auto(s))
		bot.append(PilotFlight.boost_room(s, 5000.0, false))
	_check(edges, got == [true, false] and bot == [true, false], "reserve %.2f of %.1f: by itself %s, a computer's %s" % [reserve, _cap(p, "engines") / 1000.0, got, bot])
	_retire(s)
	s = _deep_fighter()
	p = s.get("pools")
	_hold(s, _mid)
	s.velocity = Vector2(s.f_max, 0.0)
	s.flown_by_computer = false
	s.controls.forward = 1.0
	s.controls.boost = false
	var ran := 0
	var low := INF
	var stopped := -1.0
	var held := 0
	for _t in 1800:
		_straight_tick(s)
		if s.boosting:
			ran += 1
			low = minf(low, _mp(p, "engines") / 1000.0)
		elif ran > 0 and stopped < 0.0:
			stopped = _mp(p, "engines") / 1000.0
			s.controls.boost = true
			for _k in 120:
				_straight_tick(s)
				held += 1 if s.boosting else 0
			s.controls.boost = false
	_check(run, ran > 0 and low >= reserve - 0.001 and held == 120, "boosted %d ticks by itself, lowest %.2f, reserve %.2f, stopped at %.2f, then %d of 120 ticks by the key" % [ran, low, reserve, stopped, held])
	_retire(s)


## One whole tick of ship `s` on a straight run: it stays where it is and keeps its speed.
func _straight_tick(s: Ship) -> void:
	s.global_position = _mid
	s.rotation = 0.0
	s.controls.aim_point = _mid + Vector2(2000.0, 0.0)
	s.controls.face_point = s.controls.aim_point
	s.sim_update(DT)


func _case_auto_boost() -> void:
	var name := "a16 the boost that starts by itself runs only while the MAIN pool is above 35% (a stock Fighter's pipe brings more than its boost takes, so it keeps no engines' reserve); the key boosts down to the end"
	if not _no_thrust(name):
		var s := _launch("fighter", true)
		var p: Object = s.get("pools")
		var got: Array = []
		_set_mp(p, "engines", 6000)
		for n: int in [100000, 35001, 35000]:
			_set_mp(p, "main", n)
			got.append(_auto(s))
		_set_mp(p, "main", 0)
		_hold(s, _mid)
		s.controls.boost = true
		s.controls.forward = 1.0
		ShipFlight.fly(s, DT)
		_check(name, got == [true, true, false] and s.boosting, "by itself %s, by the key on an empty main pool %s" % [got, s.boosting])
		_retire(s)
	name = "a16 off, it still stops at 35% of the battery"
	if not _no_switch(name):
		var s := _launch("fighter", false)
		var got: Array = []
		for v: float in [35.6, 35.4]:
			s.energy.value = v
			got.append(_auto(s))
		_check(name, got == [true, false], str(got))
		_retire(s)


func _case_ping() -> void:
	var name := "a17 a Scout's Ping takes 35 from the main pool alone; with 34.9 there it is not ready"
	if _no_switch(name):
		return
	var s := _launch("scout", true)
	var p: Object = s.get("pools")
	s.special_cd = 0.0
	s.controls.special = true
	s._requests()
	var took := _cap(p, "main") - _mp(p, "main")
	var cells := _mp(p, "guns") == _cap(p, "guns") and _mp(p, "shields") == _cap(p, "shields") and _mp(p, "engines") == _cap(p, "engines")
	p.call("fill")
	s.special_cd = 0.0
	_set_mp(p, "main", 35000)
	var at := s.special_ready()
	_set_mp(p, "main", 34900)
	var under := s.special_ready()
	_check(name, took == 35000 and cells and at and not under, "took %d, cells untouched %s, ready at 35 %s, at 34.9 %s" % [took, cells, at, under])
	_retire(s)


func _case_refit_sizes() -> void:
	var name := "a18 a Capacitor fitted to half-full pools: main 140 and 35 each, still half, reactor 31.2"
	if _no_switch(name):
		return
	var s := _launch("fighter", true)
	var p: Object = s.get("pools")
	for w: String in ["main", "guns", "shields", "engines"]:
		@warning_ignore("integer_division")
		_set_mp(p, w, _cap(p, w) / 2)
	s.modules.append("capacitor")
	s.recompute_stats()
	var ok := _cap(p, "main") == 140000 and int(p.get("reactor_ms")) == 31200
	for w: String in ["main", "guns", "shields", "engines"]:
		ok = ok and (w == "main" or _cap(p, w) == 35000) and absi(_mp(p, w) * 2 - _cap(p, w)) <= 2
	_check(name, ok, "caps %d %d, reactor %d, %s" % [_cap(p, "main"), _cap(p, "guns"), int(p.get("reactor_ms")), _four(p)])
	_retire(s)


## Hit zone 0 of ship `s`'s shield with `raw` points, gate charge ready.
func _hit(s: Ship, raw: float) -> void:
	s.shields.gate_ready = true
	s.shields.absorb(0, raw, 0.0, true)


func _case_no_overload() -> void:
	var name := "a19 with pools a 334 hit takes the shields off and starts no overload, a setting request changes nothing; an EMP stops boost, not the reactor"
	if _no_switch(name):
		return
	var off := _launch("fighter", false)
	_hit(off, 334.0)
	_hold(off, _mid)
	off.sim_update(DT)
	_check("a19 control: the same hit overloads a battery Fighter", off.overload_left > 0.0, "lockout %.2f, hard %.1f" % [off.overload_left, off.energy.hard])
	_retire(off)
	var s := _launch("fighter", true)
	var p: Object = s.get("pools")
	_hit(s, 334.0)
	s.controls.energy_request = Rules.ENERGY_WEAPONS
	var clean := true
	for _i in 60:
		_hold(s, _mid)
		s.sim_update(DT)
		clean = clean and s.overload_left <= 0.0 and not s.venting and not s.systems_off() and s.shields.dark and s.energy.hard <= 0.0
	clean = clean and s.energy.mode == Rules.ENERGY_BALANCED and s.energy_cd <= 0.0
	s.emp_t = 3.0
	s.recompute_stats()
	var no_boost := not s.can_boost
	_empty(p, ["guns"])
	for _i in 30:
		_hold(s, _mid)
		s.sim_update(DT)
	_check(name, clean and no_boost and _mp(p, "guns") > 0, "clean %s, no boost %s, guns %d" % [clean, no_boost, _mp(p, "guns")])
	_retire(s)


## Half empty every pool of ship `s`; returns what they hold.
func _halve(s: Ship) -> Array:
	var p: Object = s.get("pools")
	for w: String in ["main", "guns", "shields", "engines"]:
		@warning_ignore("integer_division")
		_set_mp(p, w, _cap(p, w) / 2)
	p.call("set_priority", 0, 2)
	return _four(p)


func _case_lives() -> void:
	var name := "a20 a launch gives full pools, after a death and after docking too; research and a repair kit fill nothing"
	if _no_switch(name):
		return
	var s := _launch("fighter", true)
	var half := _halve(s)
	s.recompute_stats()
	var research := _four(s.get("pools")) == half
	s.use_repair_kit()
	s.recompute_stats()
	var kit := _four(s.get("pools")) == half
	var p := s.profile
	var first: Object = s.get("pools")
	var info := DamageInfo.new()
	info.amount = 1.0e6
	info.kind = Rules.W_TORP
	info.from_pos = s.global_position
	info.pierce = 1.0
	Game.team_variants[1] = {"energy_pools": "on"}
	world.combat.kill(s, info)
	var died := not s.alive
	p.state = "docked"
	p.hull_id = "fighter"
	var after := world.launch(p)
	var fresh: bool = after != null and after.get("pools") != null and after.get("pools") != first
	fresh = fresh and _all_full(after.get("pools")) and Array((after.get("pools") as Object).get("prio")) == [0, 0, 0]
	var docked := false
	if after != null:
		_halve(after)
		if world.try_dock(after, true):
			var again := world.launch(p)
			docked = again != null and again.get("pools") != null and _all_full(again.get("pools"))
			if again != null:
				_retire(again)
	Game.team_variants[1] = {}
	_check(name, research and kit and died and fresh and docked, "research %s, kit %s, died %s, fresh %s, docked %s" % [research, kit, died, fresh, docked])


func _case_two_alike() -> void:
	var name := "a20 two Fighters given the same 1,200 ticks of boost, fire and hits hold the same, checked every 60 ticks"
	if _no_switch(name):
		return
	var a := _launch("fighter", true, 1, _mid)
	var b := _launch("fighter", true, 1, _mid + Vector2(0.0, 600.0))
	var differ: Array = []
	var seen := {}
	for t in 1200:
		for i in 2:
			var s: Ship = [a, b][i]
			_hold(s, _mid + Vector2(0.0, 600.0 * i))
			s.controls.fire = t % 300 < 200
			s.controls.boost = t % 500 < 250
			s.controls.forward = 1.0
			if t % 200 == 0:
				_hit(s, 20.0)
			s.sim_update(DT)
		if t % 60 == 59:
			if _four(a.get("pools")) != _four(b.get("pools")):
				differ.append(t + 1)
			seen[str(_four(a.get("pools")))] = true
	_check(name, differ.is_empty() and seen.size() > 1, "differ at %s, %d different states seen, at the end %s" % [differ, seen.size(), _four(a.get("pools"))])
	_retire(a)
	_retire(b)


func _case_ring_speed() -> void:
	var name := "a21 the ring's empty warning of an Ion frigate at double speed: lit at 249 thousandths in the guns' pool, not at 250, and only when the main pool holds under 250 too"
	if _no_switch(name):
		return
	var s := _launch("ion", true)
	var p: Object = s.get("pools")
	var was := Engine.physics_ticks_per_second
	var got: Array = []
	for held: int in [249, 250]:
		_set_mp(p, "main", held)
		for n: int in [249, 250]:
			Engine.physics_ticks_per_second = 120
			_set_mp(p, "guns", n)
			got.append(ShipRing.energy_empty(s))
	Engine.physics_ticks_per_second = was
	_check(name, got == [true, false, false, false], str(got))
	_retire(s)


func _case_old_header() -> void:
	var name := "a22 a recording made before the rule, played with rules typed by hand, still passes the header check while the rule is off"
	if _no_switch(name):
		return
	var head := OrderLog.make_header(world)
	var old := head.replace("\"energy_pools\":\"off\",", "")
	var player := ReplayPlayer.new()
	player.data = {"header": old, "head": player._head_of(old), "version": 2}
	var off_ok := old != head and player.check_header(world)
	var was = Game.variants.get("energy_pools")
	Game.variants["energy_pools"] = "on"
	var on_ok := player.check_header(world)
	Game.variants["energy_pools"] = was
	_check(name, off_ok and not on_ok, "header named the rule %s; the old one passes off %s, on %s" % [old != head, off_ok, on_ok])


## Has the routing feature's pilot counted a Weapons hold for a ship with the pools on or off?
func _holds(on: bool) -> int:
	var s := _launch("fighter", on)
	var foe := _launch("fighter", false, 0)
	var reach := PilotTargeting.main_reach(s)
	_hold(foe, _mid + Vector2(reach * 1.5 + s.radius + foe.radius, 0.0))
	foe.visible_mask |= 1 << s.team
	world.registry.rebuild_hashes()
	var brain := PilotAI.new(world, s.profile)
	brain.skill = 1.0
	brain.target = foe
	brain.state = "push"
	var before := int(Game.usage.get("routing_holds", 0))
	RoutingPayoffSystems.new(brain).set_energy_and_shields(s)
	var n := int(Game.usage.get("routing_holds", 0)) - before
	_retire(s)
	_retire(foe)
	return n


func _case_routing_count() -> void:
	var name := "a23 a Weapons hold is counted for a battery ship and not for a ship with pools"
	if _no_switch(name):
		return
	var off := _holds(false)
	var on := _holds(true)
	_check(name, off == 1 and on == 0, "battery %d, pools %d" % [off, on])


func _case_books() -> void:
	var name := "a24 all twelve hulls, 600 ticks: what the reactor made is what was taken, what is held and what overflowed, every tick, with the thrust on its own line"
	if _no_thrust(name):
		return
	var bad: Array = []
	for hid: String in Ships.HULLS:
		var cost := _cost_of(hid)
		var p := _make(hid)
		var start := 0
		for n: int in _four(p):
			start += n
		var drain := float(Handling.row(hid)["boost_drain"]) / 60.0
		var booster := bool(Handling.row(hid)["has_boost"])
		for t in 600:
			p.call("tick", t % 120 < 60, true)
			if booster and t % 400 < 100:
				_cell(p, "engines").call("spend", drain)
			elif t % 400 < 300:
				p.call("pay_thrust", 0.7)
			if t % 200 < 150:
				_cell(p, "guns").call("spend", cost / 60.0)
			var stored := 0
			for n: int in _four(p):
				stored += n
			if int(p.get("made_mp")) != _spent(p) + (stored - start) + int(p.get("overflow_mp")):
				bad.append("%s at tick %d" % [hid, t])
				break
		var thrust := int(p.get("thrust_mp"))
		if thrust <= 0 or thrust > int(_cell(p, "engines").get("out_mp")):
			bad.append("%s: thrust line %d" % [hid, thrust])
	_check(name, bad.is_empty(), str(bad))


func _case_rows() -> void:
	var name := "b1 every hull has its row of class factors, and no row is for no hull"
	if _no_thrust(name):
		return
	var rows: Dictionary = (load("res://scripts/data/energy_pool_rules.gd") as GDScript).get_script_constant_map().get("HULLS", {})
	var missing: Array = []
	for hid: String in Ships.HULLS:
		if not rows.has(hid):
			missing.append(hid)
	_check(name, missing.is_empty() and rows.size() == Ships.HULLS.size(), "missing %s, rows %d" % [missing, rows.size()])


func _case_price() -> void:
	var name := "b2 the price of thrust on all twelve: a second of full forward takes the hull's price, half of it half, none or backward nothing"
	if _no_thrust(name):
		return
	var bad: Array = []
	for hid: String in Ships.HULLS:
		var p := _make(hid)
		var got: Array = []
		for forward: float in [1.0, 0.5, 0.0, -1.0]:
			p.call("fill")
			for _i in 60:
				p.call("pay_thrust", forward)
			got.append(_cap(p, "engines") - _mp(p, "engines"))
		var price := int(THRUST[hid])
		@warning_ignore("integer_division")
		var want: Array = [price, price / 2, 0, 0]
		if got != want or _mp(p, "guns") != _cap(p, "guns") or _mp(p, "main") != _cap(p, "main"):
			bad.append("%s %s" % [hid, got])
	_check(name, bad.is_empty(), str(bad))


## Fly ship `s` one tick with the controls as they are and return what left its engines' pool.
func _took(s: Ship, forward: float, strafe: float = 0.0, drift: bool = false, speed: float = 0.0) -> int:
	var p: Object = s.get("pools")
	p.call("fill")
	_hold(s, _mid)
	s.velocity = Vector2(speed, 0.0)
	s.drift_wait_t = 0.0
	s.controls.boost = false
	s.controls.forward = forward
	s.controls.strafe = strafe
	s.controls.drift = drift
	ShipFlight.fly(s, DT)
	s.controls.strafe = 0.0
	s.controls.drift = false
	return _cap(p, "engines") - _mp(p, "engines")


func _case_who_pays() -> void:
	var name := "b3 in flight the forward key pays; side thrust, braking and a drift's cut engine pay no thrust"
	if _no_thrust(name):
		return
	var s := _launch("fighter", true)
	var got: Array = [_took(s, 1.0), _took(s, 0.0, 1.0), _took(s, -1.0, 0.0, false, 300.0)]
	var drifted := _took(s, 0.1, 0.0, true, s.f_max)
	var drift := roundi(float(Handling.row("fighter")["drift_drain"]) * DT * 1000.0)
	var f := _launch("flak", true)
	got.append(_took(f, 1.0))
	_check(name, got == [108, 0, 0, 208] and s.has_method("push_factor") and drifted == drift, "forward, side, back, a Flak forward %s; drifting %d of %d" % [got, drifted, drift])
	_retire(s)
	_retire(f)


## Run the engines of pooled ship `s` dry and keep them dry: no reactor, an empty engine pool, and one tick of W so the
## flight has seen it. Call recompute_stats() on it no more.
func _drain(s: Ship) -> void:
	var p: Object = s.get("pools")
	p.set("reactor_ms", 0)
	_empty(p, ["engines"])
	_hold(s, _mid)
	s.controls.forward = 1.0
	ShipFlight.fly(s, DT)
	_hold(s, _mid)


## The speed along the nose after `n` ticks of flight from `speed` with the forward key at `forward`, the engines
## already spooled up.
func _speed_after(s: Ship, speed: float, forward: float, n: int = 1) -> float:
	_hold(s, _mid)
	s.velocity = Vector2(speed, 0.0)
	s.throttle = 1.0
	s.controls.forward = forward
	s.controls.boost = false
	s.straight_t = 0.0
	for _i in n:
		ShipFlight.fly(s, DT)
		s.straight_t = 0.0
	return s.velocity.x


func _case_floor() -> void:
	var name := "b4 an empty engine pool: the forward push falls to half and the top speed to 80%, on a Fighter and a Flak Frigate"
	if _no_thrust(name):
		return
	var bad: Array = []
	for hid: String in ["fighter", "flak"]:
		var full := _launch(hid, true)
		var dry := _launch(hid, true, 1, _mid + Vector2(0.0, 600.0))
		_drain(dry)
		var g1 := _speed_after(full, 0.0, 1.0)
		var g2 := _speed_after(dry, 0.0, 1.0)
		var under := _speed_after(dry, 0.7 * dry.f_max, 1.0) - 0.7 * dry.f_max
		var over := _speed_after(dry, 0.85 * dry.f_max, 1.0) - 0.85 * dry.f_max
		var whole := _speed_after(full, 0.85 * full.f_max, 1.0) - 0.85 * full.f_max
		if not (g1 > 0.0 and absf(g2 / g1 - 0.5) <= 0.01 and under > 0.0 and over <= 0.0 and whole > 0.0):
			bad.append("%s: gain %.3f of %.3f; at 70%% %.3f, at 85%% %.3f (full %.3f)" % [hid, g2, g1, under, over, whole])
		_retire(full)
		_retire(dry)
	_check(name, bad.is_empty(), str(bad))


func _case_let_go() -> void:
	var name := "b5 letting go of W never slows a drained ship: it coasts as a battery ship does"
	if _no_thrust(name):
		return
	var bad: Array = []
	for hid: String in ["fighter", "flak"]:
		var dry := _launch(hid, true)
		var off := _launch(hid, false, 1, _mid + Vector2(0.0, 600.0))
		_drain(dry)
		var a := _speed_after(dry, dry.f_max, 0.0, 60)
		var b := _speed_after(off, off.f_max, 0.0, 60)
		if absf(a - b) > 0.01 or a < 0.9 * dry.f_max:
			bad.append("%s: drained %.2f, battery %.2f of %.1f" % [hid, a, b, dry.f_max])
		_retire(dry)
		_retire(off)
	_check(name, bad.is_empty(), str(bad))


func _case_held_dry() -> void:
	var name := "b6 W held on an empty pool never brakes: from top speed a drained ship loses only what a coasting one loses"
	if _no_thrust(name):
		return
	var bad: Array = []
	for hid: String in ["fighter", "flak"]:
		var s := _launch(hid, true)
		_drain(s)
		var held := _speed_after(s, s.f_max, 1.0, 60)
		var coast := _speed_after(s, s.f_max, 0.0, 60)
		if absf(held - coast) > 0.5 or held <= 0.8 * s.f_max:
			bad.append("%s: held %.2f, coasting %.2f of %.1f" % [hid, held, coast, s.f_max])
		_retire(s)
	_check(name, bad.is_empty(), str(bad))


func _case_share_stands() -> void:
	var name := "b7 the last paid share stands until the engine pool is a tenth full again"
	if _no_thrust(name):
		return
	var p := _make("fighter")
	var got: Array = []
	# Half of a tick's price (108); then enough for the tick but under a tenth (2,500); then over a tenth.
	for n: int in [54, 1250, 5000]:
		_set_mp(p, "engines", n)
		got.append(int(p.call("pay_thrust", 1.0)))
	_check(name, got == [500, 500, 1000], str(got))


## W held until the engines are dry, let go until their pool is past a tenth full again, W and Shift until it is under
## a tenth, then W alone: the push is full, because the engines had come back in between.
func _case_boost_after_short() -> void:
	var name := "b11 engines that ran short and filled past a tenth push in full with W after a boost takes them under it"
	if _no_thrust(name):
		return
	var s := _launch("fighter", true)
	var p: Object = s.get("pools")
	var reactor := int(p.get("reactor_ms"))
	_drain(s)
	var short := float(s.call("push_factor"))
	p.set("reactor_ms", reactor)
	for _i in 600:
		if _mp(p, "engines") * 5 >= _cap(p, "engines"):
			break
		_hold(s, _mid)
		s.controls.forward = 0.0
		s.controls.boost = false
		s.sim_update(DT)
	var refilled := _mp(p, "engines") * 5 >= _cap(p, "engines")
	p.set("reactor_ms", 0)
	# The ship's periodic recompute of its stats would give the reactor back and feed the engines in the ticks below.
	s.stats_t = 1000.0
	var boosted := 0
	for _i in 600:
		if _mp(p, "engines") * 10 < _cap(p, "engines"):
			break
		_hold(s, _mid)
		s.controls.forward = 1.0
		s.controls.boost = true
		s.straight_t = 0.0
		s.sim_update(DT)
		boosted += 1 if s.boosting else 0
	var under := _mp(p, "engines") * 10 < _cap(p, "engines")
	var left := _mp(p, "engines")
	_hold(s, _mid)
	s.controls.forward = 1.0
	s.controls.boost = false
	s.straight_t = 0.0
	s.sim_update(DT)
	var push := float(s.call("push_factor"))
	var still := _mp(p, "engines") * 10 < _cap(p, "engines")
	_check(name, short < 0.99 and refilled and boosted > 0 and under and still and push == 1.0, "push when dry %.2f, refilled %s, boost ticks %d, under a tenth %s (%d), after W %s (%d), push with W alone %.2f" % [short, refilled, boosted, under, left, still, _mp(p, "engines"), push])
	_retire(s)


func _case_part_prices() -> void:
	var name := "b8 a better reactor part raises no price: thrust, upkeep and refill stay, the reactor grows"
	if _no_thrust(name):
		return
	var s := _launch("fighter", true)
	var p: Object = s.get("pools")
	s.modules.append("capacitor")
	s.recompute_stats()
	p.call("fill")
	for _i in 60:
		p.call("pay_thrust", 1.0)
	var thrust := int(p.get("thrust_mp"))
	p.call("fill")
	var out0 := int(_cell(p, "shields").get("out_mp"))
	for _i in 60:
		p.call("tick", true, true)
	var shield := int(_cell(p, "shields").get("out_mp")) - out0
	_check(name, int(p.get("reactor_ms")) == 31200 and thrust == 6500 and shield == 7800, "reactor %d, thrust %d, shield %d" % [p.get("reactor_ms"), thrust, shield])
	_retire(s)


func _case_one_team_flight() -> void:
	var name := "b9 with the switch on for one team only, the other team's ship flies as before and pays nothing"
	if _no_thrust(name):
		return
	var full := _launch("fighter", true)
	var off := _launch("fighter", false, 0, _mid + Vector2(0.0, 600.0))
	var a := _speed_after(off, 0.0, 1.0)
	var b := _speed_after(full, 0.0, 1.0)
	var same: bool = a == b and off.get("pools") == null and off.energy.value == off.energy.max_value
	_check(name, same and off.has_method("push_factor") and float(off.call("push_factor")) == 1.0, "gain %.4f and %.4f" % [a, b])
	_retire(full)
	_retire(off)


func _case_drawn_path() -> void:
	var name := "b10 the path drawn for the pilot uses the push a drained ship has"
	if _no_thrust(name):
		return
	var full := _launch("fighter", true)
	var dry := _launch("fighter", true, 1, _mid + Vector2(0.0, 600.0))
	_drain(dry)
	var got: Array = []
	for s: Ship in [full, dry]:
		_hold(s, _mid)
		s.velocity = Vector2(-300.0, 0.0)
		got.append(CoastController.brake_accel(s))
		got.append(TurnCues.key_stop(s, "thrust_forward").length())
	var ok := absf(float(got[0]) - full.f_accel) <= 0.01 and absf(float(got[2]) - 0.5 * dry.f_accel) <= 0.01
	_check(name, ok and float(got[3]) > float(got[1]) * 1.5, "full: push %.1f, stop %.1f; drained: push %.1f, stop %.1f" % got)
	_retire(full)
	_retire(dry)


## Sixty seconds of held fire and full thrust on a real ship (no boost), for three hulls. Printed, not judged.
func _thrust_lines() -> void:
	if not ResourceLoader.exists(POOLS_PATH) or not _make("fighter").has_method("pay_thrust"):
		return
	for hid: String in ["fighter", "flak", "battlecruiser"]:
		var s := _launch(hid, true)
		var p: Object = s.get("pools")
		var battery := false
		for m: WeaponMount in s.mounts:
			battery = battery or m.battery
		var lowest := 1.0
		for _i in 3600:
			_hold(s, _mid)
			if battery:
				s.controls.aim_point = _mid + Vector2(0.0, 900.0)
			s.controls.fire = true
			s.controls.boost = false
			s.controls.forward = 1.0
			s.straight_t = 0.0
			s.sim_update(DT)
			lowest = minf(lowest, float(s.call("push_factor")))
		print("pools1 flight: %s, 60 s of full thrust and fire: main %.1f of %.0f, guns %.1f, shields %.1f, engines %.1f of %.0f; thrust paid %.1f, guns paid %.1f, weakest push %.0f%%" % [hid, _mp(p, "main") / 1000.0, _cap(p, "main") / 1000.0, _mp(p, "guns") / 1000.0, _mp(p, "shields") / 1000.0, _mp(p, "engines") / 1000.0, _cap(p, "engines") / 1000.0, int(p.get("thrust_mp")) / 1000.0, int(_cell(p, "guns").get("out_mp")) / 1000.0, lowest * 100.0])
		_retire(s)


## One line for each hull from a real ship: 20 seconds of held fire (a Lance presses anew for each bolt) and, where it
## has a booster, of held boost. Battery ships aim to starboard. Printed, not judged.
func _flight_lines() -> void:
	if not Rules.VARIANT_DEFAULTS.has("energy_pools") or not ResourceLoader.exists(POOLS_PATH):
		return
	for hid: String in Ships.HULLS:
		var s := _launch(hid, true)
		var p: Object = s.get("pools")
		var battery := false
		for m: WeaponMount in s.mounts:
			battery = battery or m.battery
		var boost_ticks := 0
		for t in 1200:
			_hold(s, _mid)
			if battery:
				s.controls.aim_point = _mid + Vector2(0.0, 900.0)
			s.controls.fire = t % 2 == 0 if hid == "lance" else true
			s.controls.boost = s.can_boost
			s.controls.forward = 1.0
			s.sim_update(DT)
			boost_ticks += 1 if s.boosting else 0
		print("pools1 flight: %s after 20 s: main %.1f of %.0f, guns %.1f, shields %.1f, engines %.1f of %.0f; guns paid %.1f, boost %d ticks" % [hid, _mp(p, "main") / 1000.0, _cap(p, "main") / 1000.0, _mp(p, "guns") / 1000.0, _mp(p, "shields") / 1000.0, _mp(p, "engines") / 1000.0, _cap(p, "engines") / 1000.0, int(_cell(p, "guns").get("out_mp")) / 1000.0, boost_ticks])
		_retire(s)
