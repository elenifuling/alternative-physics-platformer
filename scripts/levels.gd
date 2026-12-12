extends RefCounted
## Level data.
## The room is a box centred on the origin; "room" is its full size.
## glue[i] (i = x, y, z) says where you come out when you leave through the +i face:
##   "shift"   plain wrap (torus)
##   "half"    half-turn about the axis you cross
##   "quarter" quarter-turn about that axis (the face must be square)
##   "mirror"  reflection of the face (Klein-bottle style)
## The -i face uses the inverse automatically.
## "boxes" are solid, axis-aligned: [centre, size, colour].
## "crates" are pushable 1x1x1 cubes: list of centres (floor top is y = -4.5, so a crate on it is y = -4).
## Jump clears ~1.2, so a 1.8 ledge needs a crate.

const ROOM := Vector3(16, 10, 16)


const FLOOR_C := Color(0.35, 0.4, 0.5)
const WALL_C := Color(0.55, 0.55, 0.65)
const LEDGE_C := Color(0.8, 0.5, 0.9)


static func all() -> Array[Dictionary]:
	return [
		crates_intro(),
		through_the_wall(),
		half_turn_drop(),
		quarter_turn_drop(),
		mirror_lane(),
		gravity_shelf(),
		sandbox(),
	]


# --- Level drafts -------------------------------------------------------------------------------

## Push the crate to the ledge, climb.
static func crates_intro() -> Dictionary:
	var boxes := full_floor()
	boxes.append([Vector3(0, -3.6, -6), Vector3(6, 1.8, 3), LEDGE_C])
	var lv := make("Crates", ["shift", "shift", "shift"])
	lv["boxes"] = boxes
	lv["spawn"] = Vector3(0, -3.5, 5)
	lv["goal"] = Vector3(0, -1.6, -6)
	lv["crates"] = [Vector3(3, -4, -1)]
	return lv


## Fence splits the room. Push the crate away from the ledge: it comes round through the wall.
static func through_the_wall() -> Dictionary:
	var boxes := full_floor()
	boxes.append([Vector3(0, -2.5, 0), Vector3(16, 4, 0.5), WALL_C])
	boxes.append([Vector3(0, -3.6, 1.5), Vector3(4, 1.8, 2.5), LEDGE_C])
	var lv := make("Through the wall", ["shift", "shift", "shift"])
	lv["boxes"] = boxes
	lv["spawn"] = Vector3(0, -3.5, -1)
	lv["goal"] = Vector3(0, -1.6, 1.2)
	lv["crates"] = [Vector3(0, -4, -3)]
	return lv


## The pen has no door. Drop the crate (and yourself) through the hole: the half-turn
## floor brings you down at (-x, -z).
static func half_turn_drop() -> Dictionary:
	var boxes := floor_with_hole(Vector2(4, -4))
	boxes.append_array(pen(Vector2(-4, 4)))
	var lv := make("Half-turn drop", ["shift", "half", "shift"])
	lv["boxes"] = boxes
	lv["spawn"] = Vector3(4, -3.5, 2.5)
	lv["goal"] = Vector3(-6, -1.6, 4)
	lv["crates"] = [Vector3(4, -4, 0)]
	return lv


## Same idea, quarter turn: falling through (x, z) lands at (-z, x).
static func quarter_turn_drop() -> Dictionary:
	var boxes := floor_with_hole(Vector2(-4, -4))
	boxes.append_array(pen(Vector2(4, -4)))
	var lv := make("Quarter-turn drop", ["shift", "quarter", "shift"])
	lv["boxes"] = boxes
	lv["spawn"] = Vector3(-4, -3.5, 2.5)
	lv["goal"] = Vector3(2, -1.6, -4)
	lv["crates"] = [Vector3(-4, -4, 0)]
	return lv


## Mirror on z: leaving through the z wall at x comes back at -x. The crate's lane is on the left,
## the ledge on the right.
static func mirror_lane() -> Dictionary:
	var boxes := full_floor()
	boxes.append([Vector3(0, -2.5, 0), Vector3(16, 4, 0.5), WALL_C])         # fence across z = 0
	boxes.append([Vector3(0, -2.5, -4), Vector3(0.5, 4, 8), WALL_C])         # split the -z half...
	boxes.append([Vector3(7.75, -2.5, -4), Vector3(0.5, 4, 8), WALL_C])      # ...also at the x seam
	boxes.append([Vector3(4, -3.6, 1.5), Vector3(3, 1.8, 2.5), LEDGE_C])
	var lv := make("Mirror lane", ["shift", "shift", "mirror"])
	lv["boxes"] = boxes
	lv["spawn"] = Vector3(-4, -3.5, -1)
	lv["goal"] = Vector3(4, -1.6, 1.2)
	lv["crates"] = [Vector3(-4, -4, -3)]
	return lv


