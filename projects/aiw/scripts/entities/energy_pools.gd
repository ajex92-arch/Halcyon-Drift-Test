class_name EnergyPools
extends RefCounted
## WHAT THIS IS: the energy of a ship with the rule variant energy_pools "on": a reactor fills a main pool, and the
## guns, the shields and the engines each have a pool of their own that is fed as it is used. It also holds the ship's
## Vent and the lockout of its shields.
##
## HOW IT WORKS: every amount is a whole number of thousandths of a point, and one tick is 1/60 s. THE ORDER INSIDE ONE
## TICK, the same for every ship:
## (1) The reactor makes its tick's worth and the pipes carry it, and what the main pool holds, into the three system
## pools. In a Vent the reactor makes half again as much, all of it into the main pool, and the pipes are shut; a main
## pool that is then full ends the Vent in this tick, and the pipes open in the next.
## (2) A standing shield pays its upkeep, and a refilling one its refill, from the shields' pool, in a Vent too. A shield
## in a lockout pays no upkeep; its refill goes on.
## (3) The ship's buttons: a Vent starts here, when there is room in the main pool (can_vent()), and the next tick is its
## first. A special pays from the main pool, in a Vent too.
## (4) A boost, or else full thrust (and the start of a torpedo run), takes from the engines' pool.
## (5) The shield refills.
## (6) The lockout counts down, this tick's blocked shield damage locks part of the shields' pool (load_blocked(): a hit
## that needs more than the pool holds starts a lockout) and locked energy clears (clear_lock()).
## (7) The guns take from their pool.
## Steps 1 and 2 are tick(), which Ship calls before anything of the tick spends; so everything after it spends from a
## pool as it stands after the pipes.
## A system pool takes in at most its pipe's worth a tick. When the reactor and the main pool cannot give every pool
## what it wants, the supply is shared by priority (EnergyPoolRules.SHARE).
## A Vent cannot be stopped early and switches nothing off. A lockout does not end a Vent, and a Vent may start in one.
## Full thrust costs energy (pay_thrust()). Engines that could not be paid in full push more weakly and fly more slowly
## (push_factor(), speed_factor()), by the share that was paid, until their pool is a tenth full again.
## Overcharge (set_over()): one system's pool at a time may hold twice its size, and its work gains by how full it then is,
## what is locked counted too (gain()).What stands above 100% in any system pool leaks all the time; tick() reads the gain and takes the leak right
## after the pipes, before the shield's costs.
## The prices of upkeep, refill and thrust come from the hull's own recharge (make()); the reactor and the pipes grow
## with parts and gear (set_base()).
## The books balance every tick: made_mp = what left the four pools + what they hold more than at the start +
## overflow_mp (made with no room for it). What full thrust took stands on its own line too (thrust_mp), a part of what
## left the engines' pool. Energy that a hit locks counts as having left the shields' pool.
##
## WHO USES IT: every Ship with the rule on owns one (Ship.pools); ShipStats sets its sizes.

