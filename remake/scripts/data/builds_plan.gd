class_name BuildsPlan
extends RefCounted
## WHAT THIS IS: the plain functions behind the Saved builds screen: which parts a place of a
## ship offers, why a pick is refused, what a planned build changes against the stock ship, the
## next free name, and what opening a saved build sets; and behind the hangar's pinned plan: the
## state of the ship and of each part of a saved build. No file and no screen; nothing is changed.
##
## HOW IT WORKS: a build in the making is `picks`, slot id -> part id; a slot that holds
## Nothing is left out (never written "", which would take the stock gun or drive away). The
## rules of the shop are asked of the shop's own functions (PilotProfileShop, Parts), so their
## words are never copied. `wave` and `guns` are the buyer's switches parts_wave and gun_parts.
##
## WHO USES IT: ui/builds_panel.gd, ui/start_screen.gd (key_is), ui/hangar.gd (key_is),
## ui/hangar_ships.gd (plan_lines) and tests/builds_screen_check.gd.

## The player's word for each stat a part changes (Fit.apply's keys).
const STAT_WORDS := {
	"speed_pct": "Top speed", "accel_pct": "Acceleration", "turn_pct": "Turn rate", "drift_pct": "Drift",
	"hull_pct": "Hull", "shield_pct": "Shields", "shield_regen_pct": "Shield regeneration",
	"shield_delay": "Shield refill delay", "energy_pct": "Energy pool", "energy_regen_pct": "Energy recharge",
	"damage_pct": "Weapon damage", "boost_pct": "Boost power", "vision_pct": "Vision range",
	"vision_add": "Vision range", "repair_drones": "Repair drones", "aura": "Bonus for nearby allies",
}


## Is the key event `k` one of the keys of row `id` of the key list's mode `mode`? Ctrl and Shift must match
## exactly.
static func key_is(k: InputEventKey, mode: String, id: String) -> bool:
	var code := int(k.physical_keycode) if int(k.physical_keycode) != 0 else int(k.keycode)
	for text: String in KeyMap.effective_keys(mode, id):
		var p := KeyCodes.parse(text)
		if not bool(p["mouse"]) and int(p["code"]) == code and bool(p["ctrl"]) == k.ctrl_pressed and bool(p["shift"]) == k.shift_pressed:
			return true
	return false


## The part ids that slot `slot_id` of `hull` offers this buyer: for sale, of the slot's kind, size and mount
## type, allowed on the hull, and not one of `held` (the parts in the other slots).
static func choices(hull: String, slot_id: String, wave: bool, guns: bool, held: Array = []) -> Array:
	var out: Array = []
	for slot: Dictionary in Ships.HULLS[hull]["slots"]:
		if String(slot["id"]) != slot_id:
			continue
		var types: Array = slot["types"]
		for pid: String in Parts.shop_order(wave, guns):
			var row: Dictionary = Parts.ROWS[pid]
			if not Parts.for_sale_to(pid, wave, guns) or held.has(pid) or Parts.fit_blocker(pid, hull) != "":
				continue
			if String(row["kind"]) != String(slot["kind"]) or int(row["size"]) > int(slot["size"]):
				continue
			if row.has("mount_types") and not types.is_empty() and not (row["mount_types"] as Array).any(func(t: String) -> bool: return types.has(t)):
				continue
			out.append(pid)
	return out


## The slots of `hull` that offer this buyer at least one part.
static func slots(hull: String, wave: bool, guns: bool) -> Array:
	return (Ships.HULLS[hull]["slots"] as Array).filter(func(slot: Dictionary) -> bool: return not choices(hull, slot["id"], wave, guns).is_empty())


## Why part `pid` may not join the parts `others` on `hull` ("" when it may): the shop's rules in the shop's
## order and words, then the two-part count in the Parts card's words. `kept`: the pilot's parts stay theirs (the
## switch kept_parts), so the shop's words say to take the held part off.
static func refusal(hull: String, others: Array, pid: String, kept: bool = false) -> String:
	var why := PilotProfileShop.core_blocker_for(hull, others, pid, kept)
	if why == "":
		why = PilotProfileShop.utility_blocker_for(hull, others, pid, kept)
		# As in the shop: a ship already full of parts says the count's words, not the slot's.
		if why != "" and PilotProfileShop.count_speaks(hull, others):
			why = ""
	if why == "":
		why = PilotProfileShop.gun_blocker_for(others, pid, kept)
	if why == "" and others.size() >= Modules.MAX_PER_SHIP:
		why = "ship already has %d parts" % Modules.MAX_PER_SHIP
	return why


