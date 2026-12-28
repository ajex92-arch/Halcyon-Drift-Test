extends Node
## WHAT THIS IS: the check of the switch hangar_ledger (CS2 S5): with it on, a part bought while
## docked sells back for all it paid until the launch, for Rules.SELL_BACK of its price after, and the
## command "undo" takes the newest part purchase back. With it off, the hangar is as before.
##
## HOW IT WORKS: cases l1 to l13 and l15 to l17 run on the built match with the world frozen, through HumanCmd.run
## (the door every hangar screen uses), for the human on a corvette; l15 and l16 read the words of the real
## hangar of the human's HUD (the run needs --force-hud), and l17 reads the shop rows of the match packet with the
## wing shop on too. Each case prints
## "hangar_ledger_check: REACHED <case> <n>" (the asks it made). Case l14 runs instead when the run also
## has --ai-packet: a person buys and then sells a part while the match steps, and the packet's "AIPB"
## rows show the money given back (read from the run's output; the test cannot read it). A run that makes
## another number of checks than EXPECTED_CHECKS (EXPECTED_PACKET_CHECKS with --ai-packet) fails.
##
## HOW TO RUN IT ("godot" is the Godot console program, started from the folder that holds remake/):
##   godot --headless --path remake --fixed-fps 60 -- --auto --role=pilot --bot=input --force-hud --test=hangar_ledger_check
##   (and the same with --ai-packet added, for l14)
##
## HOW TO READ THE OUTPUT: a "hangar_ledger_check: FAIL <case> <what>" line for each difference, then
## "hangar_ledger_check: N checks, K failures" (and, only when K is 0, "hangar_ledger_check: 0 failures").
##
## WHO USES IT: main.gd loads it for --test=hangar_ledger_check; a check list may run it. It changes
## the rule switches and the human's hull, parts, credits and ledger, so it is only for this check.

## The part on sale today, and the corvette it fits (two utility slots).
const PART := "pd_module"
const HULL := "logistics"
## Enough credits for anything.
const PURSE := 5000.0
## How many checks a run makes: l1 2, l2 to l5 4, l6 2, l7 2, l8 3, l9 3, l10 1, l11 3, l12 1, l13 2, l15 5, l16 2; and
## with --ai-packet, l14's one.
const EXPECTED_CHECKS := 37
const EXPECTED_PACKET_CHECKS := 1
## The Parts tab's note line when parts can be changed: with the switch off, and with it on.
const NOTE_OFF := "Up to 2 parts per ship. They are lost if your ship is destroyed. Click an installed part to sell it for 40%. Prices scale with ship size."
const NOTE_ON := "Up to 2 parts per ship. They are lost if your ship is destroyed. Click an installed part to sell it: full price until you launch, 50% after. Prices scale with ship size."
## What the Ships tab's status line says last with the switch on, in place of "You keep gear.".
const HULL_WORDS := "Sell parts first: you get more for them."


## A copy of the match packet (tests/ai_packet.gd) that keeps the human's shop rows as text instead of printing them, for l17.
class PacketSpy extends "res://tests/ai_packet.gd":
	## The rows of the looks since the last clear(), "what kind item price".
	var rows: Array = []

	## Keep the human's row instead of printing it (a stepped tick lets the computer pilots shop too).
	func _shop_row(p: PilotProfile, what: String, kind: String, item: String, price: float, _trade_in: float, _before: float) -> void:
		if p == world.human:
			rows.append("%s %s %s %d" % [what, kind, item, int(price)])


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
		print("hangar_ledger_check: FAIL %s %s" % [tag, what])


## Print how many asks case `tag` made.
func _reached(tag: String, n: int) -> void:
	print("hangar_ledger_check: REACHED %s %d" % [tag, n])


func _switch(on: bool) -> void:
	Game.variants["hangar_ledger"] = "on" if on else "off"


## Put the human at the mothership.
func _dock() -> void:
	var h := world.human
	if h.ship != null and is_instance_valid(h.ship):
		world.try_dock(h.ship, true)
	h.state = "docked"


