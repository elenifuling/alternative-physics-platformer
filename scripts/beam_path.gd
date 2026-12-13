extends RefCounted
## Finds the route a reverse-gun beam takes: shortest way through open space from the impact point
## back to the gun, through the gluings if that is shorter. Works on plain data, so it is safe to run
## on a worker thread. Without threads (web builds), set `tree`: the search then spreads over several frames.
##
## Everything is room-local. The result is continuous: the gun's end is in the home room, and the
## impact end may lie in a neighbouring copy's coordinates.

const CELL := 0.5
const BODY := 0.2        ## the beam never gets closer to a wall than this
const COMFORT := 0.65    ## and prefers to stay this far away, which makes it swing wide round corners
const COMFORT_COST := 12 ## extra cost per cell inside the comfort zone (a straight step costs 10)

const SLICE_USEC := 4000  ## search time per frame when there are no threads

var tree: SceneTree
var _slice_end := 0
var result := PackedVector3Array()  # impact first, gun last; empty if there is no way through
var _half: Vector3
var _dims: Vector3i
var _gens: Array[Transform3D]
var _solids: Array[AABB] = []
var _blocked := PackedByteArray()  # 0 open, 1 too close for comfort, 2 wall


func _init(half: Vector3, gens: Array[Transform3D], solids: Array[AABB]) -> void:
	_half = half
	_gens = gens.duplicate()
	_solids = solids
	_dims = Vector3i((half * 2.0 / CELL).round())


func solve(impact: Vector3, gun: Vector3) -> void:
	_slice_end = Time.get_ticks_usec() + SLICE_USEC
	_fill()
	# An open cell near each end, as a point that may lie just across a seam.
	var gun_side := _open_point_near(gun)
	var impact_side := _open_point_near(impact)
	if not gun_side.is_finite() or not impact_side.is_finite():
		return
	var gun_wrap := _wrap(gun_side)
	var impact_wrap := _wrap(impact_side)
	var from := _cell_at(gun_wrap * gun_side)
	var to := _cell_at(impact_wrap * impact_side)
	var parents: PackedInt32Array = await _search(from, to)
	if parents.is_empty():
		return
	# Cells from the impact back to the gun, then walk the other way to unfold the seams.
	var cells := PackedInt32Array([to])
	while cells[-1] != from:
		cells.append(parents[cells[-1]])
	cells.reverse()
	var frame := gun_wrap.affine_inverse()
	var points := PackedVector3Array([gun, frame * _centre(from)])
	for i in range(1, cells.size()):
		frame = frame * _step_between(cells[i - 1], cells[i])
		points.append(frame * _centre(cells[i]))
	points.append(frame * impact_wrap * impact)
	points.reverse()
	var straight: PackedVector3Array = await _straighten(points)
	result = _smooth(straight)


func _out_of_time() -> bool:
	return tree != null and Time.get_ticks_usec() > _slice_end


func _next_frame() -> void:
	await tree.process_frame
	_slice_end = Time.get_ticks_usec() + SLICE_USEC


## Dijkstra outwards from the gun, with whole-number costs in buckets. Returns each cell's parent.
func _search(from: int, to: int) -> PackedInt32Array:
	var steps: Array[Vector3i] = []
	var costs := PackedInt32Array()
	for x in range(-1, 2):
		for y in range(-1, 2):
			for z in range(-1, 2):
				var n := absi(x) + absi(y) + absi(z)
				if n == 1 or n == 2:
					steps.append(Vector3i(x, y, z))
					costs.append(10 if n == 1 else 14)
	var total := _blocked.size()
	var best := PackedInt32Array()
	best.resize(total)
	best.fill(1 << 30)
	var parents := PackedInt32Array()
	parents.resize(total)
	parents.fill(-1)
	var buckets: Array[PackedInt32Array] = [PackedInt32Array([from])]
	best[from] = 0
	var cost := 0
	while cost < buckets.size():
		for cell in buckets[cost]:
			if best[cell] != cost:
				continue
			if cell == to:
				return parents
			if _out_of_time():
				await _next_frame()
			var at := _coords(cell)
			for s in steps.size():
				var next := at + steps[s]
				var id: int
				if next.x < 0 or next.y < 0 or next.z < 0 or next.x >= _dims.x or next.y >= _dims.y or next.z >= _dims.z:
					id = _cell_at(_wrap(_point(next)) * _point(next))
				else:
					id = next.x + _dims.x * (next.y + _dims.y * next.z)
				if _blocked[id] == 2:
					continue
				var c := cost + costs[s] + (COMFORT_COST if _blocked[id] == 1 else 0)
				if c < best[id]:
					best[id] = c
					parents[id] = cell
					while buckets.size() <= c:
						buckets.append(PackedInt32Array())
					buckets[c].append(id)
		cost += 1
	return PackedInt32Array()


