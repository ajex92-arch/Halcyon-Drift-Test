class_name PoolCell
extends EnergyPool
## WHAT THIS IS: one energy pool of a ship with the rule variant energy_pools "on": the main pool, or the own pool of
## the guns, the shields or the engines. It is an EnergyPool, so a gun or an engine takes from it where it takes from a
## battery.
##
## HOW IT WORKS: it counts whole thousandths of a point (`mp` of `cap_mp`), so nothing is lost to rounding. `value` and
## `max_value` are only their mirror in points: _sync() writes them after every change, and nobody else does. A part of
## its room can be locked (`lock_mp`, the shields' pool after blocked hits): that part holds no energy and takes none in
## until it is unlocked. No routing setting applies, and nothing fills it by itself: EnergyPools feeds it. What leaves it
## through take() and spend() is counted in `out_mp` (and, in points, in `spent`): what was delivered, never what was
## only asked for.
##
## WHO USES IT: EnergyPools owns four; Ship hands them to the guns, the flight and the specials.

## What the pool holds, in thousandths of a point.
var mp := 0
## The most it can hold, in thousandths of a point.
var cap_mp := 0
## Everything that has left the pool, in thousandths of a point.
var out_mp := 0
## The room that is blocked, in thousandths of a point; mp + lock_mp is never above cap_mp + extra_mp (after overcharge
## is switched off it can stand above cap_mp until it has leaked away).
var lock_mp := 0
## The room above the pool's size that overcharge opens, in thousandths; 0 for a pool that is not overcharged. cap_mp and
## max_value still mean 100%, so fraction() can pass 1.
var extra_mp := 0


## Change the size, keeping the same share full and locked (a pool that had no size yet is full).
func resize(new_cap: int) -> void:
	if new_cap == cap_mp:
		return
	@warning_ignore("integer_division")
	mp = mp * new_cap / cap_mp if cap_mp > 0 else new_cap
	@warning_ignore("integer_division")
	lock_mp = lock_mp * new_cap / cap_mp if cap_mp > 0 else 0
	@warning_ignore("integer_division")
	extra_mp = extra_mp * new_cap / cap_mp if cap_mp > 0 else 0
	cap_mp = new_cap
	_sync()


## The room for more energy.
func room() -> int:
	return maxi(0, cap_mp + extra_mp - mp - lock_mp)


## Take `n` thousandths out and block their room; true when the pool held less than `n`.
func lock(n: int) -> bool:
	var got := take(n)
	lock_mp += got
	return got < n


## Free up to `n` thousandths of the blocked room.
func unlock(n: int) -> void:
	lock_mp = maxi(lock_mp - n, 0)


## Put up to `n` thousandths in; returns what really went in.
func put(n: int) -> int:
	var got := mini(maxi(n, 0), room())
	mp += got
	_sync()
	return got


## Take up to `n` thousandths out; returns what really came out.
func take(n: int) -> int:
	var got := mini(maxi(n, 0), mp)
	mp -= got
	_count(got)
	return got


## Take `amount` points, rounded to thousandths, if the pool holds them all; else take nothing.
func spend(amount: float) -> bool:
	var want := roundi(amount * 1000.0)
	if mp < want:
		return false
	mp -= want
	_count(want)
	return true


## Fill to the top, nothing locked, nothing above the size.
func fill() -> void:
	mp = cap_mp
	lock_mp = 0
	extra_mp = 0
	_sync()


## Set the size in points, keeping the same share full.
func set_max(capacity: float) -> void:
	resize(roundi(capacity * 1000.0))


## A pool does not fill by itself: the reactor feeds it (EnergyPools.tick()).
func tick(_dt: float, _mult: float = 1.0) -> void:
	pass


## A pool has no hard energy: EnergyPools.clear_lock() frees what is locked.
func drain_hard(_dt: float, _mult: float) -> void:
	pass


## A pool is not loaded this way: EnergyPools.load_blocked() locks the shields' pool.
func add_blocked(_points: float) -> bool:
	return false


## Count `n` thousandths as gone, and write the mirror.
func _count(n: int) -> void:
	out_mp += n
	spent = out_mp / 1000.0
	_sync()


## Write the mirror in points.
func _sync() -> void:
	value = mp / 1000.0
	max_value = cap_mp / 1000.0
