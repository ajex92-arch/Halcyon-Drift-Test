extends "res://tests/pools4_check.gd"
## WHAT THIS IS: the check of overcharge (rule variant energy_pools "on"): one system's pool may hold twice its size, its
## work runs up to half again as fast by how full it is, and everything above 100% leaks away. With the switch off nothing
## changes. It prints one PASS or FAIL line for each case, a "VALUE" line for each thing that must be equal on two builds
## or is worth reading, and "pools5_check: N failures (M checks)".
##
## HOW IT WORKS: set up as pools4_check, whose helpers it uses (they come from pools1_check too): it freezes the match and
## works real ships and pools by hand, tick by tick. The new things are reached only by get() and call(), so on a build
## without them every case fails on its own line. With the switch off it runs the o cases, with --variant=energy_pools:on
## the g (rules and effects), k (keys, click, sizes, recording), a (computer pilots and the test option) and w (words) cases. The times wanted
## are calculated ones: 5% either way, shots within one, gun clocks to the tick.
##
## HOW TO RUN IT ("godot" is the Godot console program, started from the folder that holds remake/):
##   godot --headless --path remake --fixed-fps 60 -- --auto --role=pilot --force-hud --seed=7 --test=pools5_check
##   the same with --variant=energy_pools:on
##
## WHO USES IT: main.gd loads it for --test=pools5_check (it calls setup()).

## How many cases a run with the switch off makes, and one with it on.
const CASES_OFF := 3
const CASES_ON := 30
## The gain by the fill of the overcharged pool, per mille, in 16 steps from 100% to 200%.
const GAIN_PM := [0, 44, 85, 124, 161, 196, 230, 262, 292, 322, 350, 377, 404, 429, 453, 477, 500]
## The ship's picture, whose chevrons case a5 asks for.
const VISUAL_PATH := "res://scripts/entities/ship_visual.gd"
## Where the enemy of a firing case stands, from the firing ship: ahead, or to starboard for side guns.
const AHEAD := Vector2(600.0, 0.0)
const BESIDE := Vector2(0.0, 600.0)


## Run the cases of this side of the switch, print the verdict and quit.
func _run() -> void:
	for _i in 30:
		await get_tree().process_frame
	world.asteroids.alive.fill(0)
	world.asteroids.queries.reset_clear()
	var on := Game.variant_for(world.human_team, "energy_pools") == "on"
	print("pools5_check: energy pools %s" % ("on" if on else "off"))
	if on:
		_g1()
		_g2()
		_g3()
		_g4()
		_g5()
		_g6()
		_g7()
		_g8()
		_g9()
		_g10()
		_g11()
		_g12()
		_g13()
		_g14()
		_g15()
		_g16()
		_g17()
		await _k1()
		await _k2()
		await _k3()
		_k4()
		_a1()
		_a2()
		_a3()
		_a4()
		await _a5()
		_a6()
		_a7()
		_a8()
		await _w1()
	else:
		await _o1()
		_o2()
		_o3()
	var wanted := CASES_ON if on else CASES_OFF
	if checks != wanted:
		failures += 1
		print("FAIL count: %d cases ran, %d wanted" % [checks, wanted])
	print("pools5_check: %d failures (%d checks)" % [failures, checks])
	get_tree().quit()


## On a build whose pools know no overcharge a case fails here, on its own name; true then.
func _none(name: String) -> bool:
	if _no_switch(name):
		return true
	if _make("fighter").has_method("set_over"):
		return false
	_check(name, false, "this build's pools have no overcharge")
	return true


## Overcharge system `i` of the pools `p` (-1: none).
func _over(p: Object, i: int) -> void:
	p.call("set_over", i)


## The system of `p` that is overcharged, or -1.
func _on(p: Object) -> int:
	return int(p.get("over"))


## The gain of system `i` of `p`.
func _gain(p: Object, i: int) -> float:
	return float(p.call("gain", i))


## Keep the main pool full and pool `which` at 200%, as a ship long overcharged.
func _held(p: Object, which: String) -> void:
	_set_mp(p, "main", _cap(p, "main"))
	_set_mp(p, which, 2 * _cap(p, which))


## Is `got` within 5% of `want`?
func _near(got: float, want: float) -> bool:
	return absf(got - want) <= 0.05 * want


## An enemy Battlecruiser without pools at `at` from the firing ship `s`, seen by its team.
func _foe(s: Ship, at: Vector2) -> Ship:
	var foe := _launch("battlecruiser", false, 1 - s.team, _mid + at)
	foe.visible_mask |= 1 << s.team
	world.registry.rebuild_hashes()
	return foe


## What `s` has of shield and hull.
func _life(s: Ship) -> float:
	return s.shields.total() + s.hull


## One tick of a ship that keeps its aim on `at` (from its spot) and holds fire or not.
func _shot_tick(s: Ship, at: Vector2, fire: bool) -> void:
	_hold(s, _mid)
	s.controls.aim_point = _mid + at
	s.controls.fire = fire
	s.sim_update(DT)


## The place an enemy must stand for mount `m` to bear: ahead for a fixed gun, else to starboard.
func _bearing(m: WeaponMount) -> Vector2:
	return AHEAD if m.mount_type == WeaponMount.FIXED else BESIDE


# --- with the switch off -------------------------------------------------------------------------------

func _o1() -> void:
	var s := _fly_human("fighter")
	await _frames(15)
	var page := "\n".join(HelpPanel.page_entries("Flying").map(func(e: Array) -> String: return "%s\n%s" % [e[0], e[1]]))
	var keys := KeyMapText.help_text()
	var status := _status()
	var seen := PackedStringArray()
	for at: Vector2 in [Vector2(385.0, 43.0), Vector2(200.0, 43.0), Vector2(200.0, 60.0), Vector2(300.0, 70.0), ShipStatus.vent_rect().get_center()]:
		seen.append("%s=%s" % [status.part_at(at), status._get_tooltip(at)])
	var text := "%s|%s|%s" % [page, keys, "|".join(seen)]
	print("VALUE o1 %s %d" % [text.md5_text(), text.length()])
	_check("o1 the help, the key list, the parts and their hovers", page.length() > 500 and keys.length() > 500, "%d and %d characters" % [page.length(), keys.length()])
	_retire(s)


func _o2() -> void:
	var lines := PackedStringArray()
	for k in 6:
		var c := ShipControls.new()
		c.aim_point = Vector2(100.0, 200.0)
		c.face_point = c.aim_point
		if k == 1:
			c.face_point = Vector2(300.0, 400.0)
		elif k == 2:
			c.boost = true
			c.fire = true
		elif k == 3:
			c.focus_request = 2
			c.energy_request = 1
		elif k == 4:
			c.priority_request = 27
		elif k == 5:
			c.priority_request = 5
			c.vent = true
		lines.append(HumanLines.controls_body(c))
	print("VALUE o2 %s" % " / ".join(lines))
	_check("o2 the lines of six sets of controls", lines[0] == "100 200 = 0 0 64 -1 -1" and lines[5] == "100 200 = 0 0 64 -1 -1 p5 v", " / ".join(lines))


func _o3() -> void:
	var got: Array = []
	var dealt := 0.0
	for hid: String in ["ion", "destroyer"]:
		seed(7)
		var s := _launch(hid, false)
		var foe := _foe(s, AHEAD)
		var from := _life(foe)
		for _i in 1200:
			_shot_tick(s, AHEAD, true)
		got.append("%s %.3f %.3f" % [hid, from - _life(foe), s.energy.value])
		dealt = maxf(dealt, from - _life(foe))
		_retire(s)
		_retire(foe)
	print("VALUE o3 %s" % ", ".join(got))
	_check("o3 a battery Ion Frigate and Destroyer deal their damage in 20 s", dealt > 0.0, ", ".join(got))


# --- the pools -----------------------------------------------------------------------------------------

