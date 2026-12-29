class_name KeptParts
extends RefCounted
## WHAT THIS IS: the store of the switch kept_parts (off by default): a part a pilot paid for stays theirs, for ships
## of that size, until the match ends. The ship is still lost at death, with everything else.
##
## HOW IT WORKS: PilotProfile.kept holds one entry per ship size (Ships.size_of) that the pilot bought a part for:
## "owned" (part id -> {"paid": whole credits, "flown": bool}, its keys in the order bought: only a buy adds one, only a
## sale or an undo takes one out) and "order" (the wanted part ids, the one fitted longest ago first). PilotProfile.modules
## stays what it was, the parts fitted to the chosen hull, so a waiting part is not in it. A next ship of that size gets
## its parts back free (refit()), as far as it can carry them (chosen()). A part is sold by sell() and, with the ledger in
## the hangar (hangar_ledger), an unflown one is taken back by undo(). Each buy, sale and undo is also filed in
## PilotProfile.kept_log, which the game never reads (tests/ai_packet.gd does). The words "on" and "on_full" switch it on,
## any other word is "off"; it is read by team. A crew never holds a part here.
##
## WHO USES IT: PilotProfileShop (buying, fitting, taking off, a new hull), HumanCmd ("sell_part", "undo"), WorldHangar
## (a launch marks the fitted parts flown), ShipWreck (the escape Scout), MatchRules (the words at a death), Ship and
## PilotProfile (what a ship is worth), the hangar and help screens, and both match fingerprints (marks()).


## Is the switch on for team `team`?
static func on(team: int) -> bool:
	var word := Game.variant_for(team, "kept_parts")
	return word == "on" or word == "on_full"


## Does record `p` keep its parts? A pilot does, person or computer, with the switch on for their team; a crew never.
static func holds(p: PilotProfile) -> bool:
	return not p.is_crew and on(p.team)


## The entry of `p`'s store for ship size `size`, or an empty Dictionary.
static func _entry(p: PilotProfile, size: int) -> Dictionary:
	return p.kept.get(size, {})


## The parts `p` owns for the size of hull `hull`: id -> {"paid", "flown"}, in the order bought. Empty with no hull,
## with the switch off and for a crew.
static func owned(p: PilotProfile, hull: String) -> Dictionary:
	if hull == "" or not holds(p):
		return {}
	return _entry(p, Ships.size_of(hull)).get("owned", {})


## Is a part wanted for the size of hull `hull`, that is, would the next ship of that size be given one? False with no
## hull, with the switch off and for a crew.
static func wants(p: PilotProfile, hull: String) -> bool:
	if hull == "" or not holds(p):
		return false
	return not (_entry(p, Ships.size_of(hull)).get("order", []) as Array).is_empty()


## The shop sold part `id` to `p` for the chosen hull, for `paid` whole credits: it is owned and the newest wanted.
static func bought(p: PilotProfile, id: String, paid: int) -> void:
	var size := Ships.size_of(p.hull_id)
	if not p.kept.has(size):
		p.kept[size] = {"owned": {}, "order": []}
	p.kept[size]["owned"][id] = {"paid": paid, "flown": false}
	put_on(p, id)
	_file(p, id, "bought", paid)


## Owned part `id` was fitted: it is the newest wanted part of the chosen hull's size.
static func put_on(p: PilotProfile, id: String) -> void:
	var order: Array = _entry(p, Ships.size_of(p.hull_id)).get("order", [])
	order.erase(id)
	order.append(id)


## Part `id` was taken off: still owned, no longer wanted.
static func take_off(p: PilotProfile, id: String) -> void:
	(_entry(p, Ships.size_of(p.hull_id)).get("order", []) as Array).erase(id)


## Can hull `hull`, carrying the parts `held`, carry part `id` too? The shop's own rules, but for the count.
static func _carries(hull: String, held: Array, id: String) -> bool:
	return Parts.fit_blocker(id, hull) == "" and PilotProfileShop.core_blocker_for(hull, held, id) == "" \
		and PilotProfileShop.utility_blocker_for(hull, held, id) == "" and PilotProfileShop.gun_blocker_for(held, id) == ""


