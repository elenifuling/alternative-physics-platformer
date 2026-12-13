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
## "ftl": true lets the player run (Shift). 3 s of unbroken running slows the world for 5 s.
## "movers" are platforms on world time: [centre, size, travel, period, colour]. The period is in
## world seconds (FTL runs at 5%, so 0.15 is a 3 s round trip). Only solid during FTL.
## "pendulums" swing a level platform along x, also on world time: [pivot, platform size,
## rod length, period, colour, swing degrees]. Solid only during FTL, like movers.
## "black_holes" are drawn on a pit floor: [centre, radius, (x, z) size of the pit].
## Below "kill_y" (room-local) the player dies and goes back to the spawn.
## "monsters" is a list of floor positions, or [position, speed, patrol positions]. They chase and kill, until you see one from two sides
## at once (two of its copies on screen, see monsters.gd): then it becomes a critter.
## That only works below 6 m/s, so a faster one needs FTL first. Critters go and sit on plates.
## A monster with speed 0 stays put and plugs a corridor.
## "gun": true gives the player the reverse maglev gun (see reverse_gun.gd). "beam_speed" (m/s) slows its beam.
## "critters" is a list of floor positions of critters that are harmless from the start.
## "fog" sets the fog density.
## "keys" shows key prompts until the player has used them (names in key_prompts.gd).
## Jump clears ~1.2, so a 1.8 ledge needs a crate.

const ROOM := Vector3(16, 10, 16)


const FLOOR_C := Color(0.35, 0.4, 0.5)
const WALL_C := Color(0.55, 0.55, 0.65)
const LEDGE_C := WALL_C  # was pink; now textured like the walls
const MOVER_C := Color(1.0, 0.45, 0.2)
const CEIL_C := Color(0.3, 0.32, 0.42)
const GLASS_C := Color(0.6, 0.85, 1.0, 0.22)  # alpha < 1 = drawn as glass, still solid


## Each part opens with a safe room where the new idea happens to the player on its own, then uses it.
## Every mechanic has turned up by level 13: people playing a jam game may not stay much longer.
static func all() -> Array[Dictionary]:
	return [
		# Looping space
		round_trip(),
		crates_intro(),
		echo(),
		pressure_plate(),
		# Monsters
		two_faces(),
		both_sides(),
		# FTL
		lift_off(),
		pendulum(),
		slow_motion(),
		# The reverse gun
		boomerang(),
		round_the_glass(),
		reverse_shot(),
		long_way_home(),
		# Rooms that turn
		send_the_crate(),
		half_turn_drop(),
		quarter_turn_drop(),
		mirror_lane(),
		gravity_shelf(),
		# Finale
		full_circle(),
		# Open space: no floor, no walls, floating platforms
		bottomless(),
		button_below(),
		underside(),
		crates_dont_flip(),
		left_hand(),
		wall_is_the_floor(),
		corner_to_corner(),
		whole_cube(),
		# Toys from every part
		sandbox(),
	]


# --- Title screen ------------------------------------------------------------------------------

## The menu is a level: a small island in a void that loops in every direction, so there is another
## island above, below and all around. Jump on a button to choose. See signs.gd. It has no goal.
static func title() -> Dictionary:
	var lv := make("", ["shift", "shift", "shift"], Vector3(30, 20, 30))
	var rock := Color(0.3, 0.32, 0.45)
	lv["boxes"] = [
		[Vector3(0, -4.75, 0), Vector3(15, 0.5, 15), FLOOR_C],
		[Vector3(0, -5.5, 0), Vector3(12, 1, 12), rock, "rock"],           # underside, seen from below
		[Vector3(0.5, -6.6, -0.5), Vector3(8, 1.2, 8), rock.darkened(0.15), "rock"],
		[Vector3(0, -7.9, 0), Vector3(4, 1.4, 4), rock.darkened(0.3), "rock"],
		[Vector3(-3.4, -4.05, -1), Vector3(3, 0.9, 3), WALL_C],              # button blocks
		[Vector3(3.4, -4.05, -1), Vector3(3, 0.9, 3), WALL_C],
		[Vector3(-6.6, -3, -6.6), Vector3(0.8, 3, 0.8), LEDGE_C],            # posts under the title
		[Vector3(6.6, -3, -6.6), Vector3(0.8, 3, 0.8), LEDGE_C],
	]
	lv["signs"] = [
		["ALTERNATIVE", Vector3(0, 2.1, -7), 1.7, Color(1.0, 0.8, 0.35)],
		["PHYSICS", Vector3(0, -0.3, -7), 1.7, Color(0.95, 0.5, 0.75)],
	]
	lv["buttons"] = [
		["PLAY", Vector3(-3.4, -3.6, -1), "play", Color(0.35, 0.9, 0.55)],
		["EXIT", Vector3(3.4, -3.6, -1), "exit", Color(0.95, 0.4, 0.4)],
	]
	lv.erase("goal")
	lv["haze"] = false
	lv["critters"] = [Vector3(3, -4.5, 4.2)]
	lv["crates"] = [Vector3(5.5, -4, 4)]
	lv["keys"] = ["move", "look", "jump"]
	lv["fog"] = 0.026  # see more islands
	lv["spawn"] = Vector3(0, -3.5, 6)
	return lv


## The end: a fall through a looping void with bits of level in it, into a black hole. See ending.gd.
static func ending() -> Dictionary:
	var lv := make("", ["shift", "shift", "shift"], Vector3(15, 18, 15))
	lv["boxes"] = [
		[Vector3(-5.5, 5, -4), Vector3(3, 0.5, 3), FLOOR_C],
		[Vector3(5.5, -2, -5.5), Vector3(0.5, 3, 2.5), WALL_C],
		[Vector3(6, -7, 3), Vector3(2, 0.5, 3), FLOOR_C],
		[Vector3(-6, -4, 5), Vector3(2, 2, 0.5), WALL_C],
		[Vector3(4.5, 6, 6), Vector3(1.2, 1.2, 1.2), LEDGE_C],
	]
	lv.erase("goal")
	lv["haze"] = false
	lv["ending"] = true
	lv["critters"] = [Vector3(2.6, -4.2, -2.4)]
	lv["crates"] = [Vector3(-3, -4.5, -3)]
	lv["fog"] = 0.03
	lv["spawn"] = Vector3(0, 0, 0)
	return lv


