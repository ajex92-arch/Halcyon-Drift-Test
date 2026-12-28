extends RefCounted
## WHAT THIS IS: the fun probe's meter of the energy pools: how often guns, engines, shields and the main pool run dry,
## how much is shot, boosted and spent, how ships die and which mood their pools are in. It is on only with --fun-pools,
## measures a team with the pools and one without them the same way, and only reads the match. At the end it prints one
## line, POOLS_JSON {...}, of whole numbers, so the lines of many matches can be added up.
##
## HOW IT WORKS: after each tick of the world it reads every living ship, and a dying one once more in its death event, or
## its last spending is lost. The sums are kept in rows by team, kind ("pilot", "admiral", "wingman", "crew") and hull.
##   - A shot is counted when a gun's cooldown rises (a bolt's recharge, a torpedo run's reload); a burst beam's shot at
##     its first tick with a beam, and a burst that ends without one is an unpaid burst. Guns that cost no energy count
##     apart (free_shots).
##   - "engaged": a gun that costs energy was at work this tick (a trigger held, or a gun firing on its own).
##   - Empty, in ticks: guns, an engaged gun that is ready costs more than the gun energy holds; engines, their push is
##     weakened; shields, under 1 point while a zone is not full; main, under 1 point. A ship on the battery counts its
##     guns by the same test and its battery as main.
##   - Energy spent, in thousandths of a point: the four pools' own counts, or the battery's one sum.
##   - What a row cannot have (a pool's figures for a ship on the battery, the battery's sum for a ship with pools) is
##     null.
##   - noboost_flee: ticks a ship that is getting away has a booster, does not boost and has 10 to 50 percent of its main
##     pool or battery.
##   - Deaths by the share of the main pool or battery left: under 10 percent, 10 to 50, over 50.
##   - With pools only: ticks in each mood (read from the priority word) and how often the mood changed.
##   - With pools only: ticks overcharged by system, engaged ticks with the guns overcharged, and fights begun (an
##     engaged tick after 2 s without one) with any system overcharged.
##
## WHO USES IT: tests/fun_probe.gd makes one, calls start(), tick(), on_unit_killed() and finish(); tests/pools3_check.gd
## calls start(), read(), on_unit_killed() and rows().

## The kinds of ship, in the order of the printed rows.
const KINDS := ["pilot", "admiral", "wingman", "crew"]
## The mood each priority word stands for (any other word is "other").
const MOOD_OF := {0: "rest", 16: "travel", 7: "fight", 52: "flee", 28: "flee_hit"}
## The counts every row carries.
const COUNTS := ["flown", "trigger", "engaged", "boost", "wkey", "boost_starts", "noboost_flee", "shots", "free_shots", "unpaid_bursts",
	"spent_guns", "spent_shields", "spent_engines", "spent_main", "spent_battery", "empty_guns", "empty_engines", "empty_shields", "empty_main",
	"deaths_under10", "deaths_10to50", "deaths_over50", "mood_rest", "mood_travel", "mood_fight", "mood_flee", "mood_flee_hit", "mood_other", "mood_changes",
	"over_guns", "over_shields", "over_engines", "over_engaged", "over_at_fight_start"]

## The counts a ship on the battery cannot have.
const POOL_ONLY := ["spent_guns", "spent_shields", "spent_engines", "spent_main", "empty_engines", "empty_shields",
	"mood_rest", "mood_travel", "mood_fight", "mood_flee", "mood_flee_hit", "mood_other", "mood_changes",
	"over_guns", "over_shields", "over_engines", "over_engaged", "over_at_fight_start"]
## The count of the ticks each system is overcharged, in the order of EnergyPoolRules.GUNS, SHIELDS, ENGINES.
const OVER_NAMES := ["over_guns", "over_shields", "over_engines"]
## A fight begins at an engaged tick after this many ticks without one.
const CALM_TICKS := 120

## True with --fun-pools.
var on := false
## The running match (set by start()).
var world: World = null
## The rows, by "team|kind|hull".
var _rows := {}
## What was last read of each ship, by uid: its row, its guns, its spending, whether it boosted and its mood.
var _seen := {}
## The world's tick count at the last tick().
var _last_tick := -1