func _g1() -> void:
	var name := "g1 the gain by the fill at 16 steps, the leak in proportion above 100%, none at or under it"
	if _none(name):
		return
	var bad: Array = []
	for k in 17:
		var p := _make("fighter")
		_over(p, 0)
		p.set("reactor_ms", 0)
		var cap := _cap(p, "guns")
		@warning_ignore("integer_division")
		var held := cap + (cap * k + 15) / 16
		_set_mp(p, "guns", held)
		p.call("tick", false, false)
		var got := _gain(p, 0)
		@warning_ignore("integer_division")
		var leak := 0 if held == cap else maxi(1, 20800 * (held - cap) / cap / 60)
		if not is_equal_approx(got, 1.0 + GAIN_PM[k] / 1000.0) or held - _mp(p, "guns") != leak or _gain(p, 1) != 1.0 or _gain(p, 2) != 1.0:
			bad.append("step %d: gain %.4f, leak %d of %d wanted" % [k, got, held - _mp(p, "guns"), leak])
	var under := _make("fighter")
	_over(under, 0)
	under.set("reactor_ms", 0)
	_set_mp(under, "guns", 12000)
	under.call("tick", false, false)
	if _gain(under, 0) != 1.0 or _mp(under, "guns") != 12000:
		bad.append("under 100%%: gain %.4f, %d left" % [_gain(under, 0), _mp(under, "guns")])
	_check(name, bad.is_empty(), str(bad.slice(0, 6)))


func _g2() -> void:
	var name := "g2 all twelve hulls, 1,200 ticks with switching, hits and two Vents: the books close and no pool leaves its bounds"
	if _none(name):
		return
	var bad: Array = []
	for hid: String in Ships.HULLS:
		var cost := _cost_of(hid)
		var p := _make(hid)
		var start := 0
		for n: int in _four(p):
			start += n
		var most := 0.0
		for t in 1200:
			if t % 100 == 0:
				@warning_ignore("integer_division")
				_over(p, (t / 100) % 4 - 1)
			if t == 300 or t == 850:
				_cell(p, "main").call("spend", _cap(p, "main") / 2000.0)
				if bool(p.call("can_vent")):
					p.call("start_vent")
			p.call("tick", t % 120 < 60, true)
			if t % 400 < 100:
				p.call("pay_thrust", 0.7)
			if t % 200 < 150:
				_cell(p, "guns").call("spend", cost / 60.0)
			if t % 150 == 10:
				p.call("load_blocked", 40.0, float(Ships.HULLS[hid]["shield"]))
			p.call("clear_lock", t % 100 < 50)
			var stored := 0
			for n: int in _four(p):
				stored += n
			var out := _mp(p, "main") > _cap(p, "main")
			for which: String in ["guns", "shields", "engines"]:
				most = maxf(most, float(_mp(p, which)) / _cap(p, which))
				out = out or _mp(p, which) < 0 or _mp(p, which) > 2 * _cap(p, which) or int(_cell(p, which).call("room")) < 0
			if out or int(p.get("made_mp")) != _spent(p) + (stored - start) + int(p.get("overflow_mp")):
				bad.append("%s at tick %d" % [hid, t])
				break
		if int(p.get("leak_mp")) <= 0 or most < 1.5:
			bad.append("%s: leaked %d, fullest %.2f" % [hid, int(p.get("leak_mp")), most])
	_check(name, bad.is_empty(), str(bad.slice(0, 8)))


func _g3() -> void:
	var name := "g3 a Fighter's guns' pool reaches 180% in 52 ticks"
	if _none(name):
		return
	var p := _make("fighter")
	_over(p, 0)
	var n := 0
	while _mp(p, "guns") * 10 < _cap(p, "guns") * 18 and n < 600:
		p.call("tick", false, true)
		n += 1
	print("VALUE g3 %d" % n)
	_check(name, _near(n, 52.0), "%d ticks" % n)


## The shots of a Fighter in 10 s of held fire and the tick its main pool first stood empty, overcharged and full or not.
func _gunnery(charged: bool) -> Array:
	var s := _launch("fighter", true)
	var p := _p(s)
	p.call("fill")
	if charged:
		_over(p, 0)
		_set_mp(p, "guns", 2 * _cap(p, "guns"))
	var out := int(_cell(p, "guns").get("out_mp"))
	var leak := int(p.get("leak_mp")) if charged else 0
	var shots := 0
	var empty := -1
	var n := 0
	while n < 1500 and (empty < 0 or n < 600):
		_shot_tick(s, AHEAD, true)
		n += 1
		if n == 600:
			var lost := int(p.get("leak_mp")) - leak if charged else 0
			shots = roundi((int(_cell(p, "guns").get("out_mp")) - out - lost) / 2000.0)
		if empty < 0 and _mp(p, "main") < 1000:
			empty = n
	_retire(s)
	return [shots, empty]


func _g4() -> void:
	var name := "g4 a charged Fighter fires 91 shots in 10 s (65 without) and its main pool is empty after 12.8 s"
	if _none(name):
		return
	var plain := _gunnery(false)
	var charged := _gunnery(true)
	print("VALUE g4 without %s, charged %s (shots, tick the main pool was empty)" % [plain, charged])
	_check(name, absi(int(plain[0]) - 65) <= 1 and absi(int(charged[0]) - 91) <= 1 and _near(int(charged[1]), 768.0),
		"without %d shots; charged %d, empty at %.1f s" % [plain[0], charged[0], int(charged[1]) / 60.0])


## Ticks of the pools alone, at rest or at full thrust, from the main pool empty (or full) until it is full (or empty),
## with the guns' pool overcharged and full or not.
func _main_ticks(hid: String, charged: bool, thrust: bool) -> int:
	var p := _make(hid)
	if charged:
		_over(p, 0)
		_set_mp(p, "guns", 2 * _cap(p, "guns"))
	if not thrust:
		_set_mp(p, "main", 0)
	var n := 0
	while n < 9000 and (_mp(p, "main") >= 1000 if thrust else _mp(p, "main") < _cap(p, "main") - 50):
		p.call("tick", false, true)
		if thrust:
			p.call("pay_thrust", 1.0)
		n += 1
	return n


## Ticks a Fighter's boost lasts from full pools with its cannon firing, overcharged and full or not.
func _boost_ticks(charged: bool) -> int:
	var p := _make("fighter")
	if charged:
		_over(p, 0)
		_set_mp(p, "guns", 2 * _cap(p, "guns"))
	var drain := float(Handling.row("fighter")["boost_drain"]) / 60.0
	var due := 0.0
	var n := 0
	while n < 3000:
		p.call("tick", false, true)
		if not bool(_cell(p, "engines").call("spend", drain)):
			break
		due += 6.5 * (_gain(p, 0) if charged else 1.0) / 60.0
		if due >= 1.0 and bool(_cell(p, "guns").call("spend", 2.0)):
			due -= 1.0
		n += 1
	return n


func _g5() -> void:
	var name := "g5 overcharged: the main pool refills in 25 s (Fighter) and 66 s (Battlecruiser), full thrust empties it in 39 s and 16 s (Bomber), a Fighter boosts 3.8 s while firing"
	if _none(name):
		return
	var got: Array = [_main_ticks("fighter", true, false) / 60.0, _main_ticks("battlecruiser", true, false) / 60.0,
		_main_ticks("fighter", true, true) / 60.0, _main_ticks("bomber", true, true) / 60.0, _boost_ticks(true) / 60.0]
	var want: Array = [25.0, 66.0, 39.0, 16.0, 3.8]
	var plain: Array = [_main_ticks("fighter", false, false) / 60.0, _main_ticks("battlecruiser", false, false) / 60.0, _boost_ticks(false) / 60.0]
	print("VALUE g5 overcharged %s, without %s (seconds)" % [got, plain])
	var bad: Array = []
	for i in want.size():
		if not _near(got[i], want[i]):
			bad.append("%d: %.1f for %.1f" % [i, got[i], want[i]])
	_check(name, bad.is_empty(), str(bad))