## Neighbouring cells a -> b: maps b's home coordinates to where it sits next to a.
func _step_between(a: int, b: int) -> Transform3D:
	var pa := _centre(a)
	var pb := _centre(b)
	if pa.distance_to(pb) < CELL * 1.6:
		return Transform3D.IDENTITY
	for x in range(-1, 2):
		for y in range(-1, 2):
			for z in range(-1, 2):
				var q := pa + Vector3(x, y, z) * CELL
				var g := _wrap(q)
				if (g * q).distance_to(pb) < 0.01:
					return g.affine_inverse()
	return Transform3D.IDENTITY


## Drop every point that can be skipped in a straight line.
func _straighten(points: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array([points[0]])
	var i := 0
	while i < points.size() - 1:
		var j := points.size() - 1
		while j > i + 1 and not _clear(points[i], points[j], points[0], points[-1]):
			j -= 1
			if _out_of_time():
				await _next_frame()
		out.append(points[j])
		i = j
	return out


func _clear(a: Vector3, b: Vector3, start: Vector3, end: Vector3) -> bool:
	var n := ceili(a.distance_to(b) / 0.2)
	for k in range(1, n):
		var p := a.lerp(b, float(k) / n)
		var state := _blocked[_cell_at(_wrap(p) * p)]
		if state == 2:
			# Both ends sit close to walls, so near them only the wall itself is in the way.
			if minf(p.distance_to(start), p.distance_to(end)) > 0.6 or _inside(p):
				return false
		if state == 1 and p.distance_to(start) > 1.2 and p.distance_to(end) > 1.2:
			return false
	return true


## Round the corners. Handles follow the neighbours' direction, so the curve swings wide of them.
func _smooth(points: PackedVector3Array) -> PackedVector3Array:
	var curve := Curve3D.new()
	curve.bake_interval = 0.15
	for i in points.size():
		var before := points[maxi(i - 1, 0)]
		var after := points[mini(i + 1, points.size() - 1)]
		var dir := before.direction_to(after)
		var into := dir * points[i].distance_to(before) * 0.3
		var away := dir * points[i].distance_to(after) * 0.3
		curve.add_point(points[i], -into, away)
	return curve.get_baked_points()


func _fill() -> void:
	_blocked.resize(_dims.x * _dims.y * _dims.z)
	_blocked.fill(0)
	for layer: Array in [[COMFORT, 1], [BODY, 2]]:
		for box in _solids:
			var grown := box.grow(layer[0])
			var lo := Vector3i(((grown.position + _half) / CELL - Vector3.ONE * 0.5).ceil())
			var hi := Vector3i(((grown.end + _half) / CELL - Vector3.ONE * 0.5).floor())
			lo = lo.clamp(Vector3i.ZERO, _dims)
			hi = hi.clamp(-Vector3i.ONE, _dims - Vector3i.ONE)
			for z in range(lo.z, hi.z + 1):
				for y in range(lo.y, hi.y + 1):
					for x in range(lo.x, hi.x + 1):
						_blocked[x + _dims.x * (y + _dims.y * z)] = layer[1]


## Vector3.INF if there is none in reach. Never jumps to the far side of a wall.
func _open_point_near(p: Vector3) -> Vector3:
	var best := Vector3.INF
	var corner := (p / CELL).floor() * CELL + Vector3.ONE * CELL * 0.5
	for x in range(-3, 4):
		for y in range(-3, 4):
			for z in range(-3, 4):
				var q := corner + Vector3(x, y, z) * CELL
				if best.is_finite() and q.distance_squared_to(p) >= best.distance_squared_to(p):
					continue
				if _blocked[_cell_at(_wrap(q) * q)] != 2 and _open_between(p, q):
					best = q
	return best


func _open_between(a: Vector3, b: Vector3) -> bool:
	for k in range(1, 8):
		if _inside(a.lerp(b, k / 8.0)):
			return false
	return true


func _inside(p: Vector3) -> bool:
	p = _wrap(p) * p
	for box in _solids:
		if box.has_point(p):
			return true
	return false


func _wrap(p: Vector3) -> Transform3D:
	var total := Transform3D.IDENTITY
	for _i in 6:
		var axis := -1
		for a in 3:
			if absf(p[a]) > _half[a]:
				axis = a
				break
		if axis < 0:
			break
		var g := _gens[2 * axis] if p[axis] > 0.0 else _gens[2 * axis + 1]
		p = g * p
		total = g * total
	return total


func _cell_at(p: Vector3) -> int:
	var c := Vector3i(((p + _half) / CELL).floor()).clamp(Vector3i.ZERO, _dims - Vector3i.ONE)
	return c.x + _dims.x * (c.y + _dims.y * c.z)


func _coords(id: int) -> Vector3i:
	@warning_ignore("integer_division")
	return Vector3i(id % _dims.x, (id / _dims.x) % _dims.y, id / (_dims.x * _dims.y))


func _point(c: Vector3i) -> Vector3:
	return (Vector3(c) + Vector3.ONE * 0.5) * CELL - _half


func _centre(id: int) -> Vector3:
	return _point(_coords(id))
