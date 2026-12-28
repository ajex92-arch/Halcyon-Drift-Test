extends Node
## WHAT THIS IS: the check of four small repairs on the human player's side. a: the site words under CONTESTED count
## only the enemy pilot ships the viewer's team sees (SiteMarks.view). b: a Retreat that comes off the waiting list
## forgets the old route and files the "squadron_retreating" event, for a person's team (SquadronThink, SquadOrders).
## c: a flying key that the board would also use is named as taken (KeyMapClash). d: in a practice match the pilot
## strip keeps one place with a big panel open and shut (PilotStrip, HudLayout).
##
## HOW IT WORKS: it has two runs. Without --practice it runs the cases a, b and c; with --practice the cases d; a case
## of the other run prints "SKIP <case>". A case builds its scene by hand in the running match and reads the answer,
## mostly with no tick in between. A case that got its scene prints "REACHED <case>"; a failed check prints
## "humanfix1_check: FAIL <case>: <what was seen>". The last line is "humanfix1_check: N failures" (0 = all good).
##
## HOW TO RUN IT ("godot" is the Godot console program, started from the folder that holds remake/):
##   godot --headless --path remake --fixed-fps 60 -- --auto --all-ai --no-pilots --no-jungle --no-admiral-ai --seed=7 --map=trace --test=humanfix1_check
##   godot --headless --path remake --fixed-fps 60 -- --auto --role=pilot --force-hud --practice --seed=7 --test=humanfix1_check
##
## WHO USES IT: main.gd loads it for --test=humanfix1_check.

## A shared ore field for a map that has none.
const SharedSite := preload("res://tests/lib/shared_site.gd")
## The cases of the first run.
const MATCH_CASES := ["a1", "a2", "a3", "a4", "a5", "b1", "b2", "b3", "b4", "c1", "c2", "c3", "c4"]
## The cases of the run with --practice.
const PRACTICE_CASES := ["d1", "d2", "d3", "d4"]

## The running match (set by setup()).
var world: World
## How many checks failed so far.
var fails := 0
## Has the run begun?
var _started := false


## main.gd calls this once, right after the World is built.
func setup(w: World) -> void:
	world = w
	if not Game.options.has("practice"):
		world.minion_director.next_wave = INF
		for t in 2:
			world.teams[t].income_mult = 0.0


## Run every case of this run from the first physics frame.
func _physics_process(_dt: float) -> void:
	if _started or world == null:
		return
	_started = true
	_run()


## The cases of this run, the other run's as SKIP, then the result.
func _run() -> void:
	if Game.options.has("practice"):
		for c: String in MATCH_CASES:
			print("humanfix1_check: SKIP %s" % c)
		await _cases_d()
	else:
		for c: String in PRACTICE_CASES:
			print("humanfix1_check: SKIP %s" % c)
		await _cases_a()
		await _cases_b()
		_cases_c()
	print("humanfix1_check: %d failures" % fails)
	get_tree().quit()


## Count and print a failed check of case `key`.
func _check(key: String, ok: bool, detail: String) -> void:
	if ok:
		print("humanfix1_check: PASS %s" % key)
	else:
		fails += 1
		print("humanfix1_check: FAIL %s: %s" % [key, detail])


## Note that case `key` has its scene (`held`), with what was seen there; a scene not reached is a failure.
func _reached(key: String, held: bool, seen: String) -> void:
	if held:
		print("humanfix1_check: REACHED %s (%s)" % [key, seen])
	else:
		fails += 1
		print("humanfix1_check: FAIL %s: scene not reached (%s)" % [key, seen])


## Let `n` physics ticks pass.
func _ticks(n: int) -> void:
	for i in n:
		await get_tree().physics_frame


# --- a: the site words ------------------------------------------------------------

## A pilot ship of `team` standing at `pos`, without a driver (as tests/site_marks_check.gd makes one).
func _ship(team: int, pos: Vector2) -> Ship:
	var p := PilotProfile.new("Mark%d" % world.profiles.size(), team, 20 + world.profiles.size(), false)
	p.hull_id = "fighter"
	world.profiles.append(p)
	var s := world.launch(p)
	s.controller = null
	s.global_position = pos
	s.velocity = Vector2.ZERO
	return s


## Set or clear the bit of team `team` in what `u` is seen by.
func _see(u: Unit, team: int, seen: bool) -> void:
	if seen:
		u.visible_mask |= 1 << team
	else:
		u.visible_mask &= ~(1 << team)