# --- Level drafts -------------------------------------------------------------------------------

## First steps. The goal is right there behind a window, and the only door is behind you. Walk out of
## it and you come in on the other side of the window.
static func round_trip() -> Dictionary:
	var lv := make("Round trip", ["shift", "shift", "shift"])
	var boxes := full_floor()
	boxes.append_array(shell(lv, [doorway(2, 0.0)]))
	boxes.append([Vector3(-4.75, 0, 0), Vector3(5.5, 9, 0.5), WALL_C])       # wall across z = 0...
	boxes.append([Vector3(4.75, 0, 0), Vector3(5.5, 9, 0.5), WALL_C])
	boxes.append([Vector3(0, 2, 0), Vector3(4, 5, 0.5), WALL_C])
	boxes.append([Vector3(0, -2.5, 0), Vector3(4, 4, 0.5), GLASS_C])         # ...with a big window
	lv["boxes"] = boxes
	lv["keys"] = ["move", "look"]
	lv["spawn"] = Vector3(0, -3.5, 3)
	lv["goal"] = Vector3(0, -3.5, -2.5)
	return lv


## Discovery: a plain wall splits the room. Crate and you on the +z side, ledge + goal on
## the other. Push the crate out the +z doorway and follow it: you're on the far side of the wall,
## and the crate is already there.
static func crates_intro() -> Dictionary:
	var lv := make("Other side", ["shift", "shift", "shift"])
	var boxes := full_floor()
	boxes.append_array(shell(lv, [doorway(2, 0.0)]))
	boxes.append([Vector3(0, 0, 0), Vector3(15, 9, 0.5), WALL_C])            # wall across z = 0
	boxes.append([Vector3(0, -3.6, -1.5), Vector3(6, 1.8, 2.5), LEDGE_C])    # ledge against it
	lv["boxes"] = boxes
	lv["spawn"] = Vector3(0, -3.5, 1.5)
	lv["spawn_yaw"] = 0.0  # facing the dividing wall, so the x-ray shows the goal right behind it; doorway is behind you
	lv["goal"] = Vector3(0, -1.6, -1.5)
	lv["crates"] = [Vector3(0, -4, 4)]
	lv["keys"] = ["jump", "xray"]
	return lv


## Discovery: one plate, one door, and glass windows in line with it (no haze). Stand on the plate
## and every door down the line opens at once: it's all the same door. Then the crate holds it.
static func echo() -> Dictionary:
	var lv := make("Echo", ["shift", "shift", "shift"])
	var boxes := full_floor()
	boxes.append_array(shell(lv, [doorway(0, 0.0)]))
	boxes.append([Vector3(7.75, -3, 0), Vector3(0.5, 3, 2), GLASS_C])        # glass in both window holes
	boxes.append([Vector3(-7.75, -3, 0), Vector3(0.5, 3, 2), GLASS_C])
	boxes.append([Vector3(2, 0, -4.5), Vector3(0.5, 9, 7), WALL_C])          # wall across x = 2...
	boxes.append([Vector3(2, 0, 4.5), Vector3(0.5, 9, 7), WALL_C])
	boxes.append([Vector3(2, 1.5, 0), Vector3(0.5, 6, 2), WALL_C])           # ...lintel over the door
	lv["boxes"] = boxes
	lv["haze"] = false
	lv["doors"] = [[Vector3(2, -3, 0), Vector3(0.5, 3, 2), "a"]]
	lv["plates"] = [[Vector3(-2, -4.5, 0), "a"]]
	lv["crates"] = [Vector3(-4, -4, 4)]
	lv["spawn"] = Vector3(-5, -3.5, 0)
	lv["spawn_yaw"] = -90.0  # facing +x: plate, door, and the windows beyond
	lv["goal"] = Vector3(5, -3.5, 0)
	return lv


## Glass splits the room: crate (and you) on the west side, plate + door on the east. Push the
## crate out through the west portal; it comes back in from the east, then onto the plate.
static func pressure_plate() -> Dictionary:
	var lv := make("Pressure plate", ["shift", "shift", "shift"])
	var boxes := full_floor()
	boxes.append_array(shell(lv, [doorway(0, 2.0)]))
	boxes.append([Vector3(-2.25, 0.25, -4), Vector3(10.5, 9.5, 0.5), WALL_C])  # wall across z = -4...
	boxes.append([Vector3(6.25, 0.25, -4), Vector3(2.5, 9.5, 0.5), WALL_C])
	boxes.append([Vector3(4, 1.75, -4), Vector3(2, 6.5, 0.5), WALL_C])         # ...lintel over the door
	boxes.append([Vector3(0, -2.5, 1.875), Vector3(0.5, 4, 11.25), GLASS_C])   # glass divider along x = 0
	boxes.append([Vector3(0, 2, 1.875), Vector3(0.5, 5, 11.25), WALL_C])       # wall above it
	lv["boxes"] = boxes
	lv["doors"] = [[Vector3(4, -3, -4), Vector3(2, 3, 0.5), "a"]]
	lv["plates"] = [[Vector3(4, -4.5, 2), "a"]]
	lv["crates"] = [Vector3(-4, -4, 2)]
	lv["spawn"] = Vector3(-4, -3.5, 5)
	lv["goal"] = Vector3(4, -3.5, -6)
	return lv


## Push the crate into the floor hole: the half-turn floor drops it down a sealed glass shaft
## onto the plate. The plate opens the door to the goal room, which is behind you at the start.
static func send_the_crate() -> Dictionary:
	var lv := make("Send the crate", ["shift", "half", "shift"])
	var boxes := floor_with_hole(Vector2(4, -4))
	boxes.append_array(shell(lv, [], [Rect2(-5, 3, 2, 2)]))  # sky only over the shaft
	for w: Array in [  # glass shaft round (-4, 4), 2x2 inside: the crate lands centred on the plate
		[Vector3(-5.25, 0, 4), Vector3(0.5, 9, 3)], [Vector3(-2.75, 0, 4), Vector3(0.5, 9, 3)],
		[Vector3(-4, 0, 2.75), Vector3(2, 9, 0.5)], [Vector3(-4, 0, 5.25), Vector3(2, 9, 0.5)],
	]:
		boxes.append([w[0], w[1], GLASS_C])
	boxes.append([Vector3(3, 0, 5.25), Vector3(0.5, 9, 4.5), WALL_C])        # goal room: x = 3 wall
	boxes.append([Vector3(3.875, 0, 3), Vector3(1.25, 9, 0.5), WALL_C])      # z = 3 wall, door at x 4.5..6.5
	boxes.append([Vector3(7, 0, 3), Vector3(1, 9, 0.5), WALL_C])
	boxes.append([Vector3(5.5, 1.5, 3), Vector3(2, 6, 0.5), WALL_C])         # lintel
	lv["boxes"] = boxes
	lv["doors"] = [[Vector3(5.5, -3, 3), Vector3(2, 3, 0.5), "a"]]
	lv["plates"] = [[Vector3(-4, -4.5, 4), "a"]]
	lv["crates"] = [Vector3(4, -4, -1)]
	lv["spawn"] = Vector3(4, -3.5, 1.5)
	lv["goal"] = Vector3(5.5, -3.5, 6)
	return lv


