extends RefCounted
## WHAT THIS IS: a shared jungle ore site for a test, on a map that has none. The drawn
## map holds only each team's own ore fields ("jungle_team"), so a check of what the
## game does with a shared one ("jungle_shared") makes one of its own.
##
## HOW IT WORKS: make() sets the three fields the game reads live on a built node
## (ResourceNode.node_kind, ResourceNode.side, TurretSite.kind) and gives back the old
## values, which put_back() restores. No game code is told. Nodes are chosen by their
## properties (own_fields(), partner_of()), never by a typed id, so a renamed or moved
## node cannot turn a check into one that checks nothing. A map that already has a
## shared node needs none (has_shared()).
##
## WHO USES IT: tests that need a shared node (tests/opening_fix_check.gd, and the
## files that used the old map's shared sites).

## How far (world units) a node may stand from the image of another and still count
## as its partner.
const PARTNER_TOL := 1.0


## True when the map already has a shared node.
static func has_shared(world: World) -> bool:
	for n: ResourceNode in world.nodes:
		if n.node_kind == "jungle_shared":
			return true
	return false


## Team `team`'s own ore fields, in the world's order.
static func own_fields(world: World, team: int) -> Array[ResourceNode]:
	var out: Array[ResourceNode] = []
	for n: ResourceNode in world.nodes:
		if n.node_kind == "jungle_team" and n.side == team:
			out.append(n)
	return out


## The node that stands at the image of `n`'s place (MapLayout.partner: the half-turn
## copy on the drawn map), or null.
static func partner_of(world: World, n: ResourceNode) -> ResourceNode:
	var at := MapLayout.partner(n.global_position)
	for m: ResourceNode in world.nodes:
		if m != n and m.global_position.distance_to(at) <= PARTNER_TOL:
			return m
	return null


## Make the built node `n` a shared one. Returns what put_back() needs.
static func make(n: ResourceNode) -> Dictionary:
	var was := {"node_kind": n.node_kind, "side": n.side, "site_kind": n.site.kind}
	n.node_kind = "jungle_shared"
	n.side = -1
	n.site.kind = "jungle_shared"
	return was


## Undo make(): `was` is what it returned for this node.
static func put_back(n: ResourceNode, was: Dictionary) -> void:
	n.node_kind = was["node_kind"]
	n.side = was["side"]
	n.site.kind = was["site_kind"]
