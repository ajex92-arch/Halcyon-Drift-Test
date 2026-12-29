extends "res://tests/pools1_check.gd"
## WHAT THIS IS: the check of the energy pools' Vent and of the shields' lockout (rule variant energy_pools "on"): a Vent
## feeds the main pool alone, half again as fast, until it is full; blocked shield hits lock part of the shields' pool; a
## hit that needs more than the pool holds takes the shields off for a while; a recording carries the Vent; the readout,
## the ring and the help say so; computer pilots vent by their own rule. With the switch off nothing changes. It prints one PASS or FAIL line for each case, a "VALUE" line for each thing that must be
## equal on two builds, and "pools4_check: N failures (M checks)".
##
## HOW IT WORKS: set up as pools1_check, whose helpers it uses: it freezes the match and works real ships and pools by
## hand, tick by tick. The new things are reached only by get() and call(), so on a build without them every case fails on
## its own line. With the switch off it runs the o cases, with --variant=energy_pools:on the v, k, r, s (screen) and a
## (computer pilot) cases.
##
## HOW TO RUN IT ("godot" is the Godot console program, started from the folder that holds remake/):
##   godot --headless --path remake --fixed-fps 60 -- --auto --role=pilot --force-hud --seed=7 --test=pools4_check
##   the same with --variant=energy_pools:on
##
## WHO USES IT: main.gd loads it for --test=pools4_check (it calls setup()).

## How many cases a run with the switch off makes, and one with it on.
const EXPECTED_OFF := 4
const EXPECTED_ON := 24
## The readout's two parts, reached by load() so a build without the new functions fails case by case.
const PANEL_PATH := "res://scripts/ui/pool_panel.gd"
const STATUS_PATH := "res://scripts/ui/ship_status.gd"
## A Vent from an empty main pool with full system pools lasts this many ticks (one either way).
const VENT_TICKS := {"scout": 134, "fighter": 154, "lance": 150, "bomber_light": 184, "bomber": 219, "bomber_heavy": 255,
	"logistics": 273, "support": 240, "flak": 320, "ion": 294, "destroyer": 343, "battlecruiser": 400}
## In such a Vent, with every gun and full thrust held, the seconds until [a gun, the engines] first go short (NEVER:
## not before the Vent ends).
const DRY := {"scout": [NEVER, NEVER], "fighter": [1.8, NEVER], "lance": [1.6, NEVER], "bomber_light": [NEVER, NEVER],
	"bomber": [NEVER, 2.7], "bomber_heavy": [3.8, 3.2], "logistics": [4.0, 3.4], "support": [NEVER, 3.0], "flak": [NEVER, 4.0],
	"ion": [NEVER, 3.7], "destroyer": [2.9, 4.3], "battlecruiser": [1.5, 5.0]}
## Boosting instead of thrust, the seconds until the engines go short, for the hulls with a booster.
const DRY_BOOST := {"scout": 0.8, "fighter": 0.8, "lance": 0.9, "bomber_light": 0.8}


## main.gd calls this once, right after the World is built.
func setup(w: World) -> void:
	get_tree().root.size = Vector2i(1280, 720)
	super.setup(w)


## Run the cases of this side of the switch, print the verdict and quit.
func _run() -> void:
	for _i in 30:
		await get_tree().process_frame
	world.asteroids.alive.fill(0)
	world.asteroids.queries.reset_clear()
	var on := Game.variant_for(world.human_team, "energy_pools") == "on"
	print("pools4_check: energy pools %s" % ("on" if on else "off"))
	if on:
		_case_v1()
		_case_v2()
		_case_v3()
		_case_v4()
		_case_v5()
		_case_k1()
		_case_k2()
		_case_k3()
		_case_k4()
		_case_k5()
		_case_k6()
		_case_k7()
		_case_k8()
		_case_k9()
		_case_k10()
		_case_k11()
		_case_r1()
		await _case_s1()
		await _case_s2()
		await _case_s3()
		_case_s4()
		_case_s5()
		_case_a1()
		_case_a2()
	else:
		await _case_o1()
		_case_o2()
		_case_o3()
		_case_o4()
	var wanted := EXPECTED_ON if on else EXPECTED_OFF
	if checks != wanted:
		failures += 1
		print("FAIL count: %d cases ran, %d wanted" % [checks, wanted])
	print("pools4_check: %d failures (%d checks)" % [failures, checks])
	get_tree().quit()


## On a build whose pools know no Vent a case fails here, on its own name; true then.
func _lacking(name: String) -> bool:
	if _no_switch(name):
		return true
	if _make("fighter").has_method("start_vent"):
		return false
	_check(name, false, "this build's pools have no vent")
	return true


## The pools of ship `s`.
func _p(s: Ship) -> Object:
	return s.get("pools")


## The locked part of the shields' pool of `p`, in thousandths.
func _lock(p: Object) -> int:
	return int(_cell(p, "shields").get("lock_mp"))


## Is `p` in a Vent?
func _venting(p: Object) -> bool:
	return bool(p.get("venting"))


## The ticks of lockout left in `p`.
func _dark(p: Object) -> int:
	return int(p.get("dark_left"))