## The sealed tower is only open to the sky. A trapdoor (held open by the plate) drops you in:
## the half-turn floor brings you down at (-x, -z). Needs one crate on the plate, one dropped.
static func half_turn_drop() -> Dictionary:
	var lv := make("Half-turn drop", ["shift", "half", "shift"])
	var boxes := floor_with_hole(Vector2(4, -4))
	boxes.append_array(shell(lv, [], [Rect2(-6.5, 1.5, 5, 5)]))  # open over the tower
	boxes.append_array(pen(Vector2(-4, 4), true))
	lv["boxes"] = boxes
	lv["doors"] = [[Vector3(4, -4.75, -4), Vector3(2, 0.5, 2), "a"]]
	lv["plates"] = [[Vector3(-4, -4.5, -4), "a"]]
	lv["spawn"] = Vector3(0, -3.5, 2.5)
	lv["spawn_yaw"] = 110.0  # facing the sealed tower; trapdoor and plate are behind you
	lv["goal"] = Vector3(-4, -3.5, 4)
	lv["crates"] = [Vector3(4, -4, 0), Vector3(-4, -4, -1)]
	return lv


## Same idea, quarter turn: falling through (x, z) lands at (-z, x).
static func quarter_turn_drop() -> Dictionary:
	var boxes := floor_with_holes([Vector2(-4, -4), Vector2(0, 4), Vector2(-5, 2), Vector2(5, 4), Vector2(2, 0)])
	boxes.append_array(pen(Vector2(4, -4)))
	var lv := make("Quarter-turn drop", ["shift", "quarter", "shift"])
	lv["boxes"] = boxes
	lv["spawn"] = Vector3(-4, -3.5, 2.5)
	lv["goal"] = Vector3(4, -3.5, -4)
	return lv


## Mirror on z: leaving through the z wall at x comes back at -x. The crate's lane is on the left,
## the ledge on the right.
static func mirror_lane() -> Dictionary:
	var boxes := full_floor()
	boxes.append([Vector3(0, -2.5, 0), Vector3(16, 4, 0.5), WALL_C])         # fence across z = 0
	boxes.append([Vector3(0, -2.5, -4), Vector3(0.5, 4, 8), WALL_C])         # split the -z half...
	boxes.append([Vector3(7.75, -2.5, -4), Vector3(0.5, 4, 8), WALL_C])      # ...also at the x seam
	var lv := make("Mirror lane", ["shift", "shift", "mirror"])
	lv["boxes"] = boxes
	lv["spawn"] = Vector3(-4, -3.5, -1)
	lv["goal"] = Vector3(4, -3.5, 1.5)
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


## First FTL. The only way to go is along a trench that loops, past a blur in an alcove. Keep running
## and the world slows down: the blur is a lift, and it is solid now. (The lift must stay out of the
## lane: it turns solid just before FTL, and running into it would break the charge.)
static func lift_off() -> Dictionary:
	var lv := make("Lift off", ["shift", "shift", "shift"])
	lv["boxes"] = full_floor() + [
		[Vector3(4.75, -2, 0), Vector3(6.5, 5, 16), WALL_C],                 # trench sides, top y = 0.5
		[Vector3(-6.25, -2, 0), Vector3(3.5, 5, 16), WALL_C],
		[Vector3(-3, -2, -6.5), Vector3(3, 5, 3), WALL_C],                   # alcove between these two
		[Vector3(-3, -2, 3.5), Vector3(3, 5, 9), WALL_C],
	]
	lv["haze"] = false
	lv["ftl"] = true
	lv["keys"] = ["run"]
	lv["movers"] = [[Vector3(-3, -4.6, -3), Vector3(2.9, 0.4, 3.9), Vector3(0, 5, 0), 0.2, MOVER_C]]
	lv["spawn"] = Vector3(0, -3.5, 5)
	lv["goal"] = Vector3(-6.2, 1.5, -3)
	return lv


## Not in the game at the moment: Lift off teaches the same thing.
## The platform up to the goal is a blur. Run down the open lane, round and round the torus, until
## you hit FTL: the world slows down enough to ride it.
static func light_speed() -> Dictionary:
	var lv := make("Light speed", ["shift", "shift", "shift"])
	var boxes := full_floor()
	boxes.append([Vector3(-5, -2, -4), Vector3(4, 5, 4), WALL_C])            # tower, top y = 0.5
	lv["boxes"] = boxes
	lv["haze"] = false
	lv["ftl"] = true
	lv["movers"] = [[Vector3(0, -4.3, -0.45), Vector3(3, 0.4, 3), Vector3(-5, 4.6, 0), 0.15, MOVER_C]]
	lv["spawn"] = Vector3(5, -3.5, 6)
	lv["goal"] = Vector3(-5, 1.5, -4.5)
	return lv