## The main pool.
var main := PoolCell.new()
## The three system pools, in the order of EnergyPoolRules.GUNS, SHIELDS, ENGINES.
var cells: Array[PoolCell] = [PoolCell.new(), PoolCell.new(), PoolCell.new()]
## The guns' pool (cells[0]).
var guns: PoolCell
## The shields' pool (cells[1]).
var shields: PoolCell
## The engines' pool (cells[2]).
var engines: PoolCell
## The priority of each system pool, 0 to EnergyPoolRules.MAX_PRIORITY.
var prio := PackedInt32Array([0, 0, 0])
## What the reactor makes, in thousandths a second.
var reactor_ms := 0
## Everything the reactor has made.
var made_mp := 0
## Everything it made that found no room.
var overflow_mp := 0
## What the shield's upkeep, its refill and full thrust cost, in thousandths a second.
var upkeep_ms := 0
var refill_ms := 0
var thrust_ms := 0
## What full thrust has taken from the engines' pool.
var thrust_mp := 0
## True while a Vent runs.
var venting := false
## The ticks left of the shields' lockout; 0 when they work.
var dark_left := 0
## True when the last tick() ran as a Vent's tick.
var vent_tick := false
## The system whose pool is overcharged (EnergyPoolRules.GUNS, SHIELDS or ENGINES), or -1.
var over := -1
## Its gain in this tick, per mille on top of 1000.
var over_gain := 0
## True for a ship that may not overcharge (the test option --no-overcharge).
var over_barred := false
## What a pool at 200% leaks a second, in thousandths, and everything that has leaked (a part of what left the pools).
var leak_ms := 0
var leak_mp := 0
## True while some pool may stand above its size, so tick() looks.
var _spill := false
## The engines ran short, and the share (per mille) they were last paid when they did.
var _short := false
var _short_pm := 1000
## The remainders of the five per-second amounts (reactor, upkeep, refill, thrust, clearing), so a second is paid exactly.
var _rest := PackedInt32Array([0, 0, 0, 0, 0])


## Name the three system pools.
func _init() -> void:
	guns = cells[EnergyPoolRules.GUNS]
	shields = cells[EnergyPoolRules.SHIELDS]
	engines = cells[EnergyPoolRules.ENGINES]


## Full pools for the hull `hull_id` with its own battery of `battery` points and its own recharge of `recharge` a
## second. The prices are set here and stay, whatever set_base() is given later.
static func make(battery: float, recharge: float, hull_id: String) -> EnergyPools:
	var p := EnergyPools.new()
	var own := roundi(recharge * 1000.0)
	var row: Array = EnergyPoolRules.HULLS[hull_id]
	@warning_ignore("integer_division")
	p.upkeep_ms = own * EnergyPoolRules.UPKEEP_PM / 1000
	@warning_ignore("integer_division")
	p.refill_ms = own * int(row[0]) / 1000
	@warning_ignore("integer_division")
	p.thrust_ms = own * int(row[1]) / 1000
	@warning_ignore("integer_division")
	p.leak_ms = own * EnergyPoolRules.OVER_LEAK_PM / 1000
	p.set_base(battery, recharge)
	p.fill()
	return p


## Set every size and the reactor from the battery and the recharge; a pool whose size changes keeps its share full.
func set_base(battery: float, recharge: float) -> void:
	reactor_ms = roundi(recharge * 1000.0)
	main.resize(roundi(battery * EnergyPoolRules.MAIN_PM))
	for c in cells:
		c.resize(roundi(battery * EnergyPoolRules.SYSTEM_PM))


## All four pools full, nothing locked, no Vent, no lockout, no overcharge and no remainder left over.
func fill() -> void:
	main.fill()
	for c in cells:
		c.fill()
	_rest.fill(0)
	_short = false
	venting = false
	dark_left = 0
	vent_tick = false
	over = -1
	over_gain = 0
	_spill = false


## Overcharge system `i`, or none (-1). The new pool may hold twice its size; the old one takes nothing above its size
## again, what stands above leaks away, and its gain is gone at once.
func set_over(i: int) -> void:
	if i == over or over_barred:
		return
	if over >= 0:
		cells[over].extra_mp = 0
	over = i
	over_gain = 0
	if i >= 0:
		cells[i].extra_mp = cells[i].cap_mp
		_spill = true


## The factor on the work of system `i` now: above 1 only for the overcharged one.
func gain(i: int) -> float:
	return 1.0 + over_gain / 1000.0 if i == over else 1.0


## Can a Vent start now? None runs, the reactor works and the main pool has room. The one test for everyone who asks.
func can_vent() -> bool:
	return not venting and reactor_ms > 0 and main.mp < main.cap_mp


## Start a Vent (the caller has asked can_vent()); it runs until the main pool is full.
func start_vent() -> void:
	venting = true