## One tick of ship `s` at its spot.
func _step(s: Ship, at: Vector2 = Vector2.INF) -> void:
	_hold(s, _mid if at == Vector2.INF else at)
	s.sim_update(DT)


## One tick of ship `s` with the Vent pressed.
func _press(s: Ship) -> void:
	s.controls.vent = true
	_step(s)


## Hit ship `s`'s shield with `raw` points with the hit zone made whole first, so the shield surely blocks.
func _hit_whole(s: Ship, raw: float) -> void:
	s.shields.values[0] = s.shields.cap(0)
	s.shields.gate_left[0] = 0.0
	_hit(s, raw)


## How many ticks ship `s` stays dark from here, the tick just run counted.
func _dark_ticks(s: Ship) -> int:
	var n := 0
	while s.shields.dark and n < 3000:
		n += 1
		_step(s)
	return n


## The human's own ship of hull `hid`, launched anew, flown by a PlayerController.
func _fly_human(hid: String) -> Ship:
	var h := world.human
	if h.ship != null and is_instance_valid(h.ship):
		_retire(h.ship)
	h.ship = null
	h.state = "docked"
	h.hull_id = hid
	var s := world.launch(h)
	if not (s.controller is PlayerController):
		s.controller = PlayerController.new(world)
	_hold(s, _mid)
	world.registry.rebuild_hashes()
	return s


## Switch the pools off for team `t` by name; returns what _restore() puts back.
func _off_for(t: int) -> Array:
	var kept: Array = [(Game.team_variants[t] as Dictionary).duplicate(), Game.team_variants_given]
	Game.team_variants[t] = {"energy_pools": "off"}
	Game.team_variants_given = true
	return kept


## Put team `t`'s own rules back.
func _restore(t: int, kept: Array) -> void:
	Game.team_variants[t] = kept[0]
	Game.team_variants_given = kept[1]


# --- with the switch off -------------------------------------------------------------------------------

func _case_o1() -> void:
	var s := _fly_human("fighter")
	for _i in 15:
		await get_tree().process_frame
	var page := "\n".join(HelpPanel.page_entries("Flying").map(func(e: Array) -> String: return "%s\n%s" % [e[0], e[1]]))
	var hud := get_tree().root.find_child("Hud", true, false) as Hud
	var hover := ""
	if hud != null and hud.status != null:
		hover = hud.status._get_tooltip(ShipStatus.vent_rect().get_center())
	print("VALUE o1 %s %d %s" % [page.md5_text(), page.length(), hover])
	_check("o1 the Flying page and the Vent hover have their text", page.length() > 500 and hover.begins_with("Vent the energy"), hover)
	_retire(s)


func _case_o2() -> void:
	var c := ShipControls.new()
	c.aim_point = Vector2(100.0, 200.0)
	c.face_point = c.aim_point
	c.vent = true
	var body := HumanLines.controls_body(c)
	print("VALUE o2 %s" % body)
	_check("o2 a Vent without a priority request writes its v", body == "100 200 = 0 0 64 -1 -1 v", body)


func _case_o3() -> void:
	var s := _launch("fighter", false)
	_hit(s, 334.0)
	_step(s)
	var locked := s.overload_left
	_press(s)
	print("VALUE o3 %.4f %.4f %s" % [locked, s.energy.hard, s.venting])
	_check("o3 a battery Fighter: a 334 hit starts its lockout, a Vent press in it is refused", locked > 0.0 and not s.venting and s.get("pools") == null, "lockout %.4f" % locked)
	_retire(s)


func _case_o4() -> void:
	var s := _launch("fighter", false)
	s.energy.value = s.energy.max_value * 0.5
	_press(s)
	var started := s.venting
	var n := 0
	while s.venting and n < 3000:
		n += 1
		_step(s)
	print("VALUE o4 %d %.4f" % [n, s.energy.value])
	_check("o4 a battery Fighter with half its battery spent: the Vent starts and ends by itself", started and n > 30 and not s.venting, "%d ticks" % n)
	_retire(s)


# --- the Vent ------------------------------------------------------------------------------------------

func _case_v1() -> void:
	var name := "v1 all twelve hulls, main empty: the Vent's ticks, no system pool gains in it, an emptied one does in the tick after"
	if _lacking(name):
		return
	var bad: Array = []
	var got := PackedStringArray()
	for hid: String in Ships.HULLS:
		var p := _make(hid)
		_empty(p, ["main", "guns"])
		p.call("start_vent")
		var n := 0
		while _venting(p) and n < 2000:
			var before := _four(p)
			p.call("tick", false, true)
			n += 1
			var after := _four(p)
			for i in [1, 2, 3]:
				if after[i] > before[i]:
					bad.append("%s: pool %d gained at %d" % [hid, i, n])
		var full := _mp(p, "main") == _cap(p, "main")
		p.call("tick", false, true)
		got.append("%s %d" % [hid, n])
		if absi(n - int(VENT_TICKS[hid])) > 1 or not full or _mp(p, "guns") <= 0:
			bad.append("%s: %d ticks, main full %s, guns after %d" % [hid, n, full, _mp(p, "guns")])
	print("v1 ticks: %s" % ", ".join(got))
	_check(name, bad.is_empty(), str(bad.slice(0, 8)))


