extends Node
## WHAT THIS IS: the check of the saved-builds file layer (BuildsFile, stage CS8): save a build,
## load it, the version tag, the checks of every load against today's parts table and prices, and
## that nothing is written when it must not be.
##
## HOW IT WORKS: cases b1 to b53 and the guard g1 run on the built match with the world frozen.
## Each case writes its own files under user://builds_file_check/ at its start (it deletes
## nothing) and passes the path to every call, so the file at BuildsFile.PATH is never opened.
## BuildsFile.io_fail makes a named disk call fail or a write stop half way where Windows cannot be made to, and
## BuildsFile.io_hook lets a case write a file between two calls, as another program would.
## Each prints "builds_file_check: REACHED <case> <n>" (the asks it made). "No write" means
## BuildsFile.io_log gained no "w" row during the call. Before any file call the user data folder
## is printed; unless it is the test's own (an override.cfg beside project.godot that names
## hd_cs8file_test, and no AppData/Roaming), the run fails and quits.
##
## HOW TO RUN IT ("godot" is the Godot console program, started from the folder that holds remake/):
##   godot --headless --path remake --fixed-fps 60 -- --auto --role=pilot --test=builds_file_check
##
## HOW TO READ THE OUTPUT: a "builds_file_check: FAIL <case> <what>" line for each difference, then
## "builds_file_check: N checks, K failures" (and, only when K is 0, "builds_file_check: 0 failures").
##
## WHO USES IT: main.gd loads it for --test=builds_file_check; a check list may run it. It changes
## the switches saved_builds, parts_wave and gun_parts, so it is only for this check.

## The folder of the test's own files.
const DIR := "user://builds_file_check/"
## A file with no build.
const EMPTY := {"v": 1, "builds": []}
## What a save answers while the switch is off.
const OFF_ERR := "Saved builds are off"
## How many checks a run makes.
const EXPECTED_CHECKS := 204

## The running match, its checks and the ones that failed.
var world: World
var checks := 0   # asks made
var failures := 0   # asks that failed


## main.gd calls this once, right after the World is built.
func setup(w: World) -> void:
	world = w
	world.set_physics_process(false)
	_run.call_deferred()


## Ask whose user data folder this is, run every case and print the verdict.
func _run() -> void:
	# First of all: whose user data folder is this? No file call happens before the answer.
	var dir := OS.get_user_data_dir()
	print("builds_file_check: user data folder %s" % dir)
	if not dir.contains("hd_cs8file_test") or dir.contains("AppData/Roaming"):
		print("builds_file_check: FAIL guard the user data folder is not the test's own: %s" % dir)
		get_tree().quit()
		return
	for _i in 5:
		await get_tree().process_frame
	DirAccess.make_dir_recursive_absolute(DIR)
	print("builds_file_check: launched with saved_builds=%s" % Game.variant("saved_builds"))
	for tag: String in ["b1", "b2", "b3", "b4", "b5", "b6", "b7", "b8", "b9", "b10", "b11", "b12", "b13", "b14", "b15", "b16", "b17", "b18", "b19", "b20", "b21", "b22", "b23", "b24", "b25", "b26", "b27", "b28", "b29", "b30", "b31", "b32", "b33", "b34", "b35", "b36", "b37", "b38", "b39", "b40", "b41", "b42", "b43", "b44", "b45", "b46", "b47", "b48", "b49", "b50", "b51", "b52", "b53", "g1"]:
		_switch(true, true)
		var before := checks
		call("_case_" + tag)
		print("builds_file_check: REACHED %s %d" % [tag, checks - before])
	_switch(false, false)
	if checks != EXPECTED_CHECKS:
		failures += 1
		print("builds_file_check: FAIL check count %d, expected %d" % [checks, EXPECTED_CHECKS])
	print("builds_file_check: %d checks, %d failures" % [checks, failures])
	if failures == 0:
		print("builds_file_check: 0 failures")
	get_tree().quit()


## Count one check of case `tag` and say what went wrong when `ok` is false.
func _expect(tag: String, ok: bool, what: String) -> void:
	checks += 1
	if not ok:
		failures += 1
		print("builds_file_check: FAIL %s %s" % [tag, what])


## Set the switches saved_builds and parts_wave.
func _switch(saved: bool, wave: bool) -> void:
	Game.variants["saved_builds"] = "on" if saved else "off"
	Game.variants["parts_wave"] = "on" if wave else "off"


## The path of the test's file `name`.
func _path(name: String) -> String:
	return DIR + name + ".json"


## The test's own write of a file (never through BuildsFile).
func _put(path: String, text: String) -> void:
	var f := FileAccess.open(path, FileAccess.WRITE)
	f.store_string(text)
	f.close()


## The bytes of a file, the test's own read.
func _bytes(path: String) -> PackedByteArray:
	return FileAccess.get_file_as_bytes(path)


## The file as parsed, {} when it is not a dictionary.
func _parsed(path: String) -> Dictionary:
	var v: Variant = JSON.parse_string(FileAccess.get_file_as_string(path))
	return v if v is Dictionary else {}


## The "w" rows io_log gained since row `from`.
func _writes(from: int) -> int:
	var n := 0
	for i in range(from, BuildsFile.io_log.size()):
		if BuildsFile.io_log[i][0] == "w":
			n += 1
	return n


## A build as data/builds.gd holds it.
func _build(hull: String, parts: Dictionary) -> Dictionary:
	return {"v": 1, "hull": hull, "parts": parts, "order": parts.values(), "name": "", "role": "ship", "tags": []}


## A hand-written entry with full price and stats: today's values, made-up ones for a part or hull that is gone.
func _hand(name: String, hull: String, parts: Dictionary) -> Dictionary:
	var prices := {}
	var stats := {}
	for pid: String in parts.values():
		if Parts.ROWS.has(pid) and Ships.HULLS.has(hull):
			prices[pid] = Parts.price_for(pid, hull)
			stats[pid] = (Parts.ROWS[pid]["stats"] as Dictionary).duplicate()
		else:
			prices[pid] = 100.0
			stats[pid] = {}
	var hull_price := float(Ships.HULLS[hull]["price"]) if Ships.HULLS.has(hull) else 100.0
	return {"name": name, "hull": hull, "parts": parts, "order": parts.values(), "price": {"hull": hull_price, "parts": prices}, "stats": stats}


## The text of a version 1 file that holds `entries`.
func _file_of(entries: Array) -> String:
	return JSON.stringify({"v": 1, "builds": entries})


## The note codes of a loaded build.
func _codes(entry: Dictionary) -> Array:
	var out: Array = []
	for n: Dictionary in entry["notes"]:
		out.append(n["code"])
	return out


## The notes of one code on a loaded build.
func _noted(entry: Dictionary, code: String) -> Array:
	var out: Array = []
	for n: Dictionary in entry["notes"]:
		if n["code"] == code:
			out.append(n)
	return out


## b1: save a Fighter with two parts and load it: the same build, no note, buildable, the same value.
func _case_b1() -> void:
	var p := _path("b1")
	_put(p, JSON.stringify(EMPTY))
	var build := _build("fighter", {"engine": "interceptor_drive", "util1": "sensor_mast"})
	var res := BuildsFile.save_build("Brawler", build, false, p)
	_expect("b1", res["err"] == "", "save said '%s'" % res["err"])
	var got := BuildsFile.load_file(p)
	_expect("b1", got["builds"].size() == 1, "%d builds loaded, wanted 1" % got["builds"].size())
	if got["builds"].size() != 1:
		return
	var e: Dictionary = got["builds"][0]
	var b: Dictionary = e["build"]
	_expect("b1", e["name"] == "Brawler" and b["hull"] == "fighter" and b["parts"] == build["parts"] and b["order"] == build["order"], "loaded %s %s" % [str(e["name"]), str(b)])
	_expect("b1", e["notes"].is_empty() and e["buildable"], "notes %s, buildable %s" % [str(e["notes"]), str(e["buildable"])])
	_expect("b1", Fit.value(b) == Fit.value(build), "value %.1f, the saved build's %.1f" % [Fit.value(b), Fit.value(build)])


