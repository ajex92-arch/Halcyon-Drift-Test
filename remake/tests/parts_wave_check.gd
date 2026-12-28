extends Node
## WHAT THIS IS: the check of the switch parts_wave (CS4a-S): with it on, the ten new parts
## (two engine drives, two reactors, two shields, one plating, three utility parts) are for sale to
## a person, on the Parts tab, in the shop, the help page and the team value, and to no computer
## pilot. With it off, today's shop is unchanged.
##
## HOW IT WORKS: cases w1 to w14 run on the built match with the world frozen, on the real hangar of
## the human's HUD and on bare pilot records; each case prints "parts_wave_check: REACHED <case> <n>"
## (the asks it made). Case w15 runs instead when the run also has --ai-packet: a person buys and then
## sells the Interceptor drive while the match steps, and the packet's "AIPB" rows show the price
## paid and the money given back (read from the run's output; the test cannot read it). A run that makes another number
## of checks than EXPECTED_CHECKS (EXPECTED_PACKET_CHECKS with --ai-packet) fails.
##
## HOW TO RUN IT ("godot" is the Godot console program, started from the folder that holds remake/):
##   godot --headless --path remake --fixed-fps 60 -- --auto --role=pilot --bot=input --force-hud --test=parts_wave_check
##   (and the same with --ai-packet added, for w15)
##
## HOW TO READ THE OUTPUT: a "parts_wave_check: FAIL <case> <what>" line for each difference, then
## "parts_wave_check: N checks, K failures" (and, only when K is 0, "parts_wave_check: 0 failures").
##
## WHO USES IT: main.gd loads it for --test=parts_wave_check; a check list may run it. It changes
## the rule switch, the human's hull, parts and credits, so it is only for this check.

## The ten new parts, typed here as the check's answer.
const TEN := ["interceptor_drive", "vector_drive", "deep_cells", "hot_core", "bulwark_shield", "rapid_shield", "heavy_plating", "sensor_mast", "repair_drone_bay", "command_array"]
## The words that end the card of each of the ten.
const COMPUTER_LINE := " The computer does not use this yet."
## The shop's sentences.
const ENGINE_FULL := "Only one engine part fits. Sell your Interceptor drive first."
const UTILITY_FULL := "Only one utility part fits. Sell your Sensor mast first."
## Enough credits for anything.
const PURSE := 100000.0
## How many checks a run makes: cases w1 to w14 (w9's share follows the match's eleven computer brains), and with
## --ai-packet w15's one.
const EXPECTED_CHECKS := 1171
const EXPECTED_PACKET_CHECKS := 1

var world: World
var checks := 0
var failures := 0


## main.gd calls this once, right after the World is built.
func setup(w: World) -> void:
	world = w
	if Game.opt("ai-packet") != null:
		_packet.call_deferred()
		return
	world.set_physics_process(false)
	_run.call_deferred()