## Drive the pools of `hid` through a Vent from an empty main pool, `guns` held on their triggers and full thrust (or the
## boost) held: the seconds at which [a gun, the engines] first went short, NEVER if not in the Vent.
func _vent_drive(hid: String, guns: Array, boost: bool) -> Array:
	var p := _make(hid)
	_empty(p, ["main"])
	p.call("start_vent")
	var state: Array = []
	for _g in guns:
		state.append([0.0, 0])
	var drain := float(Handling.row(hid)["boost_drain"]) / 60.0
	var out := [NEVER, NEVER]
	var n := 0
	while _venting(p) and n < 2000:
		n += 1
		p.call("tick", false, true)
		var t := (n - 1) / 60.0
		if boost:
			if not bool(_cell(p, "engines").call("spend", drain)) and out[1] == NEVER:
				out[1] = t
		elif int(p.call("pay_thrust", 1.0)) < 980 and out[1] == NEVER:
			out[1] = t
		if not _shoot(p, guns, state) and out[0] == NEVER:
			out[0] = t
	return out


func _case_v2() -> void:
	var name := "v2 all twelve hulls in a Vent, guns and thrust held: the seconds until a gun or the engines go short (0.3 either way)"
	if _lacking(name):
		return
	var bad: Array = []
	for hid: String in Ships.HULLS:
		var guns := _guns_of(hid)
		var got := _vent_drive(hid, guns, false)
		var want: Array = DRY[hid]
		var line := "%s: guns %s, engines %s" % [hid, _secs(got[0]), _secs(got[1])]
		for i in 2:
			if (float(want[i]) == NEVER) != (float(got[i]) == NEVER) or absf(float(got[i]) - float(want[i])) > 0.3:
				bad.append("%s %s: %s for %s" % [hid, ["guns", "engines"][i], _secs(got[i]), _secs(want[i])])
		if DRY_BOOST.has(hid):
			var fast := float(_vent_drive(hid, guns, true)[1])
			line += ", boosting %s" % _secs(fast)
			if fast == NEVER or absf(fast - float(DRY_BOOST[hid])) > 0.3:
				bad.append("%s boosting: %s for %s" % [hid, _secs(fast), _secs(DRY_BOOST[hid])])
		print("v2 %s" % line)
	_check(name, bad.is_empty(), str(bad))


func _case_v3() -> void:
	var name := "v3 a Vent starts only with room in the main pool, switches nothing off, and a second press does not end it"
	if _lacking(name):
		return
	var s := _launch("fighter", true)
	var p := _p(s)
	p.call("fill")
	_press(s)
	var full_no := not _venting(p)
	p.call("fill")
	_empty(p, ["guns"])
	_press(s)
	var dry_yes := _venting(p)
	var n := 0
	while _venting(p) and n < 100:
		n += 1
		_step(s)
	p.call("fill")
	_set_mp(p, "main", _cap(p, "main") - 1)
	_press(s)
	var short_no := not _venting(p)
	p.call("fill")
	_set_mp(p, "main", 50000)
	_press(s)
	var started := _venting(p)
	var guns0 := int(_cell(p, "guns").get("out_mp"))
	var boosted := false
	var off := false
	s.special_cd = 0.0
	s.controls.special = true
	for i in 30:
		s.controls.fire = true
		s.controls.boost = true
		s.controls.forward = 1.0
		s.controls.vent = i == 10
		_step(s)
		boosted = boosted or s.boosting
		off = off or s.systems_off() or s.venting
	var works := int(_cell(p, "guns").get("out_mp")) > guns0 and boosted and s.special_cd > 0.0 and not off
	var still := _venting(p)
	_retire(s)
	var t := _launch("fighter", true)
	t.energy.value = 0.0
	_press(t)
	var old := not t.venting
	_retire(t)
	_check(name, full_no and dry_yes and n <= 2 and short_no and started and works and still and old,
		"full no %s, dry yes %s (%d ticks more), 1 short no %s, guns/boost/special work %s, still venting %s, old Vent stays off %s" % [full_no, dry_yes, n, short_no, works, still, old])


func _case_v4() -> void:
	var name := "v4 a bigger battery and reactor in the middle of a Vent with energy locked: held and locked keep their shares, the Vent ends"
	if _lacking(name):
		return
	var s := _launch("fighter", true)
	var p := _p(s)
	p.call("fill")
	_hit(s, 63.0)
	_step(s)
	_set_mp(p, "main", 40000)
	_press(s)
	var shares := func() -> Array:
		@warning_ignore("integer_division")
		return [_mp(p, "main") * 1000 / _cap(p, "main"), _mp(p, "shields") * 1000 / _cap(p, "shields"), _lock(p) * 1000 / _cap(p, "shields")]
	var before: Array = shares.call()
	s.modules.append("capacitor")
	s.recompute_stats()
	var after: Array = shares.call()
	var same := true
	for i in 3:
		same = same and absi(int(after[i]) - int(before[i])) <= 1
	var went_on := _venting(p) and _cap(p, "main") == 140000 and _lock(p) > 0
	var n := 0
	while _venting(p) and n < 600:
		n += 1
		_step(s)
	_check(name, same and went_on and not _venting(p), "shares %s then %s, went on %s, ended after %d more" % [before, after, went_on, n])
	_retire(s)