## The words of the site of `n` for team `vt`: the short word.
func _word(n: ResourceNode, vt: int) -> String:
	return SiteMarks.word(SiteMarks.view(world, n, vt))


## The scene's facts: the site's state and the pilots and minions it counted.
func _counted(n: ResourceNode) -> String:
	return "state %s, pilots %s, minions %s" % [n.site.state, str(n.site.pilots), str(n.site.minions)]


## a1 to a5 on a shared jungle node. The drawn map has none, so one of Aurelian's own fields is made shared for these
## cases and put back after them.
func _cases_a() -> void:
	var node := SharedSite.own_fields(world, Rules.HALCYON)[0]
	var was := SharedSite.make(node)
	print("humanfix1_check: INFO map %s, made shared: %s" % [str(Game.opt("map")), node.node_id])
	var own := _ship(Rules.HALCYON, node.global_position + Vector2(300.0, 0.0))
	var foe := _ship(Rules.CINDER, node.global_position + Vector2(-300.0, 0.0))
	await _ticks(14)
	var both := node.site.state == TurretSite.CONTESTED and int(node.site.pilots[0]) == 1 and int(node.site.pilots[1]) == 1
	_see(foe, Rules.HALCYON, false)
	_reached("a1", both and not foe.visible_to(Rules.HALCYON), _counted(node))
	var v := SiteMarks.view(world, node, Rules.HALCYON)
	_check("a1", SiteMarks.word(v) == "CONTESTED 1v0" and SiteMarks.word_world(v) == "CONTESTED: Aurelian 1 v Vhorr 0", "word '%s', word_world '%s'" % [SiteMarks.word(v), SiteMarks.word_world(v)])
	_see(foe, Rules.HALCYON, true)
	_see(own, Rules.CINDER, false)
	_reached("a2", both and not own.visible_to(Rules.CINDER), _counted(node))
	_check("a2", _word(node, Rules.CINDER) == "CONTESTED 0v1", "word '%s'" % _word(node, Rules.CINDER))
	_see(own, Rules.CINDER, true)
	_reached("a3", both and own.visible_to(Rules.CINDER) and foe.visible_to(Rules.HALCYON), _counted(node))
	var w0 := _word(node, Rules.HALCYON)
	var w1 := _word(node, Rules.CINDER)
	_see(foe, Rules.HALCYON, false)
	var wall := _word(node, -1)
	_check("a3", w0 == "CONTESTED 1v1" and w1 == "CONTESTED 1v1" and wall == "CONTESTED 1v1", "team 0 '%s', team 1 '%s', viewer -1 '%s'" % [w0, w1, wall])
	# a4: no ship of team 0, one minion of it; two Vhorr ships, one of them hidden.
	world.combat.kill_silently(own)
	var minion := world.spawn_minion(Rules.HALCYON, "fighter", "mid", node.global_position + Vector2(0.0, 250.0))
	var foe2 := _ship(Rules.CINDER, node.global_position + Vector2(-300.0, 200.0))
	await _ticks(14)
	_see(foe, Rules.HALCYON, true)
	_see(foe2, Rules.HALCYON, false)
	var lone := node.site.state == TurretSite.CONTESTED and int(node.site.pilots[0]) == 0 and int(node.site.pilots[1]) == 2 and int(node.site.minions[0]) == 1
	_reached("a4", lone and is_instance_valid(minion) and minion.alive and not foe2.visible_to(Rules.HALCYON), _counted(node))
	_check("a4", _word(node, Rules.HALCYON) == "CONTESTED 0v1", "word '%s'" % _word(node, Rules.HALCYON))
	# a5: the same with No fog on.
	var fog_was: bool = Game.fog_off
	Game.fog_off = true
	_reached("a5", lone and FogOff.is_on() and not foe2.visible_to(Rules.HALCYON), _counted(node))
	_check("a5", _word(node, Rules.HALCYON) == "CONTESTED 0v2", "word '%s'" % _word(node, Rules.HALCYON))
	Game.fog_off = fog_was
	world.combat.kill_silently(foe)
	world.combat.kill_silently(foe2)
	world.combat.kill_silently(minion)
	SharedSite.put_back(node, was)


# --- b: a Retreat off the waiting list --------------------------------------------

## The living ships of record `sq`, in member order.
func _ships(sq: Squad) -> Array[Ship]:
	var out: Array[Ship] = []
	for uid: int in sq.member_uids:
		var u: Variant = world.by_uid.get(uid)
		if u != null and is_instance_valid(u) and (u as Unit).alive:
			out.append(u as Ship)
	return out