## One burst of an Ion Frigate at a Battlecruiser: [its damage, the ticks of the rest after it], overcharged or not.
func _burst(charged: bool) -> Array:
	seed(11)
	var s := _launch("ion", true)
	var p := _p(s)
	p.call("fill")
	var m: WeaponMount = null
	for x: WeaponMount in s.mounts:
		if x.is_beam and not x.is_bolt and float(x.def.get("on", 0.0)) > 0.0:
			m = x
			break
	var at := _bearing(m)
	var foe := _foe(s, at)
	if charged:
		_over(p, 0)
	for _i in 240:
		if charged:
			_held(p, "guns")
		_shot_tick(s, at, false)
	var from := _life(foe)
	var began := false
	for _i in 400:
		if charged:
			_held(p, "guns")
		_shot_tick(s, at, true)
		began = began or m.beam_on > 0.0
		if began and m.beam_on <= 0.0:
			break
	var dealt := from - _life(foe)
	var rest := 0
	while m.beam_off > 0.0 and rest < 600:
		if charged:
			_held(p, "guns")
		_shot_tick(s, at, false)
		rest += 1
	_retire(s)
	_retire(foe)
	return [dealt, rest]


func _g6() -> void:
	var name := "g6 an Ion Frigate's burst does the same damage, and its rest of 4.0 s takes 2.7 s at full gain"
	if _none(name):
		return
	var plain := _burst(false)
	var charged := _burst(true)
	print("VALUE g6 without %s, charged %s (damage, ticks of rest)" % [plain, charged])
	_check(name, float(plain[0]) > 0.0 and absf(float(charged[0]) - float(plain[0])) <= 0.01 * float(plain[0])
		and absi(int(plain[1]) - 240) <= 1 and absi(int(charged[1]) - 160) <= 1, "without %s, charged %s" % [plain, charged])


## A Bomber's torpedo run with the trigger held: [ticks until the bar is full, ticks of the reload after the launch].
func _torpedo(charged: bool) -> Array:
	var s := _launch("bomber", true)
	var p := _p(s)
	p.call("fill")
	if charged:
		_over(p, 0)
	var m: WeaponMount = null
	for x: WeaponMount in s.mounts:
		if x.run != null:
			m = x
	var wind := -1
	var reload := -1
	for n in 600:
		if charged:
			_held(p, "guns")
		_shot_tick(s, AHEAD, true)
		if wind < 0 and m.run.is_full():
			wind = n + 1
		if m.run.reload > 0:
			reload = m.run.reload
			break
	_retire(s)
	return [wind, reload]


func _g7() -> void:
	var name := "g7 a torpedo run's hold is as long as ever; its reload of 60 ticks takes 40"
	if _none(name):
		return
	var plain := _torpedo(false)
	var charged := _torpedo(true)
	_check(name, int(plain[0]) == int(charged[0]) and int(plain[1]) == 60 and int(charged[1]) == 40, "without %s, charged %s (hold, reload)" % [plain, charged])


## The shots of a Bomber's tail gun (it pays nothing) at an enemy behind it in 4 s, and the sum of its cooldowns.
func _free_shots(charged: bool) -> Array:
	seed(5)
	var s := _launch("bomber", true)
	var p := _p(s)
	p.call("fill")
	if charged:
		_over(p, 0)
	var m: WeaponMount = null
	for x: WeaponMount in s.mounts:
		if float(x.def.get("energy", 0.0)) <= 0.0:
			m = x
	var foe := _foe(s, Vector2(-250.0, 0.0))
	var shots := 0
	var sum := 0.0
	for _i in 240:
		if charged:
			_held(p, "guns")
		var was := m.cd
		_shot_tick(s, AHEAD, false)
		if m.cd > was + 0.05:
			shots += 1
			sum += m.cd
	_retire(s)
	_retire(foe)
	return [shots, snappedf(sum, 0.001)]


func _g8() -> void:
	var name := "g8 a gun that pays nothing fires no faster"
	if _none(name):
		return
	var plain := _free_shots(false)
	var charged := _free_shots(true)
	_check(name, int(plain[0]) > 5 and plain == charged, "without %s, charged %s (shots, cooldowns)" % [plain, charged])


## For each gun of `hid`, 3 s of fire with rate and damage gear and an ace that runs out half-way: [fixed, side, how fast a
## burst beam rests, the first shot's cooldown, pays, the last shot's, the damage factor at the first and at the last shot].
## `side` is a Broadside's charged side (0 none); `special` runs the hull's lasting special; `aim` is where the ship aims.
func _paces(hid: String, charged: bool, special: bool, side: int, aim: Vector2 = BESIDE) -> Array:
	var s := _launch(hid, true)
	var p := _p(s)
	p.call("fill")
	# Gear that fires faster and hits harder.
	s.profile.inventory[0] = {"id": "helm_target", "count": 1}
	s.profile.inventory[1] = {"id": "impl_cortex", "count": 1}
	s.profile.set("_gear_dirty", true)
	s.ace_t = 30.0
	if special:
		s.special_t = 30.0
		s.charge_side = side
	s.stats_dirty = true
	if charged:
		_over(p, 0)
	for _i in 180:
		if charged:
			_held(p, "guns")
		_shot_tick(s, aim, false)
	for m: WeaponMount in s.mounts:
		m.cd = 0.0
		m.beam_off = 0.0
	# 3 s of fire with full pools; the ace runs out half-way.
	s.ace_t = 1.5
	s.stats_dirty = true
	var shots: Array = []
	for m: WeaponMount in s.mounts:
		shots.append([])
	for _i in 180:
		if charged:
			_held(p, "guns")
		else:
			p.call("fill")
		var before: Array = s.mounts.map(func(m: WeaponMount) -> float: return m.cd)
		_shot_tick(s, aim, true)
		for j in s.mounts.size():
			var fired: WeaponMount = s.mounts[j]
			if not fired.is_beam and fired.cd > float(before[j]):
				shots[j].append([fired.cd, s.dmg_mult])
	var out: Array = []
	for j in s.mounts.size():
		var m: WeaponMount = s.mounts[j]
		var rest: Variant = m.get("rest_mult")
		var first: Array = shots[j][0] if not shots[j].is_empty() else [0.0, 0.0]
		var last: Array = shots[j][-1] if not shots[j].is_empty() else [0.0, 0.0]
		out.append([m.mount_type == WeaponMount.FIXED, int(signf(m.offset.y)), float(rest) if m.is_beam and not m.is_bolt and rest != null else 0.0,
			float(first[0]), float(m.def.get("energy", 0.0)) > 0.0, float(last[0]), float(first[1]), float(last[1])])
	_retire(s)
	return out


func _g9() -> void:
	var name := "g9 no overcharge on top of a Destroyer's double fire or a Broadside's window, with rate and damage gear and an ace that runs out; a Lance's recharge stays after switching off"
	if _none(name):
		return
	var bad: Array = []
	var alone := _paces("destroyer", false, false, 0)
	var alone_c := _paces("destroyer", true, false, 0)
	if alone == alone_c:
		bad.append("destroyer: overcharge alone changes nothing %s" % [alone])
	var plain := _paces("destroyer", false, true, 0)
	var charged := _paces("destroyer", true, true, 0)
	if plain != charged:
		bad.append("destroyer double fire: %s then %s" % [plain, charged])
	plain = _paces("battlecruiser", false, true, 1)
	charged = _paces("battlecruiser", true, true, 1)
	var window := 0
	for i in plain.size():
		var a: Array = plain[i]
		var b: Array = charged[i]
		if not bool(a[0]) and int(a[1]) == 1:
			window += 1 if float(a[3]) > 0.0 or float(a[2]) > 0.0 else 0
			if a != b:
				bad.append("window gun %d: %s then %s" % [i, a, b])
	if window == 0:
		bad.append("no gun of the window fired %s" % [plain])
	# The guns off the charged side still gain: aimed to port, where they bear.
	var port := _paces("battlecruiser", false, true, 1, -BESIDE)
	var port_c := _paces("battlecruiser", true, true, 1, -BESIDE)
	var other := 0
	for i in port.size():
		var a: Array = port[i]
		var b: Array = port_c[i]
		if (bool(a[0]) or int(a[1]) != 1) and bool(a[4]) and float(a[3]) > 0.0:
			other += 1
			# The first shot's cooldown starts from 0 (a later one carries the tick's rest); the damage factor at both.
			if absf(float(b[3]) * 1.5 - float(a[3])) > 0.001 or b[6] != a[6] or b[7] != a[7]:
				bad.append("gun %d off the side: %s then %s" % [i, a, b])
	if other == 0:
		bad.append("no paying gun off the side fired %s" % [port])
	var fired: Array = plain.filter(func(r: Array) -> bool: return float(r[6]) > 0.0)
	if fired.is_empty() or not fired.all(func(r: Array) -> bool: return float(r[7]) < float(r[6])):
		bad.append("the ace did not run out in the run %s" % [plain])
	var s := _launch("lance", true)
	var p := _p(s)
	p.call("fill")
	_over(p, 0)
	var m: WeaponMount = s.mounts[0]
	for _i in 60:
		_held(p, "guns")
		_shot_tick(s, AHEAD, true)
		if float(m.get("_bolt_cd_full")) > 0.0:
			break
	var full := float(m.get("_bolt_cd_full"))
	_over(p, -1)
	var n := 0
	while float(m.get("_bolt_cd")) > 0.0 and n < 300:
		_shot_tick(s, AHEAD, false)
		n += 1
	if absf(full - 1.0) > 0.001 or absi(n - 60) > 1:
		bad.append("lance: recharge %.3f, %d ticks left after switching off" % [full, n])
	_retire(s)
	print("VALUE g9 battlecruiser guns off the window that fired: %d, window guns %d" % [other, window])
	_check(name, bad.is_empty(), str(bad.slice(0, 6)))


