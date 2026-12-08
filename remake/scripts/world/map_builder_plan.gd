class_name MapBuilderPlan
extends RefCounted
## WHAT THIS IS: the plan step of the map maker (a part of MapBuilder, kept in its
## own file). A plan whose "generate" list has "jungle" off writes out its own
## rocks, so the jungle step (MapBuilderJungle) does not run for it; this step
## makes what that step would have made from the plan's own lists: the monster
## camps, the jungle entrances and the circles that keep rocks away from them.
##
## HOW IT WORKS: the plan step runs in the place of the jungle step, takes no
## random numbers, and makes no winding paths.
##   1. Camps: every camp of MapLayout.CAMPS (plus MapLayout.CAMPS_EXTRA while the
##      "camp4" variant is on) is written into the map twice, as authored and as
##      its partner under the plan's symmetry (the id swaps the quarter prefix:
##      "tl_a" becomes "br_a" under the half-turn), with a keep-out circle of
##      MapLayout.CAMP_CLEAR_RADIUS around each. The camps on the centre line
##      (MapLayout.CAMPS_CENTRE) are written once.
##   2. Entrances: every entrance of MapLayout.ENTRANCES is written into the map
##      with its edge point (where the line from the lane point to the inside
##      point crosses the lane's edge) and, unless the entrance carries
##      "partner_closed", with its partner copy. An entrance flagged
##      "partner_closed" keeps the flag on its built record: its partner is shut
##      by a drawn rock, so no partner entrance is made. No gate is made (the
##      gates of these entrances come in a later step).
##   3. Roads: every plan node that has a gate (MapLayout.NODES) gets a straight
##      road from the inside point of its gate to its centre, and every camp one
##      from the inside point of the nearest entrance of its own quarter (a tie
##      goes to the entrance listed first). A road has three points, the middle
##      one on the line, so the route step puts dots along it, and it is added
##      with its partner copy (the node roads first, then the camp roads). A road
##      is made even where a rock lies on it; the route graph and the map checks
##      report that.
##   4. Keep-clear circles: each circle of the plan's keep_clear list is added
##      to the builder's keep-out list.
## The camps and entrances code is a copy of the jungle step's, kept apart on
## purpose (a shared function would move the order of the standard map's jungle
## paths); the standard map's tests guard the jungle copy.
##
## WHO USES IT: only MapBuilder._run(), which makes one, calls run() once and
## throws it away. The camps and entrances it makes are read by the route step
## and by the jungle director and the AI.

## The map builder this part works for. We use its map (info) and its lists
## (corridors, keep_out).
var mb: MapBuilder


## Remember the builder. MapBuilder makes this part once per map.
func _init(builder: MapBuilder) -> void:
	mb = builder


## Lay out the camps, the entrances and the keep-out circles (see HOW IT WORKS).
func run() -> void:
	# The camps to lay out: MapLayout.CAMPS, plus (only for the "camp4" variant)
	# MapLayout.CAMPS_EXTRA.
	var camp_list: Array = MapLayout.CAMPS
	var camp4 := Game.variant("camp4")
	if camp4 != "" and camp4 != "off":
		camp_list = MapLayout.CAMPS + MapLayout.CAMPS_EXTRA
	# Step 1: camps. A partner camp's id swaps its quarter.
	for cd: Dictionary in camp_list:
		var p: Vector2 = cd["pos"]
		mb.info.camps.append({"id": cd["id"], "type": cd["type"], "pos": p, "quad": cd["quad"]})
		var mq: String = MapLayout.partner_quad(cd["quad"])
		mb.info.camps.append({"id": mq + str(cd["id"]).substr(2), "type": cd["type"], "pos": MapLayout.partner(p), "quad": mq})
		mb.keep_out.append({"c": p, "r": MapLayout.CAMP_CLEAR_RADIUS})
		mb.keep_out.append({"c": MapLayout.partner(p), "r": MapLayout.CAMP_CLEAR_RADIUS})
	for cd: Dictionary in MapLayout.CAMPS_CENTRE:
		mb.info.camps.append({"id": cd["id"], "type": cd["type"], "pos": cd["pos"], "quad": cd["quad"]})
		mb.keep_out.append({"c": cd["pos"], "r": MapLayout.CAMP_CLEAR_RADIUS})
	# Step 2: entrances. `lane` is on the corridor's centre line, `inside` is just
	# inside the jungle, `edge` is where the line between them crosses the corridor's
	# edge.
	for e: Dictionary in MapLayout.ENTRANCES:
		var lane_pt: Vector2 = e["lane"]
		var inside: Vector2 = e["inside"]
		var corr := _corridor_at(lane_pt)
		var dir := (inside - lane_pt).normalized()
		var edge := lane_pt + dir * float(corr["half"])
		var closed := bool(e.get("partner_closed", false))
		for t in 2:
			if t == 1 and closed:
				continue
			var ent := {"quad": e["quad"] if t == 0 else MapLayout.partner_quad(e["quad"]),
				"lane": lane_pt if t == 0 else MapLayout.partner(lane_pt),
				"inside": inside if t == 0 else MapLayout.partner(inside),
				"edge": edge if t == 0 else MapLayout.partner(edge)}
			if closed:
				ent["partner_closed"] = true
			mb.info.entrances.append(ent)
	# Step 3: the straight roads, the node roads first and then the camp roads. The
	# middle point makes the route step put dots along the road.
	for nd: Dictionary in MapLayout.NODES:
		if nd.has("gate"):
			var from: Vector2 = MapLayout.ENTRANCES[int(nd["gate"])]["inside"]
			var to: Vector2 = nd["pos"]
			_add_path(PackedVector2Array([from, (from + to) * 0.5, to]))
	for cd: Dictionary in camp_list:
		var near := _nearest_inside(str(cd["quad"]), cd["pos"])
		if near.x >= 0.0:
			var to: Vector2 = cd["pos"]
			_add_path(PackedVector2Array([near, (near + to) * 0.5, to]))
	# Step 4: the plan's keep-clear circles.
	for k: Dictionary in MapLayout.KEEP_CLEAR:
		mb.keep_out.append({"c": k["pos"], "r": float(k["r"])})


## The inside point of the entrance of quarter `quad` that is nearest to `p` (the
## first one listed on a tie), or (-1, -1) when the quarter has no entrance.
func _nearest_inside(quad: String, p: Vector2) -> Vector2:
	var best := Vector2(-1.0, -1.0)
	var bd := INF
	for e: Dictionary in MapLayout.ENTRANCES:
		if str(e["quad"]) == quad:
			var d := (e["inside"] as Vector2).distance_to(p)
			if d < bd:
				bd = d
				best = e["inside"]
	return best


## Add a road to the map, followed by its partner copy.
func _add_path(pl: PackedVector2Array) -> void:
	mb.info.jungle_paths.append(pl)
	var m := PackedVector2Array()
	for p in pl:
		m.append(MapLayout.partner(p))
	mb.info.jungle_paths.append(m)


## The corridor (a lane, from MapBuilder.corridors) whose centre line is closest to
## `p`. On a tie, the one listed first wins.
func _corridor_at(p: Vector2) -> Dictionary:
	var best: Dictionary = mb.corridors[0]
	var bd := INF
	for c: Dictionary in mb.corridors:
		var d := Util.dist_to_polyline(p, c["pts"])
		if d < bd:
			bd = d
			best = c
	return best