## b2: the text of the file: version 1 and no key beyond the named ones.
func _case_b2() -> void:
	var p := _path("b2")
	_put(p, JSON.stringify(EMPTY))
	var build := _build("fighter", {"engine": "interceptor_drive", "util1": "sensor_mast"})
	BuildsFile.save_build("Brawler", build, false, p)
	BuildsFile.save_last(build, p)
	var top := _parsed(p)
	_expect("b2", top.get("v") == 1.0, "v is %s" % str(top.get("v")))
	_expect("b2", top.get("builds") is Array and top["builds"].size() == 1 and top.get("last") is Dictionary and top["last"].has("fighter"), "the file holds %s" % str(top))
	if not (top.get("builds") is Array and top["builds"].size() == 1 and top.get("last") is Dictionary and top["last"].has("fighter")):
		return
	_expect("b2", _only(top, ["v", "builds", "last"]), "top keys %s" % str(top.keys()))
	for e: Dictionary in [top["builds"][0], top["last"]["fighter"]]:
		_expect("b2", _only(e, ["name", "hull", "parts", "order", "price", "stats"]) and e.size() == 6, "entry keys %s" % str(e.keys()))
		_expect("b2", _only(e["price"], ["hull", "parts"]) and e["price"]["parts"].keys() == ["interceptor_drive", "sensor_mast"] and e["stats"].keys() == ["interceptor_drive", "sensor_mast"], "price %s, stats %s" % [str(e["price"]), str(e["stats"])])


## True when `d` has no key outside `names`.
func _only(d: Dictionary, names: Array) -> bool:
	for k: Variant in d:
		if not names.has(k):
			return false
	return true


## b3: a part that is not in the table: listed, named by part_gone, not buildable, nothing written.
func _case_b3() -> void:
	var p := _path("b3")
	_put(p, _file_of([_hand("Old", "fighter", {"util1": "no_such_part"})]))
	var text := _bytes(p)
	var mark := BuildsFile.io_log.size()
	var got := BuildsFile.load_file(p)
	_expect("b3", got["builds"].size() == 1, "%d builds loaded, wanted 1" % got["builds"].size())
	if got["builds"].size() != 1:
		return
	var e: Dictionary = got["builds"][0]
	var gone := _noted(e, "part_gone")
	_expect("b3", gone.size() == 1 and gone[0]["part"] == "no_such_part", "notes %s" % str(e["notes"]))
	_expect("b3", not e["buildable"], "it is buildable")
	_expect("b3", _writes(mark) == 0 and _bytes(p) == text, "the load wrote")


## b4: a slot the hull does not have, and a part in the wrong slot.
func _case_b4() -> void:
	var p := _path("b4")
	_put(p, _file_of([_hand("A", "bomber_heavy", {"util2": "sensor_mast"}), _hand("B", "fighter", {"engine": "sensor_mast"})]))
	var got := BuildsFile.load_file(p)
	_expect("b4", got["builds"].size() == 2, "%d builds loaded, wanted 2" % got["builds"].size())
	if got["builds"].size() != 2:
		return
	var a: Dictionary = got["builds"][0]
	var b: Dictionary = got["builds"][1]
	_expect("b4", _codes(a) == ["slot_gone"] and not a["buildable"], "heavy bomber util2: %s" % str(a["notes"]))
	_expect("b4", _codes(b) == ["slot_changed"] and not b["buildable"], "sensor mast as engine: %s" % str(b["notes"]))


## b5: saved prices and stats that differ from today's: change notes with old and new, still buildable.
func _case_b5() -> void:
	var p := _path("b5")
	var hand := _hand("Old prices", "fighter", {"engine": "interceptor_drive", "util1": "sensor_mast"})
	hand["price"]["hull"] = 100.0
	hand["price"]["parts"]["interceptor_drive"] = 999.0
	hand["stats"]["sensor_mast"]["vision_add"] = 3200.0
	_put(p, _file_of([hand]))
	var text := _bytes(p)
	var mark := BuildsFile.io_log.size()
	var got := BuildsFile.load_file(p)
	_expect("b5", got["builds"].size() == 1, "%d builds loaded, wanted 1" % got["builds"].size())
	if got["builds"].size() != 1:
		return
	var e: Dictionary = got["builds"][0]
	var prices := _noted(e, "price_changed")
	var stats := _noted(e, "stats_changed")
	_expect("b5", e["notes"].size() == 3 and prices.size() == 2 and stats.size() == 1, "notes %s" % str(e["notes"]))
	if prices.size() != 2 or stats.size() != 1:
		return
	_expect("b5", prices[0]["part"] == "" and prices[0]["old"] == 100.0 and prices[0]["new"] == 150.0, "hull price note %s" % str(prices[0]))
	_expect("b5", prices[1]["part"] == "interceptor_drive" and prices[1]["old"] == 999.0 and prices[1]["new"] == 130.0, "part price note %s" % str(prices[1]))
	_expect("b5", stats[0]["part"] == "sensor_mast" and stats[0]["old"] == {"vision_add": 3200.0} and stats[0]["new"] == {"vision_add": 1600.0}, "stats note %s" % str(stats[0]))
	_expect("b5", e["buildable"], "it is not buildable")
	_expect("b5", _writes(mark) == 0 and _bytes(p) == text, "the load wrote")


## b6: not for sale: a wave part with the wave off, and a returning part with it on.
func _case_b6() -> void:
	var p := _path("b6")
	_put(p, _file_of([_hand("Wave", "fighter", {"engine": "interceptor_drive"})]))
	_switch(true, false)
	var got := BuildsFile.load_file(p)
	_expect("b6", got["builds"].size() == 1, "wave off: %d builds" % got["builds"].size())
	if got["builds"].size() != 1:
		return
	var e: Dictionary = got["builds"][0]
	var sale := _noted(e, "not_for_sale")
	_expect("b6", sale.size() == 1 and sale[0]["part"] == "interceptor_drive" and not e["buildable"], "wave off: %s" % str(e["notes"]))
	_switch(true, true)
	_put(p, _file_of([_hand("Plate", "fighter", {"armour": "plating"})]))
	got = BuildsFile.load_file(p)
	_expect("b6", got["builds"].size() == 1, "wave on: %d builds" % got["builds"].size())
	if got["builds"].size() != 1:
		return
	e = got["builds"][0]
	sale = _noted(e, "not_for_sale")
	_expect("b6", sale.size() == 1 and sale[0]["part"] == "plating" and not e["buildable"], "plating: %s" % str(e["notes"]))


## b7: more parts than a ship holds, one part twice, and a part for a bigger hull.
func _case_b7() -> void:
	var p := _path("b7")
	_put(p, _file_of([
		_hand("Three", "fighter", {"engine": "interceptor_drive", "util1": "sensor_mast", "reactor": "deep_cells"}),
		_hand("Twice", "fighter", {"util1": "sensor_mast", "util2": "sensor_mast"}),
		_hand("Point", "fighter", {"util1": "pd_module"}),
	]))
	var got := BuildsFile.load_file(p)
	_expect("b7", got["builds"].size() == 3, "%d builds loaded, wanted 3" % got["builds"].size())
	if got["builds"].size() != 3:
		return
	var wanted := ["over_cap", "part_twice", "too_small_hull"]
	for i in 3:
		var e: Dictionary = got["builds"][i]
		_expect("b7", _codes(e) == [wanted[i]] and not e["buildable"], "%s: %s" % [e["name"], str(e["notes"])])


