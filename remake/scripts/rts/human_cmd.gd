class_name HumanCmd
extends RefCounted
## WHAT THIS IS: the one door for everything the human does on a screen that changes the match
## but is not an order of the Admiral's queue and not a flight control: buying a ship, a wingman, gear or a
## repair kit in the hangar, selling a slot, fitting a module, launching, a hyperspace launch.
## The hangar screens call run() instead of the shop and the launch directly. The point is that
## the match recorder can write each command down (a `b` line of the match log, with the tick
## it was given) and a replay can give the same command again at the same moment.
##
## HOW IT WORKS: run(world, kind, args) does the command for the human pilot (World.human) and
## returns "" or the reason it was refused, exactly what the function it calls returns. Then it
## tells the order queue (OrderQueue.record_command) so that the log gets its line. The commands:
##   buy_hull <id>        PilotProfile.buy_hull        sell_slot <i> [1]  PilotProfile.sell_slot (with 1: one kit of the stack)
##   buy_gear <id>        PilotProfile.buy_gear        toggle_module <id> PilotProfile.toggle_module
##   buy_kit              PilotProfile.buy_kit         undo               the newest part purchase (see below)
##   upgrade_gear <i>     GearMk2Feature.upgrade       launch             World.launch
##   sell_part <id>       KeptParts.sell (the switch kept_parts, docked or waiting to respawn)
##   hyperspace <uid>     World.hyperspace_launch to the repair bay or turret with that unit id
##   buyback              BuybackFeature.press
##   buy_wing <hull>      Squads.buy_wingman           sell_wing <place>  Squads.sell_wingman
##   call_wing <hull>     Squads.call_wing (a flying pilot calls a wingman out from the mothership)
##   vote <yes> <inside>  SurrenderFeature.set_vote for the human's team (1 = yes, 0 = no; <inside> is 1 for an
##                        answer given inside a tick, by a key). Only a replay comes through here: cast_vote() writes the line itself.
## THE LEDGER (CS2 S5, the switch hangar_ledger, off by default, asked for the pilot's team): with it on, toggle_module
## files each part bought in PilotProfile.ledger; a sale gives back all that was paid while the line is there (before the
## launch) and Rules.SELL_BACK of the price after (Ledger.part_sell_value); "undo" takes back the newest part bought, at
## the full price; buy_hull drops the part lines, because the trade-in has paid for those parts. With it off, the parts
## commands are the shop's as before and "undo" is an unknown command.
## With the switch kept_parts on as well, the ledger holds no part line: toggle_module goes to the shop alone, and "undo"
## takes back the newest unflown part of the chosen hull's size (KeptParts.undo).
## The old swap_module command (a part bought or sold in a repair bay's range) is gone with the bay
## swap (CS2): a recording that holds one replays it as an unknown command, refused.
## A command needs a human pilot (World.human); in a match with none, or while a replay plays the
## human (the replay's own commands pass `from_replay`), a screen's command is refused. The
## computer pilots never come through here: they call the shop and the launch themselves.
## Because the hangar screens used to call those functions directly, a match played without a
## recording is exactly the match it was.
##
## WHO USES IT: the hangar screens (hangar_ships, hangar_gear, hangar_kits, hangar_modules,
## hangar_launch), main.gd and the debug launch (the automatic Fighter of a test run), and
## OrderQueue.run_commands() (a replay). tests/record_check.gd checks it.

## The reason given for a screen's command during a replay.
const TEXT_REPLAYING := "Replaying a recorded match"


## Do command `kind` with `args` for the human pilot of `w` and record it. `from_replay` is true only
## for a replay's own commands. Returns "" when it worked, else the reason it did not.
static func run(w: World, kind: String, args: Array = [], from_replay: bool = false) -> String:
	var p := w.human
	if p == null:
		return "No human pilot"
	if w.orders.playing_back() and not from_replay:
		return TEXT_REPLAYING
	var result := _do(w, p, kind, args)
	w.orders.record_command(kind, args, result)
	return result


