extends Node
## WHAT THIS IS: the check of the build functions (Fit, data/fit.gd), the build records
## (Builds, data/builds.gd) and the new slot and part fields (ships.gd, parts.gd). It
## proves that every stock build and every template is legal, that each template is
## what the computer pilots buy today (the same two modules in the same order), that the
## three functions give the game's own arithmetic (the price sum, the gun list, the stat
## sum), that each of the eleven error codes of Fit.validate can be shown by a build that
## breaks exactly that rule, and that the slot table of every hull has the shape the
## rules say. It also covers the four helpers the ships call (build_from_modules,
## parts_in_order, add_stats, grants_boost) and the options and base_count of apply. It prints a "FAIL" line for each difference, then
## "fit_check: N checks, K failures" (and, only when K is 0, "fit_check: 0 failures").
## The slot-size table (GUN_SIZES) is written by hand from the plan's sizes, and group (n) holds the Lance's frame (CS3 stage A).
##
## HOW IT WORKS: it builds the normal match and freezes it, but it reads and changes no
## match state: it is pure data and pure functions, with no randomness and no timing.
## The mutants and fixtures work on copies (duplicate(true)); no data table is changed.
## EXPECTED_CHECKS is the number of checks the run must make: 20 (per hull: the guns and
## the slot table, 10 hulls x 2) + 9 (part rows) + 30 (stock builds, 10 x 3) + 1
## (template count) + 23 x 6 (templates) + 12 (mutants) + 2 (fixtures) + 33
## (build_from_modules: 23 + 10) + 21 (apply options: 10 + 10 + 1) + 4 (purchase
## order) + 6 (stat sums to the last bit) + 9 (boost) + 8 (stat key order) + 20
## (value, 10 hulls x 2) + 5 (the Lance's frame) = 318. A
## different count is itself a failure, so a check that quietly stops running cannot pass.
##
## HOW TO RUN IT ("godot" is the Godot console program, started from the folder that holds remake/):
##   godot --headless --path remake -- --auto --all-ai --no-pilots --no-jungle --no-admiral-ai --test=fit_check
##
## WHO USES IT: main.gd loads it for --test=fit_check; a check list may run it. It only
## reads the data tables: the match stands still.

## How many checks one run must make (counted from this file: 20 + 9 + 30 + 1 + 23 x 6 + 12 + 2 + 33 + 21 + 4 + 6 + 9 + 8 + 20 + 5).
const EXPECTED_CHECKS := 318
## The eight keys of a normalised mount.
const MOUNT_KEYS := ["w", "type", "off", "arc", "face", "id", "battery", "idle_boost"]

## The size of every gun and ordnance slot of each hull, in the order of the hull's mounts, from the plan's sizes (3.8 and 3.9) for the slots the hulls have: written here, never read from ships.gd, so a changed slot size is a failure. The plan's extra slots (a size-1 auto on each corvette, an empty second size-1 slot on the Ion, an ordnance slot on each capital) are not in the table or in the hulls yet (a later CS3 stage adds them with their mounts). The two capitals keep the size the CS1 rule gave (hull size class plus one is 4) until weapon parts exist.
const GUN_SIZES := {"scout": [1], "fighter": [1], "lance": [2], "bomber": [3, 1], "logistics": [2], "support": [2], "flak": [3, 1, 1], "ion": [3, 1], "destroyer": [4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4], "battlecruiser": [4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4, 4]}

## The running match (set by setup()).
var world: World
## How many checks were made.
var checks := 0
## How many went wrong.
var failures := 0


## main.gd calls this once, right after the World is built. Freeze the match and start the run
## on the next frame.
func setup(w: World) -> void:
	world = w
	world.set_physics_process(false)
	_run.call_deferred()