func _case_v5() -> void:
	var name := "v5 no boost starts by itself in a Vent; the key still boosts"
	if _lacking(name):
		return
	var s := _launch("fighter", true)
	var p := _p(s)
	var got: Array = [_auto(s)]
	_set_mp(p, "main", 60000)
	p.call("start_vent")
	got.append(_auto(s))
	s.controls.boost = true
	got.append(ShipFlight.boost_asked(s, s.controls, DT))
	_check(name, got == [true, false, true], str(got))
	_retire(s)


# --- locked energy and the lockout ---------------------------------------------------------------------

func _case_k1() -> void:
	var name := "k1 a 63 hit locks 4725 of a Fighter's shields' pool, and held plus locked never passes the pool's size"
	if _lacking(name):
		return
	var s := _launch("fighter", true)
	var p := _p(s)
	p.call("fill")
	_hit(s, 63.0)
	_step(s)
	var first := _lock(p)
	var most := 0
	for _i in 400:
		_step(s)
		most = maxi(most, _mp(p, "shields") + _lock(p))
	_check(name, first == 4725 and most <= _cap(p, "shields"), "locked %d, most held and locked %d of %d" % [first, most, _cap(p, "shields")])
	_retire(s)


func _case_k2() -> void:
	var name := "k2 locked energy clears in 44 ticks once the shield rests and not before; in a Vent at once, in 22"
	if _lacking(name):
		return
	var s := _launch("fighter", true)
	var p := _p(s)
	p.call("fill")
	_hit(s, 63.0)
	_step(s)
	var drops := 0
	var early := 0
	var waited := 0
	for _i in 600:
		var before := _lock(p)
		if before <= 0:
			break
		_step(s)
		var resting := s.shields.since_hit >= maxf(0.5, s.shields.delay + s.shield_delay_bonus)
		if _lock(p) < before:
			drops += 1
			early += 0 if resting else 1
		else:
			waited += 1
	var left := _lock(p)
	_retire(s)
	var t := _launch("fighter", true)
	var q := _p(t)
	q.call("fill")
	_hit(t, 63.0)
	_step(t)
	_set_mp(q, "main", 0)
	var held := _lock(q)
	_press(t)
	var on_press := _lock(q) == held and _venting(q)
	var fast := 0
	var at_once := true
	while _lock(q) > 0 and fast < 600:
		var before := _lock(q)
		_step(t)
		fast += 1
		at_once = at_once and _lock(q) < before
	_check(name, absi(drops - 44) <= 1 and early == 0 and waited > 0 and left == 0 and on_press and at_once and absi(fast - 22) <= 1,
		"resting: %d ticks after %d of waiting, %d early, %d left; in a Vent: not on the press %s, %d ticks, every one %s" % [drops, waited, early, left, on_press, fast, at_once])
	_retire(t)


func _case_k3() -> void:
	var name := "k3 a 334 hit: shields off 900 ticks, guns and boost work, the next hit costs the hull what it costs a ship with no shield"
	if _lacking(name):
		return
	var s := _launch("fighter", true)
	var bare := _launch("fighter", true, 1, _mid + Vector2(0.0, 900.0))
	var p := _p(s)
	p.call("fill")
	_hit(s, 334.0)
	_step(s)
	var n := 0
	var guns0 := int(_cell(p, "guns").get("out_mp"))
	var boosted := false
	var cost: Array = []
	while s.shields.dark and n < 3000:
		n += 1
		var busy := n >= 10 and n < 40
		s.controls.fire = busy
		s.controls.boost = busy
		s.controls.forward = 1.0 if busy else 0.0
		_step(s)
		boosted = boosted or s.boosting
		if n == 50:
			for z in 4:
				bare.shields.values[z] = 0.0
			for u: Ship in [s, bare]:
				var info := DamageInfo.new()
				info.amount = 40.0
				info.kind = Rules.W_TORP
				info.from_pos = u.global_position + Vector2(200.0, 0.0)
				var was := u.hull
				u.take_hit(info, info.amount)
				cost.append(was - u.hull)
	var works := int(_cell(p, "guns").get("out_mp")) > guns0 and boosted
	var same: bool = cost.size() == 2 and float(cost[0]) > 0.0 and is_equal_approx(float(cost[0]), float(cost[1]))
	_check(name, n == 900 and works and same, "%d ticks, guns and boost %s, hull lost %s" % [n, works, cost])
	_retire(s)
	_retire(bare)


func _case_k4() -> void:
	var name := "k4 a 100 hit on a shields' pool of 5 points: shields off 360 ticks"
	if _lacking(name):
		return
	var s := _launch("fighter", true)
	var p := _p(s)
	p.call("fill")
	_set_mp(p, "shields", 5000)
	_hit(s, 100.0)
	_step(s)
	var n := _dark_ticks(s)
	_check(name, n == 360, "%d ticks" % n)
	_retire(s)


