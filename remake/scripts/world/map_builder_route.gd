class_name MapBuilderRoute
extends RefCounted
## WHAT THIS IS: step 7 of the map maker (a part of MapBuilder, kept in its
## own file). It draws the "route graph": a road map of dots ("nodes") and
## straight links between them ("edges") that AI ships and drones follow
## to get around the asteroids (see RouteGraph).
##
## HOW IT WORKS: dots are added in this order (no random numbers):
##   1. One base dot just off each mothership's bow (its front).
##   2. Dots along each lane, at most MapBuilder.LANE_NODE_STEP (1,400
##      world units) apart, each linked to the one before. Lane dots inside
##      a mothership's BASE_NODE_OFFSET are moved onto its base dot.
##   3. Jungle entrances: a dot on the lane at each entrance (linked to the
##      nearest lane dot) and a jungle dot just inside, linked to it.
##   4. A jungle dot at every camp.
##   5. Dots along the winding jungle paths, at most
##      MapBuilder.PATH_NODE_STEP (450) apart, each linked to the one before.
## Dots in the jungle, and the links that lead into it, are marked "small
## only": only small ships may use them. Two dots that would land in the
## same 20 by 20 square are merged into one (_node_at()); that is how the
## ends of paths, camps and entrances join up.
## On the new map (half_turn) the jungle has size levels instead: an entrance link
## is level 1 for a small gate and 3 for a large one, a road link has the level of
## its road (MapInfo.jungle_path_levels), a camp dot is level 1, and each jungle dot
## ends with the highest level of the links that touch it. The lanes and bases stay
## level 4. Other maps keep the small-only mark exactly as before.
##
## WHO USES IT: only MapBuilder._run(), which makes one, calls run() once
## and throws it away. The finished graph is World.map.route.

## The map builder this part works for. We read its map (info) and fill
## in info.route.
var mb: MapBuilder


## Remember the builder. MapBuilder makes this part once per map.
func _init(builder: MapBuilder) -> void:
	mb = builder


## Build the whole route graph (see HOW IT WORKS).
func run() -> void:
	var info := mb.info
	var g := info.route
	# Which dot sits in which 20 by 20 square (see _node_at()).
	var by_pos := {}
	# Step 1: the base dot sits just off each mothership's bow, not at its
	# centre. Playtest (2026-10-14): lanes start at the centre, and a route
	# dot inside the hull pinned launching ships against it for minutes.
	var bows: Array = []
	for t in 2:
		var bow: Vector2 = info.mothership_pos[t] + Vector2.from_angle(info.mothership_facing[t]) * MapBuilder.BASE_NODE_OFFSET
		bows.append(bow)
		_node_at(g, by_pos, bow, false)
	# Step 2: the lanes. Each lane is cut into `steps` equal pieces, with a
	# dot at both ends of every piece. `lane_nodes` remembers every lane dot.
	var lane_nodes: Array = []
	for id: String in MapLayout.LANE_ORDER:
		var pts: PackedVector2Array = info.lanes[id]
		var total := Util.polyline_length(pts)
		var steps := int(ceil(total / MapBuilder.LANE_NODE_STEP))
		var prev := -1
		for k in steps + 1:
			var p := Util.polyline_at(pts, total * float(k) / float(steps))
			# Too close to a mothership: use its base dot instead.
			for t in 2:
				if p.distance_to(info.mothership_pos[t]) < MapBuilder.BASE_NODE_OFFSET:
					p = bows[t]
			var nid := _node_at(g, by_pos, p, false)
			lane_nodes.append(nid)
			if prev >= 0:
				g.connect_nodes(prev, nid, false)
			prev = nid
	# Step 3: jungle entrances (both halves). A lane dot at the entrance,
	# linked to the nearest lane dot; then a jungle dot just inside, linked
	# to it by a small-only link.
	# On the new map (half_turn) the jungle dots and links carry size levels 1 and 3
	# instead of the small-only mark (see MapBuilderRoute's header).
	var levels := MapLayout.SYMMETRY == "half_turn"
	for e: Dictionary in info.entrances:
		var ln := _node_at(g, by_pos, e["lane"], false)
		var near := _nearest_of(g, lane_nodes, e["lane"])
		if near >= 0 and near != ln:
			g.connect_nodes(near, ln, false)
		if levels:
			var inside_l := _node_at_level(g, by_pos, e["inside"], 1)
			g.connect_nodes_level(ln, inside_l, 3 if str(e.get("size", "small")) == "large" else 1)
		else:
			var inside := _node_at(g, by_pos, e["inside"], true)
			g.connect_nodes(ln, inside, true)
	# Step 4: a jungle dot at every camp.
	for c: Dictionary in info.camps:
		if levels:
			_node_at_level(g, by_pos, c["pos"], 1)
		else:
			_node_at(g, by_pos, c["pos"], true)
	# Step 5: the winding jungle paths. Skip the short 2-point gate paths:
	# the entrance links from step 3 already cover them.
	if levels:
		_road_levels(g, by_pos, info)
		_write_dot_levels(g)
		return
	for pl: PackedVector2Array in info.jungle_paths:
		if pl.size() == 2:
			continue
		var total := Util.polyline_length(pl)
		var steps := maxi(1, int(ceil(total / MapBuilder.PATH_NODE_STEP)))
		var prev := -1
		for k in steps + 1:
			var p := Util.polyline_at(pl, total * float(k) / float(steps))
			var nid := _node_at(g, by_pos, p, true)
			if prev >= 0:
				g.connect_nodes(prev, nid, true)
			prev = nid