## A fresh start for a case: the human docked on the corvette with no part, `credits` and an empty ledger, the switch on
## and the parts wave off.
func _reset(credits: float = PURSE) -> PilotProfile:
	_dock()
	var h := world.human
	h.hull_id = HULL
	h.modules.clear()
	h.credits = credits
	h.ledger.clear()
	_switch(true)
	Game.variants["parts_wave"] = "off"
	return h


func _cmd(kind: String, args: Array = []) -> String:
	return HumanCmd.run(world, kind, args)


## The number of "part" lines the human's ledger holds.
func _part_lines() -> int:
	var n := 0
	for ln: Dictionary in world.human.ledger.lines:
		if String(ln["kind"]) == "part":
			n += 1
	return n


## What the human pays for part `id` on the hull they have.
func _price(id: String) -> float:
	return world.human.pay_price(Parts.price_for(id, world.human.hull_id))


func _run() -> void:
	for _i in 5:
		await get_tree().process_frame
	_case_l1()
	_case_l2()
	_case_l3()
	_case_l4()
	_case_l5()
	_case_l6()
	_case_l7()
	_case_l8()
	_case_l9()
	_case_l10()
	_case_l11()
	_case_l12()
	_case_l13()
	_case_l15()
	_case_l16()
	_case_l17()
	_switch(false)
	Game.variants["parts_wave"] = "off"
	_finish(EXPECTED_CHECKS)


## Fail the run when it did not make `expected` checks, print the verdict and quit.
func _finish(expected: int) -> void:
	if checks != expected:
		failures += 1
		print("hangar_ledger_check: FAIL check count %d, expected %d" % [checks, expected])
	print("hangar_ledger_check: %d checks, %d failures" % [checks, failures])
	if failures == 0:
		print("hangar_ledger_check: 0 failures")
	get_tree().quit()


## l1: a buy files one part line, with what left the credits as its paid.
func _case_l1() -> void:
	var h := _reset()
	var err := _cmd("toggle_module", [PART])
	var paid := PURSE - h.credits
	var one := h.ledger.size() == 1 and _part_lines() == 1
	_expect("l1", err == "" and h.modules.has(PART) and paid > 0.0, "the buy: '%s', paid %.1f" % [err, paid])
	_expect("l1", one and String(h.ledger.lines[0]["id"]) == PART and float(h.ledger.lines[0]["paid"]) == paid, "the lines after a buy: %s, paid %.1f" % [str(h.ledger.lines), paid])
	_reached("l1", 1)


## l2: a sale before the launch gives all of it back and leaves no line.
func _case_l2() -> void:
	var h := _reset()
	_cmd("toggle_module", [PART])
	var err := _cmd("toggle_module", [PART])
	_expect("l2", err == "" and h.modules.is_empty() and is_equal_approx(h.credits, PURSE) and _part_lines() == 0, "buy and sell: '%s', %s, %.1f credits, %d part lines" % [err, str(h.modules), h.credits, _part_lines()])
	_reached("l2", 1)


## l3: after a launch and a dock the part sells for the flown share of its price.
func _case_l3() -> void:
	var h := _reset()
	_cmd("toggle_module", [PART])
	var price := _price(PART)
	var launched := _cmd("launch")
	_dock()
	var before := h.credits
	var err := _cmd("toggle_module", [PART])
	var want := floorf(price * Rules.SELL_BACK)
	_expect("l3", launched == "" and err == "" and h.modules.is_empty() and is_equal_approx(h.credits - before, want), "buy, launch ('%s'), dock, sell ('%s'): +%.1f, wanted +%.1f" % [launched, err, h.credits - before, want])
	_reached("l3", 1)


## l4: an undo gives the credits and the parts back as before the buy.
func _case_l4() -> void:
	var h := _reset()
	_cmd("toggle_module", [PART])
	var err := _cmd("undo")
	_expect("l4", err == "" and h.modules.is_empty() and is_equal_approx(h.credits, PURSE) and _part_lines() == 0, "buy, undo: '%s', %s, %.1f credits, %d part lines" % [err, str(h.modules), h.credits, _part_lines()])
	_reached("l4", 1)