## Lock the shields' pool for `points` of blocked damage on a shield of `shield_max` points (a whole shield's worth locks
## EnergyPoolRules.LOCK_SHARE_PM of the pool). True when the pool held less than that: the shields' lockout is due.
func load_blocked(points: float, shield_max: float) -> bool:
	return shields.lock(roundi(shields.cap_mp * EnergyPoolRules.LOCK_SHARE_PM / 1000.0 * points / shield_max))


## One tick of clearing locked energy: fast in a Vent's tick, slowly in a lockout, else only while the shield rests
## (`resting`).
func clear_lock(resting: bool) -> void:
	if shields.lock_mp > 0:
		var speed := 1000 if resting else 0
		if vent_tick:
			speed = EnergyPoolRules.LOCK_VENT_PM
		elif dark_left > 0:
			speed = EnergyPoolRules.LOCK_DARK_PM
		if speed > 0:
			@warning_ignore("integer_division")
			shields.unlock(_due(4, reactor_ms * EnergyPoolRules.LOCK_DRAIN_PM / 1000 * speed / 1000))
	if shields.lock_mp == 0:
		_rest[4] = 0


## Give system `i` (EnergyPoolRules.GUNS, SHIELDS or ENGINES) priority `level`.
func set_priority(i: int, level: int) -> void:
	prio[i] = clampi(level, 0, EnergyPoolRules.MAX_PRIORITY)


## All three priorities as one number, guns + 4 x shields + 16 x engines (0 to 63): the form of
## ShipControls.priority_request and of the recording's "p" word.
func priority_word() -> int:
	return prio[0] + 4 * prio[1] + 16 * prio[2]


## Set all three priorities from a number in priority_word()'s form.
func set_priority_word(word: int) -> void:
	for i in 3:
		set_priority(i, (word >> (2 * i)) & 3)


## `word` with the level of system `i` changed by `step`, held between 0 and EnergyPoolRules.MAX_PRIORITY.
static func word_step(word: int, i: int, step: int) -> int:
	var shift := 2 * i
	var level := clampi(((word >> shift) & 3) + step, 0, EnergyPoolRules.MAX_PRIORITY)
	return (word & ~(3 << shift)) | (level << shift)


## The most system `i` can take in during one tick.
func pipe(i: int) -> int:
	@warning_ignore("integer_division")
	return reactor_ms * int(EnergyPoolRules.PIPE_PM[prio[i]]) / 60000


## One tick (steps 1 to 3 of the order above). `refilling`: the shield will put points back this tick. `shield_up`: the
## ship has a shield to keep up. Returns the share of the refill that was paid, 0 to 1 (1 when nothing was due).
func tick(refilling: bool, shield_up: bool) -> float:
	_reactor_and_pipes()
	# Engines that ran short are back once their pool is a tenth full, also while nothing pays thrust (no W, a boost).
	if _short and _engines_back():
		_short = false
	if _spill:
		_overcharge()
	if shield_up:
		# What the pool cannot pay of the upkeep is forgiven: the shield stands either way.
		shields.take(_due(1, upkeep_ms))
	if not refilling:
		return 1.0
	var due := _due(2, refill_ms)
	if due <= 0:
		return 1.0
	return float(shields.take(due)) / float(due)


## Pay this tick's thrust for a forward key held at `forward` (0 to 1; nothing below 0) from the engines' pool: what it
## holds of the price. Returns the share the engines now work at, per mille (thrust_share()).
func pay_thrust(forward: float) -> int:
	var due := _due(3, roundi(thrust_ms * clampf(forward, 0.0, 1.0)))
	if due > 0:
		var got := engines.take(due)
		thrust_mp += got
		if got < due:
			_short = true
			@warning_ignore("integer_division")
			_short_pm = got * 1000 / due
		elif _engines_back():
			_short = false
	return thrust_share()


## The share the engines work at, per mille: 1000, or, after they ran short and while their pool is not yet a tenth full
## again, the share they were last paid when short.
func thrust_share() -> int:
	return _short_pm if _short and not _engines_back() else 1000