## Seconds an empty shield of `hid` takes to fill, and the ticks after a hit before it refills at all. Overcharged, the run
## starts with a full main pool and the shields' pool at 200%, then the books run by themselves; `held` puts both back
## every tick.
func _refill(hid: String, charged: bool, held: bool = false) -> Array:
	var s := _launch(hid, true)
	var p := _p(s)
	p.call("fill")
	if charged:
		_over(p, 1)
		_held(p, "shields")
	for z in s.shields.values.size():
		s.shields.values[z] = 0.0
	s.shields.since_hit = 100.0
	var n := 0
	while s.shields.total() < s.shields.max_total - 0.01 and n < 9000:
		if charged and held:
			_held(p, "shields")
		_step(s)
		n += 1
	p.call("fill")
	if charged:
		_over(p, 1)
		_held(p, "shields")
	_hit(s, 60.0)
	_step(s)
	var from := s.shields.total()
	var wait := 0
	while s.shields.total() <= from and wait < 2000:
		_step(s)
		wait += 1
	_retire(s)
	return [n / 60.0, wait]


func _g10() -> void:
	var name := "g10 an empty shield fills in 7.4 s (Fighter), 25.4 s (Flak Frigate) and 33.3 s (Battlecruiser), after the same wait"
	if _none(name):
		return
	var bad: Array = []
	for pair: Array in [["fighter", 7.4], ["flak", 25.4], ["battlecruiser", 33.3]]:
		var plain := _refill(pair[0], false)
		var charged := _refill(pair[0], true)
		var held := _refill(pair[0], true, true)
		print("VALUE g10 %s: %.1f s without, %.1f s charged (%.1f s with the pools held full); wait %d and %d ticks" % [pair[0], plain[0], charged[0], held[0], plain[1], charged[1]])
		if not _near(charged[0], pair[1]) or absi(int(charged[1]) - int(plain[1])) > 1:
			bad.append("%s: %s without, %s charged" % [pair[0], plain, charged])
	_check(name, bad.is_empty(), str(bad))


## Flight of `hid` with the engines overcharged or not: [ticks from rest to 95% of its top speed, its speed after 15 s,
## the way to a stop on W from backward, the drawn one, the way to a stop on S, the drawn one, the engines' gain, the top
## speed of one boost].
func _flight(hid: String, charged: bool) -> Array:
	var s := _launch(hid, true)
	var p := _p(s)
	p.call("fill")
	if charged:
		_over(p, 2)
	var tick := func(forward: float) -> void:
		if charged:
			_held(p, "engines")
		else:
			p.call("fill")
		s.controls.forward = forward
		s.controls.face_point = s.global_position + Vector2(2000.0, 0.0)
		s.controls.aim_point = s.controls.face_point
		s.straight_t = 0.0
		s.sim_update(DT)
	tick.call(0.0)
	_hold(s, _mid)
	var reach := -1
	for n in 900:
		tick.call(1.0)
		# Kept on the spot (its speed stays), so a long run never reaches the map's edge.
		s.global_position = _mid
		if reach < 0 and s.velocity.length() >= 0.95 * s.f_max:
			reach = n + 1
	var gain := float(s.call("engine_gain")) if s.has_method("engine_gain") else 0.0
	var out: Array = [reach, s.velocity.length()]
	# One boost, held for 10 s from top speed.
	var peak := 0.0
	for _i in 600:
		s.controls.boost = true
		tick.call(1.0)
		s.global_position = _mid
		peak = maxf(peak, s.velocity.length())
	s.controls.boost = false
	for way: Array in [["thrust_forward", 1.0, -0.6], ["thrust_back", -1.0, 0.6]]:
		_hold(s, _mid)
		for _i in 240:
			tick.call(0.0)
			_hold(s, _mid)
		s.velocity = Vector2(s.f_max * float(way[2]), 0.0)
		var drawn := TurnCues.key_stop(s, way[0]).distance_to(Vector2.ZERO)
		var went := 0
		var from := s.global_position
		var sign0 := signf(s.velocity.x)
		while signf(s.velocity.x) == sign0 and absf(s.velocity.x) > 8.0 and went < 1800:
			tick.call(way[1])
			went += 1
		out.append_array([s.global_position.distance_to(from), drawn])
	out.append_array([gain, peak])
	_retire(s)
	return out


func _g11() -> void:
	var name := "g11 overcharged engines reach the same top speed sooner, and the drawn path follows W and S"
	if _none(name):
		return
	var bad: Array = []
	for hid: String in ["fighter", "battlecruiser"]:
		var a := _flight(hid, false)
		var b := _flight(hid, true)
		print("VALUE g11 %s without %s, charged %s (ticks to speed, speed, W way and drawn, S way and drawn)" % [hid, a, b])
		if int(b[0]) <= 0 or int(b[0]) >= int(a[0]) or absf(float(b[1]) - float(a[1])) > 0.01 * float(a[1]):
			bad.append("%s: speed in %d then %d ticks, top %.0f then %.0f" % [hid, a[0], b[0], a[1], b[1]])
		if absf(float(a[6]) - 1.0) > 0.001 or absf(float(b[6]) - 1.5) > 0.001:
			bad.append("%s: engines' gain %.3f then %.3f" % [hid, a[6], b[6]])
		# A Fighter's boost is faster than its top speed; a Battlecruiser's only pushes harder.
		var least := (1.02 if hid == "fighter" else 0.99) * float(b[1])
		if float(b[7]) < least or absf(float(b[7]) - float(a[7])) > 0.02 * float(a[7]):
			bad.append("%s: boost to %.0f then %.0f, top %.0f" % [hid, a[7], b[7], b[1]])
		for i: int in [2, 4]:
			var sim := float(b[i]) / maxf(1.0, float(a[i]))
			var drawn := float(b[i + 1]) / maxf(1.0, float(a[i + 1]))
			if absf(sim - drawn) > 0.08:
				bad.append("%s %s: flown %.3f of the old way, drawn %.3f" % [hid, "W" if i == 2 else "S", sim, drawn])
	_check(name, bad.is_empty(), str(bad))


func _g12() -> void:
	var name := "g12 at 200% the shields' pool takes twice the lock; switched off with 30 of 25 locked it holds nothing until the lock clears"
	if _none(name):
		return
	var p := _make("fighter")
	_over(p, 1)
	var cap := _cap(p, "shields")
	_set_mp(p, "shields", 2 * cap)
	var short := bool(_cell(p, "shields").call("lock", 30000))
	var two := _mp(p, "shields") == 2 * cap - 30000 and _lock(p) == 30000
	_over(p, -1)
	for _i in 600:
		p.call("tick", false, false)
	var dry := _mp(p, "shields") == 0 and _lock(p) == 30000
	var n := 0
	var early := false
	while _lock(p) >= cap and n < 3000:
		p.call("tick", false, false)
		early = early or _mp(p, "shields") > 0
		p.call("clear_lock", true)
		n += 1
	for _i in 60:
		p.call("tick", false, false)
		p.call("clear_lock", true)
	var fills := _mp(p, "shields") > 0 and _mp(p, "shields") + _lock(p) <= cap
	_check(name, not short and two and dry and n > 0 and not early and fills, "short %s, held %s, empty %s, %d ticks, early %s, then %d with %d locked" % [short, two, dry, n, early, _mp(p, "shields"), _lock(p)])


