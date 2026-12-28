extends Node
## WHAT THIS IS
## The check of the places where the pieces joined for this build meet: each case needs both sides of one join and turns
## red when one of them is dropped. j1: kept parts (switch kept_parts) with the mends of the joined branch (the match
## packet's own sums, the Ships tab's sentence, the Parts tab's three columns). j2: kept parts with the Saved builds
## screen (switch saved_builds): a build of the parts the pilot keeps is saved and loads again, and the planning
## touches nothing of the pilot's. j2 writes a builds file, only in a user data folder of the test's own
## (override.cfg names hd_cs8file_test). j3: kept parts with the deputy's switch deputy_own: a replay takes both
## switches from the recording, so one that names neither plays both off and one that names both plays both on. j4:
## kept parts with the hangar's jump mends (switch hangar_mends): a jump whose site dies leaves the person docked with
## nothing launched, so a part bought before it has not flown and sells for all that was paid. j5: the hold key of the
## shortcuts (--shortcut-hold, here "grave") with kept parts and the Saved builds screen: How to play names the hold
## key and says at once that the parts stay, and the rows made again for the hold key still hold the screen's keys. j6:
## kept parts with the hangar's pinned plan: its words are the shop's with the parts kept ("Take off", the count before
## the slot), and another ship is judged with the parts that would come with it. j7: kept parts with the computers'
## wingmen (switch wing_cpu and its test option wing_cpu_f): a replay takes them from the recording as it takes
## kept_parts. j8: the same for kept parts with the fight and display switches hold_quiet and ion_share.
## HOW IT WORKS
## Run with --auto --role=pilot --bot=input --force-hud --test=join5_check. The World stands still; the cases give the
## hangar's commands themselves, look at the HUD's own hangar at 1280x720 and put the switches back. What one side alone
## has no name for is read by get() and set(), so the file parses on either side. It fails on any count of checks other
## than EXPECTED_CHECKS and prints "join5_check: 0 failures" only when every check passed.
## WHO USES IT
## The check list's row join5_check; main.gd builds it through --test.

## The two parts the cases buy, both of the small set: 130 and 140 credits on a Fighter.
const VECTOR := "vector_drive"
## The second of them.
const BULWARK := "bulwark_shield"
## Enough for every buy of a case.
const PURSE := 100000.0
## The Ships tab's sentence with kept_parts on; %d is the hull's trade-in share.
const SHIPS_WORDS := "Changing ships sells your ship for %d%%. Your parts stay yours for ships of this size. You keep gear."
## The footer of an owned part that is not fitted.
const OWNED_WORDS := "Owned  ·  click to fit, free"
## j2's builds file.
const BUILDS := "user://join5_builds.json"
## j3's recording: only its header line is read.
const RECORDING := "user://join5_rec.log"
## The count of checks a whole run makes.
const EXPECTED_CHECKS := 28


## The match packet with the human's shop rows kept in a list, "what kind item price", instead of printed.
class Spy:
	extends "res://tests/ai_packet.gd"
	## The rows of the looks since the last clear().
	var rows: Array = []

	## Keep the human's row instead of printing it.
	func _shop_row(p: PilotProfile, what: String, kind: String, item: String, price: float, _trade_in: float, _before: float) -> void:
		if p == world.human:
			rows.append("%s %s %s %d" % [what, kind, item, int(price)])


## The match under test.
var world: World
## Checks made so far.
var checks := 0
## Checks that failed.
var failures := 0


## main.gd calls this once, right after the World is built.
func setup(w: World) -> void:
	world = w
	world.set_physics_process(false)
	_run.call_deferred()


## Run every case, put the switches back, print the verdict and quit.
func _run() -> void:
	await _frames(5)
	var was: Dictionary = Game.variants.duplicate()
	for sw: String in ["kept_parts", "parts_wave", "gun_parts", "wing_shop", "hangar_ledger", "saved_builds", "hangar_mends"]:
		Game.variants[sw] = "on"
	get_tree().root.size = Vector2i(1280, 720)
	await _frames(10)
	_j1_packet()
	await _j1_ships()
	await _j1_parts()
	await _j2_saved_build()
	_j3_recording()
	_j4_jump()
	_j5_hold_key()
	_j6_plan()
	_j7_recording()
	_j8_recording()
	Game.variants = was
	if checks != EXPECTED_CHECKS:
		failures += 1
		print("join5_check: FAIL check count %d, expected %d" % [checks, EXPECTED_CHECKS])
	print("join5_check: %d checks, %d failures" % [checks, failures])
	if failures == 0:
		print("join5_check: 0 failures")
	get_tree().quit()