func _case_k5() -> void:
	var name := "k5 shields that are off pay no upkeep; back on, they pay it again"
	if _lacking(name):
		return
	var s := _launch("fighter", true)
	var p := _p(s)
	p.call("fill")
	_hit(s, 334.0)
	_step(s)
	for z in 4:
		s.shields.values[z] = s.shields.cap(z)
	s.shields.since_hit = 100.0
	for _i in 120:
		_step(s)
	var held := _mp(p, "shields")
	var out0 := int(_cell(p, "shields").get("out_mp"))
	for _i in 120:
		_step(s)
	var unpaid := int(_cell(p, "shields").get("out_mp")) - out0
	var still := s.shields.dark
	_dark_ticks(s)
	var out1 := int(_cell(p, "shields").get("out_mp"))
	for _i in 60:
		_step(s)
	var paid := int(_cell(p, "shields").get("out_mp")) - out1
	_check(name, still and held > 1000 and unpaid == 0 and paid > 0, "off: %d held, %d taken in 120 ticks; on again: %d in 60" % [held, unpaid, paid])
	_retire(s)


func _case_k6() -> void:
	var name := "k6 a lockout in a Vent: each runs to its own end; a Vent starts in a lockout"
	if _lacking(name):
		return
	var s := _launch("fighter", true)
	var p := _p(s)
	_set_mp(p, "main", 0)
	_press(s)
	_set_mp(p, "shields", 5000)
	_hit(s, 100.0)
	_step(s)
	var vent_n := 1
	var dark_n := 0
	var first := _venting(p) and s.shields.dark
	while s.shields.dark and dark_n < 3000:
		dark_n += 1
		_step(s)
		if _venting(p):
			vent_n += 1
	_retire(s)
	var t := _launch("fighter", true)
	var q := _p(t)
	q.call("fill")
	_hit(t, 334.0)
	_step(t)
	_set_mp(q, "main", 50000)
	_press(t)
	var second := _venting(q) and t.shields.dark
	_check(name, first and dark_n == 360 and vent_n > 100 and vent_n < 200 and second, "both at once %s, off %d ticks, the Vent %d, a Vent started while off %s" % [first, dark_n, vent_n, second])
	_retire(t)


func _case_k7() -> void:
	var name := "k7 all twelve hulls, 600 ticks with hits and two Vents: made is what was taken, what is held more and what overflowed, every tick"
	if _lacking(name):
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
		var vents := 0
		var locked := 0
		for t in 600:
			if t == 60 or t == 330:
				_cell(p, "main").call("spend", _cap(p, "main") / 2000.0)
				if bool(p.call("can_vent")):
					p.call("start_vent")
					vents += 1
			p.call("tick", t % 120 < 60, true)
			if booster and t % 400 < 100:
				_cell(p, "engines").call("spend", drain)
			elif t % 400 < 300:
				p.call("pay_thrust", 0.7)
			if t % 200 < 150:
				_cell(p, "guns").call("spend", cost / 60.0)
			if t % 150 == 10:
				p.call("load_blocked", 40.0, float(Ships.HULLS[hid]["shield"]))
			p.call("clear_lock", t % 100 < 50)
			locked = maxi(locked, _lock(p))
			var stored := 0
			for n: int in _four(p):
				stored += n
			if int(p.get("made_mp")) != _spent(p) + (stored - start) + int(p.get("overflow_mp")) or _mp(p, "shields") + _lock(p) > _cap(p, "shields"):
				bad.append("%s at tick %d" % [hid, t])
				break
		if vents != 2 or locked <= 0:
			bad.append("%s: %d vents, most locked %d" % [hid, vents, locked])
	_check(name, bad.is_empty(), str(bad.slice(0, 8)))


func _case_k8() -> void:
	var name := "k8 two Fighters given the same 1,200 ticks of boost, fire, hits and Vents are equal at every tick"
	if _lacking(name):
		return
	var a := _launch("fighter", true, 1, _mid)
	var b := _launch("fighter", true, 1, _mid + Vector2(0.0, 900.0))
	var differ := 0
	var vent_ticks := 0
	var dark_ticks := 0
	for t in 1200:
		var seen: Array = []
		for i in 2:
			var s: Ship = [a, b][i]
			s.controls.fire = t % 300 < 200
			s.controls.boost = t % 500 < 250
			s.controls.forward = 1.0
			s.controls.vent = t == 100 or t == 800
			if t % 200 == 40:
				_hit(s, 40.0)
			if t == 600:
				_hit_whole(s, 334.0)
			_step(s, _mid + Vector2(0.0, 900.0 * i))
			var p := _p(s)
			seen.append([_four(p), _lock(p), _venting(p), _dark(p)])
		differ += 0 if seen[0] == seen[1] else 1
		vent_ticks += 1 if seen[0][2] else 0
		dark_ticks += 1 if int(seen[0][3]) > 0 else 0
	_check(name, differ == 0 and vent_ticks > 30 and dark_ticks > 300, "%d ticks differ, %d venting, %d off" % [differ, vent_ticks, dark_ticks])
	_retire(a)
	_retire(b)