## The command itself (see the table at the top). Returns "" or the reason.
static func _do(w: World, p: PilotProfile, kind: String, args: Array) -> String:
	match kind:
		"buy_hull":
			var was := p.hull_id
			var said := p.buy_hull(str(args[0]), w.teams[p.team])
			if said == "" and p.hull_id != was and _ledger_on(p):
				_drop_part_lines(p)
			return said
		"buy_gear":
			return p.buy_gear(str(args[0]))
		"buy_kit":
			return p.buy_kit()
		"sell_slot":
			# A second argument of 1 sells one kit of a stack; an old recording's line has one argument and sells it all.
			p.sell_slot(int(args[0]), args.size() > 1 and int(args[1]) != 0)
			return ""
		"toggle_module":
			# With kept_parts the store does the books: a part taken off stays owned, so the ledger must not pay it back.
			if _ledger_on(p) and not KeptParts.on(p.team):
				return _toggle_part(w, p, str(args[0]))
			return p.toggle_module(str(args[0]))
		"undo":
			# With the switch off this falls through to "Unknown command undo".
			if _ledger_on(p):
				return KeptParts.undo(p) if KeptParts.on(p.team) else _undo(p)
		"sell_part":
			# With kept_parts off this falls through to "Unknown command sell_part". A sale in flight is refused here, not
			# only by the hidden button: after it, docking would put the sold part back on the hull.
			if KeptParts.on(p.team):
				var ms := w.mothership(p.team)
				if p.state == "flying" or p.state == "spooling" or ms == null or not ms.available():
					return "You must be docked at the mothership"
				return KeptParts.sell(p, str(args[0]))
		"upgrade_gear":
			return GearMk2Feature.upgrade(p, int(args[0]))
		"launch":
			return "" if w.launch(p) != null else "Can't launch right now."
		"hyperspace":
			var bay: Variant = w.by_uid.get(int(args[0]))
			return w.hyperspace_launch(p, bay as Unit) if bay != null else "That repair bay or turret is gone"
		"buyback":
			return BuybackFeature.press(p)
		"buy_wing":
			return Squads.buy_wingman(w, p, str(args[0]))
		"sell_wing":
			return Squads.sell_wingman(w, p, int(args[0]))
		"call_wing":
			return Squads.call_wing(w, p, str(args[0]))
		"vote":
			var vote := w.features.get("surrender") as SurrenderFeature
			return "No vote is open" if vote == null else vote.set_vote(p.team, int(args[0]) != 0)
	return "Unknown command %s" % kind


## True when the switch hangar_ledger is on for pilot `p`'s team.
static func _ledger_on(p: PilotProfile) -> bool:
	return Game.variant_for(p.team, "hangar_ledger") == "on"


## toggle_module with the ledger: a held part is sold for Ledger.part_sell_value and its line taken; a part not held is
## bought by the shop and, when that worked, filed as a line at what the pilot paid. Returns "" or the shop's refusal.
static func _toggle_part(w: World, p: PilotProfile, id: String) -> String:
	if p.modules.has(id):
		var value := p.ledger.part_sell_value(id, p.pay_price(Parts.price_for(id, p.hull_id)))
		var i := p.ledger.find("part", id, -1)
		if i >= 0:
			p.ledger.take(i)
		p.modules.erase(id)
		p.credits += value
		return ""
	var said := p.toggle_module(id)
	if said == "":
		p.ledger.buy_part(id, p.pay_price(Parts.price_for(id, p.hull_id)), w.tick_count)
	return said


## Take back the newest part bought since the last launch, at the full price paid. A line whose part is no longer fitted
## is taken out and pays nothing. Returns "" or "Nothing to undo".
static func _undo(p: PilotProfile) -> String:
	while String(p.ledger.newest().get("kind", "")) == "part":
		var id := String(p.ledger.newest()["id"])
		if not p.modules.has(id):
			p.ledger.take(p.ledger.size() - 1)
			continue
		var back := p.ledger.undo_newest()
		p.modules.erase(id)
		p.credits += int(back["refund"])
		return ""
	return "Nothing to undo"


## Take every part line out of the pilot's ledger (a new hull: the old one's parts are paid for by the trade-in).
static func _drop_part_lines(p: PilotProfile) -> void:
	for i: int in range(p.ledger.size() - 1, -1, -1):
		if String(p.ledger.lines[i]["kind"]) == "part":
			p.ledger.take(i)