## The x walls are a half-turn about x: walk out at floor level, come back in near the ceiling,
## upside down relative to before. The goal shelf hangs up there.
static func gravity_shelf() -> Dictionary:
	var boxes := full_floor()
	boxes.append([Vector3(-5.5, 0.75, 0), Vector3(5, 0.5, 16), FLOOR_C])     # shelf, top y = 1
	boxes.append([Vector3(-5.5, 1.9, -6), Vector3(5, 1.8, 3), LEDGE_C])      # ledge on the shelf
	boxes.append([Vector3(7.5, -1.5, 6), Vector3(1, 6, 4), WALL_C])          # blocks the shortcut
	var lv := make("Gravity shelf", ["half", "shift", "shift"])
	lv["boxes"] = boxes
	lv["spawn"] = Vector3(0, -3.5, -1)
	lv["goal"] = Vector3(-5.5, 3.6, -6)
	lv["crates"] = [Vector3(3, -4, -1)]
	return lv


## Old test room with a couple of crates to mess around with.
static func sandbox() -> Dictionary:
	var lv := make("Sandbox", ["shift", "shift", "shift"])
	lv["crates"] = [Vector3(2, -4, -3), Vector3(-2, -4, -3)]
	return lv


# --- Building blocks ----------------------------------------------------------------------------

static func full_floor() -> Array:
	return [[Vector3(0, -4.75, 0), Vector3(16, 0.5, 16), FLOOR_C]]


## Floor with a square hole centred at (h.x, h.y) in xz.
static func floor_with_hole(h: Vector2, size := 2.0) -> Array:
	var r := size / 2.0
	var x0 := h.x - r
	var x1 := h.x + r
	var z0 := h.y - r
	var z1 := h.y + r
	var out := []
	for piece: Array in [
		[-8.0, x0, -8.0, 8.0], [x1, 8.0, -8.0, 8.0],
		[x0, x1, -8.0, z0], [x0, x1, z1, 8.0],
	]:
		var w: float = piece[1] - piece[0]
		var d: float = piece[3] - piece[2]
		if w > 0.0 and d > 0.0:
			out.append([Vector3((piece[0] + piece[1]) / 2.0, -4.75, (piece[2] + piece[3]) / 2.0),
				Vector3(w, 0.5, d), FLOOR_C])
	return out


## 5x5 walled pen centred at (c.x, c.y) in xz, too tall to climb, with a 1.8 ledge along its -x side.
static func pen(c: Vector2) -> Array:
	return [
		[Vector3(c.x - 2.75, -2.5, c.y), Vector3(0.5, 4, 6), WALL_C],
		[Vector3(c.x + 2.75, -2.5, c.y), Vector3(0.5, 4, 6), WALL_C],
		[Vector3(c.x, -2.5, c.y - 2.75), Vector3(5, 4, 0.5), WALL_C],
		[Vector3(c.x, -2.5, c.y + 2.75), Vector3(5, 4, 0.5), WALL_C],
		[Vector3(c.x - 2, -3.6, c.y), Vector3(1, 1.8, 5), LEDGE_C],
	]


static func make(level_name: String, kinds: Array) -> Dictionary:
	var g: Array[Transform3D] = []
	for a in 3:
		g.append(glue(a, ROOM, kinds[a]))
	return {
		"name": level_name,
		"room": ROOM,
		"glue": g,
		"boxes": test_room(),
		"spawn": Vector3(5, -3.5, -5),
		"goal": Vector3(-4, 1.0, 4),
		"crates": [],
	}


## Map for leaving through the +axis face: q -> B*q - room[axis]*e.
## B keeps the crossing direction e fixed and maps the face onto itself.
static func glue(axis: int, room: Vector3, kind: String) -> Transform3D:
	var e := Vector3.ZERO
	e[axis] = 1.0
	var b := Basis.IDENTITY
	match kind:
		"half":
			b = Basis(e, PI)
		"quarter":
			b = Basis(e, PI / 2.0)
		"mirror":
			var s := Vector3.ONE
			s[(axis + 1) % 3] = -1.0
			b = Basis.from_scale(s)
	b = Basis(b.x.round(), b.y.round(), b.z.round())  # exact signed permutation
	return Transform3D(b, -e * room[axis])


## Shared placeholder layout: floor with a hole, a pillar, a wall chunk, stairs to the goal.
## Deliberately asymmetric so rotations and mirrors are visible.
static func test_room() -> Array:
	var floor_c := Color(0.35, 0.4, 0.5)
	return [
		[Vector3(-5, -4.75, 0), Vector3(6, 0.5, 16), floor_c],
		[Vector3(5, -4.75, 0), Vector3(6, 0.5, 16), floor_c],
		[Vector3(0, -4.75, -5), Vector3(4, 0.5, 6), floor_c],
		[Vector3(0, -4.75, 5), Vector3(4, 0.5, 6), floor_c],
		[Vector3(-6, -2, -6), Vector3(1, 5, 1), Color(0.9, 0.25, 0.2)],
		[Vector3(6, -3.5, -2), Vector3(1, 2, 4), Color(0.2, 0.45, 0.95)],
		[Vector3(4, -3.75, 5), Vector3(2, 0.5, 2), Color(0.3, 0.8, 0.4)],
		[Vector3(2, -2.75, 6.5), Vector3(2, 0.5, 2), Color(0.3, 0.8, 0.4)],
		[Vector3(0, -1.75, 5), Vector3(2, 0.5, 2), Color(0.3, 0.8, 0.4)],
		[Vector3(-1.5, -0.75, 3), Vector3(2, 0.5, 2), Color(0.3, 0.8, 0.4)],
		[Vector3(-4, 0, 4), Vector3(3, 0.5, 3), Color(0.8, 0.5, 0.9)],
	]
