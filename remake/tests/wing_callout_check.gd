extends Node
## WHAT THIS IS: the check of the wing shop's research and places (stage 4 part 2, slice 3) and of its free Scout and
## field call-out (slice 4): the two Wing Command researches, the places they open, their clock gates, their place in the
## computer Admiral's list, the Wing tab while the research finishes; the command call_wing with its premium and its
## refusals, the flight out from the mothership, the free Scout in a shot-down wingman's place, the in-flight control,
## a recording that calls a wingman out and its replay; and the switch wing_shop off.
##
## HOW IT WORKS: it freezes the match (no physics) and uses the human's own pilot record and team (only the flight out,
## c3, lets the match run). The recording case (c12) is its own two runs: with --record it gives one call_wing and writes
## what it saw beside the recording; with --replay=<that recording> it compares. Each case starts
## from a clean state (_reset(): docked, no wing, no wing research, 1,000 credits), asks through the game's own
## commands and functions, and writes each answer it expects as text, so the check parses on a game without the two
## researches and is then red on its own FAIL lines. A research is finished through TeamTech.tick(), the path a
## match takes. Each case ends with a "REACHED <case> <n>" line: n is the number of answers it read, and a number
## other than the expected one is a failure, so a case that stops early cannot pass.
##
## HOW TO RUN IT ("godot" is the Godot console program, started from the folder that holds remake/):
##   godot --headless --path remake --fixed-fps 60 -- --auto --role=pilot --bot=input --force-hud --no-admiral-ai --seed=7 --variant=damage_model:off --test=wing_callout_check
##   godot ... -- --auto --role=pilot --seed=7 --variant=wing_shop:on --record --recordings-dir=<dir> --record-name=wingcall --test=wing_callout_check
##   godot ... -- --seed=7 --replay=<dir>/wingcall.log --test=wing_callout_check
##   The same two runs with five switches on together: --variant=wing_shop:on,parts_wave:on,gun_parts:on,hangar_ledger:on,
##   energy_pools:on on the recording one, --bot=input and --record-name=wingcall_five on it and
##   --replay=<dir>/wingcall_five.log on the other. There the recorded seat buys a Fighter, the gun and a part, takes the
##   part back, launches and fires before the call; the replay also asks the header for all five, the log's commands and
##   fingerprint lines, and the human's and the called Fighter's pools while the human's are low.
##
## HOW TO READ THE OUTPUT: a "wing_callout_check: FAIL <case> <what>" line for each difference, then
## "wing_callout_check: N checks, K failures" (and, only when K is 0, "wing_callout_check: 0 failures").
##
## WHO USES IT: main.gd loads it for --test=wing_callout_check; a check list runs it. It changes the match it builds,
## so it is only for this check.

## The record's credits at the start of each case.
const START := 1000.0
## The two researches' ids.
const WC1 := "wingCommand1"
const WC2 := "wingCommand2" # (needs the first)
## What a call from the field costs on top of the wingman's price (the design number).
const PREMIUM := 30
## The ticks of the recording runs: the call, and the end.
const CALL_AT := 60
const END_AT := 600 # (the end of the two runs)

## "" for the rule cases, "record" or "replay" for c12's two runs.
var _mode := ""
## c12: the credits just before the call, and the steps already done.
var _before := 0.0
var _mid := 0.0 # (a tick after the call)
var _step := 0 # (0 before the call, 1 called, 2 read, 3 done)
## The running match (set by setup()).
var world: World
## How many answers were checked.
var checks := 0
## How many went wrong.
var failures := 0
## The case that is running, and how many answers it has read.
var _case := ""
var _reached := 0 # (of the running case)
## The human's pilot record and its team's state.
var _h: PilotProfile
var _ts: TeamState # (the human's team)
## The match clock and the team's Admiral at the start, put back by _reset().
var _time := 0.0
var _admiral := "" # (TeamState.admiral)


## main.gd calls this once, right after the World is built. Freeze the match and start the run.
func setup(w: World) -> void:
	world = w
	process_mode = Node.PROCESS_MODE_ALWAYS
	# c12's two runs let the match play and act before the World's tick; the switch comes from the launch line.
	if Game.options.has("record") or Game.options.has("replay"):
		_mode = "replay" if Game.options.has("replay") else "record"
		process_physics_priority = -100
		_begin("c12")
		return
	world.set_physics_process(false)
	# The wing shop is off by default (Rules.VARIANT_DEFAULTS): the check turns it on for its own run.
	Game.variants["wing_shop"] = "on"
	_run.call_deferred()


## Run every case, print the verdict and quit.
func _run() -> void:
	await _frames(10)
	_h = world.human
	var hud := _hud()
	if _h == null or hud == null:
		print("wing_callout_check: FAIL setup no human seat or no HUD (the row needs --role=pilot --force-hud)")
		get_tree().quit()
		return
	_ts = world.teams[_h.team]
	_time = world.time
	_admiral = _ts.admiral
	await _r1()
	_r2()
	_r3()
	await _r4()
	_r5()
	await _r6()
	await _r7()
	_c1()
	_c2()
	await _c3()
	_c4()
	_c5()
	_c6()
	_c7()
	_c8()
	_c9()
	_c10()
	await _c11()
	await _f1()
	await _f2()
	_f3()
	await _f4()
	await _f5()
	_f6()
	_g1()
	_g2()
	_reset()
	_finish()


## Print the verdict and quit.
func _finish() -> void:
	print("wing_callout_check: %d checks, %d failures" % [checks, failures])
	if failures == 0:
		print("wing_callout_check: 0 failures")
	get_tree().quit()


# --- the free Scout and the call-out (slice 4) ------------------------------------------

## c1: a flying pilot calls a Fighter: price plus premium, at once in the lowest place.
func _c1() -> void:
	_begin("c1")
	_reset()
	world.launch(_h)
	var price := Squads.wing_price(_h, "fighter")
	var r := _cmd("call_wing", ["fighter"])
	_expect(r == "", "call a Fighter: [%s]" % r)
	_expect(_h.credits == START - float(price + PREMIUM) and _flying(0), "credits %.1f, want %.1f; place 0 flying %s" % [_h.credits, START - float(price + PREMIUM), str(_flying(0))])
	_end(2, "price %d, credits %.1f" % [price, _h.credits])


## c2: a called Scout costs the premium alone.
func _c2() -> void:
	_begin("c2")
	_reset()
	world.launch(_h)
	var r := _cmd("call_wing", ["scout"])
	_expect(r == "" and _h.credits == START - float(PREMIUM), "call a Scout: [%s], credits %.1f, want %.1f" % [r, _h.credits, START - float(PREMIUM)])
	_end(1, "credits %.1f" % _h.credits)


