class_name BuildsFile
extends RefCounted
## WHAT THIS IS: the file that holds a player's saved ship builds (hull and parts, stage
## CS8, the file layer): save one, remove one, load them all, with a version tag, and every
## load checked again against today's parts table and prices. Only the Saved builds screen
## calls it, so no computer player and no match reads the file.
##
## HOW IT WORKS: the file (PATH) is JSON, {"v": 1, "builds": [entry, ...], "last": {hull_id:
## entry}}. "last" is the last used build of a hull and may be absent. An entry holds "name",
## "hull", "parts" and "order" (as in data/builds.gd), "price" (the LIST prices at save time:
## {"hull": n, "parts": {part id: n}}) and "stats" (part id -> that part's Parts.ROWS stats at
## save time). Nothing else goes into the file.
## The switch saved_builds (Rules.VARIANT_DEFAULTS) is off by default: then nothing is opened
## or written. Every function takes the file's path (default PATH) and the alias maps of old
## ids (default ALIAS_PARTS and ALIAS_HULLS, old id -> new id), which are applied on the way in.
##   load_file(path)     {"builds": [...], "last": {hull_id: ...}, "notes": [...], "from": ...}. Each
##                       loaded build is {"name", "build", "notes", "buildable"}. "from" says what was
##                       read: "file", "new", "bak" or "" (nothing). It never writes.
##   save_build(...)     adds a build, or with replace takes the place of the one with the same
##                       hull and name. {"err": "" or why, "replaced": null or the old entry,
##                       "aside": the side copies that hold what was set aside}. A stock fill is not written.
##   save_last(...)      keeps a build as the last used one of its hull. "" or why.
##   remove_build(...)   takes the build with that hull and stored name out. "" or why.
## A note is {"code", "slot", "part", "msg"}; price_changed and stats_changed also hold "old"
## and "new". The codes: hull_gone, part_gone, slot_gone, slot_changed, not_for_sale,
## part_twice, over_cap, price_changed, stats_changed, bad_name (a name a save would not take)
## and Fit's own code for its other errors. A build is buildable with no note but
## price_changed and stats_changed; a check never changes or drops a build. An entry whose
## values have the wrong types is BROKEN: it is not listed (the file note "broken") and stays
## in the file.
## Other file notes: newer, busy (there and cannot be opened), too_big, unreadable,
## copies_unreadable, from_new, from_bak.
## Beside the file stand <path>.bak (the file as it was before the last save that had one) and,
## only after a save that did not finish, <path>.new (what it was writing). When the file is
## missing or is not builds, a load reads <path>.new if that is whole, else <path>.bak.
## A save never writes over a newer, busy or too big file, or one that is JSON of the wrong
## shape. A file whose text is not JSON is first written whole to a new name (<path>.broken1,
## .broken2 and on; a side copy that holds the same bytes is used again) and then counts as
## missing; its bytes never go to .bak. A copy that is not builds is set aside the same way
## when a save cannot use the file. With no readable file a newer, busy or too big copy is not
## stepped over either; beside a readable file the copies are the save's to write over.
## A save reads the file (when there is none, what a load would read), changes the one entry,
## keeps everything else as read, writes <path>.new and reads it back whole, copies the file's
## bytes to <path>.bak and reads those back, checks the file and .new are still as expected,
## renames .new over the file and reads it once more: the engine's rename on Windows deletes
## the file before it moves the new one there. Every file call goes through _io, which lists it in io_log
## first (the test reads the list).
##
## WHO USES IT: ui/builds_panel.gd (StartScreen asks on() for its button), ui/hangar_ships.gd (the builds
## under the ship cards; ui/hangar.gd asks on() for Ctrl+B), tests/builds_file_check.gd and
## tests/builds_screen_check.gd.