## Step 5 on the new map: the dots along every winding jungle path (level 1 each,
## in the same order the old loop makes them), then the links in two passes: first
## every path of level 1, then every path of level 3. In the second pass a pair
## already linked at level 3 is skipped, and a pair linked only lower gets a
## level 3 link added (connect_nodes_level always appends a new entry), so a link
## that two roads both make keeps the higher level.
func _road_levels(g: RouteGraph, by_pos: Dictionary, info: MapInfo) -> void:
	var made: Array = []
	for pl: PackedVector2Array in info.jungle_paths:
		var ids := PackedInt32Array()
		if pl.size() != 2:
			var total := Util.polyline_length(pl)
			var steps := maxi(1, int(ceil(total / MapBuilder.PATH_NODE_STEP)))
			for k in steps + 1:
				ids.append(_node_at_level(g, by_pos, Util.polyline_at(pl, total * float(k) / float(steps)), 1))
		made.append(ids)
	for pass_level: int in [1, 3]:
		for i in made.size():
			var lv := int(info.jungle_path_levels[i]) if i < info.jungle_path_levels.size() else 1
			if lv != pass_level:
				continue
			var ids: PackedInt32Array = made[i]
			for k in range(1, ids.size()):
				if pass_level == 3 and _linked_at(g, ids[k - 1], ids[k], 3):
					continue
				g.connect_nodes_level(ids[k - 1], ids[k], pass_level)


## Is dot `a` already linked to dot `b` at size level `lv` or higher?
func _linked_at(g: RouteGraph, a: int, b: int, lv: int) -> bool:
	for e: Array in g.adj[a]:
		if int(e[0]) == b and int(e[3]) >= lv:
			return true
	return false


## Give every jungle dot of the new map the highest level of the links that touch
## it (1 when it has none). The one place a builder writes a dot's level directly;
## the jungle mark stays 1, because every level written here is below 4.
func _write_dot_levels(g: RouteGraph) -> void:
	for i in g.node_count():
		if int(g.level[i]) >= RouteGraph.LEVEL_LANES:
			continue
		var best := 1
		for e: Array in g.adj[i]:
			best = maxi(best, int(e[3]))
		g.level[i] = best


## The dot at `p`, making a new one if needed, and return its number. Two
## spots that round to the same 20 by 20 square (world units) share one
## dot. `jungle` marks a new dot as small-ships-only; a dot that already
## exists keeps its old mark.
func _node_at(g: RouteGraph, by_pos: Dictionary, p: Vector2, jungle: bool) -> int:
	var key := Vector2i(roundi(p.x / 20.0), roundi(p.y / 20.0))
	if by_pos.has(key):
		return by_pos[key]
	var id := g.add_node(p, jungle)
	by_pos[key] = id
	return id


## The same as _node_at() for the new map: a new dot gets size level `lv` (a jungle
## dot, level 1 to 3), and a dot that already exists keeps its level.
func _node_at_level(g: RouteGraph, by_pos: Dictionary, p: Vector2, lv: int) -> int:
	var key := Vector2i(roundi(p.x / 20.0), roundi(p.y / 20.0))
	if by_pos.has(key):
		return by_pos[key]
	var id := g.add_node_level(p, lv)
	by_pos[key] = id
	return id


## Of the dots listed in `ids`, the one closest to `p` (-1 if the list is
## empty). On a tie, the one listed first wins.
func _nearest_of(g: RouteGraph, ids: Array, p: Vector2) -> int:
	var best := -1
	var bd := INF
	for i: int in ids:
		var d := g.pos[i].distance_to(p)
		if d < bd:
			bd = d
			best = i
	return best