## Begin watching match `w`; on only when --fun-pools was given.
func start(w: World) -> void:
	world = w
	_last_tick = w.tick_count
	var v: Variant = Game.opt("fun-pools")
	on = v != null and (str(v) == "true" or str(v) == "on")


## Read the ships once for each tick the world has run (nothing when off).
func tick() -> void:
	if not on or world.tick_count == _last_tick:
		return
	_last_tick = world.tick_count
	read()


## Read every living ship as this tick left it.
func read() -> void:
	for s: Ship in world.ships:
		if s.alive and s.profile != null:
			_sample(s, true)


## A ship died: its last shots and spending, any beam burst still unpaid, and what it had left.
func on_unit_killed(u: Unit) -> void:
	var s := u as Ship
	if s == null or s.profile == null:
		return
	var last := _sample(s, false)
	var row: Dictionary = last["row"]
	for gun: Dictionary in last["guns"]:
		if gun["burst"] and not gun["paid"]:
			row["unpaid_bursts"] += 1
		gun["burst"] = false
	var left := s.main_energy().fraction()
	row["deaths_under10" if left < 0.1 else ("deaths_10to50" if left <= 0.5 else "deaths_over50")] += 1


## The kind of ship `s`.
func _kind(s: Ship) -> String:
	if Squads.is_crew(s.profile):
		return "wingman" if s.profile.slot >= Crew.WING_SLOT_FIRST else "crew"
	return "admiral" if s.profile == world.admiral_profile[s.team] else "pilot"


## The row of ship `s` (made empty when new).
func _row(s: Ship) -> Dictionary:
	var kind := _kind(s)
	var key := "%d|%s|%s" % [s.team, kind, s.hull_id]
	if not _rows.has(key):
		var row := {"team": s.team, "kind": kind, "hull": s.hull_id, "pools": s.pools != null}
		for c: String in COUNTS:
			row[c] = 0
		_rows[key] = row
	return _rows[key]


## Read one ship. `ticking`: count this tick's state too, not only what was shot and spent since the last read.
## Returns what is remembered of the ship.
func _sample(s: Ship, ticking: bool) -> Dictionary:
	var last: Dictionary = _seen.get(s.uid, {})
	if last.is_empty():
		var guns: Array = []
		for _m in s.mounts:
			guns.append({"cd": 0.0, "bolt": 0.0, "reload": 0, "on": 0.0, "burst": false, "paid": false, "firing": false})
		last = {"row": _row(s), "guns": guns, "spent": [0, 0, 0, 0, 0], "boost": false, "mood": ""}
		_seen[s.uid] = last
	var row: Dictionary = last["row"]
	var engaged := false
	var dry := false
	for i in mini(s.mounts.size(), (last["guns"] as Array).size()):
		var m: WeaponMount = s.mounts[i]
		var gun: Dictionary = last["guns"][i]
		var cost := float(m.def.get("energy", 0.0))
		row["shots" if cost > 0.0 else "free_shots"] += _shots(m, gun, row)
		if cost > 0.0 and m.engaged:
			engaged = true
			var burst: bool = m.is_beam and not m.is_bolt and float(m.def.get("on", 0.0)) > 0.0
			var ready: bool = burst or (m.cd <= 0.0 and m._bolt_cd <= 0.0 and (m.run == null or m.run.reload == 0))
			if ready and cost * (1.0 / 60.0 if burst else 1.0) > s.gun_energy().value:
				dry = true
	_spending(s, last, row)
	if ticking:
		_state(s, last, row, engaged, dry)
	return last


## The shots gun `m` has made since the last read, by what is remembered of it in `gun`; a burst that ended unpaid goes
## into `row`.
func _shots(m: WeaponMount, gun: Dictionary, row: Dictionary) -> int:
	var n := 0
	if m.is_bolt:
		n = 1 if m._bolt_cd > gun["bolt"] else 0
		gun["bolt"] = m._bolt_cd
	elif m.run != null:
		n = 1 if m.run.reload > gun["reload"] else 0
		gun["reload"] = m.run.reload
	elif m.is_beam and float(m.def.get("on", 0.0)) > 0.0:
		if m.beam_on > 0.0 and gun["on"] <= 0.0:
			gun["burst"] = true
			gun["paid"] = false
		if gun["burst"] and m.beam_firing and not gun["paid"]:
			gun["paid"] = true
			n = 1
		if gun["burst"] and m.beam_on <= 0.0:
			if not gun["paid"]:
				row["unpaid_bursts"] += 1
			gun["burst"] = false
		gun["on"] = m.beam_on
	elif m.is_beam:
		n = 1 if m.beam_firing and not gun["firing"] else 0
		gun["firing"] = m.beam_firing
	else:
		n = 1 if m.cd > gun["cd"] else 0
		gun["cd"] = m.cd
	return n


