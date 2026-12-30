class_name WaveBell
extends RefCounted
## WHAT THIS IS: the bell of the computer Admiral's fleet call against a minion wave (the switch aiw_fleetwave): the one
## home of its numbers, for the rule and for the fun probe.
##
## HOW IT WORKS: look() once a second counts with the call home's own count (TeamWaveCall._count(), on a private
## TeamWaveCall, so the team's own waves are never touched): E is the enemy minions within the base alarm's radius of the
## hull that our team sees now, O our living minions there. It rings at E >= 8 with E - O >= 6, and stops once E - O has
## been 2 or less at every look for 5 seconds (the first such look is second 0), or when the mothership is gone. It draws
## no random number and writes nothing of the match.
##
## WHO USES IT: AdmiralReactions._wave_act() and tests/lib/fun_probe_aiw.gd.

## True while the bell rings.
var ringing := false
## The private call home whose count is used: it is never ticked.
var _counter: TeamWaveCall
## Seconds it has been calm (-1: it is not).
var _calm := -1


## Make the bell of team `ts`.
func _init(ts: TeamState) -> void:
	_counter = TeamWaveCall.new(ts)


## One look of team `ts` (the owner calls it once a second).
func look(ts: TeamState) -> void:
	var ms: Mothership = ts.world.mothership(ts.team)
	if ms == null or not ms.alive:
		_stop()
		return
	_counter._count(ts, ms)
	if not ringing:
		if e() < TeamWaveCall.RING_MINIONS or e() - o() < TeamWaveCall.RING_OVER:
			return
		ringing = true
	_calm = _calm + 1 if e() - o() <= TeamWaveCall.CALM_OVER else -1
	if _calm >= TeamWaveCall.CALM_S:
		_stop()


## The enemy minions we see within the radius at the last look.
func e() -> int:
	return _counter.seen.size()


## Our living minions within the radius at the last look.
func o() -> int:
	return _counter.seen.size() - _counter._over


## The radius of the last look.
func radius() -> float:
	return _counter._radius


## The wave's middle (kept while we see none).
func middle() -> Vector2:
	return _counter.wave


## Silence the bell and begin the calm count anew.
func _stop() -> void:
	ringing = false
	_calm = -1