func _g13() -> void:
	var name := "g13 switched off or moved, the old gain is gone at once and what stands above 100% can still be spent"
	if _none(name):
		return
	var p := _make("fighter")
	_over(p, 0)
	_held(p, "guns")
	p.call("tick", false, false)
	var full := _gain(p, 0)
	_over(p, 1)
	var moved := [_gain(p, 0), _gain(p, 1), int(_cell(p, "guns").get("extra_mp")), int(_cell(p, "shields").get("extra_mp")) == _cap(p, "shields")]
	var spent := bool(_cell(p, "guns").call("spend", 40.0))
	p.call("tick", false, false)
	_over(p, -1)
	var off := [_gain(p, 1), _on(p)]
	_check(name, full == 1.5 and moved == [1.0, 1.0, 0, true] and spent and off == [1.0, -1], "full %.3f, moved %s, spent %s, off %s" % [full, moved, spent, off])


func _g14() -> void:
	var name := "g14 a bigger battery at 200% keeps the share held"
	if _none(name):
		return
	var s := _launch("fighter", true)
	var p := _p(s)
	p.call("fill")
	_over(p, 0)
	_set_mp(p, "guns", 2 * _cap(p, "guns"))
	var cap := _cap(p, "guns")
	s.modules.append("capacitor")
	s.recompute_stats()
	var now := _cap(p, "guns")
	var share := float(_mp(p, "guns")) / now
	_check(name, now > cap and int(_cell(p, "guns").get("extra_mp")) == now and absf(share - 2.0) < 0.001 and _on(p) == 0, "cap %d to %d, share %.3f" % [cap, now, share])
	_retire(s)


## A takeover that began with `before` overcharged, in which the deputy's brain chose `during`: what stands as the deputy
## takes over, and the system and the request after the hand-back.
func _taken(before: int, during: int) -> Array:
	var s := _launch("fighter", true)
	var human := PlayerController.new(world)
	var d := Deputy.new(world, 1)
	var drv := Deputy.TakeoverDriver.new()
	drv.deputy = d
	drv.human = human
	s.controller = drv
	_over(_p(s), before)
	d.set("_driver", drv)
	d.set("_taken_ship", s)
	d.call("_take_pools", s)
	var taken := _on(_p(s))
	_over(_p(s), during)
	s.controls.set("over_request", during + 1)
	d.call("_end_takeover")
	var out := [taken, _on(_p(s)), int(s.controls.get("over_request"))]
	_retire(s)
	return out


func _g15() -> void:
	var name := "g15 a Vent keeps the switch and the surplus leaks and can be spent; an EMP keeps it; a launch starts off; a takeover gives it back"
	if _none(name):
		return
	var shares: Array = []
	for hid: String in ["fighter", "battlecruiser"]:
		var p := _make(hid)
		_over(p, 0)
		_set_mp(p, "guns", 2 * _cap(p, "guns"))
		_set_mp(p, "main", 0)
		p.call("start_vent")
		for _i in 60:
			p.call("tick", false, true)
		shares.append(float(_mp(p, "guns") - _cap(p, "guns")) / _cap(p, "guns"))
		shares.append(_on(p) == 0 and bool(_cell(p, "guns").call("spend", _mp(p, "guns") / 1000.0)))
	var s := _launch("fighter", true)
	var fresh := _on(_p(s)) == -1
	_over(_p(s), 2)
	s.emp_t = 1.0
	_step(s)
	var emp := _on(_p(s)) == 2
	s.fill_energy()
	var filled := _on(_p(s)) == -1 and int(_cell(_p(s), "engines").get("extra_mp")) == 0
	_over(_p(s), 0)
	var prof := s.profile
	var info := DamageInfo.new()
	info.amount = 1.0e6
	info.kind = Rules.W_TORP
	info.from_pos = s.global_position
	info.pierce = 1.0
	world.combat.kill(s, info)
	prof.state = "docked"
	prof.hull_id = "fighter"
	Game.team_variants[1] = {"energy_pools": "on"}
	var t := world.launch(prof)
	Game.team_variants[1] = {}
	var again := t != null and _on(_p(t)) == -1
	if t != null:
		_retire(t)
	var back := [_taken(0, 1), _taken(-1, 2)]
	print("VALUE g15 left after 60 ticks of a Vent: Fighter %.3f, Battlecruiser %.3f" % [shares[0], shares[2]])
	_check(name, _near(shares[0], 0.43) and _near(shares[2], 0.73) and shares[1] and shares[3] and fresh and emp and filled and again and back == [[-1, 0, -1], [-1, -1, -1]],
		"%s, new %s, EMP %s, filled %s, after a death %s, takeovers %s" % [shares, fresh, emp, filled, again, back])


func _g16() -> void:
	var name := "g16 two Fighters given the same 900 ticks of switching, fire, boost and hits are equal at every tick"
	if _none(name):
		return
	var a := _launch("fighter", true, 1, _mid)
	var b := _launch("fighter", true, 1, _mid + Vector2(0.0, 900.0))
	var differ := 0
	var on_ticks := 0
	for t in 900:
		var seen: Array = []
		for i in 2:
			var s: Ship = [a, b][i]
			s.controls.fire = t % 300 < 200
			s.controls.boost = t % 500 < 250
			s.controls.forward = 1.0
			if t % 150 == 0:
				@warning_ignore("integer_division")
				s.controls.set("over_request", (t / 150) % 4)
			if t % 200 == 40:
				_hit(s, 40.0)
			_step(s, _mid + Vector2(0.0, 900.0 * i))
			var p := _p(s)
			seen.append([_four(p), _lock(p), _on(p), s.shields.total()])
		differ += 0 if seen[0] == seen[1] else 1
		on_ticks += 1 if int(seen[0][2]) >= 0 else 0
	_check(name, differ == 0 and on_ticks > 500, "%d ticks differ, %d overcharged" % [differ, on_ticks])
	_retire(a)
	_retire(b)


## The gain and the leak are taken from one sum, what is held and what is locked above the size: nobody pays the leak for
## no gain.
func _g17() -> void:
	var name := "g17 25 held and 25 locked of 25: the full gain and the full leak at once; as the lock clears the gain follows the sum at every tick"
	if _none(name):
		return
	var p := _make("fighter")
	_over(p, 1)
	var cap := _cap(p, "shields")
	# No reactor and an empty main pool: nothing refills, so the sum falls as the lock is cleared (by hand, a hundredth a
	# tick: the pools' own clearing runs at the reactor's pace) and as the held energy leaks.
	p.set("reactor_ms", 0)
	_set_mp(p, "main", 0)
	_set_mp(p, "shields", 2 * cap)
	_cell(p, "shields").call("lock", cap)
	var start := _mp(p, "shields") == cap and _lock(p) == cap
	var first := []
	var off := 0
	var ticks := 0
	var low := 500
	while ticks < 3000 and (_lock(p) > 0 or ticks == 0):
		var before := int(p.get("leak_mp"))
		p.call("tick", false, false)
		var leaked := int(p.get("leak_mp")) - before
		var gain := int(p.get("over_gain"))
		var above := maxi(0, _mp(p, "shields") + leaked + _lock(p) - cap)
		off += 0 if gain == int(GAIN_PM[mini(16, above * 16 / cap)]) else 1
		if first.is_empty():
			first = [gain, leaked, int(p.get("leak_ms")) / 60]
		low = mini(low, gain)
		@warning_ignore("integer_division")
		_cell(p, "shields").call("unlock", cap / 100)
		ticks += 1
	_check(name, start and first.size() == 3 and first[0] == 500 and first[1] == first[2] and first[1] > 0 and off == 0 and _lock(p) == 0 and low < 500,
		"start %s, first tick [gain, leaked, full] %s, %d of %d ticks off the sum, lowest gain %d, locked %d" % [start, first, off, ticks, low, _lock(p)])


# --- the key, the click, the sizes, the recording ------------------------------------------------------