## Count one check and say what went wrong when `ok` is false.
func _expect(ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("fit_check: FAIL %s" % what)


## Run every group, print the verdict and quit.
func _run() -> void:
	for _i in 5:
		await get_tree().process_frame
	_group_hulls()
	_group_rows()
	_group_stock()
	_group_templates()
	_group_mutants()
	_group_fixtures()
	_group_bfm()
	_group_options()
	_group_order()
	_group_sums()
	_group_boost()
	_group_keys()
	_group_value()
	_group_lance()
	if checks != EXPECTED_CHECKS:
		failures += 1
		print("fit_check: FAIL check count %d, expected %d" % [checks, EXPECTED_CHECKS])
	print("fit_check: %d checks, %d failures" % [checks, failures])
	if failures == 0:
		print("fit_check: 0 failures")
	get_tree().quit()


# --- (a) the slot table of every hull ---------------------------------------------------

## 20 checks: for each hull, its gun and ordnance slots match its mounts, and its slot set
## has the shape of the slot rules.
func _group_hulls() -> void:
	for hull: String in Ships.ORDER:
		var def: Dictionary = Ships.HULLS[hull]
		var mounts: Array = def["mounts"]
		var slots: Array = def["slots"]
		var gun_slots: Array = []
		for s: Dictionary in slots:
			if s["kind"] == "gun" or s["kind"] == "ordnance":
				gun_slots.append(s)
		var same := gun_slots.size() == mounts.size()
		if same:
			for i in mounts.size():
				var gs: Dictionary = gun_slots[i]
				var m: Dictionary = mounts[i]
				same = same and gs["stock"] == m["w"]
		_expect(same, "hull %s guns" % hull)
		var problem := _slots_problem(hull)
		_expect(problem == "", "hull %s slots (%s)" % [hull, problem])


## "" when the slot set of hull `hull` has the shape the slot rules give, else the first
## thing that is wrong.
func _slots_problem(hull: String) -> String:
	var def: Dictionary = Ships.HULLS[hull]
	var slots: Array = def["slots"]
	var mounts: Array = def["mounts"]
	var special := String(def["special"])
	var seen := {}
	for s: Dictionary in slots:
		if s.size() != 5 or not (s.has("id") and s.has("kind") and s.has("size") and s.has("types") and s.has("stock")):
			return "slot keys"
		if seen.has(s["id"]):
			return "id %s twice" % s["id"]
		seen[s["id"]] = true
	if slots.size() != mounts.size() + 5:
		return "slot count %d" % slots.size()
	# The expected gun sizes come from GUN_SIZES (written from the plan), not from the hull's size class.
	for i in mounts.size():
		var s: Dictionary = slots[i]
		var m: Dictionary = mounts[i]
		var ordnance := String(m["w"]) == "torpedo"
		var want_id := String(m.get("id", "m%d" % (i + 1)))
		var want_kind := "ordnance" if ordnance else "gun"
		var sizes: Array = GUN_SIZES.get(hull, [])
		var want_size: int = int(sizes[i]) if i < sizes.size() else -1
		if s["id"] != want_id:
			return "slot %d id %s" % [i, s["id"]]
		if s["kind"] != want_kind:
			return "slot %s kind %s" % [s["id"], s["kind"]]
		if s["size"] != want_size:
			return "slot %s size %s" % [s["id"], str(s["size"])]
		if s["types"] != [m["type"]]:
			return "slot %s types" % s["id"]
		if s["stock"] != m["w"]:
			return "slot %s stock" % s["id"]
	var tail_ids := ["util1", "util2", "engine", "active", "ancient"]
	var tail_kinds := ["utility", "utility", "engine", "active", "ancient"]
	var tail_stock := ["", "", "standard", special, ""]
	for j in 5:
		var s: Dictionary = slots[mounts.size() + j]
		if s["id"] != tail_ids[j] or s["kind"] != tail_kinds[j]:
			return "tail slot %d" % j
		if s["size"] != 1 or s["types"] != []:
			return "tail slot %s size or types" % s["id"]
		if s["stock"] != tail_stock[j]:
			return "tail slot %s stock" % s["id"]
	var acts: Array = def["actives"]
	var want_acts: Array = [] if special == "" else [special]
	if acts != want_acts:
		return "actives"
	if def["tonnage"] != 999:
		return "tonnage"
	return ""


# --- (b) the part rows ------------------------------------------------------------------

## 9 checks: each of the eight rows of Parts.ORDER and the row "standard" has the four new fields.
func _group_rows() -> void:
	var ids: Array = Parts.ORDER.duplicate()
	ids.append("standard")
	for id: String in ids:
		var row: Dictionary = Parts.ROWS.get(id, {})
		_expect(row.has("kind") and row.has("size") and row.has("tonnage") and row.has("max"), "row %s fields" % id)


# --- (c) the stock builds ---------------------------------------------------------------

## 30 checks: each stock build is valid, worth the hull's price and gives the hull's own guns.
func _group_stock() -> void:
	for hull: String in Ships.ORDER:
		var b: Dictionary = Builds.STOCK[hull]
		var errs := _codes(Fit.validate(b))
		_expect(errs.is_empty(), "stock %s valid (%s)" % [hull, str(errs)])
		_expect(Fit.value(b) == float(Ships.HULLS[hull]["price"]), "stock %s value" % hull)
		var applied: Dictionary = Fit.apply(b)
		_expect(_mounts_equal(applied["mounts"], _norm_mounts(hull)), "stock %s apply" % hull)


# --- (d) the templates ------------------------------------------------------------------

## 139 checks: the count, then six checks for each of the 23 (temperament, hull) pairs.
func _group_templates() -> void:
	_expect(Builds.TEMPLATES.size() == 23, "template count %d" % Builds.TEMPLATES.size())
	for pair: Array in _pairs():
		var temp: String = pair[0]
		var hull: String = pair[1]
		var tag := "template %s %s" % [temp, hull]
		var t := _find_template(hull, temp)
		var mp: Array = Ships.MOD_PREF[hull]
		var want_parts := {}
		for i in mp.size():
			want_parts["util%d" % (i + 1)] = mp[i]
		var want_value := float(Ships.HULLS[hull]["price"])
		var want_mounts := _norm_mounts(hull)
		var want_stats := {}
		for m: String in mp:
			want_value += Modules.price_for(m, hull)
			var md: Dictionary = Modules.MODULES[m]
			if md.has("adds_mount"):
				want_mounts.append(_auto_mount(hull, String(md["adds_mount"])))
			var st: Dictionary = md["stats"]
			for k in st.keys():
				want_stats[k] = float(want_stats.get(k, 0.0)) + float(st[k])
		var found := not t.is_empty()
		var applied: Dictionary = Fit.apply(t) if found else {"mounts": [], "stats": {}}
		_expect(_count_templates(hull, temp) == 1, "%s pair" % tag)
		_expect(found and Fit.validate(t)["errors"].is_empty(), "%s valid" % tag)
		_expect(found and t["parts"] == want_parts and t["order"] == mp, "%s modules" % tag)
		_expect(found and Fit.value(t) == want_value, "%s value" % tag)
		_expect(found and _mounts_equal(applied["mounts"], want_mounts), "%s apply mounts" % tag)
		_expect(found and applied["stats"] == want_stats, "%s apply stats" % tag)


## Every (temperament, hull) pair the templates must cover: the hull wish lists, then
## the two late first picks.
func _pairs() -> Array:
	var out: Array = []
	for temp in Ships.HULL_PREF:
		var hulls: Array = Ships.HULL_PREF[temp]
		for h in hulls:
			out.append([String(temp), String(h)])
	for temp in Ships.WISH_LATE_FIRST:
		out.append([String(temp), String(Ships.WISH_LATE_FIRST[temp])])
	return out


## How many templates have hull `hull` and the one tag `tag`.
func _count_templates(hull: String, tag: String) -> int:
	var n := 0
	for t: Dictionary in Builds.TEMPLATES:
		var tags: Array = t["tags"]
		if t["hull"] == hull and tags == [tag]:
			n += 1
	return n


## The first template with hull `hull` and the one tag `tag`, or {} when there is none.
func _find_template(hull: String, tag: String) -> Dictionary:
	for t: Dictionary in Builds.TEMPLATES:
		var tags: Array = t["tags"]
		if t["hull"] == hull and tags == [tag]:
			return t
	return {}


# --- (e) one mutant per error code ------------------------------------------------------

## 12 checks: a build that breaks exactly one rule shows that rule's error code (the eleven codes, plus the active rule for a hull with an ability).
func _group_mutants() -> void:
	# M1 unknown_hull: a hull that does not exist.
	var m1 := _stock_copy("lance")
	m1["hull"] = "nope"
	_mutant("unknown_hull", m1, {})
	# M2 slot_missing: a slot the lance does not have.
	var m2 := _stock_copy("lance")
	m2["parts"] = {"util9": "plating"}
	_mutant("slot_missing", m2, {})
	# M3 unknown_part: an id that is in no table.
	var m3 := _stock_copy("lance")
	m3["parts"] = {"util1": "nothing_here"}
	_mutant("unknown_part", m3, {})
	# M4 wrong_kind: the engine part in a utility slot.
	var m4 := _stock_copy("lance")
	m4["parts"] = {"util1": "standard"}
	_mutant("wrong_kind", m4, {})
	# M5 too_big: plating made size 2 for a size 1 slot.
	var m5 := _stock_copy("lance")
	m5["parts"] = {"util1": "plating"}
	var rows5 := Parts.ROWS.duplicate(true)
	rows5["plating"]["size"] = 2
	_mutant("too_big", m5, {"parts": rows5})
	# M6 mount_type: a turret-only gun part in the scout's fixed gun slot.
	var m6 := _stock_copy("scout")
	m6["parts"] = {"m1": "gun_probe"}
	var rows6 := Parts.ROWS.duplicate(true)
	rows6["gun_probe"] = {"label": "probe", "price": 0.0, "blurb": "", "stats": {}, "kind": "gun", "size": 1, "tonnage": 0, "max": 0, "mount_types": ["turret"]}
	_mutant("mount_type", m6, {"parts": rows6})
	# M7 too_small_hull: the PD module on the scout.
	var m7 := _stock_copy("scout")
	m7["parts"] = {"util1": "pd_module"}
	_mutant("too_small_hull", m7, {})
	# M8 tonnage_over: a hull that allows 0 and a plating that weighs 1.
	var m8 := _stock_copy("lance")
	m8["parts"] = {"util1": "plating"}
	var rows8 := Parts.ROWS.duplicate(true)
	rows8["plating"]["tonnage"] = 1
	_mutant("tonnage_over", m8, {"hull_tonnage": 0, "parts": rows8})
	# M9 empty_core_or_active: the engine slot emptied.
	var m9 := _stock_copy("lance")
	m9["parts"] = {"engine": ""}
	_mutant("empty_core_or_active", m9, {})
	# M10 unique_twice: plating made unique and fitted twice.
	var m10 := _stock_copy("lance")
	m10["parts"] = {"util1": "plating", "util2": "plating"}
	var rows10 := Parts.ROWS.duplicate(true)
	rows10["plating"]["unique"] = true
	_mutant("unique_twice", m10, {"parts": rows10})
	# M11 over_max: plating limited to one and fitted twice.
	var m11 := _stock_copy("lance")
	m11["parts"] = {"util1": "plating", "util2": "plating"}
	var rows11 := Parts.ROWS.duplicate(true)
	rows11["plating"]["max"] = 1
	_mutant("over_max", m11, {"parts": rows11})
	# M12 empty_core_or_active: the fighter's active slot emptied (a hull with an ability must fill it).
	var m12 := _stock_copy("fighter")
	m12["parts"] = {"active": ""}
	_mutant("empty_core_or_active", m12, {})


## One mutant: the validate of `build` (with `ctx`) must list the error code `code`.
func _mutant(code: String, build: Dictionary, ctx: Dictionary) -> void:
	var errs := _codes(Fit.validate(build, ctx))
	_expect(errs.has(code), "mutant %s (errors: %s)" % [code, str(errs)])


# --- (f) two fixtures -------------------------------------------------------------------

## 2 checks: the PD module bolts one automatic gun on; a shared stat key is a sum.
func _group_fixtures() -> void:
	# F-a: the PD module on the logistics corvette.
	var fa := _stock_copy("logistics")
	fa["parts"] = {"util1": "pd_module"}
	var want_mounts := _norm_mounts("logistics")
	want_mounts.append(_auto_mount("logistics", "pd_gun"))
	var applied_a: Dictionary = Fit.apply(fa)
	_expect(_mounts_equal(applied_a["mounts"], want_mounts), "fixture pd apply")
	# F-b: plating and engines both change accel_pct: -0.08 and +0.08 add up to 0.
	var fb := _stock_copy("lance")
	fb["parts"] = {"util1": "plating", "util2": "engines"}
	fb["order"] = ["plating", "engines"]
	var applied_b: Dictionary = Fit.apply(fb)
	var stats_b: Dictionary = applied_b["stats"]
	var ok_b := _codes(Fit.validate(fb)).is_empty()
	ok_b = ok_b and stats_b.get("accel_pct", 1.0) == 0.0
	ok_b = ok_b and stats_b.get("hull_pct", 1.0) == 0.25
	ok_b = ok_b and stats_b.get("speed_pct", 1.0) == 0.10
	_expect(ok_b, "fixture shared stat (%s)" % str(stats_b))


# --- (n) the Lance's frame (CS3 stage A) -------------------------------------------------

## 5 checks: the Lance's gun slot is the size-2 fixed slot "m1" with the stock beam, its active
## slot is empty (the Lance has no ability), its mount row carries no id, and a size-2 gun part fits the gun slot
## while a size-3 one is too big.
func _group_lance() -> void:
	var def: Dictionary = Ships.HULLS["lance"]
	var gun := _slot_of("lance", "m1")
	_expect(String(gun.get("kind", "")) == "gun" and int(gun.get("size", 0)) == 2 and gun.get("types", []) == ["fixed"] and String(gun.get("stock", "")) == "lance_beam", "lance gun slot (%s)" % str(gun))
	var act := _slot_of("lance", "active")
	_expect(not act.is_empty() and String(act.get("stock", "x")) == "" and def["actives"] == [] and String(def["special"]) == "", "lance has no ability")
	var first: Dictionary = (def["mounts"] as Array)[0]
	_expect(not first.has("id"), "lance mount has no id")
	var rows: Dictionary = Parts.ROWS.duplicate(true)
	rows["bolt_probe"] = {"label": "probe", "price": 0.0, "blurb": "", "stats": {}, "kind": "gun", "size": 2, "tonnage": 0, "max": 0}
	rows["big_probe"] = {"label": "probe", "price": 0.0, "blurb": "", "stats": {}, "kind": "gun", "size": 3, "tonnage": 0, "max": 0}
	var small := _stock_copy("lance")
	small["parts"] = {"m1": "bolt_probe"}
	_expect(Fit.validate(small, {"parts": rows})["errors"].is_empty(), "lance takes a size 2 gun part (%s)" % str(_codes(Fit.validate(small, {"parts": rows}))))
	var big := _stock_copy("lance")
	big["parts"] = {"m1": "big_probe"}
	_expect(_codes(Fit.validate(big, {"parts": rows})).has("too_big"), "lance refuses a size 3 gun part")


## The slot of hull `hull` with the id `id` ({} when the hull has no such slot).
func _slot_of(hull: String, id: String) -> Dictionary:
	for s: Dictionary in Ships.HULLS[hull]["slots"]:
		if String(s["id"]) == id:
			return s
	return {}


# --- (g) build_from_modules -------------------------------------------------------------

## 33 checks: the module list of each of the 23 templates gives back that template's parts
## and order, and the build is legal (23); an empty module list gives an empty build for
## each of the 10 hulls (10).
func _group_bfm() -> void:
	for pair: Array in _pairs():
		var temp: String = pair[0]
		var hull: String = pair[1]
		var t := _find_template(hull, temp)
		var found := not t.is_empty()
		var b := {}
		var same := false
		if found:
			b = Fit.build_from_modules(hull, t["order"])
			same = b["parts"] == t["parts"] and b["order"] == t["order"]
		_expect(found and same and Fit.validate(b)["errors"].is_empty(), "bfm %s %s" % [temp, hull])
	for hull: String in Ships.ORDER:
		var e := Fit.build_from_modules(hull, [])
		_expect(e["parts"] == {} and e["order"] == [], "bfm none %s" % hull)


# --- (h) the options and the base count of apply ----------------------------------------

## 21 checks: base_count is the hull's own gun count (10 hulls); the option that skips the
## tail gun drops it from the Bomber and changes no other hull (10 hulls); a part's gun is
## never skipped (1).
func _group_options() -> void:
	var skip_tail := {"skip_w": ["tail_gun"]}
	for hull: String in Ships.ORDER:
		var own: Array = Ships.HULLS[hull]["mounts"]
		var applied: Dictionary = Fit.apply(Builds.STOCK[hull])
		_expect(int(applied["base_count"]) == own.size(), "base_count %s" % hull)
	for hull: String in Ships.ORDER:
		var plain: Dictionary = Fit.apply(Builds.STOCK[hull])
		var skipped: Dictionary = Fit.apply(Builds.STOCK[hull], skip_tail)
		var ok := false
		if hull == "bomber":
			var want: Array = []
			for m: Dictionary in _norm_mounts(hull):
				if String(m["w"]) != "tail_gun":
					want.append(m)
			ok = _mounts_equal(skipped["mounts"], want) and int(skipped["base_count"]) == want.size()
		else:
			ok = _mounts_equal(skipped["mounts"], plain["mounts"]) and int(skipped["base_count"]) == int(plain["base_count"])
		_expect(ok, "skip option %s" % hull)
	var lg := _stock_copy("logistics")
	lg["parts"] = {"util1": "pd_module"}
	var kept: Dictionary = Fit.apply(lg, skip_tail)
	var kept_mounts: Array = kept["mounts"]
	_expect(int(kept["base_count"]) == 1 and kept_mounts.size() == 2, "skip keeps module gun")


# --- (i) the purchase order -------------------------------------------------------------

## 4 checks: parts_in_order gives nothing for a stock build, follows the build's order list,
## and follows the slot order when the list is empty.
func _group_order() -> void:
	_expect(Fit.parts_in_order(_stock_copy("lance")) == [], "order stock")
	var b := _stock_copy("lance")
	b["parts"] = {"util1": "plating", "util2": "engines"}
	b["order"] = ["plating", "engines"]
	_expect(Fit.parts_in_order(b) == ["plating", "engines"], "order forward")
	b["order"] = ["engines", "plating"]
	_expect(Fit.parts_in_order(b) == ["engines", "plating"], "order reversed")
	b["order"] = []
	_expect(Fit.parts_in_order(b) == ["plating", "engines"], "order slots")


# --- (j) the stat sums, to the last bit -------------------------------------------------

## 6 checks: add_stats gives exactly the sums of the old module loop, key for key (three
## gear and order cases), and the fixtures are chosen so that a pre-summed total or a
## different order would show (two checks), and the key lists are the same (one).
func _group_sums() -> void:
	var g1 := {"accel_pct": 0.01}
	var g2 := {"accel_pct": 0.1}
	var pe := ["plating", "engines"]
	var ep := ["engines", "plating"]
	var o1 := _old_stats(g1, pe)
	var o2 := _old_stats(g2, ep)
	var o3 := _old_stats(g2, pe)
	_expect(_same_stat_blocks(_new_stats(g1, pe), o1), "stats gear 0.01 plating engines")
	_expect(_same_stat_blocks(_new_stats(g2, ep), o2), "stats gear 0.1 engines plating")
	_expect(_same_stat_blocks(_new_stats(g2, pe), o3), "stats gear 0.1 plating engines")
	# A pre-summed total would give exactly 0.01 here, the one-at-a-time sum does not.
	_expect(o1.v["accel_pct"] != 0.01, "fixture 1 sensitive")
	# The two orders of the same sum differ in the last bit.
	_expect(o2.v["accel_pct"] != o3.v["accel_pct"], "fixture 2 order sensitive")
	_expect(_new_stats({}, pe).v.keys() == _old_stats({}, pe).v.keys(), "stats keys")


## The old module loop of ShipStats.recompute(), written out without Fit: a block that
## holds `gear`, then the stats of each module in `mods` added one at a time in that order.
func _old_stats(gear: Dictionary, mods: Array) -> StatBlock:
	var sb := StatBlock.new()
	sb.clear()
	sb.add_dict(gear)
	for mid: String in mods:
		sb.add_dict(Modules.MODULES[mid]["stats"])
	return sb


## The same sum through Fit.add_stats: a lance build with plating in util1 and engines in
## util2, bought in the order `order`, on top of `gear`.
func _new_stats(gear: Dictionary, order: Array) -> StatBlock:
	var b := _stock_copy("lance")
	b["parts"] = {"util1": "plating", "util2": "engines"}
	b["order"] = order
	var sb := StatBlock.new()
	sb.add_dict(gear)
	Fit.add_stats(sb, b)
	return sb


## True when two stat blocks have the same keys in the same order and equal totals.
func _same_stat_blocks(a: StatBlock, b: StatBlock) -> bool:
	if a.v.keys() != b.v.keys():
		return false
	for k in a.v.keys():
		if a.v[k] != b.v[k]:
			return false
	return true


# --- (k) the boost flag -----------------------------------------------------------------

## 9 checks: of the eight parts only the Boost Cell grants the boost, and a stock build does not.
func _group_boost() -> void:
	for id: String in Parts.ORDER:
		var b := _stock_copy("lance")
		b["parts"] = {"util1": id}
		_expect(Fit.grants_boost(b) == (id == "boost_cell"), "boost %s" % id)
	_expect(not Fit.grants_boost(_stock_copy("lance")), "boost none")


# --- (l) the stat key order -------------------------------------------------------------

## 8 checks: each part's stats list the same keys in the same order as the old module table.
func _group_keys() -> void:
	for id: String in Parts.ORDER:
		var a: Array = Parts.ROWS[id]["stats"].keys()
		var b: Array = Modules.MODULES[id]["stats"].keys()
		_expect(a == b, "stat keys %s" % id)


# --- (m) the value of a module list -----------------------------------------------------

## 20 checks: for each hull, the value of the build of its preferred module list is the
## hull's price plus the module prices added in that order, and the same for the reversed list.
func _group_value() -> void:
	for hull: String in Ships.ORDER:
		var pair: Array = Ships.MOD_PREF[hull]
		var rev: Array = pair.duplicate()
		rev.reverse()
		for variant in 2:
			var mods: Array = pair if variant == 0 else rev
			var want := float(Ships.HULLS[hull]["price"])
			for m: String in mods:
				want += Modules.price_for(m, hull)
			var tag := "pair" if variant == 0 else "reversed"
			_expect(Fit.value(Fit.build_from_modules(hull, mods)) == want, "value %s %s" % [hull, tag])


# --- helpers ----------------------------------------------------------------------------

## A copy of the stock build of hull `hull` that a mutant may change.
func _stock_copy(hull: String) -> Dictionary:
	var b: Dictionary = Builds.STOCK[hull]
	return b.duplicate(true)


## The error codes of a validate answer, in order.
func _codes(result: Dictionary) -> Array:
	var out: Array = []
	for e: Dictionary in result["errors"]:
		out.append(e["code"])
	return out


## The mounts of hull `hull` with all eight keys, as Ship.setup() would build them.
func _norm_mounts(hull: String) -> Array:
	var def: Dictionary = Ships.HULLS[hull]
	var out: Array = []
	var own: Array = def["mounts"]
	for m: Dictionary in own:
		out.append({
			"w": m["w"],
			"type": m["type"],
			"off": m["off"],
			"arc": float(m["arc"]),
			"face": float(m.get("face", 0.0)),
			"id": String(m.get("id", "")),
			"battery": bool(m.get("battery", false)),
			"idle_boost": bool(def.get("side_battery", false)) and m["type"] == "turret",
		})
	return out


## The automatic gun a part with adds_mount bolts on hull `hull`, as Ship.setup() places it.
func _auto_mount(hull: String, weapon: String) -> Dictionary:
	var radius := float(Ships.HULLS[hull]["radius"])
	return {"w": weapon, "type": "auto", "off": Vector2(-radius * 0.4, 0), "arc": 180.0, "face": 0.0, "id": "", "battery": false, "idle_boost": false}


## True when two mount lists are the same item by item, all eight keys.
func _mounts_equal(a: Array, b: Array) -> bool:
	if a.size() != b.size():
		return false
	for i in a.size():
		var x: Dictionary = a[i]
		var y: Dictionary = b[i]
		if x.size() != MOUNT_KEYS.size() or y.size() != MOUNT_KEYS.size():
			return false
		for k: String in MOUNT_KEYS:
			if not x.has(k) or not y.has(k) or x[k] != y[k]:
				return false
	return true