## l5: an undo with nothing bought says so and changes nothing.
func _case_l5() -> void:
	var h := _reset()
	var err := _cmd("undo")
	_expect("l5", err == "Nothing to undo" and h.modules.is_empty() and is_equal_approx(h.credits, PURSE), "undo with nothing bought: '%s', %.1f credits" % [err, h.credits])
	_reached("l5", 1)


## l6: after a buy and a sale there is no line left and nothing to undo: no second refund.
func _case_l6() -> void:
	var h := _reset()
	_cmd("toggle_module", [PART])
	_cmd("toggle_module", [PART])
	_expect("l6", _part_lines() == 0, "buy, sell: %d part lines left" % _part_lines())
	var before := h.credits
	var err := _cmd("undo")
	_expect("l6", err == "Nothing to undo" and h.modules.is_empty() and is_equal_approx(h.credits, before), "buy, sell, undo: '%s', %.1f credits (before the undo %.1f)" % [err, h.credits, before])
	_reached("l6", 1)


## l7: buying another hull takes the part lines: the trade-in paid for the parts.
func _case_l7() -> void:
	var h := _reset()
	_cmd("toggle_module", [PART])
	var err := _cmd("buy_hull", ["fighter"])
	_expect("l7", err == "" and h.hull_id == "fighter" and h.modules.is_empty() and _part_lines() == 0, "buy part, buy Fighter: '%s', %s, %d part lines" % [err, str(h.modules), _part_lines()])
	var before := h.credits
	err = _cmd("undo")
	_expect("l7", err == "Nothing to undo" and h.hull_id == "fighter" and is_equal_approx(h.credits, before), "then undo: '%s', %.1f credits (before the undo %.1f)" % [err, h.credits, before])
	_reached("l7", 1)


## l8: an unlocked pilot pays 0 and gets 0 back, before and after flight.
func _case_l8() -> void:
	var was := Game.unlock_everything
	Game.unlock_everything = true
	var h := _reset()
	var err := _cmd("toggle_module", [PART])
	_expect("l8", err == "" and h.modules.has(PART) and h.credits == PURSE, "unlocked buy: '%s', %.1f credits" % [err, h.credits])
	err = _cmd("toggle_module", [PART])
	_expect("l8", err == "" and h.modules.is_empty() and h.credits == PURSE, "unlocked sale before flight: '%s', %.1f credits" % [err, h.credits])
	_cmd("toggle_module", [PART])
	var launched := _cmd("launch")
	_dock()
	err = _cmd("toggle_module", [PART])
	_expect("l8", launched == "" and err == "" and h.modules.is_empty() and h.credits == PURSE, "unlocked sale after flight ('%s'): '%s', %.1f credits" % [launched, err, h.credits])
	Game.unlock_everything = was
	_reached("l8", 3)


## l9: two parts, undo twice: the newest first, each refunded once, then nothing to undo.
func _case_l9() -> void:
	var h := _reset()
	Game.variants["parts_wave"] = "on"
	var first := _cmd("toggle_module", [PART])
	var second := _cmd("toggle_module", ["sensor_mast"])
	var after_two := h.credits
	var a := _cmd("undo")
	var mast := Parts.price_for("sensor_mast", HULL)
	_expect("l9", first == "" and second == "" and a == "" and h.modules == [PART] and is_equal_approx(h.credits, after_two + mast), "first undo: '%s', '%s', '%s', %s, %.1f credits (after two %.1f)" % [first, second, a, str(h.modules), h.credits, after_two])
	var b := _cmd("undo")
	_expect("l9", b == "" and h.modules.is_empty() and is_equal_approx(h.credits, PURSE), "second undo: '%s', %s, %.1f credits" % [b, str(h.modules), h.credits])
	var c := _cmd("undo")
	_expect("l9", c == "Nothing to undo" and is_equal_approx(h.credits, PURSE), "third undo: '%s', %.1f credits" % [c, h.credits])
	Game.variants["parts_wave"] = "off"
	_reached("l9", 3)