## One press of `action` by the human, carried out by one tick of ship `s`; returns the overcharged system.
func _key_tick(s: Ship, action: String) -> int:
	world.speed.tap(action)
	world.speed.step()
	_step(s)
	return _on(_p(s))


func _k1() -> void:
	var name := "k1 key 4 overcharges the picked system, again stops it, on another pick moves it; not with the wheel held"
	if _none(name):
		return
	var s := _fly_human("fighter")
	var p := _p(s)
	var got: Array = [_key_tick(s, "energy_balanced"), _key_tick(s, "energy_balanced"), _key_tick(s, "energy_shields"),
		_key_tick(s, "energy_balanced"), _key_tick(s, "energy_thrusters"), _key_tick(s, "energy_balanced")]
	world.wheel_hold = true
	got.append(_key_tick(s, "energy_balanced"))
	world.wheel_hold = false
	var word := int(p.call("priority_word"))
	_retire(s)
	# Mode 3: the real key is the command card's; out of it the same press is the ship's.
	var t := _fly_human("fighter")
	var pressed: Array = []
	for card: bool in [true, false]:
		world.view_open = card
		Input.action_press("energy_balanced")
		world.speed.step(world.mode3())
		_step(t)
		pressed.append([world.mode3(), _on(_p(t))])
		Input.action_release("energy_balanced")
	world.view_open = false
	_retire(t)
	# A frame on, so the real press above is no longer "just pressed".
	await _frames(2)
	# Docked there is no ship: the press reaches none, and nothing of it waits for the next launch.
	var h := world.human
	h.ship = null
	h.state = "docked"
	world.speed.tap("energy_balanced")
	world.speed.step()
	var u := _fly_human("fighter")
	world.speed.step()
	_step(u)
	var docked := _on(_p(u))
	_retire(u)
	_check(name, got == [0, -1, -1, 1, 1, 2, 2] and word == 0 and pressed == [[true, -1], [false, 0]] and docked == -1,
		"%s, in mode 3 and out %s, after a press while docked %d" % [got, pressed, docked])


## A real left click at `at` of the screen: the mouse moved there, pressed and let go.
func _mouse_click(at: Vector2) -> void:
	var move := InputEventMouseMotion.new()
	move.position = at
	move.global_position = at
	get_viewport().push_input(move, true)
	for down: bool in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		if down:
			ev.button_mask = MOUSE_BUTTON_MASK_LEFT
		ev.position = at
		ev.global_position = at
		get_viewport().push_input(ev, true)


func _k2() -> void:
	var name := "k2 a real click on the button overcharges the picked system and again stops it, in mode 3 too"
	if _none(name):
		return
	var s := _fly_human("fighter")
	await _frames(15)
	var status := _status()
	var box: Rect2 = (load(PANEL_PATH) as GDScript).get_script_constant_map().get("OVER", Rect2())
	var at: Vector2 = status.get_global_transform_with_canvas() * box.get_center()
	var part := status.part_at(box.get_center())
	_mouse_click(at)
	await _frames(2)
	world.speed.step()
	_step(s)
	var first := _on(_p(s))
	status.click_part("overcharge", MOUSE_BUTTON_RIGHT)
	world.speed.step()
	_step(s)
	var right := _on(_p(s))
	# In mode 3 the same real click, through the readout's own input (no frame between: a pilot's HUD shuts the view).
	world.view_open = true
	var open := world.mode3()
	_mouse_click(at)
	world.speed.step(true)
	_step(s)
	var second := _on(_p(s))
	world.view_open = false
	_check(name, part == "overcharge" and first == 0 and right == 0 and open and second == -1, "part %s, clicked %d, right-clicked %d, mode 3 %s, clicked there %d" % [part, first, right, open, second])
	_retire(s)


func _k3() -> void:
	var name := "k3 the widest texts fit: the button, the main bar in a Vent, the name with its chevrons and marks, a pool above 100%"
	if _none(name):
		return
	var panel := load(PANEL_PATH) as GDScript
	var bad: Array = []
	for damage: String in ["off", "on"]:
		var kept: Variant = Game.variants.get("damage_model")
		Game.variants["damage_model"] = damage
		var s := _fly_human("battlecruiser")
		await _frames(15)
		var font: Font = _status().font
		var k := panel.get_script_constant_map()
		var main: Rect2 = k["MAIN"]
		var box: Rect2 = k["OVER"]
		var size := int(k["TEXT_SIZE"])
		var width := func(text: String) -> float: return font.get_string_size(text, HORIZONTAL_ALIGNMENT_LEFT, -1, size).x
		var label: String = _ui(PANEL_PATH, "over_text", [])
		if label != "Overcharge (4)" or font.get_string_size(label, HORIZONTAL_ALIGNMENT_LEFT, -1, int(k["OVER_SIZE"])).x > box.size.x - 2.0:
			bad.append("button '%s'" % label)
		var vent: Rect2 = _ui(PANEL_PATH, "vent_box", [])
		if main.position.x + float(k["PAD"]) + width.call("Main 560 / 560") >= vent.end.x - width.call("Venting 9.9 s") or vent.end.x > main.end.x or main.end.x > box.position.x or box.end.x > 420.0:
			bad.append("main %s, vent %s, button %s" % [main, vent, box])
		for i in 3:
			var cell: Rect2 = _ui(PANEL_PATH, "cell_rect", [i])
			var marks: Rect2 = _ui(PANEL_PATH, "marks_rect", [i])
			var chevrons: Rect2 = _ui(PANEL_PATH, "chevrons_rect", [i, font])
			var text: String = _ui(PANEL_PATH, "name_text", [i])
			if chevrons.position.x < cell.position.x + float(k["PAD"]) + width.call(text) or chevrons.end.x > marks.position.x or chevrons.size != Vector2(9.0, 5.0):
				bad.append("cell %d '%s': chevrons %s, marks %s" % [i, text, chevrons, marks])
			var bar: Rect2 = _ui(PANEL_PATH, "bar_rect", [i])
			if float(k["PAD"]) + width.call("280 / 140") > bar.size.x:
				bad.append("bar %d" % i)
		_retire(s)
		Game.variants["damage_model"] = kept if kept != null else "off"
	_check(name, bad.is_empty(), str(bad.slice(0, 6)))


func _k4() -> void:
	var name := "k4 the o word: written only with a request, read in any mix with p and v, applied and gone in the next tick"
	if _none(name):
		return
	var c := ShipControls.new()
	var plain := HumanLines.controls_body(c)
	c.priority_request = 27
	c.vent = true
	c.set("over_request", 2)
	var full := HumanLines.controls_body(c)
	var d := ShipControls.new()
	HumanLines.apply_controls(HumanLines.parse_controls(full), d)
	var read: Array = [d.priority_request, d.vent, d.get("over_request")]
	d.clear_edges()
	var gone: Array = [d.priority_request, d.vent, d.get("over_request")]
	var only := ShipControls.new()
	only.set("over_request", 0)
	var short := HumanLines.controls_body(only)
	var vec := HumanLines.parse_controls(short)
	var old := HumanLines.parse_controls("100 200 = 1 0 64 -1 -1 p27")
	# The words are found by their letter, without a Vent and in the other order too.
	var short_one := HumanLines.parse_controls("100 200 = 1 0 64 -1 -1 p27 o2")
	var turned := HumanLines.parse_controls("100 200 = 1 0 64 -1 -1 o2 p27 v")
	var mixed: Array = [short_one.get("priority"), short_one.get("over"), short_one.get("vent"), turned.get("priority"), turned.get("over"), turned.get("vent")]
	# A damaged recording's word past the three systems is taken as the last of them.
	var s := _launch("fighter", true)
	s.controls.set("over_request", 7)
	_step(s)
	var clamped := _on(_p(s))
	_retire(s)
	_check(name, not plain.contains(" o") and full.ends_with(" p27 v o2") and read == [27, true, 2] and gone == [-1, false, -1]
		and short.ends_with("-1 -1 o0") and vec.get("over") == 0 and vec.get("priority") == -1 and vec.get("vent") == false and old.get("over") == -1 and mixed == [27, 2, false, 27, 2, true] and clamped == 2,
		"'%s', read %s, gone %s, '%s' %s, old %s, mixed %s, o7 %d" % [full, read, gone, short, vec.get("over"), old.get("over"), mixed, clamped])


