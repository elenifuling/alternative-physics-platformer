extends RefCounted
## Placeholder monster and critter, built from primitives with baked vertex colours.
## Origin at the feet, facing -Z. Fronts and backs look different on purpose: seeing both matters.

const DARK := Color(0.16, 0.1, 0.22)
const SPIKE := Color(0.42, 0.12, 0.3)
const EYE := Color(1.0, 0.2, 0.1)
const TOOTH := Color(0.95, 0.92, 0.8)
const FUR := Color(1.0, 0.72, 0.82)
const BELLY := Color(1.0, 0.94, 0.9)
const INK := Color(0.12, 0.1, 0.15)


static func monster() -> ArrayMesh:
	var st := _begin()
	_ball(st, Vector3(0, 0.95, 0), Vector3(0.55, 0.8, 0.5), DARK)
	_ball(st, Vector3(0, 1.65, -0.1), Vector3(0.42, 0.38, 0.4), DARK)
	for s in [-1.0, 1.0]:
		_ball(st, Vector3(0.17 * s, 1.75, -0.43), Vector3(0.1, 0.07, 0.08), EYE)
		_spike(st, Vector3(0.28 * s, 1.95, -0.1), Vector3(0.35 * s, 1, 0), 0.11, 0.5, SPIKE)  # horns
		_ball(st, Vector3(0.25 * s, 0.15, -0.05), Vector3(0.2, 0.18, 0.28), DARK)
		_ball(st, Vector3(0.6 * s, 0.95, -0.3), Vector3(0.15, 0.15, 0.4), DARK)               # arms
		for k in 3:
			_spike(st, Vector3(0.6 * s + (k - 1) * 0.1, 0.93, -0.72), Vector3(0, -0.4, -1), 0.04, 0.22, TOOTH)
	for k in 5:
		_spike(st, Vector3((k - 2) * 0.1, 1.5, -0.45), Vector3(0, -1, -0.15), 0.045, 0.17, TOOTH)
	for k in 4:  # spikes down the back
		_spike(st, Vector3(0, 1.75 - k * 0.35, 0.32 + 0.12 * sin(k)), Vector3(0, 0.5, 1), 0.13, 0.5, SPIKE)
	return st.commit()


static func critter() -> ArrayMesh:
	var st := _begin()
	_ball(st, Vector3(0, 0.42, 0), Vector3(0.42, 0.4, 0.4), FUR)
	_ball(st, Vector3(0, 0.36, -0.12), Vector3(0.32, 0.3, 0.32), BELLY)
	_ball(st, Vector3(0, 0.45, 0.44), Vector3(0.16, 0.16, 0.16), BELLY)       # tail
	_ball(st, Vector3(0, 0.47, -0.43), Vector3(0.04, 0.03, 0.03), SPIKE)      # nose
	for s in [-1.0, 1.0]:
		_ball(st, Vector3(0.16 * s, 0.56, -0.35), Vector3(0.08, 0.1, 0.06), INK)
		_ball(st, Vector3(0.14 * s, 0.6, -0.41), Vector3(0.028, 0.032, 0.02), Color.WHITE)
		_ball(st, Vector3(0.27 * s, 0.44, -0.33), Vector3(0.07, 0.045, 0.04), Color(1.0, 0.5, 0.6))
		_ball(st, Vector3(0.17 * s, 1.0, 0.02), Vector3(0.09, 0.3, 0.07), FUR)  # ears
		_ball(st, Vector3(0.17 * s, 1.0, -0.035), Vector3(0.05, 0.22, 0.04), Color(1.0, 0.55, 0.68))
		_ball(st, Vector3(0.18 * s, 0.07, -0.12), Vector3(0.13, 0.08, 0.2), FUR)
	return st.commit()


static func _begin() -> SurfaceTool:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	return st


static func _ball(st: SurfaceTool, centre: Vector3, radii: Vector3, color: Color) -> void:
	var mesh := SphereMesh.new()
	mesh.radius = 1.0
	mesh.height = 2.0
	mesh.radial_segments = 14
	mesh.rings = 7
	_append(st, mesh, Transform3D(Basis.from_scale(radii), centre), color)


static func _spike(st: SurfaceTool, base: Vector3, dir: Vector3, radius: float, length: float, color: Color) -> void:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.0
	mesh.bottom_radius = radius
	mesh.height = length
	mesh.radial_segments = 8
	mesh.rings = 1
	var d := dir.normalized()
	_append(st, mesh, Transform3D(Basis(Quaternion(Vector3.UP, d)), base + d * length / 2.0), color)


static func _append(st: SurfaceTool, mesh: PrimitiveMesh, xform: Transform3D, color: Color) -> void:
	var arrays := mesh.get_mesh_arrays()
	var verts: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var normal_basis := xform.basis.inverse().transposed()
	for i: int in arrays[Mesh.ARRAY_INDEX]:
		st.set_color(color)
		st.set_normal((normal_basis * normals[i]).normalized())
		st.add_vertex(xform * verts[i])