## b8: a hull that is not in the hangar's list.
func _case_b8() -> void:
	var p := _path("b8")
	_put(p, _file_of([_hand("Ghost", "no_such_hull", {"util1": "sensor_mast"})]))
	var got := BuildsFile.load_file(p)
	_expect("b8", got["builds"].size() == 1, "%d builds loaded, wanted 1" % got["builds"].size())
	if got["builds"].size() != 1:
		return
	var e: Dictionary = got["builds"][0]
	_expect("b8", _codes(e) == ["hull_gone"] and not e["buildable"], "notes %s" % str(e["notes"]))


## b9: broken entries are not listed and stay in the file through a save.
func _case_b9() -> void:
	var p := _path("b9")
	var wrong_parts := _hand("Text parts", "fighter", {})
	wrong_parts["parts"] = "sensor_mast"
	var no_price := _hand("No price", "fighter", {"util1": "sensor_mast"})
	no_price["price"]["parts"] = {}
	_put(p, _file_of(["junk", wrong_parts, no_price, _hand("Good", "fighter", {"util1": "sensor_mast"})]))
	var broken: Array = _parsed(p)["builds"].slice(0, 3)
	var got := BuildsFile.load_file(p)
	_expect("b9", got["notes"].size() == 3 and got["notes"].all(func(n: Dictionary) -> bool: return n["code"] == "broken"), "file notes %s" % str(got["notes"]))
	_expect("b9", got["builds"].size() == 1 and got["builds"][0]["name"] == "Good", "loaded %s" % str(got["builds"]))
	var res := BuildsFile.save_build("New", _build("fighter", {"shield": "rapid_shield"}), false, p)
	_expect("b9", res["err"] == "", "save said '%s'" % res["err"])
	got = BuildsFile.load_file(p)
	_expect("b9", got["builds"].size() == 2, "after the save %d builds, wanted 2" % got["builds"].size())
	if got["builds"].size() != 2:
		return
	_expect("b9", got["builds"][1]["name"] == "New" and got["builds"][1]["build"]["parts"] == {"shield": "rapid_shield"}, "the new one %s" % str(got["builds"][1]["build"]))
	var raw: Array = _parsed(p)["builds"]
	_expect("b9", raw.size() == 5 and raw.slice(0, 3) == broken, "the file holds %s" % str(raw))


## b10: files that are not version 1 in the right shape: nothing loads, both saves refuse, the file stays.
func _case_b10() -> void:
	var p := _path("b10")
	var good := _hand("Good", "fighter", {"util1": "sensor_mast"})
	var files := [
		["not a dictionary", "[1, 2]", "unreadable"],
		["no v", JSON.stringify({"builds": [good]}), "unreadable"],
		["v 2", JSON.stringify({"v": 2, "builds": [good]}), "newer"],
		["builds not a list", JSON.stringify({"v": 1, "builds": {"a": good}}), "unreadable"],
		["last not a dictionary", JSON.stringify({"v": 1, "builds": [good], "last": []}), "unreadable"],
	]
	var build := _build("fighter", {"util1": "sensor_mast"})
	for f: Array in files:
		_put(p, f[1])
		_put(p + ".new", "stale")
		_put(p + ".bak", "stale")
		var text := _bytes(p)
		var mark := BuildsFile.io_log.size()
		var got := BuildsFile.load_file(p)
		_expect("b10", got["builds"].is_empty() and got["last"].is_empty(), "%s: loaded %s" % [f[0], str(got["builds"])])
		_expect("b10", got["notes"].size() == 1 and got["notes"][0]["code"] == f[2], "%s: notes %s, wanted %s" % [f[0], str(got["notes"]), f[2]])
		var res := BuildsFile.save_build("New", build, false, p)
		var last := BuildsFile.save_last(build, p)
		_expect("b10", res["err"] != "" and last != "", "%s: save_build '%s', save_last '%s'" % [f[0], res["err"], last])
		_expect("b10", _writes(mark) == 0 and _bytes(p) == text, "%s: the file was written" % f[0])


## b11: a missing file is empty, with no note, and stays missing. The path is new each run.
func _case_b11() -> void:
	var p := _path("none_%d_%d" % [OS.get_process_id(), Time.get_ticks_usec()])
	var mark := BuildsFile.io_log.size()
	var got := BuildsFile.load_file(p)
	_expect("b11", got["builds"].is_empty() and got["last"].is_empty() and got["notes"].is_empty(), "loaded %s" % str(got))
	_expect("b11", _writes(mark) == 0 and not FileAccess.file_exists(p), "the load made the file")


## b12: the same hull and name is refused, and with replace takes the old one's place.
func _case_b12() -> void:
	var p := _path("b12")
	_put(p, JSON.stringify(EMPTY))
	var first := _build("fighter", {"engine": "interceptor_drive"})
	var second := _build("fighter", {"engine": "vector_drive"})
	var res := BuildsFile.save_build("Twin", first, false, p)
	_expect("b12", res["err"] == "", "first save said '%s'" % res["err"])
	var text := _bytes(p)
	res = BuildsFile.save_build("Twin", second, false, p)
	_expect("b12", res["err"] == "exists" and res["replaced"] == null and _bytes(p) == text, "second save said '%s'" % res["err"])
	res = BuildsFile.save_build("Twin", second, true, p)
	_expect("b12", res["err"] == "" and res["replaced"] is Dictionary and res["replaced"]["parts"] == first["parts"], "replace said '%s', gave back %s" % [res["err"], str(res["replaced"])])
	var got := BuildsFile.load_file(p)
	_expect("b12", got["builds"].size() == 1 and got["builds"][0]["build"]["parts"] == second["parts"], "a fresh load holds %s" % str(got["builds"]))


## b13: eight builds of a hull, not a ninth; another hull still saves.
func _case_b13() -> void:
	var p := _path("b13")
	_put(p, JSON.stringify(EMPTY))
	var fits := [["engine", "interceptor_drive"], ["engine", "vector_drive"], ["reactor", "deep_cells"], ["reactor", "hot_core"], ["shield", "bulwark_shield"], ["shield", "rapid_shield"], ["armour", "heavy_plating"], ["util1", "sensor_mast"], ["util1", "command_array"]]
	var errs: Array = []
	for i in 9:
		errs.append(BuildsFile.save_build("n%d" % i, _build("fighter", {fits[i][0]: fits[i][1]}), false, p)["err"])
	_expect("b13", errs.slice(0, 8) == ["", "", "", "", "", "", "", ""], "the first eight said %s" % str(errs))
	_expect("b13", errs[8] != "", "the ninth was taken")
	var other: String = BuildsFile.save_build("n0", _build("scout", {"util1": "sensor_mast"}), false, p)["err"]
	_expect("b13", other == "", "the scout save said '%s'" % other)
	var got := BuildsFile.load_file(p)
	_expect("b13", got["builds"].size() == 9, "a fresh load holds %d, wanted 9" % got["builds"].size())
	if got["builds"].size() != 9:
		return
	var seen := []
	for e: Dictionary in got["builds"]:
		seen.append("%s %s %s" % [e["build"]["hull"], e["name"], str(e["build"]["parts"].values())])
	var wanted := []
	for i in 8:
		wanted.append("fighter n%d %s" % [i, str([fits[i][1]])])
	wanted.append("scout n0 %s" % str(["sensor_mast"]))
	_expect("b13", seen == wanted, "a fresh load holds %s" % str(seen))