## l10 (guard): a refused buy files no line.
func _case_l10() -> void:
	var h := _reset(0.0)
	var err := _cmd("toggle_module", [PART])
	_expect("l10", err.begins_with("Not enough credits") and h.modules.is_empty() and h.ledger.size() == 0, "a buy with no credits: '%s', %d lines" % [err, h.ledger.size()])
	_reached("l10", 1)


## l11 (guard): with the switch off the sale gives 40% back, no line is filed, and "undo" is unknown.
func _case_l11() -> void:
	var h := _reset()
	_switch(false)
	_cmd("toggle_module", [PART])
	var price := _price(PART)
	_expect("l11", h.ledger.size() == 0, "switch off, after a buy: %d lines" % h.ledger.size())
	var before := h.credits
	var err := _cmd("toggle_module", [PART])
	_expect("l11", err == "" and h.ledger.size() == 0 and is_equal_approx(h.credits - before, floorf(price * Rules.MODULE_TRADE_IN)), "switch off, sale: '%s', +%.1f" % [err, h.credits - before])
	err = _cmd("undo")
	_expect("l11", err == "Unknown command undo", "switch off, undo: '%s'" % err)
	_reached("l11", 3)


## l12 (guard): a computer pilot's purchase files no line.
func _case_l12() -> void:
	_reset()
	var q := PilotProfile.new("ledger cpu", world.human.team, 41, false)
	q.hull_id = HULL
	q.modules.clear()
	q.credits = PURSE
	var err := q.toggle_module(PART)
	_expect("l12", err == "" and q.modules.has(PART) and q.ledger.size() == 0, "a computer buys: '%s', %d lines" % [err, q.ledger.size()])
	_reached("l12", 1)


## l13 (guard): an "undo" given through HumanCmd is recorded in the match log as a `b` line with its result word, "ok"
## or "refused". The log is a fresh one put in the order queue's place for the two commands.
func _case_l13() -> void:
	_reset()
	_cmd("toggle_module", [PART])
	var kept: OrderLog = world.orders.log
	var book := OrderLog.new()
	var opened := book.open("user://hangar_ledger_l13.log", world)
	world.orders.log = book
	var first := _cmd("undo")
	var second := _cmd("undo")
	world.orders.log = kept
	var read: Array = []
	for line: String in Array(book._early) + Array(book._buf):
		var got := HumanLines.parse_command(line)
		if got.get("kind", "") == "undo":
			read.append(got)
	_expect("l13", opened and first == "" and read.size() == 2 and read[0]["result"] == "ok" and read[0]["args"] == [], "the undo ('%s') is recorded as %s" % [first, str(read)])
	_expect("l13", second == "Nothing to undo" and read.size() == 2 and read[1]["result"] == "refused", "the refused undo ('%s') is recorded as %s" % [second, str(read)])
	_reached("l13", 2)


## The human's hangar, opened on tab `tab` and refreshed.
func _hangar(tab: String) -> Hangar:
	var hud := get_tree().root.find_child("Hud", true, false) as Hud
	var hg: Hangar = hud.hangar
	hg._set_tab(tab)
	hg._refresh()
	return hg


## The footer of the fitted part's card and the note line of the Parts tab, as they read now.
func _parts_words() -> Array:
	var hg := _hangar("Parts")
	var card := hg._cards.get("part:" + PART) as CardButton
	var note := hg._cards.get("note") as Label
	return ["" if card == null else card.foot.text, "" if note == null else note.text]