## A pit splits the room, too wide to jump, with a black hole at the bottom. The pendulum over it is
## too fast to touch. Run the lane behind the glass (it wraps in z) until FTL, then ride across.
## The wall on the x seam stops you walking round the torus to the far side, and the low gate makes
## leaping the pit at full running speed very hard (not impossible).
static func pendulum() -> Dictionary:
	var lv := make("Event horizon", ["shift", "shift", "shift"], Vector3(26, 12, 16))
	lv["boxes"] = [
		[Vector3(0, 5.75, 0), Vector3(26, 0.5, 16), CEIL_C],
		[Vector3(0, -5.75, 0), Vector3(12, 0.5, 16), FLOOR_C],               # pit floor
		[Vector3(-9.5, -3.5, 0), Vector3(7, 5, 16), FLOOR_C],                # near side, top y = -1
		[Vector3(9.5, -3.5, 0), Vector3(7, 5, 16), FLOOR_C],                 # far side
		[Vector3(-12.75, 2.25, 0), Vector3(0.5, 6.5, 16), WALL_C],           # x seam
		[Vector3(12.75, 2.25, 0), Vector3(0.5, 6.5, 16), WALL_C],
		[Vector3(-6.15, 2.25, -4.75), Vector3(0.3, 6.5, 6.5), GLASS_C],      # glass along the pit...
		[Vector3(-6.15, 2.25, 4.75), Vector3(0.3, 6.5, 6.5), GLASS_C],
		[Vector3(-6.15, 3.35, 0), Vector3(0.3, 4.3, 3), GLASS_C],            # ...and over the gate
		[Vector3(0, 3.95, 0), Vector3(0.6, 3.1, 3.2), WALL_C],               # pendulum mount
	]
	lv["haze"] = false
	lv["ftl"] = true
	lv["pendulums"] = [[Vector3(0, 2.4, 0), Vector3(3, 0.4, 3), 5.74, 0.18, MOVER_C, 50.0]]
	lv["black_holes"] = [[Vector3(0, -5.45, 0), 1.3, Vector2(12, 16)]]
	lv["kill_y"] = -3.9
	lv["spawn"] = Vector3(-11.5, -0.1, 0)
	lv["spawn_yaw"] = -90.0  # facing the gate, the pendulum and the goal beyond
	lv["goal"] = Vector3(10, -0.2, 0)
	return lv


## First monster, safely behind glass. It stands on the x seam, so from the closed door you see it on
## your left and on your right: it turns into a critter while you stand there. The critter walks onto
## the plate in its cage, and that opens the door.
static func two_faces() -> Dictionary:
	var lv := make("Two faces", ["shift", "shift", "shift"])
	var boxes := full_floor()
	boxes.append([Vector3(0, 0, 7.75), Vector3(16, 9, 0.5), WALL_C])         # no way round in z
	boxes.append([Vector3(-4.5, -2.5, 0), Vector3(7, 4, 0.5), GLASS_C])      # glass front...
	boxes.append([Vector3(4.5, -2.5, 0), Vector3(7, 4, 0.5), GLASS_C])
	boxes.append([Vector3(0, -1, 0), Vector3(2, 1, 0.5), GLASS_C])           # ...over the door
	boxes.append([Vector3(-5.75, -2.5, -5.5), Vector3(0.5, 4, 4), GLASS_C])  # cage round (8, -5.5)
	boxes.append([Vector3(5.75, -2.5, -5.5), Vector3(0.5, 4, 4), GLASS_C])
	boxes.append([Vector3(-7, -2.5, -3.75), Vector3(2, 4, 0.5), GLASS_C])
	boxes.append([Vector3(7, -2.5, -3.75), Vector3(2, 4, 0.5), GLASS_C])
	boxes.append([Vector3(0, 0, -7.75), Vector3(16, 9, 0.5), WALL_C])
	lv["boxes"] = boxes
	lv["haze"] = false
	lv["doors"] = [[Vector3(0, -3, 0), Vector3(2, 3, 0.5), "a"]]
	lv["plates"] = [[Vector3(7, -4.5, -5), "a"]]
	lv["monsters"] = [[Vector3(7.9, -4.5, -6.3), 3.0]]
	lv["spawn"] = Vector3(0, -3.5, 6.5)
	lv["goal"] = Vector3(0, -3.5, -5)
	return lv


## A monster guards the dead end with the goal. Stand halfway between it and its copy next door and
## you see its left and right side at once: it turns into a critter. Or lure it out, then beat it
## back to the goal by going round the torus.
static func both_sides() -> Dictionary:
	var lv := make("Both sides", ["shift", "shift", "shift"])
	var boxes := full_floor()
	boxes.append([Vector3(0, -2.5, -7.25), Vector3(5, 4, 0.5), WALL_C])      # dead end, open to +z
	boxes.append([Vector3(-2.25, -2.5, -5.25), Vector3(0.5, 4, 3.5), WALL_C])
	boxes.append([Vector3(2.25, -2.5, -5.25), Vector3(0.5, 4, 3.5), WALL_C])
	lv["boxes"] = boxes
	lv["haze"] = false
	lv["monsters"] = [Vector3(0, -4.5, -3)]
	lv["spawn"] = Vector3(0, -3.5, 5)
	lv["goal"] = Vector3(0, -3.5, -6)
	return lv


## FTL + monsters. The goal is in a glass cell whose door needs something on the plate, and the only
## candidate is a monster circling the cell too fast to look at. Run the lane at the x seam until FTL,
## then stop and look down the lane: the monster and its copy next door are on either side.
static func slow_motion() -> Dictionary:
	var lv := make("Slow motion", ["shift", "shift", "shift"])
	var boxes := full_floor()
	boxes.append([Vector3(0, 0, -1.75), Vector3(4, 9, 0.5), GLASS_C])        # cell, floor to ceiling
	boxes.append([Vector3(-1.75, 0, 0.25), Vector3(0.5, 9, 3.5), GLASS_C])
	boxes.append([Vector3(1.75, 0, 0.25), Vector3(0.5, 9, 3.5), GLASS_C])
	boxes.append([Vector3(0, 1.5, 1.75), Vector3(3, 6, 0.5), GLASS_C])       # over the door
	lv["boxes"] = boxes
	lv["haze"] = false
	lv["ftl"] = true
	lv["doors"] = [[Vector3(0, -3, 1.75), Vector3(3, 3, 0.5), "a"]]
	lv["plates"] = [[Vector3(0, -4.5, 6.5), "a"]]
	lv["monsters"] = [[Vector3(-3, -4.5, -3), 20.0,
		[Vector3(3, -4.5, -3), Vector3(3, -4.5, 3), Vector3(-3, -4.5, 3), Vector3(-3, -4.5, -3)]]]
	lv["spawn"] = Vector3(7.5, -3.5, 7)
	lv["goal"] = Vector3(0, -3.5, -0.4)
	return lv


