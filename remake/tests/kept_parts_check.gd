extends Node
## WHAT THIS IS: the check of the switch kept_parts (KeptParts): with it on, a part a pilot paid for stays theirs for
## ships of that size until the match ends, by computer pilots' records as by a person's; it comes back free on the next
## ship that can carry it, can be taken off and put on free, and is sold only by "sell_part". With it off, today's game.
##
## HOW IT WORKS: cases k1 to k19 run on the built match with the world frozen, on bare pilot records bought through the
## shop (a part is never put into a record by hand), and on the human's own record through HumanCmd, the hangar and the
## help page. The switches parts_wave (and for k16 gun_parts) are on for the run. Each case prints
## "kept_parts_check: REACHED <case> <n>" (the checks it made). A run that makes another number of checks than
## EXPECTED_CHECKS fails. What a build without the switch has no name for is read by get() and set().
## With --order-log or --replay it plays one short match instead (_play()): the human buys, takes off, dies, gets the
## part back and sells it, so that a replay of the recording can be compared with it.
##
## HOW TO RUN IT ("godot" is the Godot console program, started from the folder that holds remake/):
##   godot --headless --path remake --fixed-fps 60 -- --auto --role=pilot --bot=input --force-hud --test=kept_parts_check
##   the recorded match, then its replay (<log> is a file of your choice):
##   godot --headless --path remake --fixed-fps 60 -- --auto --role=pilot --seed=7 --secs=20 --no-pilots --no-jungle
##       --no-admiral-ai --variant=kept_parts:on,parts_wave:on --order-log=<log> --test=kept_parts_check
##   godot --headless --path remake --fixed-fps 60 -- --seed=7 --secs=20 --no-pilots --no-jungle --no-admiral-ai
##       --replay=<log> --test=kept_parts_check
##
## HOW TO READ THE OUTPUT: a "kept_parts_check: FAIL <case> <what>" line for each difference, then
## "kept_parts_check: N checks, K failures" (and, only when K is 0, "kept_parts_check: 0 failures").
##
## WHO USES IT: main.gd loads it for --test=kept_parts_check; a check list may run it. It changes the rule switches, the
## teams' unlocks and the human's record, so it is only for this check.

const VECTOR := "vector_drive"
const BULWARK := "bulwark_shield"
const MAST := "sensor_mast"
const BAY := "repair_drone_bay"
## Enough credits for anything.
const PURSE := 100000.0
## The words of the hangar, the toast and the help page.
const S1 := "Installed  ·  click to take off"
const S2 := "Owned  ·  click to fit, free"
const S6 := "Up to %d parts per ship. A part you buy stays yours for every ship of this size. Selling gives all you paid until you launch with it, %d%% after. Prices scale with ship size."
## The last sentence of the note with no hull.
const S7_END := "The ones you last used come back if the ship can carry them."
const S8 := "Your parts are kept. They come back on your next ship of the same size."
const S9 := "Changing ships sells your ship for %d%%. Your parts stay yours for ships of this size. You keep gear."
const S10 := "You lose your ship. Your parts stay yours for ships of that size. You keep gear and kits. Shop while you wait to respawn. The wait grows over time."
## How many checks a run makes, and how many the recorded match makes.
const EXPECTED_CHECKS := 97
const EXPECTED_MATCH_CHECKS := 3


## The match packet with its shop rows kept in a list instead of printed (k19).
class Tap:
	extends "res://tests/ai_packet.gd"
	var seen: Array[String] = []

	## One shop row: what happened, to what kind of thing, and its name.
	func _shop_row(_p: PilotProfile, what: String, kind: String, item: String, _price: float, _trade_in: float, _before: float) -> void:
		seen.append("%s %s %s" % [what, kind, item])


var world: World
var checks := 0
var failures := 0
## The seat number of the next test record (below Squads.CREW_SLOT_YARD).
var _seat := 20
## The toasts heard since the last clear.
var _toasts: Array[String] = []


## True while the recorded match is played (--order-log or --replay).
var _match := false
## The last tick of the recorded match acted on.
var _last_tick := -1


## main.gd calls this once, right after the World is built.
func setup(w: World) -> void:
	world = w
	if Game.options.has("order-log") or Game.options.has("replay"):
		_match = true
		# Before the World each tick, so a command is given where a replay gives it. det_hash ends the run at --secs.
		process_physics_priority = -100
		var det: Node = (load("res://tests/det_hash.gd") as GDScript).new()
		add_child(det)
		det.call("setup", w)
		return
	world.set_physics_process(false)
	_run.call_deferred()


## Godot calls this every tick, before the World's: the recorded match.
func _physics_process(_dt: float) -> void:
	if _match and world != null and world.human != null and world.tick_count != _last_tick:
		_last_tick = world.tick_count
		_play(world.tick_count)