func _case_k9() -> void:
	var name := "k9 a ship made whole and one launched after a death have no Vent, no lockout and nothing locked"
	if _lacking(name):
		return
	var spoil := func(u: Ship) -> bool:
		_set_mp(_p(u), "main", 50000)
		_hit_whole(u, 334.0)
		_press(u)
		return _venting(_p(u)) and _dark(_p(u)) > 0 and _lock(_p(u)) > 0
	var clear := func(u: Ship) -> bool:
		return not _venting(_p(u)) and _dark(_p(u)) == 0 and _lock(_p(u)) == 0 and not u.shields.dark
	var s := _launch("fighter", true)
	var spoiled: bool = spoil.call(s)
	s.fill_energy()
	var whole: bool = clear.call(s)
	var again: bool = spoil.call(s)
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
	var fresh: bool = t != null and _p(t) != null and clear.call(t)
	_check(name, spoiled and whole and again and fresh, "spoiled %s, made whole %s, spoiled again %s, new ship clear %s" % [spoiled, whole, again, fresh])
	if t != null:
		_retire(t)


func _case_k10() -> void:
	var name := "k10 the pools off for one team by name: its ship has none and its lockout is today's"
	if _lacking(name):
		return
	var kept := _off_for(1)
	var prof := PilotProfile.new("R%d" % world.profiles.size(), 1, 20 + world.profiles.size(), false)
	prof.hull_id = "fighter"
	world.profiles.append(prof)
	var s := world.launch(prof)
	_restore(1, kept)
	s.controller = null
	_hold(s, _mid)
	world.registry.rebuild_hashes()
	_hit(s, 334.0)
	_step(s)
	_check(name, _p(s) == null and absf(s.overload_left - 15.0) < 0.02 and s.shields.dark and s.energy.hard > 0.0, "pools %s, lockout %.3f" % [_p(s), s.overload_left])
	_retire(s)


func _case_k11() -> void:
	var name := "k11 on the last tick of a lockout a hit before the ship's tick passes; one after it is blocked and locks in the next"
	if _lacking(name):
		return
	var s := _launch("fighter", true)
	var p := _p(s)
	p.call("fill")
	_set_mp(p, "shields", 5000)
	_hit(s, 100.0)
	_step(s)
	var n := 0
	while _dark(p) > 1 and n < 3000:
		n += 1
		_step(s)
	var through := s.shields.absorb(0, 10.0)
	_step(s)
	var lit := not s.shields.dark
	s.shields.values[0] = s.shields.cap(0)
	s.shields.gate_left[0] = 0.0
	var blocked := s.shields.absorb(0, 10.0)
	var before := _lock(p)
	_step(s)
	_check(name, through == 10.0 and lit and blocked == 0.0 and before == 0 and _lock(p) == 750,
		"passed %.1f, lit %s, then passed %.1f, locked %d then %d" % [through, lit, blocked, before, _lock(p)])
	_retire(s)


# --- the recording -------------------------------------------------------------------------------------

func _case_r1() -> void:
	var name := "r1 a Vent press with pools is written p27 v, read, applied and gone in the next tick; a battery ship's line is unchanged"
	var c := ShipControls.new()
	c.priority_request = 27
	c.vent = true
	var body := HumanLines.controls_body(c)
	var vec := HumanLines.parse_controls(body)
	var d := ShipControls.new()
	HumanLines.apply_controls(vec, d)
	var read: Array = [body.ends_with(" p27 v"), vec.get("vent"), vec.get("priority"), d.vent]
	d.clear_edges()
	var next := HumanLines.controls_body(d)
	read.append(next.contains(" p") or next.contains(" v"))
	var old: Array = []
	for line: String in ["100 200 = 1 0 64 -1 -1", "100 200 = 1 0 64 -1 -1 p27", "100 200 300 400 1 0 64 -1 -1 p5", "100 200 300 400 1 0 64 -1 -1"]:
		old.append(HumanLines.parse_controls(line).get("vent"))
	# A real press by the human: with pools the present priorities go with it, without pools nothing does.
	var s := _fly_human("fighter")
	var p: Object = _p(s)
	var pressed: Array = []
	if p != null:
		p.call("set_priority_word", 6)
		world.speed.tap("vent")
		world.speed.step()
		s.controller.update(s, DT)
		pressed = [s.controls.vent, s.controls.priority_request]
	_retire(s)
	var t := world.human_team
	var kept := _off_for(t)
	s = _fly_human("fighter")
	_restore(t, kept)
	world.speed.tap("vent")
	world.speed.step()
	s.controller.update(s, DT)
	pressed.append_array([_p(s) == null, s.controls.vent, s.controls.priority_request])
	_retire(s)
	_check(name, read == [true, true, 27, true, false] and old == [false, false, false, false] and pressed == [true, 6, true, true, -1],
		"read %s, old lines %s, pressed %s" % [read, old, pressed])


# --- the screen ----------------------------------------------------------------------------------------