## Would the route of record `id` be planned again on this tick or one of the `span` - 1 after it?
func _replan_due(id: int, span: int) -> bool:
	for k in span:
		if (world.tick_count + k) % DockRefit.ROUTE_REPLAN_TICKS == id % DockRefit.ROUTE_REPLAN_TICKS:
			return true
	return false


## Three Fighters of team 0 far from home, the team's Admiral `admiral`, on a tick well clear of the record's replan tick.
func _squad_far(admiral: String) -> Squad:
	for s: Ship in world.ships.duplicate():
		if s.profile != null and s.profile.is_crew:
			world.combat.kill_silently(s)
	for id: int in world.squads.keys():
		world.squads.erase(id)
	var prod: Production = world.teams[0].production
	var it := prod.spawn_now("fighter", 3)
	var sq: Squad = world.squads.get(int(it["squad"])) as Squad
	var at := world.mothership(0).global_position + Vector2(6000.0, 0.0)
	var ships := _ships(sq)
	for i in ships.size():
		ships[i].global_position = at + Vector2(0.0, float(i - 1) * 150.0)
		ships[i].velocity = Vector2.ZERO
		ships[i].rotation = 0.0
	sq.rally = Vector2i(at)
	world.teams[0].admiral = admiral
	while _replan_due(sq.id, 6):
		await get_tree().physics_frame
	return sq


## A waiting Retreat entry as the order list holds one.
func _retreat_entry() -> Dictionary:
	return {"kind": OrderKinds.RETREAT, "target_kind": "none", "target": 0, "tick": -1, "settings": {}}


## Note a stale route of the two far points `far` in `sq`, planned one tick ago.
func _note_route(sq: Squad, far: Array) -> void:
	sq.engine["route"] = far.duplicate()
	sq.engine["route_i"] = 0
	sq.engine["route_t"] = world.tick_count - 1


## What stands now: the route's tick, then the anchor (asked of retreat_anchor, which plans a forgotten route).
func _route_seen(sq: Squad, far: Array, cursor: int) -> Dictionary:
	var anchor := DockRefit.retreat_anchor(world, sq, _ships(sq)[0])
	var route: Array = sq.engine.get("route", [])
	var events := world.events_rts.read_from(0, cursor).filter(func(e: Dictionary) -> bool: return str(e["kind"]) == "squadron_retreating" and int((e["data"] as Dictionary).get("squad", -1)) == sq.id).size()
	return {"route_t": int(sq.engine.get("route_t", -999)), "far_in_route": route.has(far[0]) or route.has(far[1]),
		"far_anchor": anchor == far[0] or anchor == far[1], "anchor": anchor, "events": events}


## Does the Retreat stand with nothing waiting behind it?
func _retreat_stands(sq: Squad) -> bool:
	return str(sq.order.get("kind", "")) == OrderKinds.RETREAT and sq.order_list.is_empty() and _ships(sq).size() == 3


