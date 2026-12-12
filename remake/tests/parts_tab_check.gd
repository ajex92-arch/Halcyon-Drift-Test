extends Node
## WHAT THIS IS: the check of the hangar's Parts tab (stage D of the parts rework): seven of its
## eight cards are dimmed with the note "Being redesigned" and cannot be clicked, the PD Module
## card is the one that can be bought (on corvettes and larger), a part already fitted still reads
## fitted, the tab button reads "Parts", and the slot lines show the utility slots. The seven ids
## are typed in this file as the check's answer. The PD Module's answers are compared with the
## old module list (Modules), never with Parts.
##
## HOW IT WORKS: groups (h) to (k) and (n) call the pure functions HangarParts.row_state and
## HangarParts.slot_lines with no hangar. Groups (l) and (m) need the real hangar of the human's
## HUD (the row passes --force-hud): they open the Parts tab and read its cards and tab buttons.
## It compares state, dim, price and reason, never a whole footer, except the note of a dimmed
## card, which it compares with Parts.RETURNING_NOTE. Groups: (h) the seven returning rows, 70;
## (i) the PD Module row per hull, 10; (j) a fitted dimmed part, 4; (k) the other states, 4;
## (l) the built tab, 9 + 7 = 16; (m) the four tab buttons, 4; (n) the slot lines per hull, 10.
## EXPECTED_CHECKS is 118; a different count is itself a failure.
##
## HOW TO RUN IT ("godot" is the Godot console program, started from the folder that holds remake/):
##   godot --headless --path remake --fixed-fps 60 -- --auto --role=pilot --bot=input --force-hud --unlock-all --test=parts_tab_check
##
## HOW TO READ THE OUTPUT: a "parts_tab_check: FAIL <what>" line for each difference, then
## "parts_tab_check: N checks, K failures" (and, only when K is 0, "parts_tab_check: 0 failures").
##
## WHO USES IT: main.gd loads it for --test=parts_tab_check; a check list may run it. It changes
## the human pilot's hull for the tab, so it is only for this check.

## How many checks one run must make (counted from this file: 70 + 10 + 4 + 4 + 16 + 4 + 10).
const EXPECTED_CHECKS := 118
## The seven parts that are not for sale, typed here as the check's answer.
const SEVEN := ["plating", "engines", "weapons", "shield_booster", "capacitor", "boost_cell", "sensor_suite"]
## The credits of the rows that must not be short.
const PURSE := 100000.0

## The running match (set by setup()).
var world: World
## How many checks were made.
var checks := 0
## How many went wrong.
var failures := 0


## main.gd calls this once, right after the World is built. Run every group and quit.
func setup(w: World) -> void:
	world = w
	_group_returning()
	_group_pd()
	_group_fitted()
	_group_states()
	_group_slot_lines()
	_group_hangar()
	if checks != EXPECTED_CHECKS:
		failures += 1
		print("parts_tab_check: FAIL check count %d, expected %d" % [checks, EXPECTED_CHECKS])
	print("parts_tab_check: %d checks, %d failures" % [checks, failures])
	if failures == 0:
		print("parts_tab_check: 0 failures")
	get_tree().quit()