## Where the builds are kept.
const PATH := "user://halcyon_builds.json"
## The version of the file.
const VERSION := 1
## The most saved builds one hull may have.
const MAX_PER_HULL := 8
## The longest name of a build.
const NAME_MAX := 24
## The most bytes a file may hold to be read.
const MAX_BYTES := 1048576
## What a save answers while the switch is off.
const OFF_ERR := "Saved builds are off"
## What a save answers for a build that may not be saved.
const BUILD_ERR := "This build cannot be saved"
## What a save answers when the file was replaced but cannot be read back: the save happened.
const UNCHECKED := "Saved, but the file could not be checked"
## The same for remove_build: the build is out of the file.
const REMOVED_UNCHECKED := "Removed, but the file could not be checked"
## Old part id -> new part id.
const ALIAS_PARTS := {}
## Old hull id -> new hull id.
const ALIAS_HULLS := {}
## The two maps as the functions take them.
const ALIASES := {"parts": ALIAS_PARTS, "hulls": ALIAS_HULLS}

## Every file call of this script, oldest first: ["r" or "w", path].
static var io_log: Array = []
## The test's seam: [op, path] pairs that _io answers as failed without touching the disk; ["short", path] cuts a
## write to that path in half. Nothing in the game sets it.
static var io_fail: Array = []
## The test's seam: called with (op, path) before each disk call, to act as another program. Nothing in the game sets it.
static var io_hook := Callable()
## The side copies (<path>.broken1 and on) the last save wrote.
static var aside: Array = []


## Is the switch saved_builds on for the person's team?
static func on() -> bool:
	return Game.variant_for(Game.human_team, "saved_builds") == "on"


## Every saved build of the file or of its copy (see _source), checked against today's tables. Never writes;
## with no file and no whole copy it is empty.
static func load_file(path: String = PATH, aliases: Dictionary = ALIASES) -> Dictionary:
	var out := {"builds": [], "last": {}, "notes": [], "from": ""}
	if not on():
		return out
	var found := _source(path)
	var read: Dictionary = found["read"]
	var from: String = found["from"]
	out["from"] = from
	if from == "new" or from == "bak":
		# First the file's own reason, when it has one, then which copy this is.
		var own: String = found["main"]["why"]
		if own != "":
			out["notes"].append(_note(own, "", "", _why_text(own)))
		out["notes"].append(_note("from_" + from, "", "", _why_text("from_" + from)))
	if read["why"] != "":
		out["notes"].append(_note(read["why"], "", "", _why_text(read["why"])))
		return out
	if from == "" and not (found["lost"] as Array).is_empty():
		out["notes"].append(_note("copies_unreadable", "", "", _why_text("copies_unreadable")))
	var top: Dictionary = read["top"]
	for raw: Variant in top["builds"]:
		var e := _entry(raw, aliases)
		if e.is_empty():
			out["notes"].append(_note("broken", "", "", "a saved build is broken and is not listed"))
		else:
			out["builds"].append(_loaded(e, true))
	var last := _rekey(top.get("last", {}), aliases["hulls"])
	for hull: String in last:
		var e := _entry(last[hull], aliases)
		if e.is_empty():
			out["notes"].append(_note("broken", "", "", "a last used build is broken and is not listed"))
		else:
			out["last"][hull] = _loaded(e, false)
	return out


## Save `build` under `name`. With `replace` it takes the place of the build with the same hull and name, which is
## returned in "replaced". "err" says why the save did not happen, "" when it did. "aside" lists the side copies
## it wrote of a file that could not be read.
static func save_build(name: String, build: Dictionary, replace: bool, path: String = PATH, aliases: Dictionary = ALIASES) -> Dictionary:
	aside = []
	var out := {"err": "", "replaced": null, "aside": aside}
	if not on():
		out["err"] = OFF_ERR
		return out
	var clean := name.strip_edges()
	if _bad_name(name, true):
		out["err"] = "A name is 1 to %d characters" % NAME_MAX
		return out
	var entry := _new_entry(clean, build, aliases)
	if entry.is_empty():
		out["err"] = BUILD_ERR
		return out
	var read := _read_to_save(path)
	if read["why"] != "":
		out["err"] = _why_text(read["why"])
		return out
	var top: Dictionary = read["top"]
	var builds: Array = top["builds"]
	var at := -1
	var count := 0
	for i in builds.size():
		var e := _entry(builds[i], aliases)
		if e.is_empty() or e["hull"] != entry["hull"]:
			continue
		count += 1
		if at < 0 and String(e["name"]).strip_edges() == clean:
			at = i
	if at >= 0 and not replace:
		out["err"] = "exists"
		return out
	if at < 0 and count >= MAX_PER_HULL:
		out["err"] = "A ship holds %d saved builds at most" % MAX_PER_HULL
		return out
	var old: Variant = null
	if at >= 0:
		old = builds[at]
		builds[at] = entry
	else:
		builds.append(entry)
	out["err"] = _write(path, read)
	if out["err"] in ["", UNCHECKED]:
		out["replaced"] = old
	return out