## b14: a build or a name that may not be saved: refused, nothing written.
func _case_b14() -> void:
	var p := _path("b14")
	_put(p, JSON.stringify(EMPTY))
	var good := _build("fighter", {"util1": "sensor_mast"})
	var unplaced := Fit.build_from_modules("fighter", ["sensor_mast", "command_array", "repair_drone_bay"])
	var text := _bytes(p)
	var tries := [
		["an illegal build", "Fine", _build("fighter", {"util1": "pd_module"})],
		["a build with an unplaced part", "Fine", unplaced],
		["an empty name", "   ", good],
		["a 25-character name", "abcdefghijklmnopqrstuvwxy", good],
		["a name with a control character", "a\tb", good],
	]
	for t: Array in tries:
		var mark := BuildsFile.io_log.size()
		var res := BuildsFile.save_build(t[1], t[2], false, p)
		_expect("b14", res["err"] != "" and _writes(mark) == 0 and _bytes(p) == text, "%s: said '%s', %d writes" % [t[0], res["err"], _writes(mark)])


## b15: old ids are renamed by the alias maps before the checks, and a replace finds the old entry.
func _case_b15() -> void:
	var p := _path("b15")
	var old := {"name": "Keeper", "hull": "old_fighter", "parts": {"util1": "old_mast"}, "order": ["old_mast"],
		"price": {"hull": 150.0, "parts": {"old_mast": 100.0}}, "stats": {"old_mast": {"vision_add": 1600.0}}}
	_put(p, JSON.stringify({"v": 1, "builds": [old], "last": {"old_fighter": old}}))
	var maps := {"parts": {"old_mast": "sensor_mast"}, "hulls": {"old_fighter": "fighter"}}
	var got := BuildsFile.load_file(p, maps)
	_expect("b15", got["builds"].size() == 1 and got["last"].keys() == ["fighter"], "builds %s, last %s" % [str(got["builds"]), str(got["last"].keys())])
	if got["builds"].size() != 1 or not got["last"].has("fighter"):
		return
	for e: Dictionary in [got["builds"][0], got["last"]["fighter"]]:
		_expect("b15", e["build"]["hull"] == "fighter" and e["build"]["parts"] == {"util1": "sensor_mast"} and e["build"]["order"] == ["sensor_mast"], "build %s" % str(e["build"]))
		_expect("b15", e["notes"].is_empty() and e["buildable"], "notes %s" % str(e["notes"]))
	_expect("b15", got["notes"].is_empty(), "file notes %s" % str(got["notes"]))
	var build := _build("fighter", {"shield": "rapid_shield"})
	var res := BuildsFile.save_build("Keeper", build, true, p, maps)
	_expect("b15", res["err"] == "" and res["replaced"] is Dictionary and res["replaced"]["hull"] == "old_fighter", "replace said '%s', gave back %s" % [res["err"], str(res["replaced"])])
	got = BuildsFile.load_file(p, maps)
	_expect("b15", got["builds"].size() == 1 and got["builds"][0]["build"]["parts"] == build["parts"], "after the replace %s" % str(got["builds"]))
	var err := BuildsFile.save_last(build, p, maps)
	var last: Dictionary = _parsed(p).get("last", {})
	_expect("b15", err == "" and last.keys() == ["fighter"], "save_last said '%s', the last keys are %s" % [err, str(last.keys())])


## b16: the new file cannot be written (a folder is in its way): an error, the old file stays.
func _case_b16() -> void:
	var p := _path("b16")
	_put(p, _file_of([_hand("Good", "fighter", {"util1": "sensor_mast"})]))
	if not DirAccess.dir_exists_absolute(p + ".new"):
		DirAccess.make_dir_absolute(p + ".new")
	var text := _bytes(p)
	var res := BuildsFile.save_build("New", _build("fighter", {"shield": "rapid_shield"}), false, p)
	_expect("b16", res["err"] != "", "the save said nothing")
	_expect("b16", _bytes(p) == text, "the old file changed")


## b17: the last used build of a hull is the one saved last.
func _case_b17() -> void:
	var p := _path("b17")
	_put(p, JSON.stringify(EMPTY))
	var first := BuildsFile.save_last(_build("fighter", {"engine": "interceptor_drive"}), p)
	var second := BuildsFile.save_last(_build("fighter", {"engine": "vector_drive"}), p)
	_expect("b17", first == "" and second == "", "said '%s' and '%s'" % [first, second])
	var got := BuildsFile.load_file(p)
	_expect("b17", got["last"].has("fighter"), "last %s" % str(got["last"]))
	if not got["last"].has("fighter"):
		return
	_expect("b17", got["last"]["fighter"]["build"]["parts"] == {"engine": "vector_drive"}, "last holds %s" % str(got["last"]["fighter"]["build"]))


## b18: the switch off: the saves say so, a load is empty, and no file call at all is made.
func _case_b18() -> void:
	var p := _path("b18")
	_put(p, _file_of([_hand("Good", "fighter", {"util1": "sensor_mast"})]))
	_switch(false, true)
	var mark := BuildsFile.io_log.size()
	var build := _build("fighter", {"shield": "rapid_shield"})
	var res := BuildsFile.save_build("New", build, false, p)
	var last := BuildsFile.save_last(build, p)
	_expect("b18", res["err"] == OFF_ERR and last == OFF_ERR, "save_build '%s', save_last '%s'" % [res["err"], last])
	var got := BuildsFile.load_file(p)
	_expect("b18", got["builds"].is_empty() and got["last"].is_empty() and got["notes"].is_empty(), "loaded %s" % str(got))
	_expect("b18", BuildsFile.io_log.size() == mark, "io_log gained %s" % str(BuildsFile.io_log.slice(mark)))


## b19: the old file cannot be replaced (it is held open): an error after the rename was tried, the old bytes stay.
func _case_b19() -> void:
	var p := _path("b19")
	_put(p, _file_of([_hand("Good", "fighter", {"util1": "sensor_mast"})]))
	var text := _bytes(p)
	var hold := FileAccess.open(p, FileAccess.READ)
	var mark := BuildsFile.io_log.size()
	var res := BuildsFile.save_build("New", _build("fighter", {"shield": "rapid_shield"}), false, p)
	var tried := BuildsFile.io_log.slice(mark).has(["w", p])
	hold.close()
	_expect("b19", res["err"] != "", "the save said nothing")
	_expect("b19", tried, "no rename was tried: %s" % str(BuildsFile.io_log.slice(mark)))
	_expect("b19", _bytes(p) == text, "the old file changed (%d bytes, was %d)" % [_bytes(p).size(), text.size()])


## b20: the first save ever: the folder and the file are missing and are made.
func _case_b20() -> void:
	var p := DIR + "first_%d_%d/builds.json" % [OS.get_process_id(), Time.get_ticks_usec()]
	var res := BuildsFile.save_build("First", _build("fighter", {"util1": "sensor_mast"}), false, p)
	_expect("b20", res["err"] == "" and FileAccess.file_exists(p), "save said '%s'" % res["err"])
	var got := BuildsFile.load_file(p)
	_expect("b20", got["builds"].size() == 1, "%d builds loaded, wanted 1" % got["builds"].size())


## b21: the new file cannot be renamed (it is held open): an error, and the old file is still there.
func _case_b21() -> void:
	var p := _path("b21")
	_put(p, _file_of([_hand("Good", "fighter", {"util1": "sensor_mast"})]))
	_put(p + ".new", "held")
	var text := _bytes(p)
	var hold := FileAccess.open(p + ".new", FileAccess.READ)
	var mark := BuildsFile.io_log.size()
	var res := BuildsFile.save_build("New", _build("fighter", {"shield": "rapid_shield"}), false, p)
	var tried := BuildsFile.io_log.slice(mark).has(["w", p])
	hold.close()
	_expect("b21", res["err"] != "", "the save said nothing")
	_expect("b21", tried, "no rename was tried: %s" % str(BuildsFile.io_log.slice(mark)))
	_expect("b21", FileAccess.file_exists(p) and _bytes(p) == text, "the old file is gone or changed (exists %s)" % str(FileAccess.file_exists(p)))