## c3: a leader far from the mothership calls a wingman: it starts at the mothership and flies to the leader, never
## turning home on the way (its straggler count is put a half second short of the limit, as a long trip leaves it).
func _c3() -> void:
	_begin("c3")
	_reset()
	world.launch(_h)
	var ms := world.mothership(_h.team)
	var foe := world.mothership(1 - _h.team)
	var span := ms.global_position.distance_to(foe.global_position)
	var far := ms.global_position + (foe.global_position - ms.global_position).normalized() * minf(span * 0.55, 9000.0)
	var lead_ship: Ship = _h.ship
	lead_ship.controller = null
	lead_ship.global_position = far
	lead_ship.velocity = Vector2.ZERO
	var r := _cmd("call_wing", ["fighter"])
	_expect(r == "", "call from far out: [%s]" % r)
	var crew := _crew_at(0)
	var from_ms := -1.0
	var from_lead := -1.0
	if crew != null and crew.ship != null:
		from_ms = crew.ship.global_position.distance_to(ms.global_position)
		from_lead = crew.ship.global_position.distance_to(far)
	_expect(from_ms >= 0.0 and from_ms < 1500.0 and from_lead > 6000.0, "starts at the mothership: %.0f from it, %.0f from the leader" % [from_ms, from_lead])
	var rec := _rec_at(0)
	_expect(rec != null and rec.flown, "the record says flown")
	if rec != null:
		rec.engine["strag"] = SquadEngine.STRAGGLER_TICKS - 30
	var frames := 0
	var turned := false
	var arrived := false
	world.set_physics_process(true)
	while crew != null and frames < 3600 and not turned and not arrived:
		lead_ship.global_position = far
		lead_ship.velocity = Vector2.ZERO
		lead_ship.hull = lead_ship.hull_max
		if crew.ship != null and is_instance_valid(crew.ship):
			crew.ship.hull = crew.ship.hull_max
		await get_tree().physics_frame
		frames += 1
		if crew.ship == null or not is_instance_valid(crew.ship):
			break
		var brain: Variant = crew.ship.controller
		turned = brain != null and str(brain.get("mode")) == "home"
		arrived = crew.ship.global_position.distance_to(lead_ship.global_position) < 3000.0
	world.set_physics_process(false)
	_expect(arrived and not turned, "arrives: %s after %d frames, turned home %s" % [str(arrived), frames, str(turned)])
	_end(4, "started %.0f from the mothership and %.0f from the leader, %d frames" % [from_ms, from_lead, frames])


## c4: every refusal of call_wing on its exact words, with credits, places and the 10 s wait left as they were.
func _c4() -> void:
	_begin("c4")
	_reset()
	world.launch(_h)
	Game.variants["wing_shop"] = "off"
	_refused("switch off", "The wing shop is closed", "fighter")
	Game.variants["wing_shop"] = "on"
	_dock_all()
	_refused("docked", "Call a wingman only while flying", "fighter")
	_h.state = "dead"
	_refused("waiting to respawn", "Call a wingman only while flying", "fighter")
	_h.state = "docked"
	world.launch(_h)
	var ms := world.mothership(_h.team)
	var bay := world.spawn_bay(_h.team, ms.global_position + Vector2(900.0, 0.0))
	bay.state = "anchored"
	ms.failure_t = 30.0
	var has_bay := world.best_bay(_h.team, ms.global_position) != null
	_refused("mothership out of action, a working repair bay %s" % str(has_bay), "No shopping while the mothership is out of action" if has_bay else "no bay", "fighter")
	ms.failure_t = 0.0
	world.combat.kill_silently(bay)
	_refused("no wingman hull", "That ship cannot fly as a wingman", "destroyer")
	_refused("locked hull", "Locked: needs %s" % Tech.ship_unlock_label("lance"), "lance")
	_reset()
	_cmd("buy_wing", ["fighter"])
	world.launch(_h)
	_refused("no empty place", "Your wing is full", "fighter")
	_reset()
	world.launch(_h)
	_h.credits = 10.0
	_refused("too few credits", "Not enough credits (%d short)" % (Squads.wing_price(_h, "fighter") + PREMIUM - 10), "fighter")
	_h.credits = START
	_finish_research(WC1)
	var r := _cmd("call_wing", ["scout"])
	_expect(r == "", "first call: [%s]" % r)
	_refused("under 10 s", "Wait 10 s before the next call", "scout")
	world.tick_count += 600
	r = _cmd("call_wing", ["scout"])
	_expect(r == "" and _wing_count() == 2, "call 10 s later: [%s], %d wingmen" % [r, _wing_count()])
	world.tick_count -= 600
	_end(11, "credits %.1f, wingmen %d" % [_h.credits, _wing_count()])


## One refusal: call_wing <hull> answers `want` and changes neither credits nor places nor the wait.
func _refused(label: String, want: String, hull: String) -> void:
	var credits := _h.credits
	var n := _wing_count()
	var t := _call_tick()
	var r := _cmd("call_wing", [hull])
	_expect(r == want and _h.credits == credits and _wing_count() == n and _call_tick() == t, "%s: [%s], want [%s]; credits %.1f was %.1f, wingmen %d was %d" % [label, r, want, _h.credits, credits, _wing_count(), n])


## c5: a called wingman sold again gives back the part of its price a flown one does, never the premium.
func _c5() -> void:
	_begin("c5")
	_reset()
	world.launch(_h)
	var price := Squads.wing_price(_h, "fighter")
	var r := _cmd("call_wing", ["fighter"])
	_expect(r == "", "call: [%s]" % r)
	_dock_all()
	var before := _h.credits
	r = _cmd("sell_wing", [0])
	_expect(r == "" and _h.credits - before == float(Ledger.refund(price, true)), "sale: [%s], back %.1f, want %d" % [r, _h.credits - before, Ledger.refund(price, true)])
	_end(2, "price %d, back %.1f" % [price, _h.credits - before])


## c6 (a guard): a buy while waiting to respawn costs the price alone.
func _c6() -> void:
	_begin("c6")
	_reset()
	_h.state = "dead"
	var price := Squads.wing_price(_h, "fighter")
	var r := _cmd("buy_wing", ["fighter"])
	_h.state = "docked"
	_expect(r == "" and _h.credits == START - float(price), "buy while waiting to respawn: [%s], credits %.1f, want %.1f" % [r, _h.credits, START - float(price)])
	_end(1, "credits %.1f" % _h.credits)


## c7: a bought Fighter is shot down; at the next launch, and not before, a free Scout takes its place.
func _c7() -> void:
	_begin("c7")
	_reset()
	_cmd("buy_wing", ["fighter"])
	world.launch(_h)
	_expect(_shoot_down(0), "the bought Fighter is shot down")
	_dock_all()
	var credits := _h.credits
	_expect(_crew_at(0) == null, "no Scout before the next launch")
	world.launch(_h)
	var rec := _rec_at(0)
	_expect(_flying(0) and rec.hull_id == Ships.FREE_HULL and rec.paid == 0 and _h.credits == credits, "at the launch: flying %s, hull %s, paid %s, credits %.1f want %.1f" % [str(_flying(0)), rec.hull_id if rec != null else "none", str(rec.paid) if rec != null else "none", _h.credits, credits])
	_end(3, "credits %.1f" % _h.credits)


## c8: a shot-down free Scout comes back as a free Scout.
func _c8() -> void:
	_begin("c8")
	_reset()
	_cmd("buy_wing", ["fighter"])
	world.launch(_h)
	_shoot_down(0)
	_dock_all()
	world.launch(_h)
	_expect(_shoot_down(0), "the free Scout is shot down")
	_dock_all()
	var credits := _h.credits
	world.launch(_h)
	var rec := _rec_at(0)
	_expect(_flying(0) and rec.hull_id == Ships.FREE_HULL and rec.paid == 0 and _h.credits == credits, "again: flying %s, hull %s" % [str(_flying(0)), rec.hull_id if rec != null else "none"])
	_end(2, "credits %.1f" % _h.credits)