# --- helpers ------------------------------------------------------------------------------

## Count one check of case `tag`; print a FAIL line when `ok` is false.
func _expect(ok: bool, tag: String, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("join5_check: FAIL %s %s" % [tag, what])


## Is the user data folder the test's own, so that a case may write there?
func _own_folder() -> bool:
	var dir := OS.get_user_data_dir()
	return dir.contains("hd_cs8file_test") and not dir.contains("AppData/Roaming")


## One line of numbers from the match for case `tag`.
func _reached(tag: String, numbers: String) -> void:
	print("join5_check: REACHED %s: %s" % [tag, numbers])


## Wait `n` frames.
func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


## The hangar's command door, for the human.
func _cmd(kind: String, args: Array = []) -> String:
	return HumanCmd.run(world, kind, args)


## The human at the mothership on hull `hid` with no part, nothing owned, an empty ledger and a full purse.
func _fresh(hid: String) -> PilotProfile:
	var h := world.human
	if h.ship != null and is_instance_valid(h.ship) and h.ship.alive:
		world.try_dock(h.ship, true)
	h.state = "docked"
	h.hull_id = hid
	h.modules.clear()
	h.set("kept", {})
	h.set("kept_log", [])
	h.ledger.clear()
	h.credits = PURSE
	return h


## Open the HUD's own hangar on `tab` and let it lay out; null with no HUD.
func _hangar(tab: String) -> Hangar:
	var hud := get_tree().root.find_child("Hud", true, false) as Hud
	if hud == null:
		return null
	hud._open_hangar()
	hud.hangar._set_tab(tab)
	hud._close_others(null)
	await _frames(3)
	hud._open_hangar()
	await _frames(30)
	hud.hangar._refresh()
	await _frames(2)
	return hud.hangar


# --- j1: kept parts with the joined branch's mends ----------------------------------------

## j1, the packet: a fitted part, an owned part that is taken off and a wingman are sold between two looks: three rows,
## each with its own sum.
func _j1_packet() -> void:
	var h := _fresh("fighter")
	var spy := Spy.new()
	spy.world = world
	var wing := Squads.wing_price(h, "fighter")
	var said := _cmd("toggle_module", [VECTOR]) + _cmd("toggle_module", [BULWARK]) + _cmd("toggle_module", [BULWARK]) + _cmd("buy_wing", ["fighter"])
	spy._watch_shops()
	spy.rows.clear()
	var lead := Squads.lead_record(world, h.team, h.slot)
	var place: int = -1 if lead == null else lead.slot_index
	var before := h.credits
	said += _cmd("sell_part", [VECTOR]) + _cmd("sell_part", [BULWARK]) + _cmd("sell_wing", [place])
	spy._watch_shops()
	var want := [
		"sold part %s 130" % String(Parts.ROWS[VECTOR]["label"]),
		"sold part %s 140" % String(Parts.ROWS[BULWARK]["label"]),
		"sold wingman %s %d" % [String(Ships.HULLS["fighter"]["label"]), wing],
	]
	_expect(said == "" and is_equal_approx(h.credits - before, 270.0 + float(wing)), "j1", "the three sales: '%s', %.0f came in, wanted %.0f" % [said, h.credits - before, 270.0 + float(wing)])
	_expect(spy.rows == want, "j1", "the packet's rows %s, wanted %s" % [str(spy.rows), str(want)])
	_reached("j1", "a wingman of %d and two parts sold in one look: %s" % [wing, str(spy.rows)])
	spy.free()


## j1, the Ships tab with the hangar ledger on too: the kept parts' sentence, and no word of selling parts.
func _j1_ships() -> void:
	_fresh("fighter")
	_cmd("toggle_module", [VECTOR])
	var hg := await _hangar("Ships")
	var said := "" if hg == null else hg._sub.text
	var want := SHIPS_WORDS % roundi(Rules.HULL_TRADE_IN * 100.0)
	_expect(said.ends_with(want) and not said.contains("its parts") and not said.contains("Sell parts first"), "j1", "the Ships line: '%s'" % said)
	_reached("j1", "the Ships line ends '%s'" % said.get_slice("\n", said.get_slice_count("\n") - 1))


## j1, the Parts tab in a Scout and a Fighter with one part fitted and one owned and taken off: the slot lines in three
## columns, the first card's name whole above the list's 20 px fade before any scrolling, the owned card saying so.
func _j1_parts() -> void:
	for hid: String in ["scout", "fighter"]:
		_fresh(hid)
		var said := _cmd("toggle_module", [VECTOR]) + _cmd("toggle_module", [BULWARK]) + _cmd("toggle_module", [BULWARK])
		var hg := await _hangar("Parts")
		var slot: Label = null if hg == null else hg._cards.get("slot:" + String(Fit.MODULE_SLOTS[0])) as Label
		var grid: GridContainer = null if slot == null else slot.get_parent() as GridContainer
		_expect(grid != null and grid.columns == 3, "j1", "%s: the slot lines stand in %s columns, wanted 3" % [hid, "no" if grid == null else str(grid.columns)])
		var owned: CardButton = null if hg == null else hg._cards.get("part:" + BULWARK) as CardButton
		_expect(said == "" and owned != null and owned.foot.text == OWNED_WORDS, "j1", "%s: the owned card says '%s' ('%s')" % [hid, "no card" if owned == null else owned.foot.text, said])
		var card: CardButton = null if hg == null else hg._cards.get("part:" + String(Parts.shop_order(true, true)[0])) as CardButton
		if card == null:
			_expect(false, "j1", "%s: the first part has no card" % hid)
			continue
		var view := hg._card_scroll.get_global_rect()
		var title := card.title.get_global_rect()
		var at := hg._card_scroll.scroll_vertical
		_expect(at == 0 and title.position.y >= view.position.y and title.end.y <= view.end.y - 20.0, "j1", "%s: the first card's name %s, the list %s less its 20 px fade, scrolled %d" % [hid, title, view, at])
		_reached("j1", "%s: the first card's name ends %.0f, the fade begins %.0f" % [hid, title.end.y, view.end.y - 20.0])


# --- j2: kept parts with the Saved builds screen ------------------------------------------

## Press the shown button under `node` whose words are `text`; false when there is none.
func _press(node: Variant, text: String) -> bool:
	if not (node is Node):
		return false
	for c: Node in (node as Node).find_children("*", "Button", true, false):
		var b := c as Button
		if b.text == text and b.is_visible_in_tree() and not b.is_queued_for_deletion():
			b.pressed.emit()
			return true
	return false


## The Saved builds screen of start screen `start`, null when it is shut or there is none.
func _panel(start: Control) -> Node:
	var v: Variant = start.get("builds_panel")
	return v if v is Node and is_instance_valid(v) and not (v as Node).is_queued_for_deletion() else null


## The picks of screen `panel`, {} with none.
func _picks(panel: Node) -> Dictionary:
	var v: Variant = null if panel == null else panel.get("picks")
	return v if v is Dictionary else {}


## The parts that j2's file holds under the name `title`, {} with none.
func _file_parts(title: String) -> Dictionary:
	var read: Variant = JSON.parse_string(FileAccess.get_file_as_string(BUILDS))
	if read is Dictionary:
		for e: Dictionary in (read as Dictionary).get("builds", []):
			if e["name"] == title:
				return e["parts"]
	return {}


## j2: a Fighter pilot keeps two parts, one on the ship and one taken off. A build of both is made on the Saved builds
## screen, saved, and loads again in a fresh screen; the pilot's store, ship and purse stay as they were.
func _j2_saved_build() -> void:
	print("join5_check: user data folder %s" % OS.get_user_data_dir())
	if not _own_folder():
		_expect(false, "j2", "the user data folder is not the test's own; nothing was written")
		return
	var h := _fresh("fighter")
	var said := _cmd("toggle_module", [VECTOR]) + _cmd("toggle_module", [BULWARK]) + _cmd("toggle_module", [BULWARK])
	var store: Dictionary = (h.get("kept") as Dictionary).duplicate(true) if h.get("kept") is Dictionary else {}
	var owned: Array = (store.get(0, {}) as Dictionary).get("owned", {}).keys()
	_expect(said == "" and h.modules == [VECTOR] and owned == [VECTOR, BULWARK], "j2", "the pilot keeps %s with %s on the ship ('%s')" % [str(owned), str(h.modules), said])
	var credits := h.credits
	var f := FileAccess.open(BUILDS, FileAccess.WRITE)
	f.store_string(JSON.stringify({"v": 1, "builds": []}))
	f.close()
	var layer := CanvasLayer.new()
	layer.layer = 100
	add_child(layer)
	var start := (load("res://scenes/ui/start_screen.tscn") as PackedScene).instantiate() as Control
	layer.add_child(start)
	start.set("builds_path", BUILDS)
	await _frames(10)
	var want := {"engine": VECTOR, "shield": BULWARK}
	_press(start, "Builds")
	await _frames(5)
	var panel := _panel(start)
	_press(panel, ">")
	await _frames(3)
	for sid: String in want:
		var groups: Variant = null if panel == null else panel.get("part_buttons")
		if groups is Dictionary and (groups as Dictionary).has(sid) and (groups[sid] as Dictionary).has(want[sid]):
			(groups[sid][want[sid]] as Button).pressed.emit()
		await _frames(3)
	_press(panel, "Save")
	await _frames(3)
	_expect(_file_parts("Fighter 1") == want, "j2", "the file holds %s under Fighter 1" % str(_file_parts("Fighter 1")))
	_press(panel, "Back")
	await _frames(5)
	_press(start, "Builds")
	await _frames(5)
	panel = _panel(start)
	var fresh := _picks(panel)
	# (A fresh screen starts at the first ship of the list, and lists only that ship's saved names.)
	_press(panel, ">")
	await _frames(3)
	_press(panel, "Fighter 1")
	await _frames(3)
	_expect(fresh.is_empty() and _picks(panel) == want, "j2", "a fresh screen held %s and after opening %s" % [str(fresh), str(_picks(panel))])
	var after: Variant = h.get("kept")
	_expect(after is Dictionary and after == store and h.modules == [VECTOR] and is_equal_approx(h.credits, credits), "j2", "planning changed the pilot: %s, %s, %.0f credits of %.0f" % [str(after), str(h.modules), h.credits, credits])
	_reached("j2", "kept %s; the file and the opened screen hold %s" % [str(owned), str(_picks(panel))])
	layer.queue_free()
	await _frames(3)


# --- j3: kept parts with the deputy's switch ----------------------------------------------

## Take the two switches from a recording whose header is `head`, after both were set to `before` by hand; answers
## "kept_parts deputy_own" as they stand then.
func _replayed(head: String, before: String) -> String:
	var f := FileAccess.open(RECORDING, FileAccess.WRITE)
	f.store_line(head)
	f.close()
	Game.variants["kept_parts"] = before
	Game.variants["deputy_own"] = before
	Game.options["replay"] = RECORDING
	Game.call("_apply_recorded_model")
	return "%s %s" % [Game.variants.get("kept_parts"), Game.variants.get("deputy_own")]


## j3: a replay plays kept_parts and deputy_own as the recording was made.
func _j3_recording() -> void:
	if not _own_folder():
		_expect(false, "j3", "the user data folder is not the test's own; nothing was written")
		return
	var options: Dictionary = Game.options.duplicate()
	var variants: Dictionary = Game.variants.duplicate()
	Game.options.erase("variant")
	var none := _replayed("log variants={}", "on")
	var both := _replayed("log variants={\"kept_parts\":\"on\",\"deputy_own\":\"on\"}", "off")
	Game.options = options
	Game.variants = variants
	_expect(none == "off off", "j3", "a recording that names neither plays kept_parts and deputy_own '%s', wanted 'off off'" % none)
	_expect(both == "on on", "j3", "a recording that names both plays '%s', wanted 'on on'" % both)
	_reached("j3", "names neither: %s; names both: %s" % [none, both])


# --- j4: kept parts with the jump's mends -------------------------------------------------

## j4: the person buys a part, starts a jump to a repair bay, and the bay dies before the spool ends. Nothing launches,
## so the part is unflown: sold at once it gives back all that was paid.
func _j4_jump() -> void:
	var h := _fresh("fighter")
	var before := h.credits
	var said := _cmd("toggle_module", [VECTOR])
	var paid := before - h.credits
	# A jump needs the team's Hyperspace Module.
	world.teams[h.team].facilities["hyperspace"] = true
	var home := world.mothership(h.team).global_position
	var bay := world.spawn_bay(h.team, home + (Vector2(MapLayout.W, MapLayout.H) * 0.5 - home).normalized() * 900.0)
	bay.anchor = bay.global_position
	bay.state = "anchored"
	var redeploy: Variant = world.features.get("redeploy")
	var started := "no jump feature" if redeploy == null else str(redeploy.call("start", h, bay))
	_expect(said == "" and started == "" and h.state == "spooling", "j4", "the part ('%s') and the jump ('%s'): %s" % [said, started, h.state])
	world.combat.kill_silently(bay)
	h.state = "docked"
	h.respawn_t = 0.0
	if redeploy != null:
		redeploy.call("finish", h)
	var flew := h.ship != null and is_instance_valid(h.ship) and h.ship.alive
	_expect(h.state == "docked" and not flew, "j4", "after the bay died: %s, a ship flying %s" % [h.state, str(flew)])
	before = h.credits
	var why := _cmd("sell_part", [VECTOR])
	var back := h.credits - before
	_expect(why == "" and is_equal_approx(back, paid), "j4", "the part sold ('%s') gave back %.0f of %.0f" % [why, back, paid])
	_reached("j4", "paid %.0f, the jump called off, sold for %.0f" % [paid, back])


# --- j5: the hold key with kept parts and the Saved builds screen -------------------------

## j5: with the hold key "grave" (and kept_parts on), How to play's fleet wheel names that key, its "When you die" says
## the parts stay, and the key rows made again for the hold key still hold the Saved builds screen's own.
func _j5_hold_key() -> void:
	var path := "res://scripts/control/hold_key.gd"
	var hold: Variant = load(path) if ResourceLoader.exists(path) else null
	if hold != null:
		hold.call("set_word", "grave")
	var words := {}
	for page: String in HelpPanel.PAGES:
		for entry: Array in HelpPanel.page_entries(page):
			words[String(entry[0])] = String(entry[1])
	var wheel := String(words.get("Fleet wheel", ""))
	var die := String(words.get("When you die", ""))
	_expect(wheel.contains("Hold ` to fill the queue.") and die.contains("Your parts stay yours"), "j5", "the wheel's words '%s'; at a death '%s'" % [wheel, die])
	var builds := KeyMap.rows("builds").size()
	var open := KeyMap.effective_keys("builds", "open") if builds > 0 else []
	_expect(builds > 0 and open == ["B"], "j5", "%d rows of the Saved builds screen, 'open' on %s" % [builds, str(open)])
	_reached("j5", "%d rows, open on %s; the wheel ends '%s'" % [builds, str(open), wheel.right(48)])
	if hold != null:
		hold.call("set_word", "off")


# --- j6: kept parts with the hangar's pinned plan -----------------------------------------

## The pinned plan's line for part `pid` of a saved build of hull `hull` (that one part, in slot `sid`), as the human
## stands with the fitted parts of their chosen ship; "" with no pinned plan in the game.
func _plan_line(hull: String, sid: String, pid: String) -> String:
	var path := "res://scripts/data/builds_plan.gd"
	var plan: GDScript = load(path) as GDScript if ResourceLoader.exists(path) else null
	if plan == null or not plan.get_script_method_list().any(func(m: Dictionary) -> bool: return m["name"] == "plan_lines"):
		return ""
	var h := world.human
	var said: PackedStringArray = plan.call("plan_lines", h, world.teams[h.team], {"hull": hull, "parts": {sid: pid}, "order": [pid]}, [h.hull_id, h.modules])
	for line: String in said:
		if line.begins_with(String(Parts.ROWS[pid]["label"]) + ":"):
			return line.substr(line.find(": ") + 2)
	return "no line"


## j6: with another engine part fitted the plan says "Take off"; with both utility slots full it says the count's words;
## for another ship of the size it judges with the kept part that would come with it.
func _j6_plan() -> void:
	_fresh("fighter")
	var said := _cmd("toggle_module", [VECTOR])
	var other := _plan_line("fighter", "engine", "interceptor_drive")
	_expect(said == "" and other == "Locked: Only one engine part fits. Take off your Vector drive first.", "j6", "another engine fitted: '%s' ('%s')" % [other, said])
	_fresh("fighter")
	said = _cmd("toggle_module", ["sensor_mast"]) + _cmd("toggle_module", ["repair_drone_bay"])
	var full := _plan_line("fighter", "util1", "command_array")
	_expect(said == "" and full == "Locked: ship already has %d parts" % Modules.MAX_PER_SHIP, "j6", "both utility slots full: '%s' ('%s')" % [full, said])
	_fresh("fighter")
	said = _cmd("toggle_module", ["interceptor_drive"])
	var scout := _plan_line("scout", "engine", VECTOR)
	_expect(said == "" and scout == "Locked: Only one engine part fits. Take off your Interceptor drive first.", "j6", "a Scout would come with the Interceptor drive: '%s' ('%s')" % [scout, said])
	var own := _plan_line("scout", "engine", "interceptor_drive")
	_expect(own == "Owned", "j6", "the part that comes with the Scout reads '%s'" % own)
	_reached("j6", "%s | %s | %s | %s" % [other, full, scout, own])


# --- j7: kept parts with the computers' wingmen -------------------------------------------

## Take the switches `keys` from a recording whose header is `head`, after each was set to its word of `before` by hand;
## answers their words, in the order of `keys`, as they stand then.
func _replayed_keys(keys: Array, head: String, before: Array) -> String:
	var f := FileAccess.open(RECORDING, FileAccess.WRITE)
	f.store_line(head)
	f.close()
	for i in keys.size():
		Game.variants[keys[i]] = before[i]
	Game.options["replay"] = RECORDING
	Game.call("_apply_recorded_model")
	return " ".join(PackedStringArray(keys.map(func(k: String) -> String: return str(Game.variants.get(k)))))


## j7: a replay plays kept_parts and the computers' wingmen switches as the recording was made.
func _j7_recording() -> void:
	if not _own_folder():
		_expect(false, "j7", "the user data folder is not the test's own; nothing was written")
		return
	var options: Dictionary = Game.options.duplicate()
	var variants: Dictionary = Game.variants.duplicate()
	Game.options.erase("variant")
	var keys := ["kept_parts", "wing_cpu", "wing_cpu_f"]
	var none := _replayed_keys(keys, "log variants={}", ["on", "on", "40"])
	var all := _replayed_keys(keys, "log variants={\"kept_parts\":\"on\",\"wing_cpu\":\"on\",\"wing_cpu_f\":\"40\"}", ["off", "off", "table"])
	Game.options = options
	Game.variants = variants
	_expect(none == "off off off", "j7", "a recording that names none plays '%s', wanted 'off off off'" % none)
	_expect(all == "on on 40", "j7", "a recording that names all three plays '%s', wanted 'on on 40'" % all)
	_reached("j7", "names none: %s; names all: %s" % [none, all])


# --- j8: kept parts with the fight and display switches ----------------------------------

## j8: a replay plays kept_parts, hold_quiet and ion_share as the recording was made.
func _j8_recording() -> void:
	if not _own_folder():
		_expect(false, "j8", "the user data folder is not the test's own; nothing was written")
		return
	var options: Dictionary = Game.options.duplicate()
	var variants: Dictionary = Game.variants.duplicate()
	Game.options.erase("variant")
	var keys := ["kept_parts", "hold_quiet", "ion_share"]
	var none := _replayed_keys(keys, "log variants={}", ["on", "on", "on"])
	var all := _replayed_keys(keys, "log variants={\"kept_parts\":\"on\",\"hold_quiet\":\"on\",\"ion_share\":\"on\"}", ["off", "off", "off"])
	Game.options = options
	Game.variants = variants
	_expect(none == "off off off", "j8", "a recording that names none plays '%s', wanted 'off off off'" % none)
	_expect(all == "on on on", "j8", "a recording that names all three plays '%s', wanted 'on on on'" % all)
	_reached("j8", "names none: %s; names all: %s" % [none, all])