## Keep `build` as the last used build of its hull. "" when it was written, else why not; `aside` lists the side
## copies it wrote.
static func save_last(build: Dictionary, path: String = PATH, aliases: Dictionary = ALIASES) -> String:
	aside = []
	if not on():
		return OFF_ERR
	var title := str(build.get("name", ""))
	if _bad_name(title, false):
		return "A name is at most %d characters" % NAME_MAX
	var entry := _new_entry(title.strip_edges(), build, aliases)
	if entry.is_empty():
		return BUILD_ERR
	var read := _read_to_save(path)
	if read["why"] != "":
		return _why_text(read["why"])
	var top: Dictionary = read["top"]
	var last: Dictionary = top.get("last", {})
	for key: String in last.keys():
		if key != entry["hull"] and _id(key, aliases["hulls"]) == entry["hull"]:
			last.erase(key)
	last[entry["hull"]] = entry
	top["last"] = last
	return _write(path, read)


## Take the one saved build of `hull` (an old hull id is renamed by the aliases) whose stored name is `name`,
## an empty or over-long one included, out of the file; everything else is kept. "" when it was written, else
## why not; `aside` lists the side copies.
static func remove_build(name: String, hull: String, path: String = PATH, aliases: Dictionary = ALIASES) -> String:
	aside = []
	if not on():
		return OFF_ERR
	var read := _read_to_save(path)
	if read["why"] != "":
		return _why_text(read["why"])
	var builds: Array = read["top"]["builds"]
	var want := _id(hull, aliases["hulls"])
	for i in builds.size():
		var e := _entry(builds[i], aliases)
		if not e.is_empty() and e["hull"] == want and String(e["name"]) == name:
			builds.remove_at(i)
			var err := _write(path, read)
			return REMOVED_UNCHECKED if err == UNCHECKED else err
	return "That build is not in the file any more"


## The one place that touches the disk: the call is listed in io_log, then tried. "exists", "dir_exists",
## "make_dir", "write" and "rename" answer true or false; "size" the file's length, or -1 when it cannot be
## opened; "read" its bytes, or null. "rename" puts <path>.new over `path`.
static func _io(op: String, path: String, bytes: PackedByteArray = PackedByteArray()) -> Variant:
	io_log.append(["r" if op in ["exists", "size", "read", "dir_exists"] else "w", path])
	if io_hook.is_valid():
		io_hook.call(op, path)
	if io_fail.has([op, path]):
		if op == "read":
			return null
		if op == "size":
			return -1
		return false
	match op:
		"exists":
			return FileAccess.file_exists(path)
		"size":
			var f := FileAccess.open(path, FileAccess.READ)
			if f == null:
				return -1
			return f.get_length()
		"read":
			var f := FileAccess.open(path, FileAccess.READ)
			if f == null:
				return null
			return f.get_buffer(f.get_length())
		"dir_exists":
			return DirAccess.dir_exists_absolute(path)
		"make_dir":
			return DirAccess.make_dir_recursive_absolute(path) == OK
		"write":
			var f := FileAccess.open(path, FileAccess.WRITE)
			if f == null:
				return false
			f.store_buffer(bytes.slice(0, bytes.size() >> 1) if io_fail.has(["short", path]) else bytes)
			f.close()
			return true
		"rename":
			return DirAccess.rename_absolute(path + ".new", path) == OK
	return false