## [line, "better" | "worse" | ""] for everything `build` changes against the stock ship.
static func changes(build: Dictionary) -> Array:
	var out: Array = []
	var stats: Dictionary = Fit.apply(build)["stats"]
	for key: String in stats:
		var v := float(stats[key])
		if is_zero_approx(v):
			continue
		var line := String(STAT_WORDS.get(key, key))
		if key.ends_with("_pct"):
			line += " %+d%%" % roundi(v * 100.0)
		elif key == "shield_delay":
			line += " %+d s" % roundi(v)
		elif key != "aura":
			line += " %+d" % roundi(v)
		# A longer wait before the shields refill is the one rise that is a loss.
		out.append([line, "better" if (v > 0.0) != (key == "shield_delay") else "worse"])
	for pid: String in Fit.parts_in_order(build):
		var row: Dictionary = Parts.ROWS[pid]
		if Parts.GUNS.has(pid):
			for slot: Dictionary in Ships.HULLS[build["hull"]]["slots"]:
				if String(slot["kind"]) == "gun":
					out.append(["Gun: %s instead of %s. %s" % [row["label"], Weapons.WEAPONS[String(slot["stock"])]["label"], row["blurb"]], ""])
					break
		if row.has("adds_mount"):
			out.append(["Adds a gun: %s" % row["label"], "better"])
	if Fit.grants_boost(build):
		out.append(["Adds boost (Shift)", "better"])
	return out


## "<label> <lowest free number>", free among the names `taken`.
static func next_name(label: String, taken: Array) -> String:
	var used := taken.map(func(t: String) -> String: return t.strip_edges())
	var n := 1
	while used.has("%s %d" % [label, n]):
		n += 1
	return "%s %d" % [label, n]


## What opening the loaded entry `entry` (BuildsFile.load_file) sets: {"picks", "order", "lines"}. A saved part
## is set only when its slot still offers it and the shop's rules allow it beside the ones before it; "lines"
## are the load notes in player words and then every part left out.
static func open(entry: Dictionary, wave: bool, guns: bool) -> Dictionary:
	var build: Dictionary = entry["build"]
	var hull: String = build["hull"]
	var lines: Array = entry["notes"].map(func(n: Dictionary) -> String: return note_words(n, hull))
	var saved: Dictionary = build["parts"]
	var picks := {}
	var order: Array = []
	for sid: String in _saved_slots(build):
		var pid: String = saved[sid]
		if choices(hull, sid, wave, guns, picks.values()).has(pid) and refusal(hull, picks.values(), pid) == "":
			picks[sid] = pid
			order.append(pid)
		else:
			lines.append("Left out: %s" % _label(pid))
	return {"picks": picks, "order": order, "lines": lines}


## The slots of saved `build` that hold a part of its own (not empty, not the stock one), in the order bought.
static func _saved_slots(build: Dictionary) -> Array:
	var saved: Dictionary = build["parts"]
	var bought: Array = build["order"]
	var slots_of: Array = Ships.HULLS[build["hull"]]["slots"]
	var sids: Array = saved.keys().filter(func(sid: String) -> bool: return saved[sid] != "" and not slots_of.any(func(s: Dictionary) -> bool: return s["id"] == sid and s["stock"] == saved[sid]))
	sids.sort_custom(func(a: String, b: String) -> bool: return bought.find(saved[a]) < bought.find(saved[b]))
	return sids


## Do this pilot's paid parts stay with them: the switch kept_parts is on for their team and the record has the store
## (a game without kept parts has no such field, and get() answers null)?
static func _keeps(profile: Object) -> bool:
	var word := Game.variant_for(profile.get("team"), "kept_parts")
	return (word == "on" or word == "on_full") and profile.get("kept") is Dictionary


## Does this pilot own `part` for a ship of `hull`'s size (the kept parts' store: size -> {"owned": {part id: ...}})?
static func owned(profile: Object, hull: String, part: String) -> bool:
	if not _keeps(profile):
		return false
	var entry: Dictionary = (profile.get("kept") as Dictionary).get(Ships.size_of(hull), {})
	return (entry.get("owned", {}) as Dictionary).has(part)