## First shot. A straight corridor with a monster stuck in it. Fire past it: the beam starts at the far
## wall, flies back to the gun, and hits the monster from behind.
static func boomerang() -> Dictionary:
	var lv := make("Boomerang", ["shift", "shift", "shift"])
	var boxes := full_floor()
	boxes.append_array(shell(lv, []))
	boxes.append([Vector3(-4.375, 0, 0), Vector3(6.25, 9, 15), WALL_C])      # corridor, 2.5 wide
	boxes.append([Vector3(4.375, 0, 0), Vector3(6.25, 9, 15), WALL_C])
	lv["boxes"] = boxes
	lv["haze"] = false
	lv["gun"] = true
	lv["beam_speed"] = 18.0  # slow enough to follow, fast enough not to look like it flew there first
	lv["keys"] = ["fire"]
	lv["monsters"] = [[Vector3(0, -4.5, -2), 0.0]]
	lv["spawn"] = Vector3(0, -3.5, 6.5)
	lv["goal"] = Vector3(0, -3.5, -5.5)
	return lv


## The beam bends. Same room as Reverse shot, but you can see through the wall: aim past the monster
## through the glass, and watch the beam come round the end of it.
static func round_the_glass() -> Dictionary:
	var lv := make("Round the glass", ["shift", "shift", "shift"])
	var boxes := full_floor()
	boxes.append_array(shell(lv, []))
	boxes.append([Vector3(2.25, 0, 0), Vector3(10.5, 9, 0.5), GLASS_C])      # gap on the left only
	boxes.append([Vector3(0, 0, -5.125), Vector3(15, 9, 4.75), WALL_C])      # leaves a lane 2.5 wide
	lv["boxes"] = boxes
	lv["haze"] = false
	lv["gun"] = true
	lv["beam_speed"] = 12.0
	lv["monsters"] = [[Vector3(1, -4.5, -1.5), 0.0]]
	lv["spawn"] = Vector3(6, -3.5, 6)
	lv["spawn_yaw"] = 20.0  # monster and goal in view
	lv["goal"] = Vector3(5.5, -3.5, -1.5)
	return lv


## The reverse gun. A monster too fast to outrun waits behind the wall, on the way to the goal. X-ray
## the wall and shoot the far side of the room: the beam comes back round the corner, through it.
static func reverse_shot() -> Dictionary:
	var lv := make("Reverse shot", ["shift", "shift", "shift"])
	var boxes := full_floor()
	boxes.append_array(shell(lv, []))
	boxes.append([Vector3(2.25, 0, 0), Vector3(10.5, 9, 0.5), WALL_C])       # gap on the left only
	lv["boxes"] = boxes
	lv["gun"] = true
	lv["haze"] = false  # it would hide your own copies when you x-ray the outer walls
	lv["monsters"] = [[Vector3(1, -4.5, -2.3), 9.0]]
	lv["keys"] = ["aim_xray"]
	lv["spawn"] = Vector3(4, -3.5, 5)
	lv["goal"] = Vector3(5.5, -3.5, -5.5)
	return lv


## The gun and the torus. The wall has no gap this time, so the only way back to the gun is out of the
## far door and in through the one on your side.
static func long_way_home() -> Dictionary:
	var lv := make("Long way home", ["shift", "shift", "shift"])
	var boxes := full_floor()
	boxes.append_array(shell(lv, [doorway(2, 5.0)]))
	boxes.append([Vector3(0, 0, 0), Vector3(15, 9, 0.5), WALL_C])            # wall across z = 0, no gap
	boxes.append([Vector3(-1.875, 0, -5.125), Vector3(11.25, 9, 4.75), WALL_C])  # leaves a lane behind it
	lv["boxes"] = boxes
	lv["haze"] = false
	lv["gun"] = true
	lv["beam_speed"] = 16.0  # slow enough to see which way it goes
	lv["monsters"] = [[Vector3(0, -4.5, -1.5), 9.0]]
	lv["spawn"] = Vector3(-1, -3.5, 4)
	lv["goal"] = Vector3(-5.5, -3.5, -1.5)
	return lv


## Finale for the gun. The goal is at the end of a winding lane with a fast monster in every stretch.
## But the last stretch is right behind you: x-ray the back wall and shoot into it, and the beam
## winds all the way back through the maze, through every monster. (Clearing it lane by lane works too.)
static func full_circle() -> Dictionary:
	var lv := make("Full circle", ["shift", "shift", "shift"])
	var boxes := full_floor()
	boxes.append_array(shell(lv, []))
	boxes.append([Vector3(1.25, 0, 2.25), Vector3(12.5, 9, 0.5), WALL_C])    # gap on the left...
	boxes.append([Vector3(-1.25, 0, -0.75), Vector3(12.5, 9, 0.5), WALL_C])  # ...right...
	boxes.append([Vector3(1.25, 0, -3.75), Vector3(12.5, 9, 0.5), WALL_C])   # ...and left again
	lv["boxes"] = boxes
	lv["haze"] = false
	lv["gun"] = true
	lv["beam_speed"] = 24.0
	lv["monsters"] = [[Vector3(0, -4.5, 0.75), 9.0], [Vector3(0, -4.5, -2.25), 9.0], [Vector3(1, -4.5, -4.9), 9.0]]  # the last one stands where the beam cuts the corner
	lv["spawn"] = Vector3(4, -3.5, 5)
	lv["goal"] = Vector3(5.5, -3.5, -5.75)
	return lv