## b1 (the think takes the Retreat off the list), b2 (a Stop of entry 0 starts it), b3 (b1 for a computer's team) and b4
## (a Stop of entry 1 behind a standing Retreat leaves its route and files nothing).
func _cases_b() -> void:
	for key: String in ["b1", "b3"]:
		var sq: Squad = await _squad_far("human" if key == "b1" else "ai")
		var guide := _ships(sq)[0]
		var far := [guide.global_position + Vector2(0.0, 4000.0), guide.global_position + Vector2(0.0, 5000.0)]
		sq.order = {}
		sq.order_list = [_retreat_entry()]
		_note_route(sq, far)
		var tick := world.tick_count
		var cursor := world.events_rts.next_index(0)
		SquadronThink.think(world, sq)
		_reached(key, _retreat_stands(sq) and not _replan_due(sq.id, 1), "tick %d, squadron %d, ships %d" % [tick, sq.id, _ships(sq).size()])
		var s := _route_seen(sq, far, cursor)
		if key == "b1":
			_check(key, s["route_t"] == tick and not s["far_in_route"] and not s["far_anchor"] and s["events"] == 1, "tick %d, %s" % [tick, str(s)])
		else:
			_check(key, s["route_t"] == tick - 1 and s["far_in_route"] and s["far_anchor"] and s["events"] == 0, "tick %d, %s" % [tick, str(s)])
	var sq2: Squad = await _squad_far("human")
	var guide2 := _ships(sq2)[0]
	var far2 := [guide2.global_position + Vector2(0.0, 4000.0), guide2.global_position + Vector2(0.0, 5000.0)]
	sq2.order = {"kind": OrderKinds.MOVE, "target_kind": "point", "target": Vector2i(guide2.global_position + Vector2(3000.0, 0.0)), "tick": world.tick_count, "settings": {}}
	sq2.order_list = [_retreat_entry()]
	_note_route(sq2, far2)
	var set_tick := world.tick_count
	var cursor2 := world.events_rts.next_index(0)
	var refused := world.orders.submit(Order.make(OrderKinds.STOP, 0, Rules.ADMIRAL_SEAT, true, {"entry": 0}, [sq2.id], "none", 0))
	await _ticks(2)
	_reached("b2", _retreat_stands(sq2) and refused == "", "ticks %d to %d, squadron %d, answer '%s'" % [set_tick, world.tick_count, sq2.id, refused])
	var s2 := _route_seen(sq2, far2, cursor2)
	_check("b2", s2["route_t"] >= set_tick and not s2["far_in_route"] and not s2["far_anchor"] and s2["events"] == 1, "set on tick %d, %s" % [set_tick, str(s2)])
	# b4: the Retreat stands already and only the order waiting behind it is taken off.
	var sq4: Squad = await _squad_far("human")
	var guide4 := _ships(sq4)[0]
	var far4 := [guide4.global_position + Vector2(0.0, 4000.0), guide4.global_position + Vector2(0.0, 5000.0)]
	sq4.order = _retreat_entry()
	sq4.order["tick"] = world.tick_count
	sq4.order_list = [{"kind": OrderKinds.HOLD, "target_kind": "none", "target": 0, "tick": -1, "settings": {}}]
	_note_route(sq4, far4)
	var set4 := world.tick_count
	var cursor4 := world.events_rts.next_index(0)
	var refused4 := world.orders.submit(Order.make(OrderKinds.STOP, 0, Rules.ADMIRAL_SEAT, true, {"entry": 1}, [sq4.id], "none", 0))
	await _ticks(2)
	_reached("b4", _retreat_stands(sq4) and refused4 == "", "ticks %d to %d, squadron %d, answer '%s'" % [set4, world.tick_count, sq4.id, refused4])
	var s4 := _route_seen(sq4, far4, cursor4)
	_check("b4", s4["route_t"] == set4 - 1 and s4["far_in_route"] and s4["far_anchor"] and s4["events"] == 0, "set on tick %d, %s" % [set4, str(s4)])
	world.teams[0].admiral = "ai"


# --- c: the keys ------------------------------------------------------------------

## The rows of `found` as "mode/action" texts.
func _names(found: Array) -> Array:
	return found.map(func(c: Dictionary) -> String: return "%s/%s" % [c["mode"], c["action"]])


## c1 to c4: conflicts() and mode_clashes() on the default keys; nothing is written. c4: a movement key given to another
## flying row is one clash, the movement row, not also the camera row that follows it.
func _cases_c() -> void:
	KeyMap.reset_to_defaults()
	var seen := []
	var named := true
	for id: String in ["vent", "use_kit"]:
		var on_i := _names(KeyMap.conflicts("flying", id, ["I"]))
		var on_u := _names(KeyMap.conflicts("flying", id, ["U"]))
		named = named and on_i.has("flying_board/idle_next") and on_u.has("flying_board/research_board")
		seen.append("%s I %s, U %s" % [id, str(on_i), str(on_u)])
	_check("c1", named, "; ".join(seen))
	var wing := _names(KeyMap.conflicts("flying", "wing_attack", ["I"]))
	var move := _names(KeyMap.conflicts("flying", "thrust_forward", ["I"]))
	var board := wing.filter(func(n: String) -> bool: return n.begins_with("flying_board/"))
	_check("c2", board.is_empty() and move.count("flying_board/idle_next") == 1, "wing_attack %s, thrust_forward %s" % [str(wing), str(move)])
	var clashes := []
	for m: String in KeyMapData.MODES:
		clashes.append_array(KeyMap.mode_clashes(m))
	_check("c3", clashes.is_empty(), str(clashes))
	var kit_w := _names(KeyMap.conflicts("flying", "use_kit", ["W"]))
	var vent_w := _names(KeyMap.conflicts("flying", "vent", ["W"]))
	_check("c4", kit_w == ["flying/thrust_forward"] and vent_w == ["flying/thrust_forward"], "use_kit W %s, vent W %s" % [str(kit_w), str(vent_w)])
	KeyMap.reset_to_defaults()