## c9 (a guard): no free Scout for a sold place, a test wing, or with the switch off.
func _c9() -> void:
	_begin("c9")
	_reset()
	_cmd("buy_wing", ["fighter"])
	_cmd("sell_wing", [0])
	world.launch(_h)
	_expect(_wing_count() == 0, "sold place: %d wingmen after a launch, want 0" % _wing_count())
	_reset()
	Squads.make_wing(world, _h, PackedStringArray(["fighter"]))
	_dock_all()
	world.launch(_h)
	var down := _shoot_down(0)
	_dock_all()
	world.launch(_h)
	_expect(down and _wing_count() == 0, "test wing: shot down %s, then %d wingmen, want 0" % [str(down), _wing_count()])
	_reset()
	_cmd("buy_wing", ["fighter"])
	world.launch(_h)
	down = _shoot_down(0)
	_dock_all()
	Game.variants["wing_shop"] = "off"
	world.launch(_h)
	_expect(down and _wing_count() == 0, "switch off: shot down %s, then %d wingmen, want 0" % [str(down), _wing_count()])
	Game.variants["wing_shop"] = "on"
	_end(3, "wingmen %d" % _wing_count())


## c10: an unlocked pilot calls for nothing.
func _c10() -> void:
	_begin("c10")
	_reset()
	Game.unlock_everything = true
	world.launch(_h)
	_h.credits = 0.0
	var r := _cmd("call_wing", ["fighter"])
	_expect(r == "" and _h.credits == 0.0 and _flying(0), "unlocked call: [%s], credits %.1f, flying %s" % [r, _h.credits, str(_flying(0))])
	Game.unlock_everything = false
	_end(1, "credits %.1f" % _h.credits)


## c11: the in-flight control is shown only with the switch on, the pilot flying and a place empty; closed it is one
## "Call" button; open it has one button for each wingman hull, dim with the command's own refusal; a press calls.
func _c11() -> void:
	_begin("c11")
	_reset()
	_hud()._close_others(null)
	var node := _call_node()
	_expect(node != null, "there is a call control")
	world.launch(_h)
	Game.variants["wing_shop"] = "off"
	await _frames(20)
	_expect(node != null and not node.is_visible_in_tree(), "switch off: hidden")
	Game.variants["wing_shop"] = "on"
	_dock_all()
	await _frames(20)
	_expect(node != null and not node.is_visible_in_tree(), "docked: hidden")
	world.launch(_h)
	await _frames(20)
	var tog := _toggle_of(node)
	_expect(tog != null and tog.is_visible_in_tree() and _drawn(node) == 0, "flying with an empty place: a Call button %s, %d hull buttons drawn" % [str(tog != null and tog.is_visible_in_tree()), _drawn(node)])
	if tog != null:
		tog.pressed.emit()
	_h.credits = 10.0
	await _frames(20)
	var fighter := _call_buttons(node).get("fighter") as Button
	var want := "Not enough credits (%d short)" % (Squads.wing_price(_h, "fighter") + PREMIUM - 10)
	_expect(_drawn(node) == Squads.WING_HULLS.size() and fighter != null and fighter.disabled and fighter.tooltip_text == want, "open, too few credits: %d drawn, dim %s, says [%s], want [%s]" % [_drawn(node), str(fighter != null and fighter.disabled), fighter.tooltip_text if fighter != null else "", want])
	_h.credits = START
	await _frames(20)
	var words := fighter.text if fighter != null else ""
	if fighter != null and not fighter.disabled:
		fighter.pressed.emit()
	var price := Squads.wing_price(_h, "fighter")
	_expect(_flying(0) and _h.credits == START - float(price + PREMIUM), "the button [%s] calls: flying %s, credits %.1f" % [words, str(_flying(0)), _h.credits])
	await _frames(20)
	_expect(node != null and not node.is_visible_in_tree(), "wing full: hidden")
	_end(7, "button [%s]" % words)


## f1: real mouse presses, at two window sizes. Closed, only the Call button takes the mouse; open, the four do, a press
## beside them goes to the guns, and the aim holds only over a button that is drawn. A second click, Esc or a call closes.
func _f1() -> void:
	_begin("f1")
	var root := get_tree().root
	var was := root.size
	for sz: Vector2i in [Vector2i(1280, 720), Vector2i(1920, 1080)]:
		root.size = sz
		_reset()
		_hud()._close_others(null)
		_finish_research(WC1)
		world.launch(_h)
		await _frames(30)
		var node := _call_node()
		var tog := _toggle_of(node)
		var map: Control = _hud().minimap
		# Where the Fighter's button stands while open, and a spot beside the four.
		if tog != null:
			tog.pressed.emit()
		await _frames(20)
		var four := _call_buttons(node)
		var fighter := four.get("fighter") as Button
		var spot := fighter.get_global_rect().get_center() if fighter != null else Vector2.ZERO
		var area := fighter.get_global_rect() if fighter != null else Rect2()
		for b: Button in four.values():
			area = area.merge(b.get_global_rect())
		var beside := Vector2(area.position.x - 30.0, area.get_center().y)
		if tog != null and _drawn(node) > 0:
			tog.pressed.emit()
		await _frames(20)
		_expect(tog != null and tog.is_visible_in_tree() and _drawn(node) == 0, "%s closed: Call drawn %s, %d hull buttons drawn" % [sz, str(tog != null), _drawn(node)])
		var credits := _h.credits
		await _move(spot)
		var held := _hud()._pointer_on_buttons()
		var fired := await _click(spot)
		_expect(fired and not held and _h.credits == credits and _wing_count() == 0, "%s closed, a press where the Fighter button opens: guns %s, aim held %s, credits %.1f, wingmen %d" % [sz, str(fired), str(held), _h.credits, _wing_count()])
		_expect(tog != null and not tog.get_global_rect().intersects(map.get_global_rect()), "%s: the Call button is clear of the minimap" % sz)
		var call_at := tog.get_global_rect().get_center() if tog != null else beside
		var fired_open := await _click(call_at)
		_expect(_drawn(node) == 4 and not fired_open and _h.credits == credits, "%s: a click on Call opens: %d drawn, guns %s" % [sz, _drawn(node), str(fired_open)])
		var clear := _drawn(node) == 4
		for b: Button in _call_buttons(node).values():
			clear = clear and not b.get_global_rect().intersects(map.get_global_rect())
		_expect(clear, "%s: the open buttons are clear of the minimap" % sz)
		await _move(spot)
		var over := _hud()._pointer_on_buttons()
		await _move(beside)
		var off := _hud()._pointer_on_buttons()
		_expect(over and not off and _drawn(node) == 4, "%s open: aim held on a button %s, beside it %s" % [sz, str(over), str(off)])
		fired = await _click(beside)
		_expect(fired and _drawn(node) == 4 and _h.credits == credits, "%s open: a press beside goes to the guns %s" % [sz, str(fired)])
		await _click(call_at)
		_expect(tog != null and _drawn(node) == 0 and tog.is_visible_in_tree(), "%s: a second click closes: %d drawn" % [sz, _drawn(node)])
		await _click(call_at)
		var opened := _drawn(node)
		await _escape()
		var menu: Control = _hud().pause_menu
		_expect(opened == 4 and _drawn(node) == 0 and (menu == null or not menu.visible) and not get_tree().paused, "%s: Esc closes: %d then %d drawn, pause menu %s" % [sz, opened, _drawn(node), str(menu != null and menu.visible)])
		_hud()._close_others(null)
		if get_tree().paused:
			menu.call("resume")
		await _click(call_at)
		await _click(spot)
		await _frames(20)
		var price := Squads.wing_price(_h, "fighter") + PREMIUM
		_expect(tog != null and _h.credits == credits - float(price) and _wing_count() == 1 and _drawn(node) == 0 and tog.is_visible_in_tree(), "%s: a call closes: credits %.1f, wingmen %d, %d drawn" % [sz, _h.credits, _wing_count(), _drawn(node)])
	root.size = was
	await _frames(10)
	_end(20, "window 1280x720 and 1920x1080")