## A static function of the script at `path`, called with `args`.
func _ui(path: String, fn: String, args: Array = []) -> Variant:
	return (load(path) as GDScript).callv(fn, args)


## The HUD's ship readout.
func _status() -> ShipStatus:
	var hud := get_tree().root.find_child("Hud", true, false) as Hud
	return hud.status if hud != null else null


## On a build whose readout shows no Vent a screen case fails here, on its own name; true then.
func _lacking_screen(name: String) -> bool:
	if _lacking(name):
		return true
	var panel := load(PANEL_PATH) as GDScript
	if panel.get_script_method_list().any(func(m: Dictionary) -> bool: return str(m["name"]) == "vent_text") and _status() != null:
		return false
	_check(name, false, "this build's readout shows no Vent, or there is no HUD")
	return true


## Frames of the screen.
func _frames(n: int) -> void:
	for _i in n:
		await get_tree().process_frame


## Print a text a player reads, on one line.
func _word(text: String) -> void:
	print("WORD s3 %s" % text.replace("\n", "\\n"))


func _case_s1() -> void:
	var name := "s1 the widest Vent words fit beside the widest main pool number, and only a Vent shows them"
	if _lacking_screen(name):
		return
	var s := _fly_human("battlecruiser")
	await _frames(15)
	var p := _p(s)
	var idle: String = _ui(PANEL_PATH, "vent_text", [s])
	_set_mp(p, "main", 0)
	p.call("start_vent")
	var full_vent: String = _ui(PANEL_PATH, "vent_text", [s])
	var constants := (load(PANEL_PATH) as GDScript).get_script_constant_map()
	var main: Rect2 = constants["MAIN"]
	var box: Rect2 = _ui(PANEL_PATH, "vent_box")
	var font: Font = _status().font
	var cap := 0.0
	for hid: String in Ships.HULLS:
		cap = maxf(cap, float(Ships.HULLS[hid]["energy"]))
	var left := font.get_string_size("Main %d / %d" % [cap, cap], HORIZONTAL_ALIGNMENT_LEFT, -1, int(constants["TEXT_SIZE"])).x
	var right := font.get_string_size("Venting 88.8 s", HORIZONTAL_ALIGNMENT_LEFT, -1, int(constants["TEXT_SIZE"])).x
	var clear := main.position.x + float(constants["PAD"]) + left < box.position.x and right <= box.size.x and box.end.x <= main.end.x
	_check(name, idle == "" and full_vent == "Venting 6.7 s" and clear,
		"idle '%s', venting '%s', number %.0f wide, words %.0f in a box of %.0f at %.0f" % [idle, full_vent, left, right, box.size.x, box.position.x])
	_retire(s)


func _case_s2() -> void:
	var name := "s2 the Vent button is dim with a full main pool, plain with room and filled while it runs; a real click starts it"
	if _lacking_screen(name):
		return
	var s := _fly_human("fighter")
	await _frames(15)
	var p := _p(s)
	var status := _status()
	var looks: Array = []
	var look := func() -> Array: return [ShipStatus.can_vent(s), _ui(STATUS_PATH, "vent_running", [s])]
	p.call("fill")
	looks.append(look.call())
	_set_mp(p, "main", 50000)
	looks.append(look.call())
	var at: Vector2 = status.get_global_transform_with_canvas() * ShipStatus.vent_rect().get_center()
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
	await _frames(2)
	world.speed.step()
	_step(s)
	looks.append(look.call())
	_check(name, looks == [[false, false], [true, false], [false, true]], str(looks))
	_retire(s)


func _case_s3() -> void:
	var name := "s3 the words: the Vent hover, the main and shields hovers, the two bars, the locked cell and the help"
	if _lacking_screen(name):
		return
	var s := _fly_human("fighter")
	await _frames(15)
	var p := _p(s)
	var status := _status()
	var vent_at := ShipStatus.vent_rect().get_center()
	var got := PackedStringArray()
	p.call("fill")
	got.append(status._get_tooltip(vent_at))
	_set_mp(p, "main", 50000)
	got.append(status._get_tooltip(vent_at))
	p.call("start_vent")
	got.append(PoolPanel.tooltip(s, "pool_main"))
	p.call("fill")
	_hit(s, 63.0)
	_step(s)
	_set_mp(p, "shields", 0)
	got.append(str(_ui(PANEL_PATH, "cell_word", [s, 1])))
	got.append(PoolPanel.tooltip(s, "pool_1").get_slice("slower. ", 1))
	p.set("dark_left", 252)
	s.shields.dark = true
	got.append(str(_ui(STATUS_PATH, "shield_line", [s])))
	got.append(PoolPanel.tooltip(s, "pool_1").get_slice("hits. ", 1))
	for entry: Array in HelpPanel.page_entries("Flying"):
		if str(entry[0]) == "Vent":
			got.append(str(entry[1]))
	var want := PackedStringArray([
		"Vent (Z): the main pool is full.",
		"Vent (Z): the main pool fills half again as fast, but feeds nothing until it is full. You can't stop it.",
		"The main pool. The reactor fills it, and it feeds guns, shields and engines. Venting: pools not fed.",
		"locked",
		"4 locked by shield hits.",
		"Shields offline 4.2 s",
		"Shields offline: a hit needed more than the pool held.",
		"Press Z to vent: the main pool fills half again as fast, but feeds nothing until it is full. Guns, shields and engines run on what their own pools hold. You can't stop a vent. Shield hits lock part of the shields' pool. If a hit needs more than is left, your shields go off for 2 to 10s by ship, longer for a heavy hit (at most 15s). Guns and engines keep working. Locked energy clears while your shields rest, and in a vent.",
	])
	for t in got:
		_word(t)
	var wrong: Array = []
	for i in want.size():
		if i >= got.size() or got[i] != want[i]:
			wrong.append(i)
	_check(name, wrong.is_empty() and got.size() == want.size(), "%d texts, wrong: %s" % [got.size(), wrong])
	_retire(s)