## A bigger room with a bit of everything. Floor and ceiling are a half-turn, so the hole drops you
## at (-x, -z); z is a mirror, so walking through it swaps left and right; x is a plain loop to run in.
static func sandbox() -> Dictionary:
	var lv := make("Sandbox", ["shift", "half", "mirror"], Vector3(20, 10, 20))
	lv["boxes"] = [
		[Vector3(-2.5, -4.75, 0), Vector3(15, 0.5, 20), FLOOR_C],            # floor, hole at (6, -5)
		[Vector3(8.5, -4.75, 0), Vector3(3, 0.5, 20), FLOOR_C],
		[Vector3(6, -4.75, -8), Vector3(2, 0.5, 4), FLOOR_C],
		[Vector3(6, -4.75, 3), Vector3(2, 0.5, 14), FLOOR_C],
		[Vector3(-4, -2, -7.5), Vector3(4, 5, 4), LEDGE_C],                  # tower for the lift, top y = 0.5
		[Vector3(-6, -2.5, -1.5), Vector3(5, 4, 0.5), WALL_C],               # something to shoot through
		[Vector3(4.25, -2.5, 1.5), Vector3(0.5, 4, 1), GLASS_C],             # monster cage, door on the left
		[Vector3(4.25, -2.5, 4.5), Vector3(0.5, 4, 1), GLASS_C],
		[Vector3(4.25, -1, 3), Vector3(0.5, 1, 2), GLASS_C],
		[Vector3(8.75, -2.5, 3), Vector3(0.5, 4, 4), GLASS_C],
		[Vector3(6.5, -2.5, 0.75), Vector3(5, 4, 0.5), GLASS_C],
		[Vector3(6.5, -2.5, 5.25), Vector3(5, 4, 0.5), GLASS_C],
	]
	lv["haze"] = false
	lv["ftl"] = true
	lv["gun"] = true
	lv["doors"] = [[Vector3(4.25, -3, 3), Vector3(0.5, 3, 2), "a"]]
	lv["plates"] = [[Vector3(0, -4.5, 3), "a"]]
	lv["crates"] = [Vector3(-2, -4, 1), Vector3(2, -4, -2)]
	lv["movers"] = [[Vector3(-0.4, -4.6, -7.5), Vector3(3, 0.4, 3), Vector3(0, 5, 0), 0.2, MOVER_C]]
	lv["monsters"] = [[Vector3(6.5, -4.5, 3), 4.0], [Vector3(-3.5, -4.5, -3.6), 0.0]]  # caged, and a target
	lv["spawn"] = Vector3(-2, -3.5, 6)
	lv["goal"] = Vector3(-4.5, 1.5, -7.5)
	return lv


# --- Open space ---------------------------------------------------------------------------------
## No shell, no floor: floating platforms in a taller room, so falling just loops. "haze" is off
## (open on every side). Platform tops are the heights you stand on; standing centre = top + 1.
const OPEN := Vector3(16, 12, 16)
const RED_C := Color(0.95, 0.6, 0.6)
const BLUE_C := Color(0.6, 0.7, 1.0)


## Slab with its top at `top`, spanning x0..x1 and z0..z1.
static func plat(x0: float, x1: float, z0: float, z1: float, top: float, col := FLOOR_C) -> Array:
	return [Vector3((x0 + x1) / 2.0, top - 0.25, (z0 + z1) / 2.0), Vector3(x1 - x0, 0.5, z1 - z0), col]


## Glass corridor along x on a ledge whose top is `top`, centred on z = zc, with a lid, so nothing can be
## dropped into it from above (the floor loops, so you could otherwise fall in from the top). The open
## end is x0; put doors across it. Inner width 2, inner height 2.7.
static func corridor(x0: float, x1: float, zc: float, top: float) -> Array:
	var h := 2.7
	var cy := top + h / 2.0
	var len := x1 - x0
	return [
		[Vector3((x0 + x1) / 2.0, cy, zc + 1.25), Vector3(len, h, 0.5), GLASS_C],
		[Vector3((x0 + x1) / 2.0, cy, zc - 1.25), Vector3(len, h, 0.5), GLASS_C],
		[Vector3(x1 + 0.25, cy, zc), Vector3(0.5, h, 3.0), GLASS_C],
		[Vector3((x0 + x1 + 0.5) / 2.0, top + h + 0.25, zc), Vector3(len + 0.5, 0.5, 3.0), GLASS_C],
	]


## Floor and ceiling are one plain loop. The goal hangs in the air over the start platform: climb the
## staircase round the room and jump at it, or step off the edge and fall in from above.
static func bottomless() -> Dictionary:
	var lv := make("Bottomless", ["shift", "shift", "shift"], OPEN)
	lv["boxes"] = [
		plat(-6.5, -3.5, 2.5, 5.5, -4.5), plat(-2, 1, 4, 7, -3.5), plat(2, 5, 1, 4, -2.5),
		plat(2, 5, -4, -1, -1.5), plat(-2.5, 0.5, -6.5, -3.5, -0.5), plat(-7, -4, -4.5, -1.5, 0.5),
		plat(-7, -4, 0, 3, 1.5),
	]
	lv["haze"] = false
	lv["spawn"] = Vector3(-5, -3.5, 4)
	lv["goal"] = Vector3(-5, 3.0, 4)
	return lv


## Half-turn floor again. Fall off the start platform's east edge and you land on the crate's platform.
## Push the crate off its east edge: it lands on the plate by the start. The plate opens the lid on the
## glass tube over the goal, and the way into the tube is falling from the crate platform's north edge.
static func button_below() -> Dictionary:
	var lv := make("Button below", ["shift", "half", "shift"], OPEN)
	var boxes := [plat(1.5, 7, 3, 7, -4.5), plat(-8, -3.5, -6.5, -3, -4.5), plat(3.5, 7.5, 4.1, 8, 0.0)]
	for w: Array in [  # glass tube, 3 x 2.9 inside, round (5.5, 6.05)
		[Vector3(3.75, 1.5, 6.05), Vector3(0.5, 3, 3.9)], [Vector3(7.25, 1.5, 6.05), Vector3(0.5, 3, 3.9)],
		[Vector3(5.5, 1.5, 4.35), Vector3(3, 3, 0.5)], [Vector3(5.5, 1.5, 7.75), Vector3(3, 3, 0.5)],
	]:
		boxes.append([w[0], w[1], GLASS_C])
	lv["boxes"] = boxes
	lv["doors"] = [[Vector3(5.5, 3.25, 6.05), Vector3(3, 0.5, 2.9), "a"]]
	lv["plates"] = [[Vector3(2.8, -4.5, 5.0), "a"]]
	lv["crates"] = [Vector3(-5.5, -4, -5)]
	lv["haze"] = false
	lv["spawn"] = Vector3(5.5, -3.7, 5.0)
	lv["goal"] = Vector3(5.5, 1.0, 6.05)
	return lv


## The x walls are a half-turn about x: you come out at height -y and depth -z, still falling room-down.
## Ahead (east) are stepping stones with a gap too wide to jump, so trying it just drops you. The way is
## BACK: walk west off the start platform, cross the west wall at floor level, and you come out near the
## ceiling on the east side, onto the goal ledge.
static func underside() -> Dictionary:
	var lv := make("Height swap", ["half", "shift", "shift"], OPEN)
	lv["boxes"] = [
		plat(-8, 2, -6, -1, -4.5), plat(6.5, 8, -6, -1, -4.5),  # start platform, far stone (gap 4.5)
		plat(1, 8, 0, 7, 2.5),                                   # goal ledge, up by the ceiling
	]
	lv["haze"] = false
	lv["kill_y"] = -5.2  # falling off the east end restarts; walking back is the way
	lv["spawn"] = Vector3(0.5, -3.7, -3.5)
	lv["spawn_yaw"] = -90.0
	lv["goal"] = Vector3(3.5, 3.3, 3.5)
	return lv