## Add what `s` has spent since the last read.
func _spending(s: Ship, last: Dictionary, row: Dictionary) -> void:
	var now := [0, 0, 0, 0, 0]
	if s.pools != null:
		now = [s.pools.guns.out_mp, s.pools.shields.out_mp, s.pools.engines.out_mp, s.pools.main.out_mp, 0]
	else:
		now[4] = roundi(s.energy.spent * 1000.0)
	var names := ["spent_guns", "spent_shields", "spent_engines", "spent_main", "spent_battery"]
	for i in 5:
		row[names[i]] += now[i] - last["spent"][i]
	last["spent"] = now


## Count this tick's state of ship `s`. `engaged`: a gun with a price was at work; `dry`: one of them could not pay.
func _state(s: Ship, last: Dictionary, row: Dictionary, engaged: bool, dry: bool) -> void:
	var c := s.controls
	row["flown"] += 1
	row["trigger"] += 1 if c.fire else 0
	row["engaged"] += 1 if engaged else 0
	row["boost"] += 1 if s.boosting else 0
	row["boost_starts"] += 1 if s.boosting and not last["boost"] else 0
	last["boost"] = s.boosting
	row["wkey"] += roundi(clampf(c.forward, 0.0, 1.0) * 1000.0)
	row["empty_guns"] += 1 if dry else 0
	row["empty_main"] += 1 if s.main_energy().value < 1.0 else 0
	var pilot := s.controller as PilotAI
	var share := s.main_energy().fraction()
	if pilot != null and pilot.leaving() and s.can_boost and not s.boosting and share >= 0.1 and share <= 0.5:
		row["noboost_flee"] += 1
	if s.pools == null:
		return
	row["empty_engines"] += 1 if s.pools.thrust_share() < 1000 else 0
	if s.pools.shields.value < 1.0:
		for zone in s.shields.values.size():
			if s.shields.values[zone] < s.shields.cap(zone) - 0.01:
				row["empty_shields"] += 1
				break
	var mood: String = MOOD_OF.get(s.pools.priority_word(), "other")
	row["mood_" + mood] += 1
	row["mood_changes"] += 1 if last["mood"] != "" and last["mood"] != mood else 0
	last["mood"] = mood
	var over := s.pools.over
	if over >= 0:
		row[OVER_NAMES[over]] += 1
	row["over_engaged"] += 1 if engaged and over == EnergyPoolRules.GUNS else 0
	var calm := int(last.get("calm", CALM_TICKS))
	row["over_at_fight_start"] += 1 if engaged and calm >= CALM_TICKS and over >= 0 else 0
	last["calm"] = 0 if engaged else calm + 1


## Every row, in the order of team, kind and hull, with null for what it cannot have.
func rows() -> Array:
	var out: Array = []
	for r: Dictionary in _rows.values():
		var row := r.duplicate()
		for c: String in (["spent_battery"] if row["pools"] else POOL_ONLY):
			row[c] = null
		out.append(row)
	out.sort_custom(func(a: Dictionary, b: Dictionary) -> bool: return _order(a) < _order(b))
	return out


## The place of row `r` in the fixed order.
func _order(r: Dictionary) -> String:
	var hull := Ships.HANGAR_LIST.find(r["hull"])
	return "%d %d %02d %s" % [r["team"], KINDS.find(r["kind"]), hull if hull >= 0 else 99, r["hull"]]


## Print the POOLS_JSON line (only when on).
func finish() -> void:
	if not on:
		return
	tick()
	print("POOLS_JSON " + JSON.stringify({"seed": int(Game.opt("seed", -1)), "minutes": snappedf(world.time / 60.0, 0.01),
		"winner": world.winner if world.phase != "play" else -1,
		"pools": [Game.variant_for(0, "energy_pools") == "on", Game.variant_for(1, "energy_pools") == "on"], "rows": rows()}))