## One file as read: {"why": "", "top": its dictionary, "bytes": its bytes, "json": true}; a missing file is an
## empty one with null for bytes. Else "why" is "busy" (it is there and cannot be opened), "too_big" (over
## MAX_BYTES, not read), "newer" or "unreadable"; "json" is false for a text that is not JSON.
static func _read(path: String) -> Dictionary:
	if not _io("exists", path):
		return {"why": "", "top": {"v": VERSION, "builds": []}, "bytes": null, "json": true}
	var size: int = _io("size", path)
	if size > MAX_BYTES:
		return _answer("too_big", null, true)
	var bytes: Variant = null
	if size >= 0:
		bytes = _io("read", path)
	if bytes == null:
		return _answer("busy", null, true)
	var json := JSON.new()
	if json.parse((bytes as PackedByteArray).get_string_from_utf8()) != OK:
		return _answer("unreadable", bytes, false)
	var top: Variant = json.data
	if not (top is Dictionary) or not _is_number(top.get("v")):
		return _answer("unreadable", bytes, true)
	if float(top["v"]) > VERSION:
		return _answer("newer", bytes, true)
	if float(top["v"]) != VERSION or not (top.get("builds") is Array) or not (top.get("last", {}) is Dictionary):
		return _answer("unreadable", bytes, true)
	return {"why": "", "top": top, "bytes": bytes, "json": true}


## The _read answer of a file that cannot be used.
static func _answer(why: String, bytes: Variant, json: bool) -> Dictionary:
	return {"why": why, "top": {}, "bytes": bytes, "json": json}


## Is this a file or copy that nothing may step over or write over?
static func _stops(read: Dictionary) -> bool:
	return read["why"] in ["newer", "busy", "too_big"]


## What there is to read: the file, or, when it is missing or is not builds, <path>.new if that is whole, else
## <path>.bak if that is. {"read": the _read of what was chosen (the file's own when nothing was), "from":
## "file", "new", "bak" or "", "main": the file's own _read, "lost": the copies that are there and not builds}.
## A newer, busy or too big file or copy stops the search.
static func _source(path: String) -> Dictionary:
	var main := _read(path)
	var out := {"read": main, "from": "", "main": main, "lost": []}
	if main["why"] == "" and main["bytes"] != null:
		out["from"] = "file"
		return out
	if _stops(main):
		return out
	for copy: String in ["new", "bak"]:
		var read := _read(path + "." + copy)
		if _stops(read):
			out["read"] = read
			return out
		if read["why"] != "":
			out["lost"].append({"path": path + "." + copy, "bytes": read["bytes"]})
		elif read["bytes"] != null:
			out["read"] = read
			out["from"] = copy
			return out
	return out


## What a save starts from: {"why": "" or why it may not save, "top": the dictionary to change, "was": the
## file's bytes on disk (null with no file), "there": those bytes when they go to .bak (else null), "only":
## .new's bytes when that is the source and there is no file, so they are the only copy, else null, "aside":
## the {"path", "bytes"} to keep under a new name first}. A file that is not JSON is set aside and counts as
## missing; a copy that is there and is not builds is set aside too.
static func _read_to_save(path: String) -> Dictionary:
	var main := _read(path)
	var was: Variant = main["bytes"]
	var junk: bool = main["why"] == "unreadable" and not main["json"]
	var out := {"why": main["why"], "top": main["top"], "was": was, "there": was, "only": null, "aside": []}
	if not (junk or (main["why"] == "" and was == null)):
		return out
	var found := _source(path)
	var read: Dictionary = found["read"]
	if _stops(read):
		out["why"] = read["why"]
		return out
	out["why"] = ""
	out["there"] = null
	out["aside"] = found["lost"]
	if found["from"] == "":
		out["top"] = {"v": VERSION, "builds": []}
	else:
		out["top"] = read["top"]
		if found["from"] == "new":
			out["only"] = read["bytes"]
	if junk:
		out["aside"].push_front({"path": path, "bytes": was})
	return out


## Write `bytes` to `path` and read them back: true when they are there whole.
static func _write_whole(path: String, bytes: PackedByteArray) -> bool:
	return _io("write", path, bytes) and _io("read", path) == bytes


