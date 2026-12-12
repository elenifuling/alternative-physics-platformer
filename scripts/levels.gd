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

const ROOM := Vector3(16, 10, 16)


static func all() -> Array[Dictionary]:
	return [
		make("3-Torus", ["shift", "shift", "shift"]),
		make("Half-turn floor", ["shift", "half", "shift"]),
		make("Quarter-turn floor", ["shift", "quarter", "shift"]),
		make("Mirror walls (Klein)", ["shift", "shift", "mirror"]),
		make("Gravity flip walls", ["half", "shift", "shift"]),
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