## f2: the Admiral flying their own ship has no call control, and neither call_wing nor buy_wing serves them.
func _f2() -> void:
	_begin("f2")
	_reset()
	_hud()._close_others(null)
	var role := _h.role
	var seat := world.human_role
	world.launch(_h)
	_h.role = "admiral"
	world.human_role = "admiral"
	await _frames(20)
	var node := _call_node()
	_expect(node != null and not node.is_visible_in_tree(), "a flying Admiral sees no control")
	var r := _cmd("call_wing", ["fighter"])
	_expect(r == "The Admiral has no wingmen" and _h.credits == START and _wing_count() == 0, "call: [%s], credits %.1f, wingmen %d" % [r, _h.credits, _wing_count()])
	_dock_all()
	r = _cmd("buy_wing", ["fighter"])
	_expect(r == "The Admiral has no wingmen" and _h.credits == START and _wing_count() == 0, "buy: [%s], credits %.1f, wingmen %d" % [r, _h.credits, _wing_count()])
	_h.role = role
	world.human_role = seat
	await _frames(20)
	_end(3, "role admiral")


## f3: a called or newly bought wingman takes over the wing's standing order, and the lead record's is not overwritten.
func _f3() -> void:
	_begin("f3")
	_reset()
	_finish_research(WC1)
	_cmd("buy_wing", ["fighter"])
	world.launch(_h)
	_order_wing(_hold())
	var was := str(_rec_at(0).order)
	_cmd("call_wing", ["scout"])
	var got := _rec_at(1)
	_expect(got != null and str(got.order) == was and str(_rec_at(0).order) == was, "on Hold, a call: new %s, lead %s" % [str(got.order.get("kind")) if got != null else "none", str(_rec_at(0).order.get("kind"))])
	_reset()
	_finish_research(WC1)
	_cmd("buy_wing", ["fighter"])
	_cmd("buy_wing", ["fighter"])
	world.launch(_h)
	_shoot_down(0)
	_order_wing(_hold())
	was = str(_rec_at(0).order)
	_cmd("call_wing", ["scout"])
	_expect(_flying(0) and str(_rec_at(0).order) == was, "a call into the lead's place keeps its order: %s" % str(_rec_at(0).order.get("kind")))
	_reset()
	_finish_research(WC1)
	_cmd("buy_wing", ["fighter"])
	var ms := world.mothership(_h.team)
	_order_wing({"kind": OrderKinds.GUARD, "target_kind": "unit", "target": ms.uid, "tick": world.tick_count, "settings": {}})
	_cmd("buy_wing", ["scout"])
	got = _rec_at(1)
	_expect(got != null and str(got.order) == str(_rec_at(0).order) and got.order.get("kind") == OrderKinds.GUARD, "on Guard, a buy: new %s" % (str(got.order.get("kind")) if got != null else "none"))
	_reset()
	_finish_research(WC1)
	_cmd("buy_wing", ["fighter"])
	world.launch(_h)
	var cover := Squads.follow_order(_h.ship.uid, world.tick_count)
	cover["settings"] = {"role": "defend"}
	_order_wing(cover)
	_cmd("call_wing", ["scout"])
	got = _rec_at(1)
	_expect(got != null and got.order.get("kind") == OrderKinds.ESCORT and str((got.order.get("settings", {}) as Dictionary).get("role", "")) == "defend" and int(got.order.get("target", 0)) == _h.ship.uid, "on Cover, a call: %s" % (str(got.order) if got != null else "none"))
	_end(4, "hold, guard and cover")


## f4: no call leaves a match the player holds still: the pause menu's Look around, and the pilot's own pause.
func _f4() -> void:
	_begin("f4")
	_reset()
	var hud := _hud()
	hud._close_others(null)
	world.launch(_h)
	await _frames(20)
	var node := _call_node()
	hud._toggle_pause_menu()
	await _frames(5)
	hud.pause_menu.look_around()
	await _frames(5)
	var held := get_tree().paused
	var tog := _toggle_of(node)
	if tog != null:
		tog.pressed.emit()
	_expect(tog != null and held and _drawn(node) == 0, "Look around: Call opens nothing, %d drawn" % _drawn(node))
	if node != null:
		node.call("call_out", "fighter")
	_expect(node != null and held and _h.credits == START and _wing_count() == 0, "Look around: held %s, credits %.1f, wingmen %d" % [str(held), _h.credits, _wing_count()])
	hud.pause_menu.resume()
	await _frames(5)
	_clear_wing()
	_h.credits = START
	if node != null:
		node.call("close")
	hud.panels.toggle_command_pause()
	await _frames(5)
	held = get_tree().paused
	if tog != null:
		tog.pressed.emit()
	_expect(tog != null and held and _drawn(node) == 0, "own pause: Call opens nothing, %d drawn" % _drawn(node))
	if node != null:
		node.call("call_out", "fighter")
	_expect(node != null and held and _h.credits == START and _wing_count() == 0, "own pause: held %s, credits %.1f, wingmen %d" % [str(held), _h.credits, _wing_count()])
	hud.panels.toggle_command_pause()
	await _frames(5)
	_end(4, "both pauses")


## f5: the Wing tab says that a free Scout comes where a wingman was shot down, and not where one was sold.
func _f5() -> void:
	_begin("f5")
	_reset()
	var hud := _hud()
	hud._close_others(null)
	_cmd("buy_wing", ["fighter"])
	world.launch(_h)
	_shoot_down(0)
	_dock_all()
	hud._open_hangar()
	var hg: Hangar = hud.hangar
	hg._set_tab("Wing")
	await _frames(5)
	var card := hg._cards.get("place:0") as CardButton
	var said := card.sub.text if card != null else "[no card]"
	_expect(said == "Empty: a free Scout joins at launch", "a shot-down wingman's place says [%s]" % said)
	_cmd("buy_wing", ["fighter"])
	_cmd("sell_wing", [0])
	hg._refresh()
	said = card.sub.text if card != null else "[no card]"
	_expect(said == "Empty", "a sold place says [%s]" % said)
	hg._set_tab("Ships")
	hud._close_others(null)
	_end(2, "place card [%s]" % said)