## Count one check of case `tag` and say what went wrong when `ok` is false.
func _expect(tag: String, ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("parts_wave_check: FAIL %s %s" % [tag, what])


## Print how many asks case `tag` made.
func _reached(tag: String, n: int) -> void:
	print("parts_wave_check: REACHED %s %d" % [tag, n])


func _wave(on: bool) -> void:
	Game.variants["parts_wave"] = "on" if on else "off"


## A record of a person (or of a computer pilot when `person` is false) on hull `hid` with no parts.
func _record(hid: String, person: bool = true) -> PilotProfile:
	var p := PilotProfile.new("wave %s" % hid, world.human.team, 40, person)
	p.hull_id = hid
	p.modules.clear()
	p.credits = PURSE
	return p


## Put the human at the mothership on hull `hid` with the parts `mods` and PURSE credits, and open the Parts tab.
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


func _dock() -> void:
	var h := world.human
	if h.ship != null and is_instance_valid(h.ship):
		world.try_dock(h.ship, true)
	h.state = "docked"


## The card of part `id` on the hangar `hg`, or null.
func _card(hg: Hangar, id: String) -> CardButton:
	return hg._cards.get("part:" + id) as CardButton


## The words of the slot line `sid` on the hangar `hg`, "" when there is none.
func _line(hg: Hangar, sid: String) -> String:
	var l := hg._cards.get("slot:" + sid) as Label
	return "" if l == null else l.text


func _run() -> void:
	for _i in 5:
		await get_tree().process_frame
	_wave(true)
	_case_w1()
	_case_w2()
	_case_w3()
	_case_w4()
	_case_w5()
	_case_w6()
	_case_w7()
	_case_w8()
	_case_w9()
	_case_w10()
	_case_w11()
	_case_w12()
	_case_w13()
	_case_w14()
	_wave(false)
	_finish(EXPECTED_CHECKS)


## Fail the run when it did not make `expected` checks, print the verdict and quit.
func _finish(expected: int) -> void:
	if checks != expected:
		failures += 1
		print("parts_wave_check: FAIL check count %d, expected %d" % [checks, expected])
	print("parts_wave_check: %d checks, %d failures" % [checks, failures])
	if failures == 0:
		print("parts_wave_check: 0 failures")
	get_tree().quit()


## w1: a person buys each of the ten on each hull, and pays its price.
func _case_w1() -> void:
	_wave(true)
	var n := 0
	for hid: String in Ships.ORDER:
		for id: String in TEN:
			var p := _record(hid)
			var err := p.toggle_module(id)
			var cost := Parts.price_for(id, hid)
			_expect("w1", err == "" and p.modules == [id] and p.credits == PURSE - cost, "buying %s on %s: '%s', %s, %.1f credits (price %.1f)" % [id, hid, err, str(p.modules), p.credits, cost])
			n += 1
	_reached("w1", n)


## w2: each of the ten, held without a buy, sells back for the trade-in share.
func _case_w2() -> void:
	_wave(true)
	var n := 0
	for id: String in TEN:
		var p := _record("fighter")
		p.modules.append(id)
		var err := p.toggle_module(id)
		var back := floorf(Parts.price_for(id, "fighter") * Rules.MODULE_TRADE_IN)
		_expect("w2", err == "" and p.modules.is_empty() and p.credits == PURSE + back, "selling a held %s: '%s', %s, %.1f credits (wanted +%.1f)" % [id, err, str(p.modules), p.credits, back])
		n += 1
	_reached("w2", n)


## w3: the Parts tab has 18 part cards and the ten are not dim on an empty Fighter.
func _case_w3() -> void:
	_wave(true)
	var hg := _tab("fighter", [])
	var count := 0
	for key: String in hg._cards:
		if key.begins_with("part:"):
			count += 1
	_expect("w3", count == 18, "the Parts tab has %d part: cards, wanted 18" % count)
	var n := 0
	for id: String in TEN:
		var c := _card(hg, id)
		_expect("w3", c != null and not c.disabled, "the card of %s on an empty Fighter is %s" % [id, "missing" if c == null else "dim: %s" % c.foot.text])
		n += 1
	_reached("w3", n)


## w4: each of the ten's card says that the computer does not use the part yet.
func _case_w4() -> void:
	_wave(true)
	var hg := _tab("fighter", [])
	var n := 0
	for id: String in TEN:
		var c := _card(hg, id)
		_expect("w4", c != null and c.sub.text.ends_with(COMPUTER_LINE), "the card of %s reads '%s'" % [id, "" if c == null else c.sub.text])
		n += 1
	_reached("w4", n)


## w5: with an engine part held, the other engine part's card is blocked with the shop's sentence.
func _case_w5() -> void:
	_wave(true)
	var hg := _tab("fighter", ["interceptor_drive"])
	var c := _card(hg, "vector_drive")
	_expect("w5", c != null and c.disabled and c.foot.text == ENGINE_FULL, "the Vector drive card: %s" % ("missing" if c == null else "dim %s, '%s'" % [str(c.disabled), c.foot.text]))
	_reached("w5", 1)


## w6: a Heavy Bomber has one utility slot: the second utility part is refused, in the shop and on the card.
func _case_w6() -> void:
	_wave(true)
	var p := _record("bomber_heavy")
	p.modules.append("sensor_mast")
	var err := p.toggle_module("repair_drone_bay")
	_expect("w6", err == UTILITY_FULL and p.modules == ["sensor_mast"] and p.credits == PURSE, "the shop: '%s', %s, %.1f credits" % [err, str(p.modules), p.credits])
	var hg := _tab("bomber_heavy", ["sensor_mast"])
	var c := _card(hg, "repair_drone_bay")
	_expect("w6", c != null and c.disabled and c.foot.text == UTILITY_FULL, "the Repair drone bay card: %s" % ("missing" if c == null else "dim %s, '%s'" % [str(c.disabled), c.foot.text]))
	_reached("w6", 2)


## w7: the docked Fighter's six slot lines, and the engine line after the engine part is sold.
func _case_w7() -> void:
	_wave(true)
	var hg := _tab("fighter", ["interceptor_drive", "sensor_mast"])
	var want := {
		"util1": "Utility slot, size 1: Sensor mast", "util2": "Utility slot, size 1: empty",
		"engine": "Engine slot, size 1: Interceptor drive", "reactor": "Reactor slot, size 1: Standard",
		"shield": "Shield slot, size 1: Standard", "armour": "Armour slot, size 1: Standard",
	}
	var n := 0
	for sid: String in want:
		_expect("w7", _line(hg, sid) == str(want[sid]), "slot line %s reads '%s', wanted '%s'" % [sid, _line(hg, sid), want[sid]])
		n += 1
	HangarParts.toggle(hg, "interceptor_drive")
	_expect("w7", not world.human.modules.has("interceptor_drive") and _line(hg, "engine") == "Engine slot, size 1: Standard", "after the sale: parts %s, engine line '%s'" % [str(world.human.modules), _line(hg, "engine")])
	_reached("w7", n + 1)


## w8: the help page's parts sentence says "Fit up to 2 parts.", with the switch on match-wide and on
## for the person's team only.
func _case_w8() -> void:
	var want := " Fit up to %d parts." % Fit.MODULE_SLOTS.size()
	var team := world.human.team
	_wave(true)
	_expect("w8", _help_has(want), "match-wide: the parts sentence is '%s'" % str(HelpPanel.marks()["parts"]))
	_wave(false)
	Game.team_variants[team]["parts_wave"] = "on"
	_expect("w8", _help_has(want), "the person's team only: the parts sentence is '%s'" % str(HelpPanel.marks()["parts"]))
	Game.team_variants[team].erase("parts_wave")
	_wave(true)
	_reached("w8", 2)


## True when the sentence of the help marks is `want` and a help page shows it.
func _help_has(want: String) -> bool:
	if str(HelpPanel.marks()["parts"]) != want:
		return false
	for page: String in HelpPanel.PAGES.keys():
		for e: Array in HelpPanel.page_entries(page):
			if str(e[1]).contains(want):
				return true
	return false


## w9 (guard): a computer record is refused all ten, and the computer's two buying lists are the same
## with the switch off and on, for every computer brain, hull and life 0 to 5.
func _case_w9() -> void:
	_wave(true)
	var refused := 0
	for hid: String in Ships.ORDER:
		for id: String in TEN:
			var q := _record(hid, false)
			var err := q.toggle_module(id)
			_expect("w9", err != "" and q.modules.is_empty() and q.credits == PURSE, "a computer buys %s on %s: '%s', %s" % [id, hid, err, str(q.modules)])
			refused += 1
	var asked := 0
	var brains := 0
	for p: PilotProfile in world.pilot_ai:
		var brain := world.pilot_ai[p] as PilotAI
		brains += 1
		var deaths := p.deaths
		for hid: String in Ships.HANGAR_LIST:
			for life in 6:
				p.deaths = life
				_wave(false)
				var off := [brain.shopping.cpu_order(hid), PilotShopping.sale_order(hid, brain.temperament)]
				_wave(true)
				var on := [brain.shopping.cpu_order(hid), PilotShopping.sale_order(hid, brain.temperament)]
				_expect("w9", off == on, "seat %d on %s, life %d: off %s, on %s" % [p.slot, hid, life, str(off), str(on)])
				asked += 1
		p.deaths = deaths
	_expect("w9", brains > 0, "no computer brain in the match")
	print("parts_wave_check: REACHED w9 refusals %d, brains %d, list asks %d" % [refused, brains, asked])


## w10 (guard): with the switch off a person is refused all ten.
func _case_w10() -> void:
	_wave(false)
	var n := 0
	for hid: String in Ships.ORDER:
		for id: String in TEN:
			var p := _record(hid)
			var err := p.toggle_module(id)
			_expect("w10", err != "" and p.modules.is_empty() and p.credits == PURSE, "switch off, buying %s on %s: '%s', %s" % [id, hid, err, str(p.modules)])
			n += 1
	_wave(true)
	_reached("w10", n)


## w11 (guard): the gun rows, the seven dimmed rows and the Standard rows stay refused.
func _case_w11() -> void:
	_wave(true)
	var ids: Array = []
	for id: String in Parts.ROWS:
		if String(Parts.ROWS[id]["kind"]) == "gun":
			ids.append(id)
	ids.append_array(Parts.RETURNING)
	ids.append_array(Parts.HIDDEN)
	var n := 0
	for id: String in ids:
		var p := _record("fighter")
		var err := p.toggle_module(id)
		_expect("w11", err != "" and p.modules.is_empty() and p.credits == PURSE, "buying %s: '%s', %s" % [id, err, str(p.modules)])
		n += 1
	_reached("w11", n)


## Launch a Fighter with the parts `mods` for the human's team, with no driver.
func _ship(mods: Array) -> Ship:
	var p := PilotProfile.new("wave ship", world.human.team, 20 + world.profiles.size(), false)
	p.hull_id = "fighter"
	p.modules.assign(mods)
	world.profiles.append(p)
	var s := world.spawner.spawn_pilot_ship(p, Vector2(MapLayout.CX, MapLayout.CY - 1400.0), 0.0)
	s.controller = null
	return s


## Put ship `s` away and make it dead.
func _retire(s: Ship) -> void:
	s.global_position = Vector2(-5000.0, -5000.0)
	s.alive = false


## w12 (guard): a launched ship carrying each of the ten differs from the bare ship in a number the part names.
func _case_w12() -> void:
	_wave(true)
	var bare := _ship([])
	var n := 0
	for id: String in TEN:
		var s := _ship([id])
		var ok := false
		var said := ""
		match id:
			"interceptor_drive":
				ok = s.f_max > bare.f_max and s.f_turn < bare.f_turn
				said = "speed %.3f/%.3f, turn %.3f/%.3f" % [s.f_max, bare.f_max, s.f_turn, bare.f_turn]
			"vector_drive":
				ok = s.f_turn > bare.f_turn and s.f_max < bare.f_max
				said = "turn %.3f/%.3f, speed %.3f/%.3f" % [s.f_turn, bare.f_turn, s.f_max, bare.f_max]
			"deep_cells":
				ok = s.energy.max_value > bare.energy.max_value and s.energy.regen < bare.energy.regen
				said = "energy %.1f/%.1f" % [s.energy.max_value, bare.energy.max_value]
			"hot_core":
				ok = s.energy.regen > bare.energy.regen and s.energy.max_value < bare.energy.max_value
				said = "recharge %.2f/%.2f" % [s.energy.regen, bare.energy.regen]
			"bulwark_shield":
				ok = s.shields.max_total > bare.shields.max_total
				said = "shields %.1f/%.1f" % [s.shields.max_total, bare.shields.max_total]
			"rapid_shield":
				ok = s.shield_delay_bonus < bare.shield_delay_bonus and s.shields.max_total < bare.shields.max_total
				said = "delay %.1f/%.1f" % [s.shield_delay_bonus, bare.shield_delay_bonus]
			"heavy_plating":
				ok = s.hull_max > bare.hull_max
				said = "hull %.1f/%.1f" % [s.hull_max, bare.hull_max]
			"sensor_mast":
				ok = s.vision_radius > bare.vision_radius
				said = "vision %.0f/%.0f" % [s.vision_radius, bare.vision_radius]
			"repair_drone_bay":
				ok = s.has_escorts and not bare.has_escorts
				said = "drones %s/%s" % [str(s.has_escorts), str(bare.has_escorts)]
			"command_array":
				ok = s.stats.g("aura") > bare.stats.g("aura")
				said = "aura %.1f/%.1f" % [s.stats.g("aura"), bare.stats.g("aura")]
		_expect("w12", ok, "%s (with/bare): %s" % [id, said])
		_retire(s)
		n += 1
	_retire(bare)
	_reached("w12", n)


## w13: a person holding a new part buys another hull, and both trade in.
func _case_w13() -> void:
	_wave(true)
	var p := _record("destroyer")
	p.modules.append("interceptor_drive")
	var back := float(Ships.HULLS["destroyer"]["price"]) * Rules.HULL_TRADE_IN + Parts.price_for("interceptor_drive", "destroyer") * Rules.MODULE_TRADE_IN
	var err := p.buy_hull("scout", world.teams[p.team])
	_expect("w13", err == "" and p.hull_id == "scout" and p.modules.is_empty() and is_equal_approx(p.credits, PURSE + back - float(Ships.HULLS["scout"]["price"])), "buying a Scout from a Destroyer with the drive: '%s', %s, %.1f credits (wanted +%.1f)" % [err, str(p.modules), p.credits, back])
	_reached("w13", 1)


## w14: a person holding a new part while docked: the team's value counts its price.
func _case_w14() -> void:
	_wave(true)
	_dock()
	var h := world.human
	h.hull_id = "fighter"
	h.modules.clear()
	var before: float = MatchSeries.team_value(world, h.team)[1]
	h.modules.assign(["interceptor_drive"])
	var after: float = MatchSeries.team_value(world, h.team)[1]
	_expect("w14", is_equal_approx(after - before, Parts.price_for("interceptor_drive", "fighter")), "the team value of parts moved by %.1f, wanted %.1f" % [after - before, Parts.price_for("interceptor_drive", "fighter")])
	h.modules.clear()
	_reached("w14", 1)


## Wait `n` physics ticks.
func _ticks(n: int) -> void:
	for _i in n:
		await get_tree().physics_frame


## w15 (with --ai-packet): a person on a Fighter buys and then sells the Interceptor drive while the
## match steps, so the packet prints a "bought" and a "sold" part row.
func _packet() -> void:
	_wave(true)
	await _ticks(5)
	_dock()
	var h := world.human
	h.hull_id = "fighter"
	h.modules.clear()
	h.credits = 1000.0
	await _ticks(10)
	var buy := HumanCmd.run(world, "toggle_module", ["interceptor_drive"])
	await _ticks(10)
	var sell := HumanCmd.run(world, "toggle_module", ["interceptor_drive"]) if h.modules.has("interceptor_drive") else "not held"
	await _ticks(10)
	_expect("w15", buy == "" and sell == "" and h.modules.is_empty(), "buy '%s', sell '%s', parts %s" % [buy, sell, str(h.modules)])
	_reached("w15", 2)
	_wave(false)
	_finish(EXPECTED_PACKET_CHECKS)