func _a4() -> void:
	var name := "a4 --no-overcharge=team1: only team 0 overcharges; without the option the header's words are the old ones"
	if _none(name):
		return
	var before := OrderLog.opts_word()
	var got: Array = []
	var words: Array = []
	for value: Variant in ["team1", "team0", true]:
		Game.options["no-overcharge"] = value
		words.append(OrderLog.opts_word().contains("no-overcharge"))
		for team in 2:
			var s := _launch("fighter", true, team)
			_over(_p(s), 0)
			got.append(_on(_p(s)))
			_retire(s)
	Game.options.erase("no-overcharge")
	var listed := ReplayOptions.SIM_OPTIONS.has("no-overcharge")
	_check(name, got == [0, -1, -1, 0, -1, -1] and words == [true, true, true] and listed and OrderLog.opts_word() == before,
		"%s, words %s, listed %s, '%s' then '%s'" % [got, words, listed, before, OrderLog.opts_word()])


# --- the computer pilots -------------------------------------------------------------------------------

## The facts of a think of brain `b` for ship `s`: the target (or none), its state, the hull's share and a hit just now or long ago.
func _facts(b: PilotAI, s: Ship, foe: Ship, state: String = "lane", hull: float = 1.0, hit: bool = false) -> void:
	b.state = state
	s.hull = s.hull_max * hull
	s.last_damage_time = world.time if hit else -999.0
	b.target = foe
	b.goal = s.global_position + Vector2(100.0, 0.0)


## One think of brain `b` for ship `s` at tick `tick` with the main pool at `pct` per cent: what it asks of overcharge
## (-1: nothing, 0: off, 1 to 3: a system).
func _asks_over(b: PilotAI, s: Ship, tick: int, pct: int) -> int:
	world.tick_count = tick
	var p := _p(s)
	_set_mp(p, "main", _cap(p, "main") * pct / 100)
	s.controls.set("over_request", -1)
	b.systems.set_energy_and_shields(s)
	return int(s.controls.get("over_request"))


## Leave every shield zone of `s` with `share` of its cap, long after the last hit.
func _shields_at(s: Ship, share: float) -> void:
	for z in 4:
		s.shields.values[z] = s.shields.cap(z) * share
	s.shields.since_hit = 99.0


## The farthest reach of a gun of `s` that pays energy.
func _paying_reach(s: Ship) -> float:
	var reach := 0.0
	for m: WeaponMount in s.mounts:
		if float(m.def.get("energy", 0.0)) > 0.0:
			reach = maxf(reach, m.reach * s.range_mult)
	return reach


func _a1() -> void:
	var name := "a1 a computer pilot's overcharge at its edges: on from 50% of main, kept down to 25%, off below that at once; guns by reach, shields when nobody is near"
	if _none(name):
		return
	var was := world.tick_count
	var s := _launch("fighter", true)
	var p := _p(s)
	var foe := _foe(s, AHEAD)
	var b := PilotAI.new(world, s.profile)
	b.skill = 0.0
	var t := was + 1000
	_facts(b, s, foe)
	var got: Array = [_asks_over(b, s, t, 49), _asks_over(b, s, t, 51)]
	_over(p, 0)
	got.append_array([_asks_over(b, s, t + 20, 51), _asks_over(b, s, t + 40, 26), _asks_over(b, s, t + 60, 24)])
	_over(p, 0)
	got.append_array([_asks_over(b, s, t + 200, 51), _asks_over(b, s, t + 220, 49), _asks_over(b, s, t + 225, 26)])
	_over(p, 0)
	_facts(b, s, foe, "retreat")
	got.append(_asks_over(b, s, t + 230, 100))
	_over(p, 0)
	_facts(b, s, foe, "retreat", 1.0, true)
	got.append(_asks_over(b, s, t + 240, 100))
	_over(p, -1)
	# Guns by reach: just inside and just outside a paying gun's reach and the lead.
	var reach := _paying_reach(s)
	var far: Array = []
	for off: float in [1400.0, 1600.0]:
		var fresh := PilotAI.new(world, s.profile)
		_hold(foe, _mid + Vector2(reach + off + foe.radius, 0.0))
		world.registry.rebuild_hashes()
		_facts(fresh, s, foe)
		far.append(_asks_over(fresh, s, t + 1000, 100))
	# Shields: under 80% with nobody near; not at 90%, not with an enemy near.
	_retire(foe)
	var shields: Array = []
	for share: float in [0.7, 0.9]:
		var fresh := PilotAI.new(world, s.profile)
		_facts(fresh, s, null)
		_shields_at(s, share)
		shields.append(_asks_over(fresh, s, t + 2000, 100))
	var near := _foe(s, Vector2(0.0, 2000.0))
	var last := PilotAI.new(world, s.profile)
	_facts(last, s, null)
	_shields_at(s, 0.7)
	shields.append(_asks_over(last, s, t + 3000, 100))
	_retire(near)
	_retire(s)
	world.tick_count = was
	_check(name, got == [-1, 1, -1, -1, 0, -1, -1, -1, 0, 0] and far == [1, -1] and shields == [2, -1, -1], "guns %s, by reach %s (reach %.0f), shields %s" % [got, far, reach, shields])


func _a2() -> void:
	var name := "a2 a target that comes and goes: at most 5 switches in 10 s"
	if _none(name):
		return
	var was := world.tick_count
	var s := _launch("fighter", true)
	var p := _p(s)
	var foe := _foe(s, AHEAD)
	var b := PilotAI.new(world, s.profile)
	var switches := 0
	var thinks := 0
	for t in range(0, 600, 15):
		_facts(b, s, foe if thinks % 2 == 0 else null)
		_shields_at(s, 1.0)
		var asked := _asks_over(b, s, was + 1000 + t, 100)
		thinks += 1
		if asked >= 0:
			_over(p, asked - 1)
			switches += 1
	_retire(foe)
	_retire(s)
	world.tick_count = was
	_check(name, switches >= 1 and switches <= 5 and thinks == 40, "%d switches in %d thinks" % [switches, thinks])


func _a3() -> void:
	var name := "a3 a wingman, a bought squadron's ship, the stand-in and the deputy's brain overcharge alike, whatever their skill"
	if _none(name):
		return
	var was := world.tick_count
	var s := _launch("fighter", true)
	var p := _p(s)
	var foe := _foe(s, AHEAD)
	var brains := {"wingman": WingmanAI.new(world, s.profile), "squadron": SquadronBrain.new(world, s.profile), "stand-in": PilotAI.new(world, s.profile), "deputy": PilotAI.new(world, s.profile)}
	var got := {}
	for who: String in brains:
		var b: PilotAI = brains[who]
		b.skill = 0.0
		_over(p, -1)
		_facts(b, s, foe)
		var on := _asks_over(b, s, was + 1000, 100)
		_over(p, 0)
		got[who] = [on, _asks_over(b, s, was + 1001, 24)]
	_retire(foe)
	_retire(s)
	world.tick_count = was
	var bad: Array = got.keys().filter(func(who: String) -> bool: return got[who] != [1, 0])
	_check(name, got.size() == 4 and bad.is_empty(), "%s" % [got])


func _a6() -> void:
	var name := "a6 a main pool moving between 45 and 55% for 20 s: one switch"
	if _none(name):
		return
	var was := world.tick_count
	var s := _launch("fighter", true)
	var p := _p(s)
	var foe := _foe(s, AHEAD)
	var b := PilotAI.new(world, s.profile)
	var switches := 0
	var seen := [100, 0]
	for t in range(0, 1200, 15):
		var pct := roundi(50.0 + 5.0 * sin(TAU * t / 240.0))
		seen = [mini(seen[0], pct), maxi(seen[1], pct)]
		_facts(b, s, foe)
		_shields_at(s, 1.0)
		var asked := _asks_over(b, s, was + 1000 + t, pct)
		if asked >= 0:
			_over(p, asked - 1)
			switches += 1
	var last := _on(p)
	_retire(foe)
	_retire(s)
	world.tick_count = was
	_check(name, switches == 1 and last == 0 and seen == [45, 55], "%d switches, ends on %d, main %s" % [switches, last, seen])