## l15: the Parts tab says what a sale really gives: with the switch on all that was paid before the launch and the flown
## share after, and the note says so; with the switch off the old words, letter for letter.
func _case_l15() -> void:
	_reset()
	_cmd("toggle_module", [PART])
	var price := _price(PART)
	var on := _parts_words()
	_expect("l15", on[0] == "Installed  ·  click to sell for %d" % int(price), "switch on, before the launch, the card: '%s'" % on[0])
	_expect("l15", on[1] == NOTE_ON, "switch on, the note: '%s'" % on[1])
	var launched := _cmd("launch")
	_dock()
	var flown := _parts_words()
	_expect("l15", launched == "" and flown[0] == "Installed  ·  click to sell for %d" % int(floorf(price * Rules.SELL_BACK)), "switch on, after a flight ('%s'), the card: '%s'" % [launched, flown[0]])
	_switch(false)
	var off := _parts_words()
	_expect("l15", off[0] == "Installed  ·  click to sell for %d" % int(floorf(price * Rules.MODULE_TRADE_IN)), "switch off, the card: '%s'" % off[0])
	_expect("l15", off[1] == NOTE_OFF, "switch off, the note: '%s'" % off[1])
	_reached("l15", 5)


## l16: with the switch on the Ships tab says to sell parts before changing ships, and leaves "You keep gear." out; with it
## off it says "You keep gear." and not that.
func _case_l16() -> void:
	_reset()
	var on: String = _hangar("Ships")._sub.text
	_expect("l16", on.ends_with("%. " + HULL_WORDS) and not on.contains("You keep gear."),"switch on, the status line: '%s'" % on)
	_switch(false)
	var off: String = _hangar("Ships")._sub.text
	_expect("l16", off.ends_with("You keep gear.") and not off.contains(HULL_WORDS), "switch off, the status line: '%s'" % off)
	_reached("l16", 2)


## The place of the human's first wing record, or -1 when there is none.
func _place() -> int:
	var lead := Squads.lead_record(world, world.human.team, world.human.slot)
	return -1 if lead == null else lead.slot_index


## Put the human and the flying wingman of its lead record at the mothership.
func _dock_wing() -> void:
	var crew := Squads.crew_of(world, Squads.lead_record(world, world.human.team, world.human.slot))
	_dock()
	if crew != null and crew.ship != null and is_instance_valid(crew.ship) and crew.ship.alive:
		world.try_dock(crew.ship, true)