## Count one check and say what went wrong when `ok` is false.
func _expect(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("parts_tab_check: FAIL %s" % what)


## Group (h): 10 hulls x 7 ids = 70 checks. A dimmed row, whatever the hull.
func _group_returning() -> void:
	for hid: String in Ships.ORDER:
		for id: String in SEVEN:
			var r := HangarParts.row_state(hid, [], id, "dock", PURSE, false)
			_expect(r["state"] == "returning" and r["dim"] == true and r["foot"] == Parts.RETURNING_NOTE, "%s on %s: state %s, dim %s, foot '%s'" % [id, hid, r["state"], str(r["dim"]), r["foot"]])


## Group (i): 10 checks. The PD Module row against the old module list.
func _group_pd() -> void:
	for hid: String in Ships.ORDER:
		var r := HangarParts.row_state(hid, [], "pd_module", "dock", PURSE, false)
		var fit := Modules.fit_blocker("pd_module", hid)
		var want := "open" if fit == "" else "blocked"
		_expect(r["state"] == want and r["price"] == Modules.price_for("pd_module", hid) and r["reason"] == fit, "pd_module on %s: state %s (wanted %s), price %.1f, reason '%s' (wanted '%s')" % [hid, r["state"], want, r["price"], r["reason"], fit])


## Group (j): 4 checks. A fitted plating on the fighter and the destroyer: fitted and clickable
## when docked; fitted and dim while flying.
func _group_fitted() -> void:
	for hid: String in ["fighter", "destroyer"]:
		var d := HangarParts.row_state(hid, ["plating"], "plating", "dock", 0.0, false)
		_expect(d["state"] == "fitted" and d["dim"] == false, "docked fitted plating on %s: state %s, dim %s" % [hid, d["state"], str(d["dim"])])
		var f := HangarParts.row_state(hid, ["plating"], "plating", "flying", 0.0, false)
		_expect(f["state"] == "fitted" and f["dim"] == true, "flying fitted plating on %s: state %s, dim %s" % [hid, f["state"], str(f["dim"])])


## Group (k): 4 checks. The other states of the PD Module on the destroyer.
func _group_states() -> void:
	var fitted := HangarParts.row_state("destroyer", ["pd_module"], "pd_module", "dock", 0.0, false)
	_expect(fitted["state"] == "fitted", "a fitted pd_module reads %s" % fitted["state"])
	var full: Array = []
	for id: String in Parts.ORDER:
		if id != "pd_module" and full.size() < Fit.MODULE_SLOTS.size():
			full.append(id)
	var full_row := HangarParts.row_state("destroyer", full, "pd_module", "dock", PURSE, false)
	_expect(full_row["state"] == "blocked", "a full ship's pd_module reads %s" % full_row["state"])
	var short := HangarParts.row_state("destroyer", [], "pd_module", "dock", 1.0, false)
	_expect(short["state"] == "blocked", "a pd_module with 1 credit reads %s" % short["state"])
	var flying := HangarParts.row_state("destroyer", [], "pd_module", "flying", PURSE, false)
	_expect(flying["dim"] == true, "a pd_module while flying has dim %s" % str(flying["dim"]))


## Group (n): 10 checks. The slot lines of every hull: one line per utility slot that its
## data holds, with that slot's kind and size.
func _group_slot_lines() -> void:
	for hid: String in Ships.ORDER:
		var slots: Array = []
		for s: Dictionary in Ships.HULLS[hid]["slots"]:
			if Fit.MODULE_SLOTS.has(String(s["id"])):
				slots.append(s)
		var lines := HangarParts.slot_lines(hid, [])
		var ok := lines.size() == slots.size()
		if ok:
			for i in slots.size():
				var head := "%s slot, size %d: " % [String(slots[i]["kind"]).capitalize(), int(slots[i]["size"])]
				if not String(lines[i]).begins_with(head):
					ok = false
		_expect(ok, "slot lines of %s: %s, wanted %d lines" % [hid, str(lines), slots.size()])


## Groups (l) and (m): 16 + 4 checks on the real hangar (needs --force-hud).
func _group_hangar() -> void:
	var hud := get_tree().root.find_child("Hud", true, false) as Hud
	if hud == null or world.human == null:
		print("parts_tab_check: FAIL no HUD or no human seat (the row needs --role=pilot --force-hud)")
		failures += 1
		return
	var h := world.human
	var hg: Hangar = hud.hangar
	h.hull_id = "destroyer"
	hg._set_tab("Parts")
	var count := 0
	for key: String in hg._cards:
		if key.begins_with("part:"):
			count += 1
	for id: String in Parts.ORDER:
		_expect(hg._cards.has("part:" + id), "the Parts tab has no card part:%s" % id)
	var has_mod := false
	for key: String in hg._cards:
		if key.begins_with("mod:"):
			has_mod = true
	_expect(count == Parts.ORDER.size() and not has_mod, "the Parts tab has %d part: cards, an old mod: key %s" % [count, str(has_mod)])
	for id: String in SEVEN:
		var card := hg._cards["part:" + id] as CardButton
		_expect(card.disabled and card.foot.text.begins_with(Parts.RETURNING_NOTE), "the %s card: disabled %s, foot '%s'" % [id, str(card.disabled), card.foot.text])
	var keys := ["Ships", "Parts", "Gear", "Kits"]
	var shown := ["Ships", "Parts", "Pilot Gear", "Kits"]
	for i in 4:
		var b: Button = hg._tab_buttons[i]
		_expect(String(b.name) == keys[i] and b.text == shown[i], "tab button %d: key %s, text '%s'" % [i, String(b.name), b.text])