## Which of the wanted parts go on hull `hull`. `order` is the wanted ids, the one fitted longest ago first; the answer
## keeps that order and holds at most Modules.MAX_PER_SHIP of them, each one the hull can carry beside those kept.
## They are tried from the newest to the oldest, so a part that waited never pushes out a part fitted since (this one
## function holds that rule).
static func chosen(order: Array, hull: String) -> Array[String]:
	var out: Array[String] = []
	for i in range(order.size() - 1, -1, -1):
		var id := String(order[i])
		if out.size() < Modules.MAX_PER_SHIP and _carries(hull, out, id):
			out.push_front(id)
	return out


## A new hull: fit the owned, wanted parts of its size again, free. Nothing is sold and no credits move.
static func refit(p: PilotProfile) -> void:
	if p.hull_id == "" or not holds(p):
		return
	var back := chosen(_entry(p, Ships.size_of(p.hull_id)).get("order", []), p.hull_id)
	p.modules.assign(back)
	if not back.is_empty():
		Game.count_usage("kept_refit:team%d" % p.team, back.size())


## A launch: the fitted parts have flown from now on. The wanted parts that are not on the ship are counted as waiting.
static func launched(p: PilotProfile) -> void:
	if p.hull_id == "" or not holds(p):
		return
	var entry := _entry(p, Ships.size_of(p.hull_id))
	if entry.is_empty():
		return
	var waiting := 0
	for id: String in entry["order"]:
		if not p.modules.has(id):
			waiting += 1
	if waiting > 0:
		Game.count_usage("kept_waiting:team%d" % p.team, waiting)
	for id: String in p.modules:
		if entry["owned"].has(id):
			entry["owned"][id]["flown"] = true


## Sell owned part `id` of the chosen hull's size: all it cost if it has not flown, else half (Ledger.refund). Returns ""
## or why not. The caller (HumanCmd) has already asked that the pilot is docked or waiting to respawn.
static func sell(p: PilotProfile, id: String) -> String:
	var part: Dictionary = owned(p, p.hull_id).get(id, {})
	if part.is_empty():
		## DRAFT.
		return "You do not own that part"
	_give_up(p, id, Ledger.refund(int(part["paid"]), bool(part["flown"])))
	Game.count_usage("kept_sold:team%d" % p.team)
	return ""


## Take back the newest part of the chosen hull's size that has not flown, at all it cost. Returns "" or "Nothing to undo".
static func undo(p: PilotProfile) -> String:
	var parts := owned(p, p.hull_id)
	var ids := parts.keys()
	ids.reverse()
	for id: String in ids:
		if not parts[id]["flown"]:
			_give_up(p, id, int(parts[id]["paid"]))
			return ""
	return "Nothing to undo"


## Part `id` of the chosen hull's size is no longer `p`'s: off the ship, out of the store, and `back` credits paid.
static func _give_up(p: PilotProfile, id: String, back: int) -> void:
	var entry := _entry(p, Ships.size_of(p.hull_id))
	(entry["owned"] as Dictionary).erase(id)
	(entry["order"] as Array).erase(id)
	p.modules.erase(id)
	p.credits += back
	_file(p, id, "sold", back)


## One line of the record's own log: what happened to which part, for how many credits.
static func _file(p: PilotProfile, id: String, kind: String, credits: int) -> void:
	p.kept_log.append({"part": id, "kind": kind, "credits": credits})


## The match fingerprints' parts: one per pilot and size with an owned part (the owned ids in the order bought, each with
## what it cost and whether it flew; the wanted order; the fitted parts), none while nothing is owned.
static func marks(w: World) -> PackedStringArray:
	var out := PackedStringArray()
	for p: PilotProfile in w.profiles:
		var sizes := p.kept.keys()
		sizes.sort()
		for size: int in sizes:
			var parts: Dictionary = p.kept[size]["owned"]
			if parts.is_empty():
				continue
			var words := PackedStringArray()
			for id: String in parts:
				words.append("%s=%d%s" % [id, parts[id]["paid"], "f" if parts[id]["flown"] else ""])
			out.append("kept:%s:%d:%s:%s:%s" % [p.callsign, size, ",".join(words), ",".join(PackedStringArray(p.kept[size]["order"])), ",".join(PackedStringArray(p.modules))])
	return out