## Write `read`'s builds (see _read_to_save): what is to be set aside first, then <path>.new, then the file's bytes
## to <path>.bak, each read back, and only then .new renamed over `path`. "" when done, else why not. The file is
## compared before the rename (another save may have been there) and after it (it holds this save). The engine's
## rename on Windows deletes the target before it moves the new file there, so when the move then fails the old
## bytes are written back.
static func _write(path: String, read: Dictionary) -> String:
	var top: Dictionary = read["top"]
	top["v"] = VERSION
	var bytes := JSON.stringify(top, "\t", false).to_utf8_buffer()
	if bytes.size() > MAX_BYTES:
		return "Too many saved builds for the file"
	var was: Variant = read["was"]
	var there: Variant = read["there"]
	var dir := path.get_base_dir()
	if not _io("dir_exists", dir) and not _io("make_dir", dir):
		return "The folder for saved builds could not be made"
	# What is about to be written over and is not builds is kept under a new name, never over an old one; a
	# side copy that already holds these bytes is used as it is (a save that fails each time makes one, not many).
	for lost: Dictionary in read["aside"]:
		var n := 1
		var held := false
		while _io("exists", path + ".broken%d" % n):
			if _io("read", path + ".broken%d" % n) == lost["bytes"]:
				held = true
				break
			n += 1
		var kept := path + ".broken%d" % n
		if not held and not _write_whole(kept, lost["bytes"]):
			return "The unreadable file could not be set aside"
		aside.append(kept)
	# No file, and .new holds the only copy of these builds: keep it in .bak before .new is written over.
	if read["only"] != null and not _write_whole(path + ".bak", read["only"]):
		return "The saved builds file could not be backed up"
	if not _write_whole(path + ".new", bytes):
		return "The saved builds file could not be written"
	if there != null and not _write_whole(path + ".bak", there):
		return "The saved builds file could not be backed up"
	var now: Variant = null
	if _io("exists", path):
		now = _io("read", path)
		if now == null:
			return "The saved builds file is in use and cannot be opened"
	# .new is asked once more as well: another game saving now may have written its own over it. This narrows
	# the gap only; there is no lock.
	if now != was or _io("read", path + ".new") != bytes:
		return "The saved builds file changed while saving; nothing was replaced"
	if not _io("rename", path):
		if was != null and not _io("exists", path) and not _write_whole(path, was):
			return "The saved builds file could not be replaced or put back; the next load reads the new builds from their copy"
		return "The saved builds file could not be replaced"
	var after: Variant = _io("read", path)
	if after == null:
		return UNCHECKED
	if after != bytes:
		return "The saved builds file does not hold this save"
	return ""


## The words of a file note, and of a save's refusal, for one "why".
static func _why_text(why: String) -> String:
	match why:
		"newer":
			return "The saved builds file is from a newer version of the game"
		"busy":
			return "The saved builds file is in use and cannot be opened"
		"too_big":
			return "The saved builds file is too big to be read"
		"copies_unreadable":
			return "The saved builds file is missing and its copies cannot be read"
		"from_new":
			return "These builds are read from the copy of your builds that the last save wrote"
		"from_bak":
			return "These builds are read from an older copy of your builds"
	return "The saved builds file cannot be read"


## An entry of the file with its ids renamed, or {} when it is broken (a value of the wrong type, or a
## fitted part with no saved price or stats).
static func _entry(raw: Variant, aliases: Dictionary) -> Dictionary:
	if not (raw is Dictionary):
		return {}
	var d: Dictionary = raw
	if not (d.get("name") is String and d.get("hull") is String and d.get("parts") is Dictionary and d.get("order") is Array
			and d.get("price") is Dictionary and d.get("stats") is Dictionary):
		return {}
	var price: Dictionary = d["price"]
	if not (_texts((d["parts"] as Dictionary).values()) and _texts(d["order"]) and _is_number(price.get("hull")) and price.get("parts") is Dictionary):
		return {}
	var swap: Dictionary = aliases["parts"]
	var parts := _renamed_parts(d["parts"], swap)
	var order := _renamed_order(d["order"], swap)
	var hull := _id(d["hull"], aliases["hulls"])
	var prices := _rekey(price["parts"], swap)
	var stats := _rekey(d["stats"], swap)
	for pid: String in _fitted(hull, parts).values():
		if not _is_number(prices.get(pid)) or not (stats.get(pid) is Dictionary):
			return {}
		for v: Variant in (stats[pid] as Dictionary).values():
			if not _is_number(v):
				return {}
	return {"name": d["name"], "hull": hull, "parts": parts, "order": order, "price": {"hull": price["hull"], "parts": prices}, "stats": stats}