## A path no run has used: no file and no copy stands beside it.
func _gone(tag: String) -> String:
	return _path("%s_%d_%d" % [tag, OS.get_process_id(), Time.get_ticks_usec()])


## The text of a file that holds one build named `name`.
func _one(name: String) -> String:
	return _file_of([_hand(name, "fighter", {"util1": "sensor_mast"})])


## The names of the builds a load gave.
func _names(got: Dictionary) -> Array:
	var out: Array = []
	for e: Dictionary in got["builds"]:
		out.append(e["name"])
	return out


## b22: the state after a crash between the engine's delete and its move (no file, a whole .new): the new content is read.
func _case_b22() -> void:
	var p := _gone("b22")
	_put(p + ".new", _one("Newest"))
	_put(p + ".bak", _one("Older"))
	var mark := BuildsFile.io_log.size()
	var got := BuildsFile.load_file(p)
	_expect("b22", _names(got) == ["Newest"] and got.get("from", "") == "new", "loaded %s from '%s'" % [str(_names(got)), got.get("from", "")])
	_expect("b22", _writes(mark) == 0 and not FileAccess.file_exists(p), "the load wrote")


## b23: no file and a .new cut short: the .bak is read.
func _case_b23() -> void:
	var p := _gone("b23")
	var whole := _one("Newest")
	_put(p + ".new", whole.substr(0, whole.length() - 2))
	_put(p + ".bak", _one("Older"))
	var mark := BuildsFile.io_log.size()
	var got := BuildsFile.load_file(p)
	_expect("b23", _names(got) == ["Older"] and got.get("from", "") == "bak", "loaded %s from '%s'" % [str(_names(got)), got.get("from", "")])
	_expect("b23", _writes(mark) == 0 and not FileAccess.file_exists(p), "the load wrote")


## b24: the file cut short and a whole .bak: the .bak is read, and a save sets the cut file aside and goes on.
func _case_b24() -> void:
	var p := _gone("b24")
	var whole := _one("Kept")
	_put(p, whole.substr(0, whole.length() >> 1))
	_put(p + ".new", "stale")
	_put(p + ".bak", _one("Older"))
	var text := _bytes(p)
	var copy := _bytes(p + ".bak")
	var mark := BuildsFile.io_log.size()
	var got := BuildsFile.load_file(p)
	_expect("b24", _names(got) == ["Older"] and got.get("from", "") == "bak", "loaded %s from '%s'" % [str(_names(got)), got.get("from", "")])
	_expect("b24", _writes(mark) == 0 and _bytes(p) == text, "the load wrote")
	var res := BuildsFile.save_build("Another", _build("fighter", {"shield": "rapid_shield"}), false, p)
	got = BuildsFile.load_file(p)
	_expect("b24", res["err"] == "" and res.get("aside", []) == [p + ".broken1", p + ".broken2"] and _bytes(p + ".broken1") == text and FileAccess.get_file_as_string(p + ".broken2") == "stale" and _bytes(p + ".bak") == copy and _names(got) == ["Older", "Another"], "the save said '%s', now loads %s" % [res["err"], str(_names(got))])


## b25: a save while the file is gone starts from the copy a load would read, and that copy is kept in .bak.
func _case_b25() -> void:
	for from: String in ["new", "bak"]:
		var p := _gone("b25" + from)
		_put(p + "." + from, _one("Kept"))
		var before := _bytes(p + "." + from)
		var res := BuildsFile.save_build("Another", _build("fighter", {"shield": "rapid_shield"}), false, p)
		var got := BuildsFile.load_file(p)
		_expect("b25", res["err"] == "" and _names(got) == ["Kept", "Another"] and got.get("from", "") == "file", "from .%s: said '%s', loaded %s" % [from, res["err"], str(_names(got))])
		_expect("b25", _bytes(p + ".bak") == before, "from .%s: the .bak does not hold the copy the save started from" % from)


## b26: after a save the .bak holds the file as it was, and no .new is left.
func _case_b26() -> void:
	var p := _path("b26")
	_put(p, _one("First"))
	_put(p + ".bak", "stale")
	var before := _bytes(p)
	var res := BuildsFile.save_build("Second", _build("fighter", {"shield": "rapid_shield"}), false, p)
	_expect("b26", res["err"] == "" and _bytes(p + ".bak") == before, "said '%s', the .bak does not hold the old file" % res["err"])
	var got := BuildsFile.load_file(p)
	_expect("b26", _names(got) == ["First", "Second"] and got.get("from", "") == "file" and not FileAccess.file_exists(p + ".new"), "loaded %s from '%s'" % [str(_names(got)), got.get("from", "")])


## b27: a step before the rename fails (the .bak cannot be written or read back, the .new cannot be read back):
## the save says no, the file is untouched and no rename is tried.
func _case_b27() -> void:
	for how: String in ["folder", "bak", "new"]:
		var p := _path("b27" + how)
		_put(p, _one("Good"))
		if how == "folder":
			if not DirAccess.dir_exists_absolute(p + ".bak"):
				DirAccess.make_dir_absolute(p + ".bak")
		else:
			BuildsFile.io_fail = [["read", p + "." + how]]
		var before := _bytes(p)
		var mark := BuildsFile.io_log.size()
		var res := BuildsFile.save_build("New", _build("fighter", {"shield": "rapid_shield"}), false, p)
		BuildsFile.io_fail = []
		_expect("b27", res["err"] != "" and _bytes(p) == before and not BuildsFile.io_log.slice(mark).has(["w", p]), "%s: the save said '%s'" % [how, res["err"]])


## b28: the rename loses the file and writing the old bytes back fails too: the save says no, the .bak holds the
## old file and a load reads the .new.
func _case_b28() -> void:
	var p := _path("b28")
	_put(p, _one("Good"))
	_put(p + ".new", "held")
	_put(p + ".bak", "stale")
	var before := _bytes(p)
	var hold := FileAccess.open(p + ".new", FileAccess.READ)
	BuildsFile.io_fail = [["write", p]]
	var mark := BuildsFile.io_log.size()
	var res := BuildsFile.save_build("New", _build("fighter", {"shield": "rapid_shield"}), false, p)
	BuildsFile.io_fail = []
	hold.close()
	_expect("b28", res["err"] != "", "the save said nothing")
	_expect("b28", BuildsFile.io_log.slice(mark).count(["w", p]) == 2 and not FileAccess.file_exists(p), "the rename and the write-back were not both tried and lost")
	_expect("b28", _bytes(p + ".bak") == before, "the .bak does not hold the old file")
	var got := BuildsFile.load_file(p)
	_expect("b28", _names(got) == ["Good", "New"] and got.get("from", "") == "new", "loaded %s from '%s'" % [str(_names(got)), got.get("from", "")])


## b29: no file and a .new from a newer version: it is not stepped over, and no save writes on it.
func _case_b29() -> void:
	var p := _gone("b29")
	_put(p + ".new", JSON.stringify({"v": 2, "builds": []}))
	_put(p + ".bak", _one("Older"))
	var before := _bytes(p + ".new")
	var got := BuildsFile.load_file(p)
	_expect("b29", got["builds"].is_empty() and got["notes"].size() == 1 and got["notes"][0]["code"] == "newer", "loaded %s, notes %s" % [str(_names(got)), str(got["notes"])])
	var res := BuildsFile.save_build("New", _build("fighter", {"shield": "rapid_shield"}), false, p)
	_expect("b29", res["err"] != "" and _bytes(p + ".new") == before and not FileAccess.file_exists(p), "the save said '%s'" % res["err"])