## f6: a standing order does not outlive the wing. With the whole wing shot down on Hold, a call, a hangar buy and a launch
## with free Scouts each give "follow", the shape and the fire setting unchanged; with one wingman alive the order stands.
func _f6() -> void:
	_begin("f6")
	_wing_down_on_hold()
	var lead := _rec_at(0)
	lead.formation = Formations.LINE
	lead.fire_stance = 2
	var r := _cmd("call_wing", ["scout"])
	_expect(r == "" and _follows(0) and _rec_at(0).formation == Formations.LINE and _rec_at(0).fire_stance == 2, "all down, a call: [%s], order %s, shape and fire kept %s" % [r, str(_rec_at(0).order.get("kind")), str(_rec_at(0).formation == Formations.LINE and _rec_at(0).fire_stance == 2)])
	_wing_down_on_hold()
	_dock_all()
	r = _cmd("buy_wing", ["scout"])
	_expect(r == "" and _follows(0), "all down, a hangar buy: [%s], order %s" % [r, str(_rec_at(0).order.get("kind"))])
	_wing_down_on_hold()
	_dock_all()
	world.launch(_h)
	_expect(_flying(0) and _flying(1) and _follows(0) and _follows(1), "all down, a launch with free Scouts: flying %s %s, orders %s %s" % [str(_flying(0)), str(_flying(1)), str(_rec_at(0).order.get("kind")), str(_rec_at(1).order.get("kind"))])
	_reset()
	_finish_research(WC1)
	_cmd("buy_wing", ["fighter"])
	_cmd("buy_wing", ["fighter"])
	world.launch(_h)
	_order_wing(_hold())
	_shoot_down(0)
	_cmd("call_wing", ["scout"])
	_expect(str(_rec_at(0).order.get("kind")) == OrderKinds.HOLD and str(_rec_at(1).order.get("kind")) == OrderKinds.HOLD, "one alive, a call: the Hold stands")
	_shoot_down(0)
	_dock_all()
	world.launch(_h)
	_expect(_flying(0) and str(_rec_at(0).order.get("kind")) == OrderKinds.HOLD, "one alive, a launch with a free Scout: order %s" % str(_rec_at(0).order.get("kind")))
	_end(5, "all down and one alive")


## Two bought wingmen flying, put on Hold and both shot down.
func _wing_down_on_hold() -> void:
	_reset()
	_finish_research(WC1)
	_cmd("buy_wing", ["fighter"])
	_cmd("buy_wing", ["fighter"])
	world.launch(_h)
	_order_wing(_hold())
	_shoot_down(0)
	_shoot_down(1)


## Is the standing order of the record in place `place` "follow me"?
func _follows(place: int) -> bool:
	var rec := _rec_at(place)
	return rec != null and rec.order.get("kind") == OrderKinds.ESCORT and str((rec.order.get("settings", {}) as Dictionary).get("role", "")) == "follow"


## g1 (a guard): an escape Scout and a pilot waiting for a hyperspace launch call nobody.
func _g1() -> void:
	_begin("g1")
	_reset()
	world.launch(_h)
	_h.ship.escape_craft = true
	_refused("escape Scout", "Call a wingman only while flying", "fighter")
	_h.ship.escape_craft = false
	_dock_all()
	_h.state = "spooling"
	_refused("hyperspace wait", "Call a wingman only while flying", "fighter")
	_h.state = "docked"
	_end(2, "escape Scout and spool")


## g2 (a guard): the switch is each team's own: one team on and the other off.
func _g2() -> void:
	_begin("g2")
	_reset()
	var other := 1 - _h.team
	var was: Array = Game.team_variants.duplicate(true)
	Game.variants["wing_shop"] = "off"
	Game.team_variants[_h.team] = {"wing_shop": "on"}
	_finish_research(WC1)
	var ots: TeamState = world.teams[other]
	ots.set("wing_places", 1)
	var them: PilotProfile = null
	for p: PilotProfile in world.profiles:
		if p.team == other and not Squads.is_crew(p):
			them = p
			break
	var mine := Squads.wing_slots(world, _h)
	_expect(mine == 2, "the team with the switch on: %d places, want 2" % mine)
	_expect(them != null and Squads.wing_slots(world, them) == 1 and not Squads.shop_on(other), "the team with it off: one place")
	world.time = 1000.0
	var r := ots.tech_blocker(WC1) if Tech.TECHS.has(WC1) else "no such row"
	_expect(r == "The wing shop is closed", "the team with it off cannot research: [%s]" % r)
	ots.set("wing_places", 0)
	Game.team_variants = was
	Game.variants["wing_shop"] = "on"
	_end(3, "team %d on, team %d off" % [_h.team, other])


## The call control, or null.
func _call_node() -> Control:
	return get_tree().root.find_child("WingCall", true, false) as Control


## The control's "Call" button (its meta "toggle"), or null.
func _toggle_of(node: Control) -> Button:
	if node == null:
		return null
	for b: Node in node.find_children("*", "Button", true, false):
		if b.has_meta("toggle"):
			return b as Button
	return null


## How many of the control's hull buttons are drawn.
func _drawn(node: Control) -> int:
	var n := 0
	for b: Button in _call_buttons(node).values():
		if b.is_visible_in_tree():
			n += 1
	return n