## The recorded match at tick `t`. A replay gives the hangar commands itself; the dock and the death are done in both.
func _play(t: int) -> void:
	var h := world.human
	var drive := not world.orders.playing_back()
	if t == 30:
		_dock()
	elif t == 60 and drive:
		_cmd("buy_hull", ["fighter"])
		_cmd("toggle_module", [VECTOR])
		_cmd("toggle_module", [BULWARK])
	elif t == 90 and drive:
		_cmd("toggle_module", [BULWARK])
	elif t == 120 and drive:
		_cmd("launch")
	elif t == 300:
		_die(h.ship)
		_expect("match", h.state == "dead" and h.modules.is_empty(), "the death: %s %s" % [h.state, str(h.modules)])
	elif t == 420 and drive:
		_cmd("buy_hull", ["fighter"])
	elif t == 450:
		_expect("match", h.modules == [VECTOR], "refitted: %s" % str(h.modules))
	elif t == 480 and drive:
		_cmd("sell_part", [VECTOR])
	elif t == 540 and drive:
		_cmd("toggle_module", [BULWARK])
	elif t == 600:
		var owned: Array = (_store(h).get(0, {}) as Dictionary).get("owned", {}).keys()
		_expect("match", h.modules == [BULWARK] and owned == [BULWARK], "at the end: %s, owned %s" % [str(h.modules), str(owned)])
		if checks != EXPECTED_MATCH_CHECKS:
			failures += 1
			print("kept_parts_check: FAIL check count %d, expected %d" % [checks, EXPECTED_MATCH_CHECKS])
		print("kept_parts_check: recorded match, %d checks, %d failures" % [checks, failures])
		if failures == 0:
			print("kept_parts_check: 0 failures")


## Run every case with the switches on, put them back, print the verdict and quit.
func _run() -> void:
	for _i in 5:
		await get_tree().process_frame
	var kept_was: String = Game.variant("kept_parts")
	var wave_was: String = Game.variant("parts_wave")
	Game.variants["parts_wave"] = "on"
	_unlock()
	Events.toast.connect(func(text: String) -> void: _toasts.append(text))
	var cases: Array[Callable] = [_k1, _k2, _k3, _k4, _k5, _k6, _k7, _k8, _k9, _k10, _k11, _k12, _k13, _k14, _k15, _k16, _k17, _k18, _k19]
	for i in cases.size():
		_switch("on")
		var before := checks
		cases[i].call()
		print("kept_parts_check: REACHED k%d %d" % [i + 1, checks - before])
	Game.variants["kept_parts"] = kept_was
	Game.variants["parts_wave"] = wave_was
	if checks != EXPECTED_CHECKS:
		failures += 1
		print("kept_parts_check: FAIL check count %d, expected %d" % [checks, EXPECTED_CHECKS])
	print("kept_parts_check: %d checks, %d failures" % [checks, failures])
	if failures == 0:
		print("kept_parts_check: 0 failures")
	get_tree().quit()


# --- helpers ------------------------------------------------------------------------------

