extends Node
## WHAT THIS IS: the check of who placed a ward (Ward.placed_by), of the one
## rule for which ward makes room at the team limit (AdmiralCommand.ward_room
## and launch_ward) and of the automatic spending saying who it is
## (AdmiralSinksFeature).
##
## HOW IT WORKS: after 60 ticks it runs every case in one go on team 0 and
## quits. A case starts from no wards, or from six wards at six spots round the
## mothership whose placed_at (1 to 6, so "ward 1" is the oldest) and placed_by
## (0 the Admiral, 1 the automatic spending, 2 a pilot) it writes by hand, with
## 5,000 in the treasury. It names no new word of the code and calls the order
## functions by name, so it also reads on a game without them and fails there
## case by case. The last case writes a match log in the game's user folder.
##
## HOW TO RUN IT ("godot" is the Godot console program, started from the folder
## that holds remake/):
##   godot --headless --path remake --fixed-fps 60 -- --auto --all-ai --no-pilots --no-jungle --no-admiral-ai --seed=7 --variant=admiral_sinks:fleet --test=wards1_check
##
## HOW TO READ THE OUTPUT: one line per check, "PASS <case> <what> <detail>" or
## "FAIL <case> <what> <detail>". The last line is "wards1_check: N failures";
## 0 means every check passed.
##
## WHO USES IT: main.gd loads it for --test=wards1_check.

## The team every case plays on.
const TEAM := 0
## How far from the mothership the six spots are (world units).
const RING := 900.0
## The treasury before each case (credits).
const MONEY := 5000.0
## The refusal when no ward may make room.
const NO_ROOM := "Team limit reached for wards"
## How many checks a full run makes.
const CHECKS := 26

## The running match (set by setup()).
var world: World
## How many checks failed so far.
var fails := 0
## How many checks have run so far.
var checks := 0
## True once the cases have run.
var done := false
## Spots round the mothership where a ward may go.
var spots: Array[Vector2] = []


## main.gd calls this once, right after the World is built.
func setup(w: World) -> void:
	world = w


## Wait 60 ticks, then run every case and quit.
func _physics_process(_delta: float) -> void:
	if done or world == null or world.tick_count < 60:
		return
	done = true
	_run()
	# A script error ends the function it is in and the run goes on to here, so
	# a run that skipped checks must not read as clean.
	if checks != CHECKS:
		print("FAIL all every check ran: %d of %d" % [checks, CHECKS])
		fails += 1
	print("wards1_check: %d failures" % fails)
	get_tree().quit()


## Every case, in order.
func _run() -> void:
	var home := world.mothership(TEAM).global_position
	for k in 24:
		var p := home + Vector2.from_angle(TAU * float(k) / 24.0) * RING
		if _blocker(p) == "":
			spots.append(p)
	_check("w0", "six spots round the mothership", spots.size() >= 6, "found %d" % spots.size())
	if spots.size() < 6:
		return
	var extra := spots[6] if spots.size() > 6 else spots[0]
	_w1_to_w6(extra)
	_w7()
	_w8(extra)
	_w9(extra)


## The cases of the share rule through place_ward().
func _w1_to_w6(extra: Vector2) -> void:
	# w1: six from the Admiral, a seventh.
	var six := _six([0, 0, 0, 0, 0, 0])
	_place(extra)
	_gone("w1", "a seventh of the Admiral's retires ward 1", six, [1])
	# w2: who placed it is written on the ward.
	_clear()
	_rich()
	_place(spots[0])
	var a := str(_newest([]).get("placed_by"))
	var first := _standing()
	_place(spots[1], 1)
	var b := str(_newest(first).get("placed_by"))
	_check("w2", "placed_by is 0 for a plain call and 1 for the automatic one", a == "0" and b == "1", "got %s and %s" % [a, b])
	# w3: the Admiral spares a pilot's ward.
	six = _six([2, 0, 0, 0, 0, 0])
	_place(extra)
	_gone("w3", "the Admiral retires the oldest that is not a pilot's", six, [2])
	# w3b: an automatic ward is not a pilot's either, so the oldest one goes.
	six = _six([1, 0, 0, 0, 0, 0])
	_place(extra)
	_gone("w3b", "the Admiral retires an automatic ward like one of theirs", six, [1])
	# w4: all six are pilots'.
	six = _six([2, 2, 2, 2, 2, 2])
	_place(extra)
	_gone("w4", "with six pilot wards the Admiral retires the oldest", six, [1])
	# w5: the automatic spending spares the pilots' wards.
	six = _six([2, 2, 2, 0, 0, 0])
	_place(extra, 1)
	_gone("w5", "the automatic spending retires the oldest that is not a pilot's", six, [4])
	# w6: and is refused when there is none, at no price.
	six = _six([2, 2, 2, 2, 2, 2])
	var r := _place(extra, 1)
	_check("w6", "the refusal", r == NO_ROOM and OrderKinds.reason_code(r) == "room", "said '%s', code %s" % [r, OrderKinds.reason_code(r)])
	_gone("w6", "the same six stand", six, [])
	_check("w6", "nothing is paid", _treasury() == MONEY, "treasury %.1f" % _treasury())