## Move the mouse to `at` (canvas pixels) as the window would.
func _move(at: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = at
	ev.global_position = at
	get_viewport().push_input(ev, true)
	await _frames(2)


## A left click at `at`: move, press, release. True when the press reached the guns (World.mouse_fire).
func _click(at: Vector2) -> bool:
	await _move(at)
	world.mouse_fire = false
	var fired := false
	for down: bool in [true, false]:
		var ev := InputEventMouseButton.new()
		ev.button_index = MOUSE_BUTTON_LEFT
		ev.pressed = down
		ev.position = at
		ev.global_position = at
		get_viewport().push_input(ev, true)
		if down:
			fired = world.mouse_fire
		await _frames(2)
	return fired


## A press and release of Esc.
func _escape() -> void:
	for down: bool in [true, false]:
		var ev := InputEventKey.new()
		ev.keycode = KEY_ESCAPE
		ev.physical_keycode = KEY_ESCAPE
		ev.pressed = down
		get_viewport().push_input(ev)
		await _frames(2)


## A Hold order as the wing's orders are kept.
func _hold() -> Dictionary:
	return {"kind": OrderKinds.HOLD, "target_kind": "point", "target": Vector2i(500, 600), "tick": world.tick_count, "settings": {"heading": 90}}


## Put the standing order `order` into every record of the human's wing, as an order does (SquadOrders).
func _order_wing(order: Dictionary) -> void:
	var lead := Squads.lead_record(world, _h.team, _h.slot)
	for rec: Squad in Squads.wing_records(world, lead.wing_id):
		rec.order = order.duplicate(true)


## The control's buttons by the hull they call (their meta "hull").
func _call_buttons(node: Control) -> Dictionary:
	var out := {}
	if node == null:
		return out
	for b: Node in node.find_children("*", "Button", true, false):
		if b.has_meta("hull"):
			out[str(b.get_meta("hull"))] = b
	return out


## Shoot down the wingman in place `place` as a fight does (Combat.kill()); true when its crew is gone for it.
func _shoot_down(place: int) -> bool:
	var crew := _crew_at(place)
	if crew == null or crew.ship == null or not is_instance_valid(crew.ship):
		return false
	var s: Ship = crew.ship
	world.combat.kill(s, DamageInfo.from_unit(null, 100000.0, Rules.W_PURE, s.global_position))
	return _crew_at(place) == null


## The tick of the human's last call, or -1.
func _call_tick() -> int:
	var lead := Squads.lead_record(world, _h.team, _h.slot)
	return int(lead.engine.get("call_tick", -1)) if lead != null else -1


# --- c12: the recording and its replay ---------------------------------------------------

## Before each World tick in c12's two runs: the call at CALL_AT (given when recording, played by the replay), the
## credits a tick later, and at END_AT the state written beside the recording, or compared with it.
func _physics_process(_dt: float) -> void:
	if _mode == "" or world == null or world.human == null:
		return
	_h = world.human
	var n := world.tick_count
	var five := _is_five()
	if five:
		_five_seat(n)
	if _step == 0 and n >= (FIVE_CALL_AT if five else CALL_AT):
		_step = 1
		_before = _h.credits
		if _mode == "record":
			var price := Squads.wing_price(_h, "fighter")
			var r := HumanCmd.run(world, "call_wing", ["fighter"])
			_expect(r == "", "the call in the recorded run: [%s]" % r)
			_expect(_before - _h.credits == float(price + PREMIUM), "debit %.2f, want %d" % [_before - _h.credits, price + PREMIUM])
	elif _step == 1 and n >= (FIVE_CALL_AT if five else CALL_AT) + 1:
		_step = 2
		_mid = _h.credits
		if _mode == "replay":
			# One tick's income lies between the two readings.
			var price := Squads.wing_price(_h, "fighter")
			_expect(absf((_before - _mid) - float(price + PREMIUM)) < 5.0, "debit in the replay %.2f, want %d" % [_before - _mid, price + PREMIUM])
	elif _step == 2 and n >= END_AT:
		_step = 3
		if _mode == "record":
			_write_state()
		else:
			_compare_state()
		_finish()


## The credits after the call and at the end, and the wing: place, hull, flying, paid and flown of each record.
func _state_text() -> String:
	var parts := PackedStringArray()
	var lead := Squads.lead_record(world, _h.team, _h.slot)
	if lead != null:
		for rec: Squad in Squads.wing_records(world, lead.wing_id):
			parts.append("%d:%s:%s:%s:%s" % [rec.slot_index, rec.hull_id, str(_flying(rec.slot_index)), str(rec.get("paid")), str(rec.get("flown"))])
	return "mid=%.3f end=%.3f wing=%s" % [_mid, _h.credits, ",".join(parts)]


## The five switches of the pair that plays them together: its recording and its file are named "wingcall_five".
const FIVE := ["wing_shop", "parts_wave", "gun_parts", "hangar_ledger", "energy_pools"]
## The pair's hangar commands of the recording run, by tick: a Fighter, the Scattergun, a part, the part taken back, the
## launch. Then it holds fire and W, and the call comes at FIVE_CALL_AT, with the pools low.
const FIVE_COMMANDS := {10: ["buy_hull", ["fighter"]], 20: ["toggle_module", ["gun_scatter"]], 25: ["toggle_module", ["sensor_mast"]], 28: ["undo", []], 30: ["launch", []]}
const FIVE_CALL_AT := 420
const FIVE_FIRE_AT := 60
## The credits both runs of the pair give the human, and when (a gift is not a command, so a replay does not hold it).
const FIVE_GIFT := 100000.0
const FIVE_GIFT_AT := 5


## True in the two runs of the pair with five switches.
func _is_five() -> bool:
	return str(Game.opt("record-name", "")).ends_with("five") or str(Game.opt("replay", "")).ends_with("five.log")


## The pair's seat before the World's tick `n`: both runs give the purse; the recording run gives the hangar commands, then
## flies and fires with the aim ahead of the nose.
func _five_seat(n: int) -> void:
	if n == FIVE_GIFT_AT:
		_h.credits = FIVE_GIFT
	if _mode != "record":
		return
	if FIVE_COMMANDS.has(n):
		var said := HumanCmd.run(world, String(FIVE_COMMANDS[n][0]), FIVE_COMMANDS[n][1])
		_expect(said == "", "%s in the recorded run: [%s]" % [FIVE_COMMANDS[n][0], said])
	elif n >= FIVE_FIRE_AT and _h.ship != null and is_instance_valid(_h.ship) and _h.ship.alive:
		world.test_mouse = _h.ship.global_position + Vector2.from_angle(_h.ship.rotation) * 600.0
		world.mouse_fire = true
		Input.action_press("thrust_forward")


## The pools of ship `s` as text: main, guns, shields and engines in thousandths, then their sizes; "none" without a ship
## or pools.
func _ship_pools(s: Ship) -> String:
	if s == null or not is_instance_valid(s) or s.pools == null:
		return "none"
	var p := s.pools
	return "%d/%d/%d/%d of %d/%d/%d/%d" % [p.main.mp, p.guns.mp, p.shields.mp, p.engines.mp, p.main.cap_mp, p.guns.cap_mp, p.shields.cap_mp, p.engines.cap_mp]


## The human's and the called Fighter's pools as one line.
func _pools_text() -> String:
	var lead := Squads.lead_record(world, _h.team, _h.slot)
	var crew: PilotProfile = null if lead == null else Squads.crew_of(world, lead)
	return "human %s; called %s" % [_ship_pools(_h.ship), _ship_pools(null if crew == null else crew.ship)]


## One ask of the pair: the human's main pool is under half full, and the ship carries the gun and not the part taken back.
func _five_low() -> void:
	var s := _h.ship
	var low := s != null and is_instance_valid(s) and s.pools != null and s.pools.main.mp * 2 < s.pools.main.cap_mp
	_expect(low and _h.modules == ["gun_scatter"], "the human's main pool is under half with the gun alone: %s, parts %s" % [_pools_text(), str(_h.modules)])


## The recorded run: keep what it saw beside the recording.
func _write_state() -> void:
	var text := _state_text()
	_expect(text.contains("wing=0:fighter:true"), "a Fighter flies at the end: %s" % text)
	world.orders.flush()
	var f := FileAccess.open(world.orders.log.path + ".state", FileAccess.WRITE)
	f.store_line(text)
	if _is_five():
		f.store_line(_pools_text())
		_expect(not _pools_text().contains("none"), "both ships have pools at the end: %s" % _pools_text())
		_five_low()
		f.close()
		_end(10, "%s | pools %s" % [text, _pools_text()])
		return
	f.close()
	_end(3, text)


## The replay: the recorded line says ok under a header with the switch on, and the credits and the crew are the same.
func _compare_state() -> void:
	var path := str(Game.opt("replay"))
	var read := OrderLog.read(path)
	var said := "no call_wing line"
	for entry: Dictionary in read["commands"]:
		if str(entry["kind"]) == "call_wing":
			said = str(entry["result"])
	var diffs := world.orders.replay.command_diffs if world.orders.replay != null else -1
	_expect(said == "ok" and diffs == 0, "the recorded call says [%s], %d commands answered otherwise in the replay" % [said, diffs])
	_expect(str(read["header"]).contains("\"wing_shop\":\"on\""), "the header says the switch on")
	var kept := FileAccess.get_file_as_string(path + ".state").strip_edges().split("\n")
	var was: String = kept[0].strip_edges()
	var now := _state_text()
	_expect(was.get_slice(" wing=", 0) == now.get_slice(" wing=", 0), "credits: recorded [%s], replayed [%s]" % [was, now])
	_expect(now.contains("wing=0:fighter:true") and was.get_slice(" wing=", 1) == now.get_slice(" wing=", 1), "crew: recorded [%s], replayed [%s]" % [was, now])
	if not path.ends_with("five.log"):
		_end(5, now)
		return
	var header := str(read["header"])
	var missing := FIVE.filter(func(key: String) -> bool: return not header.contains("\"%s\":\"on\"" % key))
	_expect(missing.is_empty(), "the header says all five switches on; missing %s" % str(missing))
	var pools := _pools_text()
	var recorded: String = kept[1].strip_edges() if kept.size() > 1 else "no line"
	_expect(not pools.contains("none") and pools == recorded, "the pools: recorded [%s], replayed [%s]" % [recorded, pools])
	_five_low()
	var played: Array = []
	for entry: Dictionary in read["commands"]:
		played.append(str(entry["kind"]))
	var r := world.orders.replay
	_expect(played == ["buy_hull", "toggle_module", "toggle_module", "undo", "launch", "call_wing"] and r != null and r.commands_left() == 0, "the log's hangar commands, all played: %s" % str(played))
	_expect(r != null and r.compared > 0 and r.mismatches == 0 and r.controls_played > 100, "fingerprint lines compared %d, differing %d, ticks of controls played %d" % ([0, 0, 0] if r == null else [r.compared, r.mismatches, r.controls_played]))
	_end(10, "%s | pools %s" % [now, pools])


# --- the research and the places (slice 3) ----------------------------------------------

## r1: the two rows, in the table, in the board's order, each with a bonus line, and their cards on the board.
func _r1() -> void:
	_begin("r1")
	_reset()
	var one: Dictionary = Tech.TECHS.get(WC1, {})
	var two: Dictionary = Tech.TECHS.get(WC2, {})
	_expect(float(one.get("cost", 0.0)) == 300.0 and float(one.get("time", 0.0)) == 60.0, "row I: %s, want cost 300 and time 60" % str(one))
	_expect(float(two.get("cost", 0.0)) == 600.0 and float(two.get("time", 0.0)) == 90.0 and str(two.get("req", [])) == str([WC1]), "row II: %s, want cost 600, time 90, needs I" % str(two))
	_expect(Tech.ORDER.has(WC1) and Tech.ORDER.has(WC2), "both ids in the board's order")
	var lines := ""
	for id: String in [WC1, WC2]:
		lines += str(TechEffects.lines(_ts, id)) if Tech.TECHS.has(id) else "[no row]"
	_expect(not lines.contains("No bonus of its own") and not lines.contains("[no row]"), "bonus lines: %s" % lines)
	var cards := await _board_cards()
	_expect(cards.has("tech:" + WC1) and cards.has("tech:" + WC2), "switch on: both cards on the Research tab")
	_end(5, lines)


## r2: one place; two after Wing Command I; three after II.
func _r2() -> void:
	_begin("r2")
	_reset()
	var a := Squads.wing_slots(world, _h)
	_expect(a == 1, "places at the start: %d, want 1" % a)
	_finish_research(WC1)
	var b := Squads.wing_slots(world, _h)
	_expect(b == 2, "places after I: %d, want 2" % b)
	_finish_research(WC2)
	var c := Squads.wing_slots(world, _h)
	_expect(c == 3, "places after II: %d, want 3" % c)
	_end(3, "places %d, %d, %d" % [a, b, c])


## r3: with I a second buy works and both wingmen launch; a third is refused until II.
func _r3() -> void:
	_begin("r3")
	_reset()
	_h.credits = 5000.0
	var r := _cmd("buy_wing", ["fighter"])
	_expect(r == "", "first buy: [%s]" % r)
	_finish_research(WC1)
	r = _cmd("buy_wing", ["fighter"])
	_expect(r == "", "second buy with I: [%s]" % r)
	_expect(_crew_at(0) != null and _crew_at(1) != null, "wingmen in places 0 and 1")
	world.launch(_h)
	_expect(_flying(0) and _flying(1), "both launch: place 0 %s, place 1 %s" % [str(_flying(0)), str(_flying(1))])
	var flew := _wing_count()
	_dock_all()
	r = _cmd("buy_wing", ["fighter"])
	_expect(r == "Your wing is full", "third buy with I: [%s], want [Your wing is full]" % r)
	_finish_research(WC2)
	r = _cmd("buy_wing", ["fighter"])
	_expect(r == "" and _crew_at(2) != null, "third buy with II: [%s], place 2 %s" % [r, str(_crew_at(2) != null)])
	_end(6, "wingmen launched %d, then %d" % [flew, _wing_count()])


## r4: the clock gates, asked through the queue the research order uses, for a normal and an unlocked Admiral.
func _r4() -> void:
	_begin("r4")
	_reset()
	world.time = 419.0
	var r := _queue(WC1)
	_expect(r == "From 7:00" and _ts.production.items.is_empty(), "I at 6:59: [%s], %d in the list, want [From 7:00] and 0" % [r, _ts.production.items.size()])
	var cards := await _board_cards()
	var card := cards.get("tech:" + WC1) as CardButton
	var foot := card.foot.text if card != null else "[no card]"
	_expect(foot == "From 7:00", "the card says why it is shut: [%s]" % foot)
	world.time = 420.0
	r = _queue(WC1)
	_expect(r == "" and _ts.production.items.size() == 1, "I at 7:00: [%s], %d in the list, want [] and 1" % [r, _ts.production.items.size()])
	_ts.production.items.clear()
	world.time = 990.0
	r = _queue(WC2)
	_expect(r == "Needs Wing Command I" and _ts.production.items.is_empty(), "II without I at 16:30: [%s], %d in the list" % [r, _ts.production.items.size()])
	_finish_research(WC1)
	world.time = 989.0
	r = _queue(WC2)
	_expect(r == "From 16:30" and _ts.production.items.is_empty(), "II at 16:29: [%s], %d in the list, want [From 16:30] and 0" % [r, _ts.production.items.size()])
	world.time = 990.0
	r = _queue(WC2)
	_expect(r == "" and _ts.production.items.size() == 1, "II at 16:30: [%s], %d in the list, want [] and 1" % [r, _ts.production.items.size()])
	_reset()
	_ts.admiral = "human"
	Game.unlock_everything = true
	var unlocked := UnlockAll.is_unlocked(_ts)
	world.time = 419.0
	r = _queue(WC1)
	_expect(unlocked and r == "From 7:00" and _ts.production.items.is_empty(), "unlocked Admiral, I at 6:59: unlocked %s, [%s], %d in the list" % [str(unlocked), r, _ts.production.items.size()])
	world.time = 989.0
	r = _queue(WC2)
	_expect(unlocked and r == "From 16:30" and _ts.production.items.is_empty(), "unlocked Admiral, II at 16:29: [%s], %d in the list" % [r, _ts.production.items.size()])
	_reset()
	_end(8, "clock set to 419, 420, 989, 990")


## r5: the computer Admiral's list, looking one step ahead: each research is named at its place once open; while its
## clock shuts it the list names the step behind it. Asked for each Admiral preset, with the preset's own front steps done.
func _r5() -> void:
	_begin("r5")
	var seen := ""
	for preset: String in ["balanced", "attack", "defend", "economy"]:
		_reset()
		var over: Array = _ts.plan_override
		var hook := _ts.plan_hook
		_ts.plan_override = []
		_ts.plan_hook = Callable()
		var front := AdmiralProfile.plan_front(preset)
		for step: Array in front:
			if str(step[0]) == "t":
				_ts.done[str(step[1])] = true
			else:
				_ts.facilities[str(step[1])] = true
		for id: String in ["lancetTorps", "fusionBombs", "repairBays"]:
			_ts.done[id] = true
		world.time = 420.0
		var open1 := _plan_step(front)
		world.time = 419.0
		var shut1 := _plan_step(front)
		_expect(open1 == WC1, "%s, I open: the list names [%s], want [%s]" % [preset, open1, WC1])
		_expect(shut1 == "corvetteChassis", "%s, I shut: the list names [%s], want [corvetteChassis]" % [preset, shut1])
		_ts.done[WC1] = true
		_ts.done["corvetteChassis"] = true
		_ts.facilities["platform"] = true
		world.time = 990.0
		var open2 := _plan_step(front)
		world.time = 989.0
		var shut2 := _plan_step(front)
		_expect(open2 == WC2, "%s, II open: the list names [%s], want [%s]" % [preset, open2, WC2])
		_expect(shut2 == "corvette", "%s, II shut: the list names [%s], want [corvette]" % [preset, shut2])
		_ts.plan_override = over
		_ts.plan_hook = hook
		seen = "%s, %s, %s, %s" % [open1, shut1, open2, shut2]
	_end(16, "four presets; the last: %s" % seen)


## r6: the Wing tab is open while Wing Command I finishes: a second place card appears.
func _r6() -> void:
	_begin("r6")
	_reset()
	var hud := _hud()
	hud._open_hangar()
	var hg: Hangar = hud.hangar
	hg._set_tab("Wing")
	await _frames(3)
	var before := _place_cards(hg)
	_expect(before == 1, "place cards with the tab open: %d, want 1" % before)
	_finish_research(WC1)
	await _frames(40)
	var after := _place_cards(hg)
	_expect(hg.visible and hg.tab == "Wing" and after == 2, "place cards after I: %d (tab %s), want 2" % [after, hg.tab])
	hg._set_tab("Ships")
	hud._close_others(null)
	_end(2, "cards %d, %d" % [before, after])


## r7 (a guard): with the switch off the two rows are not shown, the order is refused, the computer's list never names
## them and a pilot has one place whatever was researched.
func _r7() -> void:
	_begin("r7")
	_reset()
	Game.variants["wing_shop"] = "off"
	world.time = 1000.0
	var cards := await _board_cards()
	_expect(cards.has("tech:fusionBombs") and not cards.has("tech:" + WC1) and not cards.has("tech:" + WC2), "no wing cards on the Research tab")
	var r := _queue(WC1)
	_expect(r != "" and _ts.production.items.is_empty(), "order refused: [%s], %d in the list" % [r, _ts.production.items.size()])
	# (A queued research counts as under way: the list is emptied so that the plan answer does not hang on the order's.)
	_ts.production.items.clear()
	var over: Array = _ts.plan_override
	var hook := _ts.plan_hook
	_ts.plan_override = []
	_ts.plan_hook = Callable()
	for id: String in ["lancetTorps", "fusionBombs", "repairBays"]:
		_ts.done[id] = true
	var first := _plan_step()
	_expect(first == "corvetteChassis", "the list names [%s], want [corvetteChassis]" % first)
	_ts.plan_override = over
	_ts.plan_hook = hook
	_finish_research(WC1)
	_finish_research(WC2)
	var places := Squads.wing_slots(world, _h)
	_expect(places == 1, "places with the switch off: %d, want 1" % places)
	Game.variants["wing_shop"] = "on"
	_end(4, "switch off at 1000 s")


# --- helpers ----------------------------------------------------------------------------

## Start case `case_name`.
func _begin(case_name: String) -> void:
	_case = case_name
	_reached = 0


## End the running case: it must have read `want` answers. `note` says what was seen.
func _end(want: int, note: String) -> void:
	print("wing_callout_check: REACHED %s %d (%s)" % [_case, _reached, note])
	if _reached != want:
		failures += 1
		print("wing_callout_check: FAIL %s read %d answers, expected %d" % [_case, _reached, want])


## Count one answer and say what went wrong when `ok` is false.
func _expect(ok: bool, what: String) -> void:
	checks += 1
	_reached += 1
	if not ok:
		failures += 1
		print("wing_callout_check: FAIL %s %s" % [_case, what])


## The match's HUD, or null.
func _hud() -> Hud:
	return get_tree().root.find_child("Hud", true, false) as Hud


## Wait `n` frames.
func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## Put the state every case starts from: the switch on, nothing unlocked, the clock back, a working mothership, the
## human docked in a Fighter with START credits, no wing, no research done or queued but the Research Module built.
func _reset() -> void:
	Game.variants["wing_shop"] = "on"
	Game.unlock_everything = false
	_ts.admiral = _admiral
	world.time = _time
	world.mothership(_h.team).failure_t = 0.0
	_dock_all()
	_clear_wing()
	_h.hull_id = "fighter"
	_h.credits = START
	_h.respawn_t = 0.0
	_ts.done.clear()
	_ts.set("wing_places", 0)
	_ts.research.clear()
	_ts.production.items.clear()
	_ts.facilities.clear()
	_ts.facilities["fighter"] = true
	_ts.facilities["research"] = true


## Dock the human's ship and every flying wingman of its wing.
func _dock_all() -> void:
	if _h.state == "flying" and _h.ship != null and is_instance_valid(_h.ship):
		world.try_dock(_h.ship, true)
	var lead := Squads.lead_record(world, _h.team, _h.slot)
	if lead != null:
		for rec: Squad in Squads.wing_records(world, lead.wing_id):
			var crew := Squads.crew_of(world, rec)
			if crew != null and crew.state == "flying" and crew.ship != null and is_instance_valid(crew.ship):
				world.try_dock(crew.ship, true)
	_h.state = "docked"
	_h.ship = null


## Take the human's wing out of the match: every record and every crew.
func _clear_wing() -> void:
	var lead := Squads.lead_record(world, _h.team, _h.slot)
	if lead == null:
		return
	for rec: Squad in Squads.wing_records(world, lead.wing_id):
		var crew := Squads.crew_of(world, rec)
		if crew != null:
			world.profiles.erase(crew)
		world.squads.erase(rec.id)
	world.squad_changes += 1


## Finish research `id` by the path a match takes (TeamTech.tick()); nothing on a game that has no such row.
func _finish_research(id: String) -> void:
	if not Tech.TECHS.has(id):
		return
	_ts.research.clear()
	_ts.research.append({"id": id, "left": 0.0, "total": 1.0})
	_ts.tech.tick(0.1, world.mothership(_h.team))


## Queue research `id` as the Admiral's order does; "" or why not.
func _queue(id: String) -> String:
	if not Tech.TECHS.has(id):
		return "no such row"
	return _ts.queue_research(id)


## The cards of the Research tab, built now (the board is opened and closed again).
func _board_cards() -> Dictionary:
	var hud := _hud()
	hud.panels.open_board_at("Research")
	await _frames(3)
	hud.board._refresh()
	var cards: Dictionary = hud.board._cards.duplicate()
	hud._close_others(null)
	return cards


## The id the computer Admiral's list names now, looking one step ahead ("" when it names none), with a preset's steps
## `front` before it.
func _plan_step(front: Array = []) -> String:
	return str(AdmiralPlan.next_step(_ts, 1.0, front).get("id", ""))


## How many place cards the hangar's tab holds.
func _place_cards(hg: Hangar) -> int:
	var n := 0
	for key: String in hg._cards:
		if key.begins_with("place:"):
			n += 1
	return n


## Give command `kind` with `args` for the human's pilot record, without the recording (HumanCmd._do()).
func _cmd(kind: String, args: Array) -> String:
	return HumanCmd._do(world, _h, kind, args)


## The record in place `place` of the human's wing, or null.
func _rec_at(place: int) -> Squad:
	var lead := Squads.lead_record(world, _h.team, _h.slot)
	if lead == null:
		return null
	for rec: Squad in Squads.wing_records(world, lead.wing_id):
		if rec.slot_index == place:
			return rec
	return null


## The crew of the wingman in place `place`, or null.
func _crew_at(place: int) -> PilotProfile:
	var rec := _rec_at(place)
	return Squads.crew_of(world, rec) if rec != null else null


## Is the wingman in place `place` flying?
func _flying(place: int) -> bool:
	var crew := _crew_at(place)
	return crew != null and crew.state == "flying"


## How many wingmen the human has.
func _wing_count() -> int:
	return Squads.wingmen_of(world, _h).size()