## b30: the name of the player's file, as a value only: nothing opens it.
func _case_b30() -> void:
	_expect("b30", BuildsFile.PATH == "user://halcyon_builds.json", "PATH is %s" % BuildsFile.PATH)


## The note codes a load gave.
func _notes(got: Dictionary) -> Array:
	var out: Array = []
	for n: Dictionary in got["notes"]:
		out.append(n["code"])
	return out


## A save of one more build (a shield part) under `title` to `p`.
func _add(title: String, p: String) -> Dictionary:
	return BuildsFile.save_build(title, _build("fighter", {"shield": "rapid_shield"}), false, p)


## b31: no file and no whole copy: the load says so, and a save first sets the broken bytes aside.
func _case_b31() -> void:
	var p := _gone("b31")
	var cut := _one("Lost").substr(0, 60)
	_put(p + ".new", cut)
	_put(p + ".bak", cut + "x")
	var news := _bytes(p + ".new")
	var baks := _bytes(p + ".bak")
	var got := BuildsFile.load_file(p)
	_expect("b31", _names(got) == [] and _notes(got) == ["copies_unreadable"], "notes %s" % str(_notes(got)))
	var res := _add("New", p)
	_expect("b31", res["err"] == "" and res.get("aside", []) == [p + ".broken1", p + ".broken2"], "said '%s', aside %s" % [res["err"], str(res.get("aside"))])
	_expect("b31", _bytes(p + ".broken1") == news and _bytes(p + ".broken2") == baks, "the side copies do not hold the broken bytes")
	got = BuildsFile.load_file(p)
	_expect("b31", _names(got) == ["New"] and got.get("from", "") == "file", "loaded %s" % str(_names(got)))


## b32: the rename loses the file and the write-back is cut short: it says it was not put back, and the next
## save gets out of that state.
func _case_b32() -> void:
	var p := _gone("b32")
	_put(p, _one("Good"))
	_put(p + ".new", "held")
	var before := _bytes(p)
	var hold := FileAccess.open(p + ".new", FileAccess.READ)
	BuildsFile.io_fail = [["short", p]]
	var res := _add("New", p)
	BuildsFile.io_fail = []
	hold.close()
	_expect("b32", String(res["err"]).contains("put back"), "said '%s'" % res["err"])
	_expect("b32", _bytes(p).size() < before.size() and _bytes(p + ".bak") == before, "the file is not cut, or the .bak does not hold the old file")
	res = _add("Third", p)
	var got := BuildsFile.load_file(p)
	_expect("b32", res["err"] == "" and _names(got) == ["Good", "New", "Third"], "the next save said '%s', loaded %s" % [res["err"], str(_names(got))])


## b33: a file that is not JSON: a save keeps its bytes under a new name, never over an old one, and never in .bak.
func _case_b33() -> void:
	for copy: String in ["bak", "new"]:
		var p := _gone("b33" + copy)
		_put(p, "this is not json {")
		_put(p + "." + copy, _one("Kept"))
		var junk := _bytes(p)
		var kept := _bytes(p + "." + copy)
		var res := _add("New", p)
		_expect("b33", res["err"] == "" and res.get("aside", []) == [p + ".broken1"], "%s: said '%s', aside %s" % [copy, res["err"], str(res.get("aside"))])
		_expect("b33", _bytes(p + ".broken1") == junk and _bytes(p + ".bak") == kept, "%s: the side copy or the .bak is wrong" % copy)
		var got := BuildsFile.load_file(p)
		_expect("b33", _names(got) == ["Kept", "New"] and got.get("from", "") == "file", "%s: loaded %s" % [copy, str(_names(got))])
		_put(p, "not json either {")
		res = _add("More", p)
		_expect("b33", res.get("aside", []) == [p + ".broken2"] and _bytes(p + ".broken1") == junk, "%s: the second time, aside %s" % [copy, str(res.get("aside"))])


## b34: the side copy cannot be written whole: the save says no and nothing else is written.
func _case_b34() -> void:
	for how: String in ["write", "short"]:
		var p := _gone("b34" + how)
		_put(p, "this is not json {")
		_put(p + ".bak", _one("Older"))
		var text := _bytes(p)
		var copy := _bytes(p + ".bak")
		BuildsFile.io_fail = [[how, p + ".broken1"]]
		var mark := BuildsFile.io_log.size()
		var res := _add("New", p)
		BuildsFile.io_fail = []
		_expect("b34", res["err"] != "" and _bytes(p) == text and _bytes(p + ".bak") == copy and not BuildsFile.io_log.slice(mark).has(["w", p]), "%s: said '%s'" % [how, res["err"]])


## b35: a file or a copy that is there but cannot be opened is "busy": nothing is stepped over and nothing written.
func _case_b35() -> void:
	var p := _path("b35")
	_put(p, _one("Good"))
	_put(p + ".bak", _one("Older"))
	var q := _gone("b35copy")
	_put(q + ".new", _one("Newest"))
	_put(q + ".bak", _one("Older"))
	for held: Array in [[p, p], [q, q + ".new"]]:
		var text := _bytes(held[1])
		BuildsFile.io_fail = [["read", held[1]]]
		var mark := BuildsFile.io_log.size()
		var got := BuildsFile.load_file(held[0])
		var res := _add("New", held[0])
		BuildsFile.io_fail = []
		_expect("b35", _names(got) == [] and got.get("from", "") == "" and _notes(got) == ["busy"], "loaded %s, notes %s" % [str(_names(got)), str(_notes(got))])
		_expect("b35", res["err"] != "" and _writes(mark) == 0 and _bytes(held[1]) == text, "the save said '%s'" % res["err"])


## b36: a load from a copy says so in a note, after the file's own reason.
func _case_b36() -> void:
	for copy: String in ["new", "bak"]:
		var p := _gone("b36" + copy)
		_put(p + "." + copy, _one("Kept"))
		var got := BuildsFile.load_file(p)
		_expect("b36", _notes(got) == ["from_" + copy], "no file: notes %s" % str(_notes(got)))
		_put(p, "this is not json {")
		got = BuildsFile.load_file(p)
		_expect("b36", _notes(got) == ["unreadable", "from_" + copy], "not JSON: notes %s" % str(_notes(got)))


## b37: another program writes between two steps: the save says no and does not report the other's file as its own.
func _case_b37() -> void:
	var other := _one("Other")
	for at: String in ["write", "rename"]:
		var p := _gone("b37" + at)
		_put(p, _one("Good"))
		var target := p + ".new" if at == "write" else p
		var changed := p if at == "write" else p + ".new"
		BuildsFile.io_hook = func(op: String, path: String) -> void:
			if op == at and path == target:
				_put(changed, other)
		var mark := BuildsFile.io_log.size()
		var res := _add("New", p)
		BuildsFile.io_hook = Callable()
		var tried := BuildsFile.io_log.slice(mark).has(["w", p])
		_expect("b37", res["err"] != "", "at the %s: the save said nothing" % at)
		_expect("b37", FileAccess.get_file_as_string(p) == other and tried == (at == "rename"), "at the %s: rename tried %s, the file holds %d characters" % [at, str(tried), FileAccess.get_file_as_string(p).length()])