## l17: the packet's rows when a part and a wingman change hands between two looks (each row its own sum, also when one is
## bought as the other is sold); a flown wingman's sale (half back); a wingman called from the field (its premium shown);
## a called one shot down and its place bought again at the dock (no premium); and a call in a match that steps a tick, the
## leader beside the mothership, where the wingman's brain has dropped its note "called" before the look (premium shown).
func _case_l17() -> void:
	var h := _reset()
	Game.variants["wing_shop"] = "on"
	var spy := PacketSpy.new()
	spy.world = world
	var part := int(_price(PART))
	var wing := Squads.wing_price(h, "fighter")
	var called := Squads.call_price(h, "fighter")
	var p_name := String(Parts.ROWS[PART]["label"])
	var w_name := String(Ships.HULLS["fighter"]["label"])
	spy._watch_shops()
	var said := _cmd("toggle_module", [PART]) + _cmd("buy_wing", ["fighter"])
	spy._watch_shops()
	spy.rows.clear()
	said += _cmd("toggle_module", [PART]) + _cmd("sell_wing", [_place()])
	spy._watch_shops()
	_expect("l17", said == "" and spy.rows == ["sold part %s %d" % [p_name, part], "sold wingman %s %d" % [w_name, wing]], "both sold in one look ('%s'): %s" % [said, str(spy.rows)])
	said = _cmd("toggle_module", [PART])
	spy._watch_shops()
	spy.rows.clear()
	said += _cmd("toggle_module", [PART]) + _cmd("buy_wing", ["fighter"])
	spy._watch_shops()
	_expect("l17", said == "" and spy.rows == ["sold part %s %d" % [p_name, part], "bought wingman %s %d" % [w_name, wing]], "a part sold as a wingman is bought ('%s'): %s" % [said, str(spy.rows)])
	spy.rows.clear()
	said = _cmd("sell_wing", [_place()]) + _cmd("toggle_module", [PART])
	spy._watch_shops()
	_expect("l17", said == "" and spy.rows == ["bought part %s %d" % [p_name, part], "sold wingman %s %d" % [w_name, wing]], "a wingman sold as a part is bought ('%s'): %s" % [said, str(spy.rows)])
	said = _cmd("buy_wing", ["fighter"])
	spy._watch_shops()
	said += _cmd("launch")
	spy._watch_shops()
	_dock_wing()
	spy.rows.clear()
	said += _cmd("sell_wing", [_place()])
	spy._watch_shops()
	var half := int(floorf(wing * Rules.SELL_BACK))
	_expect("l17", said == "" and spy.rows == ["sold wingman %s %d" % [w_name, half]], "a flown wingman sold ('%s'): %s, wanted %d" % [said, str(spy.rows), half])
	said = _cmd("launch")
	spy._watch_shops()
	spy.rows.clear()
	said += _cmd("call_wing", ["fighter"])
	spy._watch_shops()
	_expect("l17", said == "" and called > wing and spy.rows == ["bought wingman %s %d" % [w_name, called]], "a called wingman ('%s'): %s, wanted %d" % [said, str(spy.rows), called])
	# It is shot down before it joins, and its place is bought again at the dock: a plain price.
	var lead := Squads.lead_record(world, h.team, h.slot)
	var shot: Ship = Squads.crew_of(world, lead).ship
	world.combat.kill(shot, DamageInfo.from_unit(null, 100000.0, Rules.W_PURE, shot.global_position))
	spy._watch_shops()
	_dock()
	spy._watch_shops()
	spy.rows.clear()
	said = _cmd("buy_wing", ["fighter"])
	spy._watch_shops()
	_expect("l17", said == "" and spy.rows == ["bought wingman %s %d" % [w_name, wing]], "a called wingman shot down, its place bought again ('%s'): %s, wanted %d" % [said, str(spy.rows), wing])
	# A call in a stepping match, the leader beside the mothership.
	said = _cmd("sell_wing", [_place()]) + _cmd("launch")
	lead.engine.erase("call_tick")  # (the 10 s wait between two calls is not this case's)
	spy._watch_shops()
	spy.rows.clear()
	said += _cmd("call_wing", ["fighter"])
	world._physics_process(1.0 / 60.0)
	var noted := lead.engine.has("called")
	var away := h.ship.global_position.distance_to(world.mothership(h.team).global_position)
	spy._watch_shops()
	print("hangar_ledger_check: REACHED l17 a tick after the call: the note 'called' %s, the leader %.0f from the mothership, %d ticks after the call" % ["stands" if noted else "is gone", away, world.tick_count - int(lead.engine.get("call_tick", -1000))])
	_expect("l17", said == "" and not noted and spy.rows == ["bought wingman %s %d" % [w_name, called]], "a call beside the mothership ('%s', the note %s): %s, wanted %d" % [said, noted, str(spy.rows), called])
	spy.free()
	_dock_wing()
	Game.variants["wing_shop"] = "off"
	_reached("l17", 7)


## Wait `n` physics ticks.
func _ticks(n: int) -> void:
	for _i in n:
		await get_tree().physics_frame


## l14 (with --ai-packet): a person on a corvette buys and then sells a part before launch while the match steps, so the
## packet prints a "bought" and a "sold" part row.
func _packet() -> void:
	_switch(true)
	await _ticks(5)
	_reset(1000.0)
	await _ticks(10)
	var buy := _cmd("toggle_module", [PART])
	await _ticks(10)
	var sell := _cmd("toggle_module", [PART]) if world.human.modules.has(PART) else "not held"
	await _ticks(10)
	_expect("l14", buy == "" and sell == "" and world.human.modules.is_empty(), "buy '%s', sell '%s', parts %s" % [buy, sell, str(world.human.modules)])
	_reached("l14", 2)
	_switch(false)
	_finish(EXPECTED_PACKET_CHECKS)