## The lines under a pinned `build`: its ship, then each of its parts, each judged alone against today's credits.
## `loadout` is [the chosen ship, its fitted parts] (the flying ship's in flight). The first that is true: locked;
## fitted; owned (with why it cannot go on); the shop's reason; short; buy.
static func plan_lines(profile: PilotProfile, ts: TeamState, build: Dictionary, loadout: Array) -> PackedStringArray:
	var hull: String = build["hull"]
	var chosen: bool = loadout[0] == hull
	var held: Array = loadout[1] if chosen else []
	var keeps := _keeps(profile)
	# With kept_parts on, another ship is not bare: it comes with the wanted parts of its size that it can carry.
	if keeps and not chosen:
		var size_entry: Dictionary = (profile.get("kept") as Dictionary).get(Ships.size_of(hull), {})
		held = KeptParts.chosen(size_entry.get("order", []), hull)
	var parts: Array = [""]   # "" stands for the ship
	for sid: String in _saved_slots(build):
		parts.append(build["parts"][sid])
	var out := PackedStringArray()
	for pid: String in parts:
		var state := ""
		if not profile.hull_unlocked(hull, ts):
			state = "Locked: needs %s" % Tech.ship_unlock_label(hull)
		elif chosen and (pid == "" or held.has(pid)):
			state = "Fitted"
		elif pid == "":
			# The trade-in as the ship's card counts it.
			var refund := 0.0
			if profile.hull_id != "":
				refund = float(Ships.HULLS[profile.hull_id]["price"]) * Rules.HULL_TRADE_IN
				if not _keeps(profile):
					for mid: String in profile.modules:
						refund += Parts.price_for(mid, profile.hull_id) * Rules.MODULE_TRADE_IN
			state = _money(profile.pay_price(float(Ships.HULLS[hull]["price"])), profile.credits, refund)
		else:
			var mine := owned(profile, hull, pid)
			var why := ""
			if not Parts.ROWS.has(pid):
				why = note_words({"code": "part_gone", "part": pid}, hull)
			elif not mine and not Parts.for_sale_to(pid, profile.shop.wave_on(), profile.shop.guns_on()):
				why = Parts.RETURNING_REFUSAL
			else:
				why = Parts.fit_blocker(pid, hull)
				# A part that comes with the ship is not judged against itself.
				if why == "" and not held.has(pid):
					why = refusal(hull, held, pid, keeps)
			if mine:
				state = "Owned" if why == "" else "Owned, %s" % why
			elif why != "":
				state = "Locked: %s" % why
			else:
				state = _money(profile.pay_price(Parts.price_for(pid, hull)), profile.credits)
		out.append("%s: %s" % [String(Ships.HULLS[hull]["label"]) if pid == "" else _label(pid), state])
	return out


## What `price` less the trade-in `refund` asks of `credits`: "Buy for N", "N short", or, when nothing is to pay, the
## ship card's words "Free" and "you get N back".
static func _money(price: float, credits: float, refund: float = 0.0) -> String:
	var net := price - refund
	if net <= 0.0:
		return "you get %d back" % int(-net) if refund > 0.0 else "Free"
	return "%d short" % int(ceil(net - credits)) if credits < net else "Buy for %d" % int(net)


## One load note of BuildsFile in player words.
static func note_words(n: Dictionary, hull: String) -> String:
	var pid: String = n["part"]
	var part := _label(pid)
	match String(n["code"]):
		"price_changed":
			return "%s cost %d, now %d" % ["The ship" if pid == "" else part, int(n["old"]), int(n["new"])]
		"stats_changed":
			return "%s has changed: %s" % [part, Parts.ROWS[pid]["blurb"]]
		"part_gone":
			return "The part %s is gone" % pid
		"slot_gone":
			return "%s: the ship no longer has its place" % part
		"not_for_sale":
			return "%s is not for sale" % part
		"part_twice":
			return "%s was in two places" % part
		"over_cap":
			return "A ship holds %d parts at most" % Modules.MAX_PER_SHIP
		"empty_core_or_active":
			return "A place that must not be empty was empty"
		"bad_name":
			return "This name cannot be saved again"
	if Parts.ROWS.has(pid) and Parts.fit_blocker(pid, hull) != "":
		return "%s: %s" % [part, Parts.fit_blocker(pid, hull)]
	return "%s no longer fits its place" % part


## A part's name for players; a part that is gone keeps its id.
static func _label(pid: String) -> String:
	return String(Parts.ROWS[pid]["label"]) if Parts.ROWS.has(pid) else pid