## b38: a file over the size limit is not read, and a save that would pass the limit is refused.
func _case_b38() -> void:
	var p := _path("b38")
	_put(p, JSON.stringify({"v": 1, "builds": [], "pad": "x".repeat(1100000)}))
	var text := _bytes(p)
	var ops: Array = []
	BuildsFile.io_hook = func(op: String, path: String) -> void:
		if path == p:
			ops.append(op)
	var got := BuildsFile.load_file(p)
	var res := _add("New", p)
	BuildsFile.io_hook = Callable()
	_expect("b38", _names(got) == [] and _notes(got) == ["too_big"], "notes %s" % str(_notes(got)))
	_expect("b38", not ops.has("read"), "it was read: %s" % str(ops))
	_expect("b38", res["err"] != "" and _bytes(p) == text, "the save said '%s'" % res["err"])
	var q := _path("b38near")
	_put(q, JSON.stringify({"v": 1, "builds": [], "pad": "x".repeat(1048400)}))
	text = _bytes(q)
	res = _add("New", q)
	_expect("b38", res["err"] != "" and _bytes(q) == text, "a save past the limit said '%s'" % res["err"])


## b39: a loaded name a save would not take is noted; a last used build may have no name.
func _case_b39() -> void:
	var p := _path("b39")
	var fit := {"util1": "sensor_mast"}
	_put(p, JSON.stringify({"v": 1, "builds": [_hand("", "fighter", fit), _hand("abcdefghijklmnopqrstuvwxy", "fighter", fit), _hand("a\nb", "fighter", fit), _hand("Good", "fighter", fit)], "last": {"fighter": _hand("", "fighter", fit)}}))
	var got := BuildsFile.load_file(p)
	_expect("b39", got["builds"].size() == 4, "%d builds loaded, wanted 4" % got["builds"].size())
	if got["builds"].size() != 4:
		return
	for i in 3:
		var e: Dictionary = got["builds"][i]
		_expect("b39", _codes(e) == ["bad_name"] and not e["buildable"], "name %d: %s" % [i, str(e["notes"])])
	_expect("b39", _codes(got["builds"][3]) == [] and got["last"].has("fighter") and _codes(got["last"]["fighter"]) == [], "the good ones are noted: %s" % str(got["last"]))


## b40: save_last refuses a name that is too long or holds a control character; an empty one is fine.
func _case_b40() -> void:
	var p := _path("b40")
	_put(p, JSON.stringify(EMPTY))
	for bad: String in ["abcdefghijklmnopqrstuvwxy", "a\tb"]:
		var build := _build("fighter", {"util1": "sensor_mast"})
		build["name"] = bad
		var mark := BuildsFile.io_log.size()
		var err := BuildsFile.save_last(build, p)
		_expect("b40", err != "" and _writes(mark) == 0, "a bad name said '%s'" % err)
	var padded := _build("fighter", {"util1": "sensor_mast"})
	padded["name"] = "  Padded  "
	var said := BuildsFile.save_last(padded, p)
	var got := BuildsFile.load_file(p)
	_expect("b40", said == "" and got["last"].has("fighter") and got["last"]["fighter"]["name"] == "Padded", "said '%s', loaded %s" % [said, str(got["last"])])


## b41: a slot filled with its own stock is left out of the file; an emptied slot stays "".
func _case_b41() -> void:
	var p := _path("b41")
	_put(p, JSON.stringify(EMPTY))
	var build := _build("fighter", {"m1": "fighter_cannon", "engine": "standard", "util1": "sensor_mast", "util2": ""})
	var res := BuildsFile.save_build("Stock", build, false, p)
	var raw: Array = _parsed(p).get("builds", [])
	_expect("b41", res["err"] == "" and raw.size() == 1, "said '%s', %d builds" % [res["err"], raw.size()])
	if raw.size() != 1:
		return
	_expect("b41", raw[0]["parts"] == {"util1": "sensor_mast", "util2": ""}, "parts %s" % str(raw[0]["parts"]))
	_expect("b41", raw[0]["order"] == ["sensor_mast", ""], "order %s" % str(raw[0]["order"]))
	var got := BuildsFile.load_file(p)
	_expect("b41", got["builds"].size() == 1 and got["builds"][0]["buildable"] and got["builds"][0]["notes"].is_empty(), "loaded %s" % str(got["builds"]))


## b42: a file directly under user://, as PATH is (in the test's own user folder).
func _case_b42() -> void:
	var p := "user://builds_file_root.json"
	_put(p, JSON.stringify(EMPTY))
	var before := _bytes(p)
	var res := BuildsFile.save_build("Root", _build("fighter", {"util1": "sensor_mast"}), false, p)
	_expect("b42", res["err"] == "" and _bytes(p + ".bak") == before, "said '%s'" % res["err"])
	var got := BuildsFile.load_file(p)
	_expect("b42", _names(got) == ["Root"] and got.get("from", "") == "file", "loaded %s" % str(_names(got)))


## b43: a Fighter with the paid Needle (the switches parts_wave and gun_parts on) is saved and read back with no note.
func _case_b43() -> void:
	Game.variants["gun_parts"] = "on"
	var p := _path("b43")
	_put(p, JSON.stringify(EMPTY))
	var build := _build("fighter", {"m1": "gun_needle"})
	var res := BuildsFile.save_build("Needle", build, false, p)
	var got := BuildsFile.load_file(p)
	_expect("b43", res["err"] == "" and got["builds"].size() == 1 and got["builds"][0]["build"]["parts"] == build["parts"] and got["builds"][0]["notes"].is_empty() and got["builds"][0]["buildable"], "save said '%s', loaded %s" % [res["err"], str(got["builds"])])
	Game.variants["gun_parts"] = "off"


## b44: another save writes .new just before the rename: refused, nothing renamed, the file as it was.
func _case_b44() -> void:
	var p := _path("b44")
	_put(p, _one("Good"))
	var before := _bytes(p)
	var other := _one("Other")
	var seen := [0]
	BuildsFile.io_hook = func(op: String, path: String) -> void:
		if op == "exists" and path == p:
			seen[0] += 1
			if seen[0] == 2:
				_put(p + ".new", other)
	var mark := BuildsFile.io_log.size()
	var res := _add("New", p)
	BuildsFile.io_hook = Callable()
	_expect("b44", res["err"] != "" and _bytes(p) == before, "said '%s', the file changed: %s" % [res["err"], str(_bytes(p) != before)])
	_expect("b44", seen[0] == 2 and not BuildsFile.io_log.slice(mark).has(["w", p]), "%d looks at the file, a rename tried" % seen[0])


## b45: no file, a cut .new and a whole .bak: the save sets the cut .new aside before it writes over it.
func _case_b45() -> void:
	var p := _gone("b45")
	_put(p + ".new", _one("Newest").substr(0, 60))
	_put(p + ".bak", _one("Older"))
	var news := _bytes(p + ".new")
	var res := _add("New", p)
	_expect("b45", res["err"] == "" and res.get("aside", []) == [p + ".broken1"] and FileAccess.file_exists(p + ".broken1") and _bytes(p + ".broken1") == news, "said '%s', aside %s" % [res["err"], str(res.get("aside"))])
	var got := BuildsFile.load_file(p)
	_expect("b45", _names(got) == ["Older", "New"], "loaded %s" % str(_names(got)))


## b46: a file that is not JSON and a save that fails each time: one side copy, not one more each try.
func _case_b46() -> void:
	var p := _gone("b46")
	_put(p, "this is not json {")
	BuildsFile.io_fail = [["rename", p]]
	var first := _add("New", p)
	# Another name: the second save starts from .new, which holds the first, and must get as far as the rename.
	var second := _add("Again", p)
	BuildsFile.io_fail = []
	_expect("b46", first["err"] == "The saved builds file could not be replaced" and second["err"] == first["err"], "said '%s' and '%s'" % [first["err"], second["err"]])
	_expect("b46", FileAccess.file_exists(p + ".broken1") and not FileAccess.file_exists(p + ".broken2"), "a second side copy was made")