## The automatic spending itself (AdmiralSinksFeature._think).
func _w7() -> void:
	var sinks = world.features["admiral_sinks"]
	# Our entrances, listed the way the sinks list them.
	var mine: Array[Vector2] = []
	for e: Dictionary in world.map.entrances:
		var q: String = e["quad"]
		if (q == "tl" or q == "bl") == (TEAM == Rules.HALCYON):
			mine.append(e["lane"])
	var at := -1
	for i in mine.size():
		if not world.asteroids.blocked(mine[i], 20.0):
			at = i
			break
	_check("w7", "an entrance clear of rocks", at >= 0, "%d entrances" % mine.size())
	if at < 0:
		return
	var p := mine[at]
	# A ship of ours parked there, so that the team sees the spot.
	var profile := PilotProfile.new("Lamp", TEAM, 40, false)
	profile.hull_id = Ships.DEFAULT_HULL
	world.spawner.spawn_pilot_ship(profile, p, 0.0)
	world.vision.update_team(TEAM, world.visibility.viewers(TEAM))
	_clear()
	print("wards1_check: entrance %d at %s, a ship put there, seen %s, blocker '%s'" % [at, str(p), str(world.vision.is_visible(TEAM, p)), _blocker(p)])
	_check("w7", "the entrance is seen and clear", _blocker(p) == "", "blocker '%s'" % _blocker(p))
	# w7a: six pilot wards; the spending does nothing.
	var six := _six([2, 2, 2, 2, 2, 2])
	var used := _sink_wards()
	_refresh(sinks, at)
	_gone("w7a", "the same six stand", six, [])
	_check("w7a", "nothing is paid", _treasury() == MONEY, "treasury %.1f" % _treasury())
	_check("w7a", "sink_wards is unchanged", _sink_wards() == used, "%d then %d" % [used, _sink_wards()])
	# w7b: one of the six is the Admiral's; it makes room.
	six = _six([0, 2, 2, 2, 2, 2])
	used = _sink_wards()
	_refresh(sinks, at)
	_gone("w7b", "the Admiral's ward makes room", six, [1])
	var w := _newest(six)
	var by := "none" if w == null else str(w.get("placed_by"))
	var near := w != null and w.anchor.distance_to(p) < 1.0
	_check("w7b", "a new ward of the automatic spending at that entrance", near and by == "1", "at the entrance %s, placed_by %s" % [str(near), by])
	_check("w7b", "75 is paid", _treasury() == MONEY - 75.0, "treasury %.1f" % _treasury())
	_check("w7b", "sink_wards is one more", _sink_wards() == used + 1, "%d then %d" % [used, _sink_wards()])


## The blocker and the two steps a pilot's drop takes.
func _w8(extra: Vector2) -> void:
	# w8a: a pilot is refused until one of the six is a pilot's.
	var six := _six([0, 0, 0, 0, 0, 0])
	var none := _blocker(extra, 2)
	six[0].set("placed_by", 2)
	var one := _blocker(extra, 2)
	_check("w8a", "a pilot with six Admiral wards, then with one pilot ward", none == NO_ROOM and one == "", "said '%s' then '%s'" % [none, one])
	# w8b: ward_room() picks, launch_ward() does exactly that.
	six = _six([0, 2, 0, 0, 2, 0])
	if not world.command.has_method("ward_room"):
		_check("w8b", "ward_room() and launch_ward()", false, "no such method")
		_check("w8c", "launch_ward() with a refused room", false, "no such method")
		return
	var room = world.command.callv("ward_room", [TEAM, 2])
	world.command.callv("launch_ward", [TEAM, extra, 2, room])
	_gone("w8b", "the oldest pilot ward makes room", six, [2])
	var w := _newest(six)
	var by := "none" if w == null else str(w.get("placed_by"))
	_check("w8b", "the new ward is a pilot's", by == "2", "placed_by %s" % by)
	# w8c: launch_ward() handed a refused room does nothing.
	six = _six([2, 2, 2, 2, 2, 2])
	var refused = world.command.callv("ward_room", [TEAM, 1])
	_check("w8c", "the automatic spending has no room among six pilot wards", not bool(refused["ok"]), str(refused))
	world.command.callv("launch_ward", [TEAM, extra, 1, refused])
	_gone("w8c", "a refused room: the same six stand", six, [])