## A crate goes through the half-turn too: it comes out near the ceiling and drops onto the plate up on
## the goal ledge, which opens the gate across it. Push the crate east off the start platform, then follow.
static func crates_dont_flip() -> Dictionary:
	var lv := make("Lifted crate", ["half", "shift", "shift"], OPEN)
	var boxes := [plat(0, 8, -6, -1, -4.5), plat(-8, -1, 0, 7, 2.5)]
	boxes.append_array(corridor(-4.5, -1.5, 3.5, 2.5))
	lv["boxes"] = boxes
	lv["doors"] = [[Vector3(-4.25, 3.85, 3.5), Vector3(0.5, 2.7, 2.0), "a"]]
	lv["plates"] = [[Vector3(-6.0, 2.5, 3.5), "a"]]
	lv["crates"] = [Vector3(4, -4, -3.5)]
	lv["haze"] = false
	lv["spawn"] = Vector3(1.5, -3.7, -3.5)
	lv["spawn_yaw"] = -90.0
	lv["goal"] = Vector3(-2.3, 3.3, 3.5)
	return lv


## z is a mirror, so the red lane and the blue lane are one long lane: go off the north end of one and
## you are at the south end of the other. Crate 1 on plate a opens the bridge. Crate 2 has to go
## round the mirror to land on plate b, and that opens the cage round the goal.
static func left_hand() -> Dictionary:
	var lv := make("Left hand", ["shift", "shift", "mirror"], OPEN)
	var boxes := [
		plat(-5.5, -2, -8, 8, -4.5, RED_C), plat(2, 5.5, -8, 8, -4.5, BLUE_C), plat(-2, 2, -1.5, 1.5, -4.5),
	]
	for w: Array in [  # cage round the goal (4, -5.5): door b on the north face
		[Vector3(2.75, -3, -5.5), Vector3(0.5, 3, 2.5)], [Vector3(5.25, -3, -5.5), Vector3(0.5, 3, 2.5)],
		[Vector3(4, -3, -6.75), Vector3(2, 3, 0.5)], [Vector3(4, -1.25, -5.5), Vector3(2.5, 0.5, 2.5)],
	]:
		boxes.append([w[0], w[1], GLASS_C])
	lv["boxes"] = boxes
	lv["doors"] = [[Vector3(0, -3, 0), Vector3(0.5, 3, 3), "a"], [Vector3(4, -3, -4.25), Vector3(2, 3, 0.5), "b"]]
	lv["plates"] = [[Vector3(-4, -4.5, -1.3), "a"], [Vector3(-4, -4.5, -6.9), "b"]]
	lv["crates"] = [Vector3(-4, -4, -3.3), Vector3(4, -4, 3)]
	lv["haze"] = false
	lv["spawn"] = Vector3(-4, -3.5, -5.0)
	lv["spawn_yaw"] = 180.0
	lv["goal"] = Vector3(4, -3.5, -5.5)
	return lv


## The x walls are a quarter turn (the room is square in y and z): you come out at height -z, so where
## you cross decides how high you arrive. The goal is on the top ledge, which needs a high arrival; a
## middle crossing lands on the lower ledge and you climb the steps. Cross too low and you fall out.
static func wall_is_the_floor() -> Dictionary:
	var lv := make("Wall is the floor", ["quarter", "shift", "shift"], Vector3(16, 12, 12))
	lv["boxes"] = [
		plat(-4, 8, -3.5, 3.5, -4.5), plat(-8, -1, -5.5, -2.5, -1.0), plat(-8, -1, -5.5, -2.5, 2.0),
		plat(-8, -6.5, -2, -0.5, 0.0), plat(-5, -3.5, -2, -0.5, 1.0),
	]
	lv["haze"] = false
	lv["spawn"] = Vector3(4, -3.7, 0)
	lv["spawn_yaw"] = -90.0
	lv["goal"] = Vector3(-4, 2.8, -4.0)
	return lv


## Half-turn on x and a mirror on z. The goal ledge is up near the ceiling and a gate shuts it. Push the
## crate north along the lane: through the mirror it comes out on the far platform, onto the plate. Follow
## it, jump back over to the lane, and cross the east end: you come out high, on the ledge, past the plate.
static func corner_to_corner() -> Dictionary:
	var lv := make("Corner to corner", ["half", "shift", "mirror"], OPEN)
	var boxes := [
		plat(0, 6, -8, 8, -4.5), plat(6, 8, -6, -1, -4.5), plat(-6, -2, -8, -4, -4.5), plat(-8, -1, 0, 7, 2.5),
	]
	boxes.append_array(corridor(-4.5, -1.5, 3.5, 2.5))
	lv["boxes"] = boxes
	lv["doors"] = [[Vector3(-4.25, 3.85, 3.5), Vector3(0.5, 2.7, 2.0), "a"]]
	lv["plates"] = [[Vector3(-4, -4.5, -6.2), "a"]]
	lv["crates"] = [Vector3(4, -4, 2)]
	lv["haze"] = false
	lv["spawn"] = Vector3(4, -3.7, -1.5)
	lv["spawn_yaw"] = 180.0
	lv["goal"] = Vector3(-2.3, 3.3, 3.5)
	return lv