## Count one check of case `tag` and say what went wrong when `ok` is false.
func _expect(tag: String, ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("kept_parts_check: FAIL %s %s" % [tag, what])


## Set the match's switch kept_parts to `word`.
func _switch(word: String) -> void:
	Game.variants["kept_parts"] = word


## Both teams get every hull: its facility and its research.
func _unlock() -> void:
	for t: TeamState in world.teams:
		# (HANGAR_LIST: the Heavy Bomber is not in Ships.ORDER.)
		for hid: String in Ships.HANGAR_LIST:
			var u := String(Ships.HULLS[hid]["unlock"])
			if u.begins_with("fac:"):
				t.facilities[u.substr(4)] = true
			elif u != "":
				t.facilities[["fighter", "corvette", "frigate", "capital"][Ships.size_of(hid)]] = true
				t.done[u] = true


## A record of a person (or of a computer pilot) on hull `hid` with no parts and PURSE credits, in the match's list.
func _record(hid: String, person: bool = true, team: int = -1, callsign: String = "") -> PilotProfile:
	_seat += 1
	var p := PilotProfile.new(callsign if callsign != "" else "kept %d" % _seat, world.human.team if team < 0 else team, _seat, person)
	p.hull_id = hid
	p.credits = PURSE
	world.profiles.append(p)
	return p


## Buy (or fit, or take off) each part of `ids` at the shop; the refusals joined.
func _buy(p: PilotProfile, ids: Array) -> String:
	var said := ""
	for id: String in ids:
		said += p.toggle_module(id)
	return said


## Launch record `p` through World.launch; a record that is not the human's flies with no driver.
func _launch(p: PilotProfile) -> Ship:
	p.state = "docked"
	var s := world.launch(p)
	if s != null and p != world.human:
		s.controller = null
	return s


## Destroy ship `s`, with no killer.
func _die(s: Ship) -> void:
	if s != null:
		world.combat.kill(s, DamageInfo.new())


## The next ship of record `p`, bought as after a death or at the dock.
func _hull(p: PilotProfile, hid: String) -> String:
	p.state = "docked"
	return p.buy_hull(hid, world.teams[p.team])


## The store of record `p`; empty on a build without one.
func _store(p: PilotProfile) -> Dictionary:
	var v: Variant = p.get("kept")
	return v if v is Dictionary else {}


## The human back at the mothership on hull `hid` with no part, nothing owned and a full purse.
func _human(hid: String) -> PilotProfile:
	_dock()
	var h := world.human
	h.hull_id = hid
	h.modules.clear()
	h.set("kept", {})
	h.set("kept_log", [])
	h.ledger.clear()
	h.credits = PURSE
	return h


## Bring the human back to the mothership.
func _dock() -> void:
	var h := world.human
	if h.ship != null and is_instance_valid(h.ship) and h.ship.alive:
		world.try_dock(h.ship, true)
	h.state = "docked"


## The hangar's command door, for the human.
func _cmd(kind: String, args: Array = []) -> String:
	return HumanCmd.run(world, kind, args)


## Open tab `tab_name` of the human's hangar.
func _tab(tab_name: String) -> Hangar:
	var hud := get_tree().root.find_child("Hud", true, false) as Hud
	var hg: Hangar = hud.hangar
	hg._set_tab(tab_name)
	hg._refresh()
	return hg


## The card `key` of hangar `hg`, or null.
func _card(hg: Hangar, key: String) -> CardButton:
	return hg._cards.get(key) as CardButton


## The footer of card `c`, "" with no card.
func _foot(c: CardButton) -> String:
	return "" if c == null else c.foot.text


## The sell button of card `c`, or null when there is none to see.
func _button(c: CardButton) -> Button:
	var b := (null if c == null else c.extra.get_node_or_null("Sell")) as Button
	return b if b != null and b.visible else null


## The text of button `b`, "" with no button.
func _words(b: Button) -> String:
	return "" if b == null else b.text


# --- the cases ----------------------------------------------------------------------------

## k1: a death keeps the parts.
func _k1() -> void:
	var p := _record("fighter")
	var said := _buy(p, [VECTOR, BULWARK])
	_expect("k1", said == "" and p.modules == [VECTOR, BULWARK], "buying: '%s' %s" % [said, str(p.modules)])
	_die(_launch(p))
	_expect("k1", p.state == "dead" and p.modules.is_empty(), "destroyed: %s %s" % [p.state, str(p.modules)])
	var had := p.credits
	_hull(p, "fighter")
	_expect("k1", p.modules == [VECTOR, BULWARK] and is_equal_approx(had - p.credits, 150.0), "a new Fighter: %s, paid %.0f (want 150)" % [str(p.modules), had - p.credits])


## k2: Fighter to Lance at the dock: the parts go along and no part money moves.
func _k2() -> void:
	var p := _record("fighter")
	_buy(p, [VECTOR, BULWARK])
	var had := p.credits
	var said := _hull(p, "lance")
	_expect("k2", said == "" and p.modules == [VECTOR, BULWARK], "on the Lance: '%s' %s" % [said, str(p.modules)])
	_expect("k2", is_equal_approx(p.credits - had, 75.0 - 300.0), "credits changed %.0f (want -225)" % (p.credits - had))


## k3: each size owns its own.
func _k3() -> void:
	var p := _record("fighter")
	_buy(p, [VECTOR])
	_hull(p, "logistics")
	_expect("k3", p.modules.is_empty(), "a Logistics Corvette starts with %s" % str(p.modules))
	var had := p.credits
	var said := _buy(p, [VECTOR])
	_expect("k3", said == "" and p.modules == [VECTOR] and is_equal_approx(had - p.credits, 208.0), "buying it there: '%s' %s, paid %.0f" % [said, str(p.modules), had - p.credits])
	var back := float(Ships.HULLS["logistics"]["price"]) * Rules.HULL_TRADE_IN
	had = p.credits
	_hull(p, "fighter")
	_expect("k3", p.modules == [VECTOR] and is_equal_approx(p.credits - had, back - 150.0), "back on a Fighter: %s, credits changed %.0f" % [str(p.modules), p.credits - had])
	had = p.credits
	_hull(p, "logistics")
	_expect("k3", p.modules == [VECTOR] and is_equal_approx(p.credits - had, 75.0 - float(Ships.HULLS["logistics"]["price"])), "the Corvette again: %s, credits changed %.0f" % [str(p.modules), p.credits - had])


## k4: a part the hull cannot carry waits.
func _k4() -> void:
	var p := _record("fighter")
	_buy(p, [MAST, BAY])
	_hull(p, "bomber_heavy")
	_expect("k4", p.modules == [BAY], "on the Heavy Bomber: %s" % str(p.modules))
	var errs: Array = Fit.validate(Fit.build_from_modules("bomber_heavy", p.modules))["errors"]
	_expect("k4", errs.is_empty(), "the build: %s" % str(errs))
	_expect("k4", p.module_blocker(BULWARK) == "", "a Bulwark there: '%s'" % p.module_blocker(BULWARK))
	var s := _launch(p)
	_expect("k4", s != null and s.modules == [BAY], "it launches with %s" % ("nothing" if s == null else str(s.modules)))
	if s != null:
		world.try_dock(s, true)
	_hull(p, "fighter")
	_expect("k4", p.modules == [MAST, BAY], "back on a Fighter: %s" % str(p.modules))
	_expect("k4", PilotProfileShop.utility_blocker_for("fighter", [MAST, BAY], "command_array") != "", "a third utility part on two slots passes the slot check")


## k5: the newer choice wins; the waiting part does not push it out.
func _k5() -> void:
	var p := _record("fighter")
	_buy(p, [MAST, BAY])
	_hull(p, "bomber_heavy")
	var said := _buy(p, [BULWARK])
	_expect("k5", said == "" and p.modules == [BAY, BULWARK], "a Bulwark on the Heavy Bomber: '%s' %s" % [said, str(p.modules)])
	_hull(p, "fighter")
	_expect("k5", p.modules == [BAY, BULWARK], "the Fighter then: %s" % str(p.modules))
	var had := p.credits
	p.toggle_module(BULWARK)
	said = _buy(p, [MAST])
	_expect("k5", said == "" and p.modules == [BAY, MAST] and is_equal_approx(p.credits, had), "the mast waits, still owned: '%s' %s, credits changed %.0f" % [said, str(p.modules), p.credits - had])


## k6: more parts owned than places.
func _k6() -> void:
	var places := Modules.MAX_PER_SHIP
	var pool: Array = [VECTOR, BULWARK, MAST, "deep_cells", "heavy_plating"]
	var first: Array = pool.slice(0, places)
	var extra: String = pool[places]
	var put_away: String = first[0]
	var p := _record("fighter")
	var said := _buy(p, first)
	p.toggle_module(put_away)
	said += _buy(p, [extra])
	var wanted: Array = first.slice(1)
	wanted.append(extra)
	_expect("k6", said == "" and p.modules == wanted, "one put away, another bought: '%s' %s" % [said, str(p.modules)])
	var no := p.toggle_module(put_away)
	_expect("k6", no == "Ships hold %d parts; take one off first" % places and p.modules == wanted, "the put-away part with the places full: '%s' %s" % [no, str(p.modules)])
	_die(_launch(p))
	var had := p.credits
	_hull(p, "fighter")
	_expect("k6", p.modules == wanted and is_equal_approx(had - p.credits, 150.0), "the new ship: %s, paid %.0f" % [str(p.modules), had - p.credits])
	had = p.credits
	p.toggle_module(extra)
	var back := p.toggle_module(put_away)
	_expect("k6", back == "" and p.modules.has(put_away) and not p.modules.has(extra) and is_equal_approx(p.credits, had), "swapped free: '%s' %s, credits changed %.0f" % [back, str(p.modules), p.credits - had])


## k7: a sale pays all until the launch, half after; only at the dock or waiting to respawn.
func _k7() -> void:
	var h := _human("fighter")
	_cmd("toggle_module", [VECTOR])
	var had := h.credits
	var said := _cmd("sell_part", [VECTOR])
	_expect("k7", said == "" and is_equal_approx(h.credits - had, 130.0) and h.modules.is_empty(), "not flown: '%s', %.0f back, %s" % [said, h.credits - had, str(h.modules)])
	had = h.credits
	_cmd("toggle_module", [VECTOR])
	_expect("k7", is_equal_approx(had - h.credits, 130.0), "a sold part costs again: %.0f" % (had - h.credits))
	_cmd("launch")
	_dock()
	had = h.credits
	said = _cmd("sell_part", [VECTOR])
	_expect("k7", said == "" and is_equal_approx(h.credits - had, 65.0), "flown and docked: '%s', %.0f back" % [said, h.credits - had])
	_cmd("toggle_module", [VECTOR])
	_cmd("launch")
	_die(h.ship)
	h.state = "docked"
	_cmd("buy_hull", ["fighter"])
	had = h.credits
	said = _cmd("sell_part", [VECTOR])
	_expect("k7", said == "" and is_equal_approx(h.credits - had, 65.0), "flown, destroyed, sold from the next ship: '%s', %.0f back" % [said, h.credits - had])
	had = h.credits
	for i in 2:
		_cmd("toggle_module", [VECTOR])
		_cmd("sell_part", [VECTOR])
	_expect("k7", is_equal_approx(h.credits, had) and h.modules.is_empty(), "bought and sold twice unflown: credits changed %.0f, %s" % [h.credits - had, str(h.modules)])
	_cmd("toggle_module", [VECTOR])
	_cmd("launch")
	had = h.credits
	said = _cmd("sell_part", [VECTOR])
	_dock()
	_expect("k7", said == "You must be docked at the mothership" and is_equal_approx(h.credits, had) and h.modules == [VECTOR], "a sale in flight: '%s', credits changed %.0f, %s" % [said, h.credits - had, str(h.modules)])
	_cmd("toggle_module", [VECTOR])
	had = h.credits
	said = _cmd("sell_part", [VECTOR])
	_expect("k7", said == "" and is_equal_approx(h.credits - had, 65.0), "a taken-off part: '%s', %.0f back" % [said, h.credits - had])
	var log_v: Variant = h.get("kept_log")
	var filed: Array = log_v if log_v is Array else []
	var bought := filed.filter(func(e: Dictionary) -> bool: return e["kind"] == "bought").size()
	var sold := filed.filter(func(e: Dictionary) -> bool: return e["kind"] == "sold").size()
	_expect("k7", bought == 6 and sold == 6, "filed: %d bought and %d sold (want 6 and 6)" % [bought, sold])
	_cmd("toggle_module", [VECTOR])
	had = h.credits
	h.state = "spooling"
	said = _cmd("sell_part", [VECTOR])
	h.state = "docked"
	_expect("k7", said == "You must be docked at the mothership" and is_equal_approx(h.credits, had) and h.modules == [VECTOR], "a sale while spooling: '%s', credits changed %.0f, %s" % [said, h.credits - had, str(h.modules)])
	var ms := world.mothership(h.team)
	var failure_was := ms.failure_t
	ms.failure_t = 30.0
	said = _cmd("sell_part", [VECTOR])
	ms.failure_t = failure_was
	_expect("k7", said == "You must be docked at the mothership" and is_equal_approx(h.credits, had) and h.modules == [VECTOR], "a sale with the mothership offline: '%s', credits changed %.0f, %s" % [said, h.credits - had, str(h.modules)])


## k8: with the ledger in the hangar, the store still does the parts' books.
func _k8() -> void:
	Game.variants["hangar_ledger"] = "on"
	var h := _human("fighter")
	var start := h.credits
	var got: Array = []
	var said := ""
	for step: Array in [["toggle_module", [VECTOR]], ["toggle_module", [VECTOR]], ["sell_part", [VECTOR]], ["undo", []]]:
		said = _cmd(step[0], step[1])
		got.append(int(h.credits - start))
	_expect("k8", got == [-130, -130, 0, 0] and said == "Nothing to undo", "buy, take off, sell, undo: %s, '%s'" % [str(got), said])
	h = _human("fighter")
	_cmd("toggle_module", [VECTOR])
	_cmd("toggle_module", [BULWARK])
	_cmd("buy_hull", ["lance"])
	var had := h.credits
	said = _cmd("undo")
	_expect("k8", said == "" and is_equal_approx(h.credits - had, 140.0) and h.modules == [VECTOR], "undo on a Lance: '%s', %.0f back, %s" % [said, h.credits - had, str(h.modules)])
	var log_v: Variant = h.get("kept_log")
	var last: Dictionary = (log_v as Array).back() if log_v is Array and not (log_v as Array).is_empty() else {}
	_expect("k8", last.get("part") == BULWARK and last.get("kind") == "sold" and int(last.get("credits", 0)) == 140, "the undo filed as %s" % str(last))
	_cmd("launch")
	said = _cmd("undo")
	_dock()
	_expect("k8", said == "Nothing to undo" and h.modules == [VECTOR], "undo after a launch: '%s', %s" % [said, str(h.modules)])
	Game.variants["hangar_ledger"] = "off"


## k9: what a kill pays ("on" the hull alone, "on_full" hull and parts); insurance, buyback and the series hold the hull alone.
func _k9() -> void:
	for word: String in ["on", "on_full"]:
		_switch(word)
		var v := _record("fighter", true, 1 - world.human.team)
		v.slot = 9
		_buy(v, [VECTOR, BULWARK])
		v.inventory[0] = {"id": "chair_eject", "count": 1}
		v.gear_changed()
		var killer := _record("")
		var s := _launch(v)
		var back := BuybackFeature.new()
		back.world = world
		back._on_unit_killed(s, null)
		var ser := MatchSeries.new()
		ser.setup(world)
		ser.set("_started", true)
		var d := DamageInfo.new()
		d.source_uid = 900000 + killer.slot
		d.source_profile = killer
		d.source_team = killer.team
		d.source_is_pilot = true
		var had := v.credits
		var earned := killer.earned
		world.combat.kill(s, d)
		var worth := 420.0 if word == "on_full" else 150.0
		var want := float(Rules.tune("kill_base", Rules.KILL_BASE)) + worth * float(Rules.tune("kill_value_share", Rules.KILL_VALUE_SHARE))
		_expect("k9", is_equal_approx(killer.earned - earned, want), "%s: the kill paid %.2f, want %.2f" % [word, killer.earned - earned, want])
		_expect("k9", is_equal_approx(v.credits - had, 45.0), "%s: insurance paid %.2f, want 45" % [word, v.credits - had])
		_expect("k9", is_equal_approx(float(back.lost_value.get(v, -1.0)), 150.0), "%s: buyback holds %s" % [word, str(back.lost_value.get(v, -1.0))])
		var rows := ser.events.filter(func(e: Dictionary) -> bool: return e["k"] == "ship" and e["victim"] == v.callsign)
		_expect("k9", rows.size() == 1 and int(rows[0]["lost"]) == 150, "%s: the series filed %s" % [word, str(rows)])
		ser.free()


## k10: a computer pilot keeps parts by the same code, fitted before its shopping looks.
func _k10() -> void:
	var p := _record("logistics", false)
	var price := float(Ships.HULLS["logistics"]["price"])
	var had := p.credits
	var said := _buy(p, ["pd_module"])
	_expect("k10", said == "" and is_equal_approx(had - p.credits, 320.0), "buying Point defense: '%s', paid %.0f" % [said, had - p.credits])
	_die(_launch(p))
	had = p.credits
	_hull(p, "logistics")
	_expect("k10", p.modules == ["pd_module"] and is_equal_approx(had - p.credits, price), "the next Corvette at once: %s, paid %.0f" % [str(p.modules), had - p.credits])
	had = p.credits
	PilotShopping.buy_list(p, 0, ["pd_module"])
	_expect("k10", p.modules == ["pd_module"] and is_equal_approx(p.credits, had), "after its shopping: %s, paid %.0f more" % [str(p.modules), had - p.credits])


## k11: the escape Scout carries the small set.
func _k11() -> void:
	var p := _record("fighter")
	_buy(p, [VECTOR, BULWARK])
	_hull(p, "destroyer")
	ShipWreck.abandon(_launch(p))
	var craft := p.ship
	_expect("k11", craft != null and craft.hull_id == "scout" and craft.modules == [VECTOR, BULWARK], "the escape Scout: %s" % ("none" if craft == null else "%s with %s" % [craft.hull_id, str(craft.modules)]))


## k12: "off" is today's game, and the switch is read by team.
func _k12() -> void:
	_switch("off")
	var p := _record("fighter")
	_buy(p, [VECTOR])
	_expect("k12", _store(p).is_empty(), "off: stored %s" % str(_store(p)))
	var had := p.credits
	p.toggle_module(VECTOR)
	_expect("k12", is_equal_approx(p.credits - had, 52.0), "off: taking it off gave %.0f, want 52" % (p.credits - had))
	_buy(p, [VECTOR])
	had = p.credits
	_hull(p, "scout")
	_expect("k12", p.modules.is_empty() and is_equal_approx(p.credits - had, 127.0), "off: a new hull: %s, %.0f back, want 127" % [str(p.modules), p.credits - had])
	_buy(p, [VECTOR])
	_die(_launch(p))
	_hull(p, "scout")
	_expect("k12", p.modules.is_empty() and _store(p).is_empty(), "off: after a death %s, stored %s" % [str(p.modules), str(_store(p))])
	var off_log: Variant = p.get("kept_log")
	_expect("k12", not (off_log is Array) or (off_log as Array).is_empty(), "off: filed %s" % str(off_log))
	# A crew never holds a part, with the switch on for its team.
	_switch("on")
	var crew := _record("logistics", false)
	crew.is_crew = true
	var said := _buy(crew, ["pd_module"])
	_expect("k12", said == "" and crew.modules == ["pd_module"] and _store(crew).is_empty(), "a crew: '%s' %s, stored %s" % [said, str(crew.modules), str(_store(crew))])
	_hull(crew, "support")
	_expect("k12", crew.modules.is_empty(), "a crew's new hull carries %s" % str(crew.modules))
	world.profiles.erase(crew)
	_switch("off")
	var own_was: Dictionary = Game.team_variants[1].duplicate()
	Game.team_variants[1]["kept_parts"] = "on"
	var one := _record("fighter", true, 1)
	var zero := _record("fighter", true, 0)
	for q: PilotProfile in [one, zero]:
		_buy(q, [VECTOR])
		_die(_launch(q))
		_hull(q, "fighter")
	_expect("k12", one.modules == [VECTOR], "team 1 on: its pilot has %s" % str(one.modules))
	_expect("k12", zero.modules.is_empty() and _store(zero).is_empty(), "team 0 off: its pilot has %s, stored %s" % [str(zero.modules), str(_store(zero))])
	Game.team_variants[1] = own_was


## The two match fingerprints: the recording's (OrderLog) and det_hash's.
func _prints() -> Array:
	var det: Node = (load("res://tests/det_hash.gd") as GDScript).new()
	det.set("world", world)
	var out := [OrderLog.fingerprint(world), String(det.call("_fingerprint"))]
	det.free()
	return out


## Both fingerprints of `a` and `b` must differ; `what` is the one thing that does.
func _differ(what: String, a: Array, b: Array) -> void:
	_expect("k13", a[0] != b[0], "the recording's fingerprint does not see %s" % what)
	_expect("k13", a[1] != b[1], "det_hash's fingerprint does not see %s" % what)


## k13: both fingerprints see the store, and a recording keeps the switch.
func _k13() -> void:
	var p := _record("fighter")
	_buy(p, [VECTOR, BULWARK])
	var was: Dictionary = _store(p).duplicate(true)
	var one := _prints()
	var order: Array = (_store(p).get(0, {}) as Dictionary).get("order", [])
	order.reverse()
	_differ("the wanted order", one, _prints())
	var paid: Dictionary = was.duplicate(true)
	if paid.has(0):
		paid[0]["owned"][VECTOR]["paid"] = 999
	p.set("kept", paid)
	_differ("a paid sum", one, _prints())
	var turned: Dictionary = was.duplicate(true)
	if turned.has(0):
		var ids: Array = turned[0]["owned"].keys()
		ids.reverse()
		var entries := {}
		for id: String in ids:
			entries[id] = turned[0]["owned"][id]
		turned[0]["owned"] = entries
	p.set("kept", turned)
	_differ("the purchase order", one, _prints())
	p.set("kept", was)
	var both: Array = []
	for after: bool in [false, true]:
		var q := _record("fighter", true, -1, "kept twin")
		_buy(q, [MAST, BAY])
		if not after:
			q.toggle_module(BAY)
		_hull(q, "bomber_heavy")
		if after:
			q.toggle_module(BAY)
		both.append(_prints())
		world.profiles.erase(q)
	_differ("a part taken off before or after a change of hull", both[0], both[1])
	var named := false
	for line: String in (load("res://scripts/autoload/game.gd") as GDScript).source_code.split("\n"):
		if line.contains("for key: String in [\"damage_model\""):
			named = line.contains("\"kept_parts\"")
	_expect("k13", named, "game.gd's list of the rules a recording keeps holds no kept_parts")


## The human team's count of usage key `key`.
func _used(key: String) -> int:
	return int(Game.usage.get("%s:team%d" % [key, world.human.team], 0))


## k14: the four counters.
func _k14() -> void:
	var p := _record("fighter")
	var was := _used("parts_paid")
	_buy(p, [VECTOR, BULWARK])
	_expect("k14", _used("parts_paid") - was == 270, "parts_paid rose by %d, want 270" % (_used("parts_paid") - was))
	_die(_launch(p))
	was = _used("kept_refit")
	_hull(p, "fighter")
	_expect("k14", _used("kept_refit") - was == 2, "kept_refit rose by %d, want 2" % (_used("kept_refit") - was))
	var q := _record("fighter")
	_buy(q, [MAST, BAY])
	_hull(q, "bomber_heavy")
	was = _used("kept_waiting")
	var s := _launch(q)
	_expect("k14", _used("kept_waiting") - was == 1, "kept_waiting rose by %d, want 1" % (_used("kept_waiting") - was))
	if s != null:
		world.try_dock(s, true)
	_human("fighter")
	_cmd("toggle_module", [VECTOR])
	was = _used("kept_sold")
	_cmd("sell_part", [VECTOR])
	_expect("k14", _used("kept_sold") - was == 1, "kept_sold rose by %d, want 1" % (_used("kept_sold") - was))


## k15: the words on the screens (switch on).
func _k15() -> void:
	var places := Modules.MAX_PER_SHIP
	var h := _human("fighter")
	# The Vector drive is bought and taken off, and every place is then filled with other parts.
	var others: Array = [BULWARK, MAST, "deep_cells", "heavy_plating"]
	_cmd("toggle_module", [VECTOR])
	_cmd("toggle_module", [VECTOR])
	for i in places:
		_cmd("toggle_module", [others[i]])
	var hg := _tab("Parts")
	var full := "Owned  ·  Ships hold %d parts; take one off first" % places
	_expect("k15", _foot(_card(hg, "part:" + VECTOR)) == full, "S3, the places full: '%s'" % _foot(_card(hg, "part:" + VECTOR)))
	var dim := _card(hg, "part:" + VECTOR)
	if dim != null:
		dim.mouse_entered.emit()
		dim.mouse_exited.emit()
	_expect("k15", dim != null and dim.disabled and _button(dim) != null and is_equal_approx(dim.extra.modulate.a, 1.0), "the Sell button on a dim card is faded to %.2f" % (0.0 if dim == null else dim.extra.modulate.a))
	_expect("k15", _foot(_card(hg, "part:" + BULWARK)) == S1, "S1: '%s'" % _foot(_card(hg, "part:" + BULWARK)))
	_expect("k15", _words(_button(_card(hg, "part:" + BULWARK))) == "Sell for 140", "the button: '%s'" % _words(_button(_card(hg, "part:" + BULWARK))))
	var note := (hg._cards.get("note") as Label).text
	_expect("k15", note == S6 % [places, 50], "S6: '%s'" % note)
	hg = _tab("Ships")
	var lance := _foot(_card(hg, "ship:lance"))
	_expect("k15", lance == "300 credits (225 after trade-in)", "the Ships footer: '%s'" % lance)
	_expect("k15", hg._sub.text.contains(S9 % roundi(Rules.HULL_TRADE_IN * 100.0)), "S9: '%s'" % hg._sub.text)
	_cmd("toggle_module", [MAST])
	hg = _tab("Parts")
	_expect("k15", _foot(_card(hg, "part:" + VECTOR)) == S2, "S2: '%s'" % _foot(_card(hg, "part:" + VECTOR)))
	var had := h.credits
	var sell := _button(_card(hg, "part:" + VECTOR))
	if sell != null:
		sell.pressed.emit()
	_expect("k15", is_equal_approx(h.credits - had, 130.0) and _button(_card(hg, "part:" + VECTOR)) == null, "the button sells: %.0f back" % (h.credits - had))
	had = h.credits
	var bulwark := _card(hg, "part:" + BULWARK)
	if bulwark != null:
		bulwark.pressed.emit()
	_expect("k15", h.modules.is_empty() and is_equal_approx(h.credits, had), "a click on a fitted card takes off and never sells: %s, credits changed %.0f" % [str(h.modules), h.credits - had])
	_cmd("toggle_module", [VECTOR])
	_cmd("toggle_module", [BULWARK])
	_cmd("toggle_module", [VECTOR])
	_cmd("toggle_module", [MAST])
	var kept_hull := h.hull_id
	h.hull_id = ""
	h.modules.clear()
	hg = _tab("Parts")
	note = (hg._cards.get("note") as Label).text
	var bare := _card(hg, "part:" + BULWARK)
	_expect("k15", note.begins_with("Owned: Strike craft: ") and note.ends_with(S7_END), "S7: '%s'" % note)
	_expect("k15", note.contains("Vector drive") and note.contains("Bulwark") and note.contains("Sensor mast"), "S7 names each owned part: '%s'" % note)
	_expect("k15", _foot(bare) == "Pick a ship first" and _button(bare) == null, "no hull: the card says '%s' and sells nothing" % _foot(bare))
	h.hull_id = kept_hull
	var help := ""
	for page: String in HelpPanel.PAGES:
		for entry: Array in HelpPanel.page_entries(page):
			if entry[0] == "When you die":
				help = entry[1]
	_expect("k15", help == S10, "S10: '%s'" % help)
	_cmd("buy_hull", ["lance"])
	_cmd("launch")
	hg = _tab("Parts")
	var fitted := _card(hg, "part:" + (h.modules[0] if not h.modules.is_empty() else BULWARK))
	_expect("k15", _foot(fitted) == "Installed" and _button(fitted) == null, "in flight: '%s'" % _foot(fitted))
	_toasts.clear()
	_die(h.ship)
	_expect("k15", _toasts.count(S8) == 1, "S8 at the death: %s" % str(_toasts))


## k16: a paid gun is the plainest part that waits (the switch gun_parts).
func _k16() -> void:
	var guns_was: String = Game.variant("gun_parts")
	Game.variants["gun_parts"] = "on"
	var p := _record("fighter")
	var said := _buy(p, ["gun_needle"])
	_expect("k16", said == "" and p.modules == ["gun_needle"], "buying the Needle: '%s' %s" % [said, str(p.modules)])
	_hull(p, "lance")
	_expect("k16", p.modules.is_empty() and p.module_blocker(VECTOR) == "", "on a Lance it waits and uses no place: %s" % str(p.modules))
	var had := p.credits
	_hull(p, "scout")
	_expect("k16", p.modules == ["gun_needle"] and is_equal_approx(p.credits - had, 150.0), "the next Scout: %s, credits changed %.0f" % [str(p.modules), p.credits - had])
	var s := _launch(p)
	var gun := "" if s == null or s.mounts.is_empty() else String(s.mounts[0].weapon_id)
	_expect("k16", gun == "needle_gun", "the Scout flies '%s'" % gun)
	Game.variants["gun_parts"] = guns_was


## k17: the words at a death only when a wanted part of the lost ship's size is kept.
func _k17() -> void:
	var h := _human("destroyer")
	_cmd("toggle_module", [VECTOR])
	_cmd("buy_hull", ["fighter"])
	_cmd("launch")
	_toasts.clear()
	_die(h.ship)
	_expect("k17", _toasts.count(S8) == 0, "only a Destroyer part, lost a Fighter: %s" % str(_toasts))
	h = _human("fighter")
	_cmd("toggle_module", [VECTOR])
	_cmd("toggle_module", [VECTOR])
	_cmd("launch")
	_toasts.clear()
	_die(h.ship)
	_expect("k17", _toasts.count(S8) == 0, "every part taken off: %s" % str(_toasts))


## k18: with more places than utility slots (the limit set to 3 here, and put back) an owned third part goes on from its card.
func _k18() -> void:
	var table: GDScript = load("res://scripts/data/modules.gd")
	var places_was: int = table.get("MAX_PER_SHIP")
	table.set("MAX_PER_SHIP", 3)
	_expect("k18", int(table.get("MAX_PER_SHIP")) == 3, "the limit could not be set: %d" % int(table.get("MAX_PER_SHIP")))
	var h := _human("fighter")
	_cmd("toggle_module", [VECTOR])
	_cmd("toggle_module", [VECTOR])
	_cmd("toggle_module", [BULWARK])
	_cmd("toggle_module", [MAST])
	var c := _card(_tab("Parts"), "part:" + VECTOR)
	_expect("k18", _foot(c) == S2 and not c.disabled, "two of three places, the third part owned: '%s'" % _foot(c))
	var had := h.credits
	if c != null and not c.disabled:
		c.pressed.emit()
	_expect("k18", h.modules.size() == 3 and h.modules.has(VECTOR) and is_equal_approx(h.credits, had), "put on from the card: %s, credits changed %.0f" % [str(h.modules), h.credits - had])
	table.set("MAX_PER_SHIP", places_was)


## k19: the match packet files no "refitted" row for a part bought between the same two looks.
func _k19() -> void:
	var p := _record("fighter")
	_buy(p, [VECTOR])
	var tap := Tap.new()
	tap._watch_shop(p, tap._held(p, {}))
	tap.seen.clear()
	_hull(p, "lance")
	_buy(p, [BULWARK])
	tap._watch_shop(p, tap._held(p, {}))
	var bought := String(Parts.ROWS[BULWARK]["label"])
	_expect("k19", tap.seen.has("bought part " + bought) and not tap.seen.has("refitted part " + bought), "the part bought in the same look: %s" % str(tap.seen))
	_expect("k19", tap.seen.has("refitted part " + String(Parts.ROWS[VECTOR]["label"])), "the part that came along: %s" % str(tap.seen))
	tap.free()