## The entry for `build` as it is written today, or {} when the build may not be saved (it is not buildable,
## or a part found no slot).
static func _new_entry(name: String, build: Dictionary, aliases: Dictionary) -> Dictionary:
	if not (build.get("unplaced", []) as Array).is_empty():
		return {}
	if not (build.get("hull") is String and build.get("parts") is Dictionary and build.get("order", []) is Array):
		return {}
	if not (_texts((build["parts"] as Dictionary).values()) and _texts(build.get("order", []))):
		return {}
	var hull := _id(build["hull"], aliases["hulls"])
	if not Ships.HANGAR_LIST.has(hull):
		return {}
	var parts := _renamed_parts(build["parts"], aliases["parts"])
	var order := _renamed_order(build.get("order", []), aliases["parts"])
	# A slot filled with its own stock is left out: the file holds no stock id, as a hull's stock may change.
	var stock := _stock(hull)
	for sid: String in parts.keys():
		if parts[sid] != "" and parts[sid] == String(stock.get(sid, "")):
			order.erase(parts[sid])
			parts.erase(sid)
	var prices := {}
	var stats := {}
	for pid: String in _fitted(hull, parts).values():
		if not Parts.ROWS.has(pid):
			return {}
		prices[pid] = Parts.price_for(pid, hull)
		stats[pid] = (Parts.ROWS[pid]["stats"] as Dictionary).duplicate()
	var entry := {"name": name, "hull": hull, "parts": parts, "order": order, "price": {"hull": float(Ships.HULLS[hull]["price"]), "parts": prices}, "stats": stats}
	if not _check(entry).is_empty():
		return {}
	return entry


## A read entry as load_file gives it. `needed`: its name may not be empty (see _bad_name).
static func _loaded(e: Dictionary, needed: bool) -> Dictionary:
	var build := {"v": 1, "hull": e["hull"], "parts": e["parts"], "order": e["order"], "name": e["name"], "role": "ship", "tags": []}
	var notes := _check(e)
	if _bad_name(e["name"], needed):
		notes.append(_note("bad_name", "", "", "the name is one a save would not take"))
	var buildable := true
	for n: Dictionary in notes:
		if n["code"] != "price_changed" and n["code"] != "stats_changed":
			buildable = false
	return {"name": e["name"], "build": build, "notes": notes, "buildable": buildable}


## The notes of an entry against today's hulls, parts, slots, shop and prices.
static func _check(e: Dictionary) -> Array:
	var hull: String = e["hull"]
	if not Ships.HANGAR_LIST.has(hull):
		return [_note("hull_gone", "", "", "the ship %s is gone" % hull)]
	var notes: Array = []
	var wave := Game.variant_for(Game.human_team, "parts_wave") == "on"
	var guns := PilotProfileShop.guns_switch_on(Game.human_team)
	var fitted := _fitted(hull, e["parts"])
	var seen := {}   # part id -> the first slot that holds it
	for sid: String in fitted:
		var pid: String = fitted[sid]
		if not Parts.ROWS.has(pid):
			notes.append(_note("part_gone", sid, pid, "the part %s is gone" % pid))
		elif not Parts.for_sale_to(pid, wave, guns):
			notes.append(_note("not_for_sale", sid, pid, "the part %s is not for sale" % pid))
		if seen.has(pid):
			notes.append(_note("part_twice", sid, pid, "the part %s is in two slots" % pid))
		else:
			seen[pid] = sid
	# A part that is gone takes no place: it is left out when the build is opened.
	if fitted.values().filter(func(pid: String) -> bool: return Parts.ROWS.has(pid)).size() > Modules.MAX_PER_SHIP:
		notes.append(_note("over_cap", "", "", "a ship holds %d parts at most" % Modules.MAX_PER_SHIP))
	var errors: Array = Fit.validate({"hull": hull, "parts": e["parts"], "order": e["order"]})["errors"]
	for err: Dictionary in errors:
		var code: String = err["code"]
		var msg: String = err["msg"]
		if code == "unknown_part":
			continue   # part_gone says it
		if code == "slot_missing":
			code = "slot_gone"
		elif code in ["wrong_kind", "too_big", "mount_type"]:
			code = "slot_changed"
		elif code == "wrong_hull":
			# A paid gun on a hull outside its list: the shop's words.
			code = "slot_changed"
			msg = Parts.fit_blocker(err["part"], hull)
		notes.append(_note(code, err["slot"], err["part"], msg))
	var price: Dictionary = e["price"]
	var hull_price := float(Ships.HULLS[hull]["price"])
	if float(price["hull"]) != hull_price:
		notes.append(_change("price_changed", "", "", "the ship's price changed", price["hull"], hull_price))
	for pid: String in seen:
		if not Parts.ROWS.has(pid):
			continue
		var today := Parts.price_for(pid, hull)
		if float(price["parts"][pid]) != today:
			notes.append(_change("price_changed", seen[pid], pid, "the price of %s changed" % pid, price["parts"][pid], today))
		var now: Dictionary = Parts.ROWS[pid]["stats"]
		if not _same(e["stats"][pid], now):
			notes.append(_change("stats_changed", seen[pid], pid, "what %s does changed" % pid, e["stats"][pid], now.duplicate()))
	return notes