# --- d: the pilot strip in practice -----------------------------------------------

## Wait five drawn frames, then read the strip and the score line.
func _look(hud: Hud, score: Control) -> Dictionary:
	for i in 5:
		await get_tree().process_frame
	var rect := hud.pilot_strip.get_global_rect()
	return {"y": rect.position.y, "bottom": rect.end.y, "strip": hud.pilot_strip.visible, "score": score.visible, "score_end": score.get_global_rect().end.y}


## d1 (the strip keeps one place) and d2 (the panels start below it), with the scoreboard shut, open and shut. d3 and d4:
## the same two after the score box was two lines taller, was moved and lost the lines again: it keeps its height, so
## the strip must clear the box as it is, not the least it needs.
func _cases_d() -> void:
	var hud: Hud = null
	for i in 600:
		hud = get_tree().root.find_child("Hud", true, false) as Hud
		if hud != null and hud.pilot_strip != null and hud.pilot_strip.visible and hud.get_node_or_null("PracticeStatus") != null:
			break
		await get_tree().process_frame
	if hud == null or hud.pilot_strip == null or hud.get_node_or_null("PracticeStatus") == null:
		for c: String in PRACTICE_CASES:
			_reached(c, false, "no HUD with a pilot strip and a practice score line")
		return
	var score := hud.get_node("PracticeStatus") as Control
	hud.panels.close_others(null)
	var shut: Dictionary = await _look(hud, score)
	hud.panels.show_scoreboard(true)
	var open: Dictionary = await _look(hud, score)
	var board_rect := hud.scoreboard.get_global_rect()
	var top := hud.layout.panel_top(board_rect.position.x)
	hud.panels.show_scoreboard(false)
	var again: Dictionary = await _look(hud, score)
	var held: bool = world.practice and shut["strip"] and open["strip"] and again["strip"] and shut["score"] and not open["score"] and again["score"]
	var seen := "score line shown %s, %s, %s" % [str(shut["score"]), str(open["score"]), str(again["score"])]
	_reached("d1", held, seen)
	_check("d1", absf(float(shut["y"]) - float(open["y"])) <= 0.5 and absf(float(shut["y"]) - float(again["y"])) <= 0.5 and float(shut["y"]) >= float(shut["score_end"]) - 0.5 and float(again["y"]) >= float(again["score_end"]) - 0.5,
		"strip y shut %.1f, open %.1f, shut %.1f; score line ends at %.1f" % [shut["y"], open["y"], again["y"], shut["score_end"]])
	_reached("d2", held, seen)
	_check("d2", top >= float(open["bottom"]) - 0.5 and board_rect.position.y >= float(open["bottom"]) - 0.5, "panel_top %.1f, scoreboard top %.1f, strip bottom %.1f" % [top, board_rect.position.y, open["bottom"]])
	# d3, d4: grow the box by two lines, move it (as a window resize does), then take the lines away.
	var extra := Label.new()
	extra.text = "one more line\nand another"
	score.get_child(0).add_child(extra)
	await _look(hud, score)
	score.position += Vector2(1.0, 0.0)
	await _look(hud, score)
	score.get_child(0).remove_child(extra)
	extra.queue_free()
	var grown: Dictionary = await _look(hud, score)
	var box := score.size.y
	var least := score.get_combined_minimum_size().y
	hud.panels.show_scoreboard(true)
	var under: Dictionary = await _look(hud, score)
	var top2 := hud.layout.panel_top(hud.scoreboard.get_global_rect().position.x)
	hud.panels.show_scoreboard(false)
	var kept: bool = held and box > least + 8.0 and not under["score"]
	var sizes := "box %.1f, its least %.1f" % [box, least]
	_reached("d3", kept, sizes)
	_check("d3", float(grown["y"]) >= float(grown["score_end"]) - 0.5 and absf(float(grown["y"]) - float(under["y"])) <= 0.5,
		"strip y shut %.1f, open %.1f; score box ends at %.1f" % [grown["y"], under["y"], grown["score_end"]])
	_reached("d4", kept, sizes)
	_check("d4", top2 >= float(under["bottom"]) - 0.5, "panel_top %.1f, strip bottom %.1f" % [top2, under["bottom"]])