func _case_s4() -> void:
	var name := "s4 the ring warns when the guns are dry in a Vent with the main pool half full, not outside one"
	if _lacking(name):
		return
	var s := _launch("fighter", true)
	var p := _p(s)
	p.call("fill")
	_set_mp(p, "guns", 0)
	_set_mp(p, "main", 50000)
	var outside := ShipRing.energy_empty(s)
	p.call("start_vent")
	var inside := ShipRing.energy_empty(s)
	p.call("fill")
	p.call("start_vent")
	_set_mp(p, "main", 0)
	var armed := ShipRing.energy_empty(s)
	_check(name, not outside and inside and not armed, "outside %s, in a Vent %s, in a Vent with guns full %s" % [outside, inside, armed])
	_retire(s)


func _case_s5() -> void:
	var name := "s5 the red ring of an overload stands on a ship whose shields are off, not on one that vents"
	if _lacking(name):
		return
	var s := _launch("fighter", true)
	var p := _p(s)
	_set_mp(p, "main", 50000)
	_press(s)
	var vent := ShipVisual.overload_on(s)
	p.call("fill")
	_hit_whole(s, 334.0)
	_step(s)
	var dark := ShipVisual.overload_on(s)
	_check(name, not vent and dark, "in a Vent %s, shields off %s" % [vent, dark])
	_retire(s)


# --- computer pilots -----------------------------------------------------------------------------------

## Does `brain` press Vent for ship `s` at this think?
func _presses(brain: PilotAI, s: Ship) -> bool:
	s.controls.vent = false
	brain.vent.think(s)
	var out := s.controls.vent
	s.controls.vent = false
	return out


func _case_a1() -> void:
	var name := "a1 a computer pilot of any skill, a wingman and a squadron ship vent with the main pool under a quarter and nobody near"
	if _lacking(name):
		return
	var s := _launch("fighter", true)
	var p := _p(s)
	var brains: Array = [PilotAI.new(world, s.profile), WingmanAI.new(world, s.profile), SquadronBrain.new(world, s.profile)]
	(brains[0] as PilotAI).skill = 0.1
	var low: Array = []
	var high: Array = []
	var boost: Array = []
	var seen: Array = []
	for brain: PilotAI in brains:
		_set_mp(p, "main", 24000)
		low.append(_presses(brain, s))
		s.boosting = true
		boost.append(_presses(brain, s))
		s.boosting = false
		_set_mp(p, "main", 26000)
		high.append(_presses(brain, s))
	_set_mp(p, "main", 24000)
	var foe := _launch("fighter", true, 1 - s.team, _mid + Vector2(2300.0, 0.0))
	foe.visible_mask |= 1 << s.team
	world.registry.rebuild_hashes()
	for brain: PilotAI in brains:
		seen.append(_presses(brain, s))
	_check(name, low == [true, true, true] and high == [false, false, false] and boost == [false, false, false] and seen == [false, false, false],
		"at 24%% %s, at 26%% %s, boosting %s, an enemy at 2,300 %s" % [low, high, boost, seen])
	_retire(s)
	_retire(foe)


func _case_a2() -> void:
	var name := "a2 the bonus of a target that cannot fire back goes to an enemy whose shields are off, none to one that vents"
	if _lacking(name):
		return
	var s := _launch("fighter", true)
	var near := _launch("fighter", true, 1 - s.team, _mid + Vector2(700.0, 0.0))
	var far := _launch("fighter", true, 1 - s.team, _mid + Vector2(-900.0, 0.0))
	for u: Ship in [near, far]:
		u.visible_mask |= 1 << s.team
	world.registry.rebuild_hashes()
	var brain := PilotAI.new(world, s.profile)
	var pick := func() -> Unit:
		brain.target = null
		return brain.targeting.pick_target(s, 2000.0)
	var plain: Unit = pick.call()
	_p(far).call("start_vent")
	var vent: Unit = pick.call()
	_p(far).set("dark_left", 100)
	far.shields.dark = true
	var dark: Unit = pick.call()
	_check(name, plain == near and vent == near and dark == far, "plain %s, venting %s, shields off %s" % [plain == near, vent == near, dark == far])
	_retire(s)
	_retire(near)
	_retire(far)