## Everything together. Two crates, two plates, two gates in a row on the goal ledge. Crate 1 goes off
## the west edge and falls onto plate a up above. Crate 2 goes north through the mirror onto plate b.
## Then cross the east end and walk through both gates.
static func whole_cube() -> Dictionary:
	var lv := make("The whole cube", ["half", "shift", "mirror"], OPEN)
	var boxes := [
		plat(0, 6, -8, 8, -4.5), plat(6, 8, -6, -1, -4.5), plat(-6, -2, -8, -4, -4.5),
		plat(-2, 2, -6, -1, 3.5), plat(-8, -1, 0, 7, 2.5),
	]
	boxes.append_array(corridor(-6.5, -1.5, 3.5, 2.5))
	lv["boxes"] = boxes
	lv["doors"] = [
		[Vector3(-6.25, 3.85, 3.5), Vector3(0.5, 2.7, 2.0), "a"],
		[Vector3(-4.25, 3.85, 3.5), Vector3(0.5, 2.7, 2.0), "b"],
	]
	lv["plates"] = [[Vector3(-0.9, 3.5, -3.5), "a"], [Vector3(-4, -4.5, -6.2), "b"]]
	lv["crates"] = [Vector3(3, -4, -3.5), Vector3(4, -4, 2)]
	lv["haze"] = false
	lv["spawn"] = Vector3(4, -3.7, -1.5)
	lv["spawn_yaw"] = 180.0
	lv["goal"] = Vector3(-2.5, 3.3, 3.5)
	return lv


# --- Building blocks ----------------------------------------------------------------------------

## Solid outer walls on the x and z faces (0.5 thick, floor to ceiling), with walk-through portals.
## Each portal is [axis, Rect2] on the +axis face in (u, v) = (axis+1, axis+2) coords; the matching
## hole on the -axis face is found through the gluing, so mirrors/turns line up automatically.
## Also a solid ceiling, except over `sky` (Rect2s in x, z) where things should fall in from above.
static func shell(lv: Dictionary, portals: Array, sky: Array = []) -> Array:
	var out := []
	var room: Vector3 = lv["room"]
	var half := room / 2.0
	var ceil_pieces := [Rect2(-half.x, -half.z, room.x, room.z)]
	for r: Rect2 in sky:
		ceil_pieces = _subtract(ceil_pieces, r)
	for p: Rect2 in ceil_pieces:
		var cc := p.get_center()
		out.append([Vector3(cc.x, half.y - 0.25, cc.y), Vector3(p.size.x, 0.5, p.size.y), CEIL_C])
	for a: int in [0, 2]:
		var u := (a + 1) % 3
		var v := (a + 2) % 3
		var t: Transform3D = lv["glue"][a]
		var cuts_plus := []
		var cuts_minus := []
		for pt: Array in portals:
			if pt[0] != a:
				continue
			var r: Rect2 = pt[1]
			cuts_plus.append(r)
			var c0 := Vector3.ZERO
			var c1 := Vector3.ZERO
			c0[a] = half[a]
			c1[a] = half[a]
			c0[u] = r.position.x
			c0[v] = r.position.y
			c1[u] = r.end.x
			c1[v] = r.end.y
			var m0 := t * c0
			var m1 := t * c1
			cuts_minus.append(Rect2(Vector2(minf(m0[u], m1[u]), minf(m0[v], m1[v])),
				Vector2(absf(m1[u] - m0[u]), absf(m1[v] - m0[v]))))
		for side in [1.0, -1.0]:
			var pieces := [Rect2(Vector2(-half[u], -half[v]), Vector2(room[u], room[v]))]
			for cut: Rect2 in (cuts_plus if side > 0.0 else cuts_minus):
				pieces = _subtract(pieces, cut)
			for p: Rect2 in pieces:
				var c := Vector3.ZERO
				var sz := Vector3.ZERO
				c[a] = side * (half[a] - 0.25)
				sz[a] = 0.5
				c[u] = p.get_center().x
				sz[u] = p.size.x
				c[v] = p.get_center().y
				sz[v] = p.size.y
				out.append([c, sz, WALL_C])
	return out


## Portal in the +axis wall (axis 0 = x, 2 = z), standing on the floor, centred at `along`.
static func doorway(axis: int, along: float, width := 2.0, height := 3.0) -> Array:
	# Cut from the room's bottom (-5), not the floor top (-4.5): a 0.5 wall strip left under the
	# opening has its top flush with the floor and z-fights it.
	if axis == 0:  # u = y, v = z
		return [0, Rect2(Vector2(-5.0, along - width / 2.0), Vector2(height + 0.5, width))]
	return [2, Rect2(Vector2(along - width / 2.0, -5.0), Vector2(width, height + 0.5))]  # u = x, v = y


static func _subtract(pieces: Array, cut: Rect2) -> Array:
	var out := []
	for r: Rect2 in pieces:
		if not r.intersects(cut):
			out.append(r)
			continue
		var i := r.intersection(cut)
		for p in [
			Rect2(r.position.x, r.position.y, i.position.x - r.position.x, r.size.y),
			Rect2(i.end.x, r.position.y, r.end.x - i.end.x, r.size.y),
			Rect2(i.position.x, r.position.y, i.size.x, i.position.y - r.position.y),
			Rect2(i.position.x, i.end.y, i.size.x, r.end.y - i.end.y),
		]:
			if p.size.x > 0.001 and p.size.y > 0.001:
				out.append(p)
	return out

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


## Floor with several 2x2 holes (centres in xz). Only the hole at (-4, -4) in Quarter-turn drop is the way.
static func floor_with_holes(holes: Array) -> Array:
	var pieces := [Rect2(-8, -8, 16, 16)]
	for h: Vector2 in holes:
		pieces = _subtract(pieces, Rect2(h.x - 1.0, h.y - 1.0, 2.0, 2.0))
	var out := []
	for r: Rect2 in pieces:
		out.append([Vector3(r.get_center().x, -4.75, r.get_center().y), Vector3(r.size.x, 0.5, r.size.y), FLOOR_C])
	return out


## 5x5 walled pen centred at (c.x, c.y) in xz, too tall to climb.
## tall: walls go to the ceiling, so you can't see in.
static func pen(c: Vector2, tall := false) -> Array:
	var h := 9.5 if tall else 4.0
	var y := -4.5 + h / 2.0
	return [
		[Vector3(c.x - 2.75, y, c.y), Vector3(0.5, h, 6), WALL_C],
		[Vector3(c.x + 2.75, y, c.y), Vector3(0.5, h, 6), WALL_C],
		[Vector3(c.x, y, c.y - 2.75), Vector3(5, h, 0.5), WALL_C],
		[Vector3(c.x, y, c.y + 2.75), Vector3(5, h, 0.5), WALL_C],
	]


static func make(level_name: String, kinds: Array, room := ROOM) -> Dictionary:
	var g: Array[Transform3D] = []
	for a in 3:
		g.append(glue(a, room, kinds[a]))
	return {
		"name": level_name,
		"room": room,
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