## Would a fresh pilot's brain overcharge the guns of `s` now, fighting `foe` with a full main pool?
func _guns_asked(s: Ship, foe: Ship, tick: int) -> int:
	var b := PilotAI.new(world, s.profile)
	_facts(b, s, foe)
	_shields_at(s, 1.0)
	return _asks_over(b, s, tick, 100)


func _a7() -> void:
	var name := "a7 a gun that is knocked out is no reason to overcharge the guns"
	if _none(name):
		return
	var was := world.tick_count
	var kept: Variant = Game.variants.get("damage_model")
	Game.variants["damage_model"] = "on"
	var s := _launch("destroyer", true)
	Game.variants["damage_model"] = kept if kept != null else "off"
	var foe := _foe(s, AHEAD)
	var paying: Array = []
	for i in s.mounts.size():
		if s.parts != null and float(s.mounts[i].def.get("energy", 0.0)) > 0.0 and i < s.parts.mount_part.size() and s.parts.mount_part[i] >= 0:
			paying.append(int(s.parts.mount_part[i]))
	var got: Array = [_guns_asked(s, foe, was + 1000)]
	for part: int in paying:
		s.parts.offline[part] = 1
	got.append(_guns_asked(s, foe, was + 1001))
	if not paying.is_empty():
		s.parts.offline[paying[0]] = 0
	got.append(_guns_asked(s, foe, was + 1002))
	_retire(foe)
	_retire(s)
	world.tick_count = was
	_check(name, not paying.is_empty() and got == [1, -1, 1], "%d paying parts, asked %s" % [paying.size(), got])


func _a8() -> void:
	var name := "a8 no overcharge of the guns while a Destroyer's double fire runs"
	if _none(name):
		return
	var was := world.tick_count
	var s := _launch("destroyer", true)
	var foe := _foe(s, AHEAD)
	var got: Array = [_guns_asked(s, foe, was + 1000)]
	s.special_t = 5.0
	got.append(_guns_asked(s, foe, was + 1001))
	s.special_t = 0.0
	got.append(_guns_asked(s, foe, was + 1002))
	_retire(foe)
	_retire(s)
	world.tick_count = was
	_check(name, got == [1, -1, 1], "asked %s" % [got])


# --- what an enemy sees --------------------------------------------------------------------------------

## The chevrons of system `which` on a ring of radius 100, one world unit to the pixel, the ship facing east.
func _lines(which: int) -> Array:
	return _ui(VISUAL_PATH, "over_lines", [which, 100.0, 1.0, 0.0])


## Is every point of chevron `line` on side `axis` of the ship (+x ahead, +y to starboard), beyond the ring?
func _beyond(line: PackedVector2Array, axis: Vector2) -> bool:
	for pt in line:
		if pt.dot(axis) <= 100.0:
			return false
	return line.size() == 3


func _a5() -> void:
	var name := "a5 the amber chevrons from 150% of the overcharged pool on: nose for guns, sides for shields, stern for engines; none in fog"
	if _none(name):
		return
	var me := _fly_human("fighter")
	await _frames(5)
	var s := _launch("fighter", true, 1 - me.team, _mid + Vector2(500.0, 0.0))
	s.visible_mask |= 1 << me.team
	s.visible = true
	var p := _p(s)
	var mark :=func() -> int: return int(_ui(VISUAL_PATH, "over_mark", [s]))
	var fill := func(which: String, pct: int) -> void: _set_mp(p, which, _cap(p, which) * pct / 100)
	var got: Array = [mark.call()]
	var vis := s.get_node_or_null("Visual")
	_over(p, 0)
	fill.call("guns", 149)
	got.append(mark.call())
	var quiet := vis != null and not bool(vis.call("_wants_live", 1.0))
	fill.call("guns", 151)
	got.append(mark.call())
	var live := vis != null and bool(vis.call("_wants_live", 1.0))
	# Drawn while the ship is seen, not while the fog hides it.
	await _frames(4)
	var seen_n := int(vis.get("chevron_draws")) if vis != null else 0
	s.visible_mask &= ~(1 << me.team)
	s.visible = false
	await _frames(4)
	var hid_n := int(vis.get("chevron_draws")) - seen_n if vis != null else -1
	s.visible_mask |= 1 << me.team
	s.visible = true
	_over(p, -1)
	got.append(mark.call())
	_over(p, 1)
	# 151% as held and locked together, of which only 51% is held: the chevrons take the gain's own sum.
	fill.call("shields", 151)
	_cell(p, "shields").call("lock", _cap(p, "shields"))
	got.append(mark.call())
	_over(p, 2)
	fill.call("engines", 151)
	got.append(mark.call())
	var plain := _launch("fighter", false, 1 - me.team, _mid + Vector2(700.0, 0.0))
	got.append(int(_ui(VISUAL_PATH, "over_mark", [plain])))
	var nose := _lines(0)
	var sides := _lines(1)
	var stern := _lines(2)
	var placed := nose.size() == 2 and sides.size() == 2 and stern.size() == 2 \
		and _beyond(nose[0], Vector2.RIGHT) and _beyond(nose[1], Vector2.RIGHT) \
		and _beyond(sides[0], Vector2.UP) and _beyond(sides[1], Vector2.DOWN) \
		and _beyond(stern[0], Vector2.LEFT) and _beyond(stern[1], Vector2.LEFT)
	_retire(plain)
	_retire(s)
	_retire(me)
	_check(name, got == [-1, -1, 0, -1, 1, 2, -1] and quiet and live and seen_n > 0 and hid_n == 0 and placed,
		"marks %s, quiet at 149%% %s, live at 151%% %s, drawn %d then %d in fog, placed %s" % [got, quiet, live, seen_n, hid_n, placed])


# --- the words -----------------------------------------------------------------------------------------

func _w1() -> void:
	var name := "w1 the words: the button and its hovers, the key list, the help and the Destroyer's ability"
	if _none(name):
		return
	var s := _fly_human("destroyer")
	await _frames(15)
	var p := _p(s)
	var pc := s.controller as PlayerController
	var got := PackedStringArray([str(_ui(PANEL_PATH, "over_text", []))])
	for i in 3:
		pc.energy_pick = i
		got.append(PoolPanel.tooltip(s, "overcharge"))
	_over(p, 0)
	for i in 2:
		pc.energy_pick = i
		got.append(PoolPanel.tooltip(s, "overcharge"))
	got.append(str(ShipStatus.ability_line(s).get("text", "")).get_slice(":", 0))
	for entry: Array in HelpPanel.page_entries("Flying"):
		if str(entry[0]) == "Power":
			got.append(str(entry[1]).get_slice("\n", str(entry[1]).get_slice_count("\n") - 1))
	var tail := " fills their pool up to 200%. Up to 50% "
	var after := ", but it leaks energy all the time. One system at a time."
	var want := PackedStringArray(["Overcharge (4)",
		"Overcharge guns (4):" + tail + "faster fire" + after,
		"Overcharge shields (4):" + tail + "faster refill" + after,
		"Overcharge engines (4):" + tail + "more push, same top speed" + after,
		"Overcharge is on: guns. Click to stop.",
		"Overcharge is on: guns. Click to move it to shields.",
		"Double fire",
		"4 · Overcharge the system you picked, up to 200%: guns fire, shields refill or engines push up to 50% faster. It leaks energy the whole time: switch it off when you don't need it.",
	])
	for t in got:
		print("WORD w1 %s" % t)
	var wrong: Array = []
	for i in want.size():
		if i >= got.size() or got[i] != want[i]:
			wrong.append(i)
	var keys := KeyMapText.help_text()
	var route := str(KeyMap.row("flying", "energy_balanced").get("route", ""))
	var rows := keys.contains("Overcharge the picked system | 4 |") and route == "Overcharge button on the readout" and not keys.contains("unavailable\nRaise")
	_retire(s)
	var t := world.human_team
	var kept := _off_for(t)
	var battery := _fly_human("destroyer")
	_restore(t, kept)
	var old := str(ShipStatus.ability_line(battery).get("text", "")).get_slice(":", 0)
	_retire(battery)
	_check(name, wrong.is_empty() and got.size() == want.size() and rows and old == "Overcharge", "%d texts, wrong: %s; key rows %s; without pools '%s'" % [got.size(), wrong, rows, old])