## The share of its forward push a ship with these engines gets: its floor plus the paid part of the rest.
func push_factor() -> float:
	return lerpf(EnergyPoolRules.PUSH_FLOOR_PM / 1000.0, 1.0, thrust_share() / 1000.0)


## The share of its top speed under the engines' own push, by the same rule with its own floor.
func speed_factor() -> float:
	return lerpf(EnergyPoolRules.SPEED_FLOOR_PM / 1000.0, 1.0, thrust_share() / 1000.0)


## Is the engines' pool full enough again for the engines to work in full?
func _engines_back() -> bool:
	return engines.mp * 1000 >= engines.cap_mp * EnergyPoolRules.THRUST_BACK_PM


## This tick's whole thousandths of an amount of `per_second` a second, remainder `k` carried on.
func _due(k: int, per_second: int) -> int:
	_rest[k] += per_second
	@warning_ignore("integer_division")
	var n := _rest[k] / 60
	_rest[k] -= n * 60
	return n


## Step 1: the reactor's tick and the main pool feed the three system pools; the rest stays in the main pool. In a Vent
## all of a bigger tick goes into the main pool alone.
func _reactor_and_pipes() -> void:
	vent_tick = venting
	@warning_ignore("integer_division")
	var made := _due(0, reactor_ms * EnergyPoolRules.VENT_PM / 1000 if venting else reactor_ms)
	made_mp += made
	if venting:
		var room := main.cap_mp - main.mp
		overflow_mp += made - main.put(made)
		venting = made < room and reactor_ms > 0
		return
	var have := main.mp + made
	var wants := PackedInt32Array([0, 0, 0])
	var total := 0
	for i in 3:
		wants[i] = mini(pipe(i), cells[i].room())
		total += wants[i]
	var give := wants if total <= have else _share(have, wants)
	var given := 0
	for i in 3:
		given += cells[i].put(give[i])
	var left := have - given
	var kept := mini(left, main.cap_mp)
	overflow_mp += left - kept
	main.mp = kept
	main._sync()


## This tick's gain from the fill of the overcharged pool, then the leak of everything that stands above 100% in any
## system pool. Both take the same sum, held and locked together (only what is held can leak): a locked shields' pool
## pays no leak without its gain.
func _overcharge() -> void:
	if over >= 0:
		var c := cells[over]
		@warning_ignore("integer_division")
		var step := maxi(0, c.mp + c.lock_mp - c.cap_mp) * 16 / c.cap_mp
		over_gain = int(EnergyPoolRules.OVER_GAIN_PM[mini(16, step)])
	var spilling := over >= 0
	for c in cells:
		var above := clampi(c.mp + c.lock_mp - c.cap_mp, 0, c.mp)
		if above > 0:
			spilling = true
			@warning_ignore("integer_division")
			leak_mp += c.take(mini(above, maxi(1, leak_ms * above / c.cap_mp / 60)))
	_spill = spilling


## Share a supply of `have` that is too small for `wants`, by priority: a system whose want fits in its part gets its
## want and leaves, the rest is shared again among the others; when nobody leaves, each gets its part, rounded down.
func _share(have: int, wants: PackedInt32Array) -> PackedInt32Array:
	var give := PackedInt32Array([0, 0, 0])
	var open: Array[int] = [0, 1, 2]
	var left := have
	while not open.is_empty():
		var shares := 0
		for i in open:
			shares += int(EnergyPoolRules.SHARE[prio[i]])
		var kept: Array[int] = []
		var gone := 0
		for i in open:
			@warning_ignore("integer_division")
			var part := left * int(EnergyPoolRules.SHARE[prio[i]]) / shares
			if wants[i] <= part:
				give[i] = wants[i]
				gone += wants[i]
			else:
				kept.append(i)
		if kept.size() == open.size():
			for i in open:
				@warning_ignore("integer_division")
				give[i] = left * int(EnergyPoolRules.SHARE[prio[i]]) / shares
			break
		left -= gone
		open = kept
	return give