## b47: the file cannot be read right after a good rename: the save says it could not check, and it holds the build.
func _case_b47() -> void:
	var p := _path("b47")
	_put(p, _one("Good"))
	BuildsFile.io_hook = func(op: String, path: String) -> void:
		if op == "rename" and path == p:
			BuildsFile.io_fail = [["read", p]]
	var res := _add("New", p)
	BuildsFile.io_hook = Callable()
	BuildsFile.io_fail = []
	_expect("b47", res["err"] == "Saved, but the file could not be checked", "said '%s'" % res["err"])
	var got := BuildsFile.load_file(p)
	_expect("b47", _names(got) == ["Good", "New"], "loaded %s" % str(_names(got)))


## b48: remove_build takes the one entry with that hull and stored name, an over-long name too, and nothing else.
func _case_b48() -> void:
	var p := _path("b48")
	var long := "x".repeat(30)
	var fit := {"util1": "sensor_mast"}
	# The Scout's build of the same name stands first, so that a removal that asks no hull takes it.
	var entries: Array = [_hand(long, "scout", fit)]
	for i in 7:
		entries.append(_hand("n%d" % i, "fighter", fit))
	entries.append(_hand(long, "fighter", fit))
	_put(p, _file_of(entries))
	var script: Script = load("res://scripts/data/builds_file.gd")
	var has := false
	for m: Dictionary in script.get_script_method_list():
		has = has or m["name"] == "remove_build"
	_expect("b48", has, "no remove_build")
	if not has:
		return
	var said: String = script.call("remove_build", long, "fighter", p)
	_expect("b48", said == "", "remove said '%s'" % said)
	var wanted := [long, "n0", "n1", "n2", "n3", "n4", "n5", "n6"]
	var got := BuildsFile.load_file(p)
	_expect("b48", _names(got) == wanted and got["builds"][0]["build"]["hull"] == "scout", "left %s" % str(_names(got)))
	var res := _add("New", p)
	_expect("b48", res["err"] == "", "the save said '%s'" % res["err"])
	got = BuildsFile.load_file(p)
	_expect("b48", _names(got) == wanted + ["New"], "loaded %s" % str(_names(got)))
	_switch(false, true)
	var mark := BuildsFile.io_log.size()
	said = script.call("remove_build", "New", "fighter", p)
	_expect("b48", said == OFF_ERR and BuildsFile.io_log.size() == mark, "with the switch off it said '%s'" % said)


## b49: a file of no bytes and one of NUL bytes: set aside, and the save works.
func _case_b49() -> void:
	for how: String in ["zero", "nul"]:
		var p := _gone("b49" + how)
		var f := FileAccess.open(p, FileAccess.WRITE)
		if how == "nul":
			var nul := PackedByteArray()
			nul.resize(64)
			f.store_buffer(nul)
		f.close()
		var junk := _bytes(p)
		var res := _add("New", p)
		_expect("b49", res["err"] == "" and res.get("aside", []) == [p + ".broken1"] and FileAccess.file_exists(p + ".broken1") and _bytes(p + ".broken1") == junk, "%s: said '%s', aside %s" % [how, res["err"], str(res.get("aside"))])
		var got := BuildsFile.load_file(p)
		_expect("b49", _names(got) == ["New"], "%s: loaded %s" % [how, str(_names(got))])


## b50: the file's size cannot be asked: "busy", and nothing is written.
func _case_b50() -> void:
	var p := _path("b50")
	_put(p, _one("Good"))
	var text := _bytes(p)
	BuildsFile.io_fail = [["size", p]]
	var mark := BuildsFile.io_log.size()
	var got := BuildsFile.load_file(p)
	var res := _add("New", p)
	BuildsFile.io_fail = []
	_expect("b50", _names(got) == [] and _notes(got) == ["busy"], "loaded %s, notes %s" % [str(_names(got)), str(_notes(got))])
	_expect("b50", res["err"] != "" and _writes(mark) == 0 and _bytes(p) == text, "the save said '%s'" % res["err"])


## b51: with gun_parts on a paid gun saves; on a hull outside the gun's list it is noted as the shop words it; with
## gun_parts off it is not for sale.
func _case_b51() -> void:
	Game.variants["gun_parts"] = "on"
	var p := _path("b51")
	_put(p, JSON.stringify(EMPTY))
	var res := BuildsFile.save_build("Scatter", _build("fighter", {"m1": "gun_scatter"}), false, p)
	var got := BuildsFile.load_file(p)
	_expect("b51", res["err"] == "" and got["builds"].size() == 1 and got["builds"][0]["buildable"] and got["builds"][0]["notes"].is_empty(), "the Fighter: said '%s', loaded %s" % [res["err"], str(got["builds"])])
	_put(p, _file_of([_hand("Lance", "lance", {"m1": "gun_needle"})]))
	got = BuildsFile.load_file(p)
	var notes: Array = _noted(got["builds"][0], "slot_changed")
	_expect("b51", not got["builds"][0]["buildable"] and notes.size() == 1 and notes[0]["part"] == "gun_needle" and notes[0]["msg"] == "Scout and Fighter only", "the Lance: notes %s" % str(got["builds"][0]["notes"]))
	res = BuildsFile.save_build("Other", _build("lance", {"m1": "gun_needle"}), false, p)
	_expect("b51", res["err"] != "", "a Lance with the Needle was saved")
	Game.variants["gun_parts"] = "off"
	got = BuildsFile.load_file(p)
	_expect("b51", _codes(got["builds"][0]).has("not_for_sale") and not got["builds"][0]["buildable"], "guns off: %s" % str(got["builds"][0]["notes"]))


## b52: the words are a player's: no file endings, and "ship".
func _case_b52() -> void:
	for copy: String in ["new", "bak"]:
		var p := _gone("b52" + copy)
		_put(p + "." + copy, _one("Kept"))
		var msg: String = BuildsFile.load_file(p)["notes"][0]["msg"]
		_expect("b52", not msg.contains("(.") and msg.contains("copy of your builds"), "from .%s: '%s'" % [copy, msg])
	var full: Array = []
	for i in 8:
		full.append(_hand("n%d" % i, "fighter", {"util1": "sensor_mast"}))
	var q := _path("b52full")
	_put(q, _file_of(full))
	var res := _add("Ninth", q)
	_expect("b52", res["err"] == "A ship holds 8 saved builds at most", "said '%s'" % res["err"])


## b53: a part that is gone takes no place in the two-part count; three parts that are there still do.
func _case_b53() -> void:
	var p := _path("b53")
	var two := {"util1": "sensor_mast", "engine": "interceptor_drive", "reactor": "no_such_part"}
	var three := two.merged({"shield": "rapid_shield"})
	_put(p, _file_of([_hand("Two", "fighter", two), _hand("Three", "fighter", three)]))
	var got := BuildsFile.load_file(p)
	_expect("b53", _codes(got["builds"][0]) == ["part_gone"], "two parts and a gone one: %s" % str(got["builds"][0]["notes"]))
	_expect("b53", _codes(got["builds"][1]) == ["part_gone", "over_cap"], "three parts and a gone one: %s" % str(got["builds"][1]["notes"]))


## g1, last: no file call of the whole run named the builds file a player would have.
func _case_g1() -> void:
	var bad := BuildsFile.io_log.filter(func(row: Array) -> bool: return String(row[1]).begins_with(BuildsFile.PATH))
	_expect("g1", bad.is_empty(), "calls on PATH: %s" % str(bad))