## Slot id -> the hull's own stock in it; {} for a hull that is not in the table.
static func _stock(hull: String) -> Dictionary:
	var out := {}
	if Ships.HULLS.has(hull):
		for slot: Dictionary in Ships.HULLS[hull]["slots"]:
			out[slot["id"]] = slot["stock"]
	return out


## Is `title` a name a save would not take? `needed`: a saved build must have one, a last used build need not.
static func _bad_name(title: String, needed: bool) -> bool:
	var clean := title.strip_edges()
	return (needed and clean == "") or clean.length() > NAME_MAX or _has_control(title)


## The fitted parts of a slot -> part id dictionary: without the emptied slots and the hull's own stock.
static func _fitted(hull: String, parts: Dictionary) -> Dictionary:
	var stock := _stock(hull)
	var out := {}
	for sid: String in parts:
		var pid: String = parts[sid]
		if pid != "" and pid != String(stock.get(sid, "")):
			out[sid] = pid
	return out


## Do two stats dictionaries hold the same keys and (about) the same numbers?
static func _same(a: Dictionary, b: Dictionary) -> bool:
	if a.size() != b.size():
		return false
	for key: String in b:
		if not a.has(key) or not is_equal_approx(float(a[key]), float(b[key])):
			return false
	return true


## `id` under its new name.
static func _id(id: String, map: Dictionary) -> String:
	return String(map.get(id, id))


## `d` with its keys renamed; where an old and a current key meet, the current one's value wins.
static func _rekey(d: Dictionary, map: Dictionary) -> Dictionary:
	var out := {}
	for key: String in d:
		var id := _id(key, map)
		if id != key and d.has(id):
			continue
		out[id] = d[key]
	return out


## A slot -> part id dictionary with the part ids renamed.
static func _renamed_parts(parts: Dictionary, map: Dictionary) -> Dictionary:
	var out := {}
	for sid: String in parts:
		out[sid] = _id(parts[sid], map)
	return out


## A list of part ids, renamed.
static func _renamed_order(order: Array, map: Dictionary) -> Array:
	var out: Array = []
	for pid: String in order:
		out.append(_id(pid, map))
	return out


## Is every value a text?
static func _texts(values: Array) -> bool:
	return values.all(func(v: Variant) -> bool: return v is String)


## Is `v` a number?
static func _is_number(v: Variant) -> bool:
	return typeof(v) == TYPE_FLOAT or typeof(v) == TYPE_INT


## Does `text` hold a control character?
static func _has_control(text: String) -> bool:
	for i in text.length():
		var c := text.unicode_at(i)
		if c < 32 or (c >= 127 and c < 160):
			return true
	return false


## One note of a check.
static func _note(code: String, slot: String, part: String, msg: String) -> Dictionary:
	return {"code": code, "slot": slot, "part": part, "msg": msg}


## A note of something that changed since the save: the old value and today's.
static func _change(code: String, slot: String, part: String, msg: String, was: Variant, now: Variant) -> Dictionary:
	return {"code": code, "slot": slot, "part": part, "msg": msg, "old": was, "new": now}