## A replay carries a computer's order out from its log line. So an automatic
## ward and one of the Admiral's are placed with a match log open, the log is
## read back, and its ward orders are carried out again.
func _w9(extra: Vector2) -> void:
	var path := "user://wards1_check_%d.log" % OS.get_process_id()
	_clear()
	_rich()
	if not world.orders.open_log(path):
		_check("w9", "a match log to write", false, path)
		return
	world.orders.log.header()
	_place(extra, 1)
	_place(spots[0])
	world.orders.log.flush()
	var lines: Array = OrderLog.read(path)["orders"]
	_clear()
	_rich()
	var before: Array = []
	var got: Array = []
	var said: Array = []
	for o: Dictionary in lines:
		said.append(o["settings"])
		world.orders.apply(o)
		var w := _newest(before)
		got.append("none" if w == null else str(w.get("placed_by")))
		before.append(w)
	_check("w9", "the log: the automatic order names who placed it, the Admiral's names nobody", said == [{"by": 1}, {}], str(said))
	_check("w9", "replayed, the automatic ward is still one and the Admiral's is the Admiral's", got == ["1", "0"], "placed_by %s" % str(got))


## Print a PASS or FAIL line for case `id` and count the failures.
func _check(id: String, what: String, ok: bool, detail: String = "") -> void:
	checks += 1
	print("%s %s %s: %s" % ["PASS" if ok else "FAIL", id, what, detail])
	if not ok:
		fails += 1


## Check which of the six (numbered 1 to 6) no longer stand, and that six wards
## stand.
func _gone(id: String, what: String, six: Array, want: Array) -> void:
	var got: Array = []
	for i in six.size():
		if not is_instance_valid(six[i]) or not six[i].alive:
			got.append(i + 1)
	var alive := _standing().size()
	_check(id, what, got == want and alive == 6, "gone %s (wanted %s), %d stand" % [str(got), str(want), alive])


## Our standing wards.
func _standing() -> Array:
	var out: Array = []
	for w in world.wards:
		if w.team == TEAM and w.alive:
			out.append(w)
	return out


## The standing ward that is not in `before`, or null.
func _newest(before: Array) -> Ward:
	for w: Ward in _standing():
		if not before.has(w):
			return w
	return null


## Remove every ward of ours.
func _clear() -> void:
	for w: Ward in _standing():
		world.combat.kill_silently(w)


## Fill the treasury.
func _rich() -> void:
	world.teams[TEAM].treasury = MONEY


## What the treasury holds now (credits).
func _treasury() -> float:
	return world.teams[TEAM].treasury


## The usage counter sink_wards so far.
func _sink_wards() -> int:
	return int(Game.usage.get("sink_wards", 0))


## Six fresh wards at the six spots, ward i with placed_at i and placed_by
## `kinds`[i - 1], and a full treasury after them.
func _six(kinds: Array) -> Array:
	_clear()
	var out: Array = []
	for i in 6:
		_rich()
		_place(spots[i])
		var w := _newest(out)
		w.placed_at = float(i + 1)
		w.set("placed_by", kinds[i])
		out.append(w)
	_rich()
	return out


## The arguments of an order call: the placer `by` only when one is named and
## the game knows the share rule.
func _args(spot: Vector2, by: int) -> Array:
	var out: Array = [TEAM, spot]
	if by >= 0 and world.command.has_method("ward_room"):
		out.append(by)
	return out


## place_ward() for our team at `spot`, as `by` (-1 = no placer named).
func _place(spot: Vector2, by: int = -1) -> String:
	return str(world.command.callv("place_ward", _args(spot, by)))


## ward_blocker() for our team at `spot`, as `by` (-1 = no placer named).
func _blocker(spot: Vector2, by: int = -1) -> String:
	return str(world.command.callv("ward_blocker", _args(spot, by)))


## Make the automatic spending's next think place a ward, trying entrance `at`
## first.
func _refresh(sinks, at: int) -> void:
	_rich()
	sinks._ward_t[TEAM] = 0.0
	sinks._ward_i[TEAM] = at
	sinks._think(TEAM)
