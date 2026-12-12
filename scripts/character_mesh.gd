extends RefCounted
## Builds the placeholder runner used for the player and its afterimages.
## The origin is at the feet and the figure faces -Z.


static func build() -> ArrayMesh:
	var surface := SurfaceTool.new()
	surface.begin(Mesh.PRIMITIVE_TRIANGLES)
	var head := SphereMesh.new()
	head.radius = 0.17
	head.height = 0.36
	head.radial_segments = 12
	head.rings = 6
	surface.append_from(head, 0, Transform3D(Basis(), Vector3(0, 1.62, -0.12)))
	_limb(surface, Vector3(0, 1.32, -0.08), Vector3(0, 0.92, 0), 0.19)
	# Legs, mid-stride.
	_limb(surface, Vector3(0.11, 0.85, 0), Vector3(0.11, 0.55, -0.32), 0.09)
	_limb(surface, Vector3(0.11, 0.55, -0.32), Vector3(0.11, 0.12, -0.25), 0.075)
	_limb(surface, Vector3(-0.11, 0.85, 0), Vector3(-0.11, 0.48, 0.2), 0.09)
	_limb(surface, Vector3(-0.11, 0.48, 0.2), Vector3(-0.11, 0.3, 0.6), 0.075)
	# Arms, opposite to the legs.
	_limb(surface, Vector3(0.25, 1.38, -0.08), Vector3(0.29, 1.1, 0.2), 0.065)
	_limb(surface, Vector3(0.29, 1.1, 0.2), Vector3(0.27, 0.92, 0.0), 0.055)
	_limb(surface, Vector3(-0.25, 1.38, -0.08), Vector3(-0.29, 1.1, -0.28), 0.065)
	_limb(surface, Vector3(-0.29, 1.1, -0.28), Vector3(-0.25, 1.3, -0.48), 0.055)
	return surface.commit()


static func _limb(surface: SurfaceTool, from: Vector3, to: Vector3, radius: float) -> void:
	var capsule := CapsuleMesh.new()
	capsule.radius = radius
	capsule.height = from.distance_to(to) + radius * 2.0
	capsule.radial_segments = 8
	capsule.rings = 1
	var along := Basis(Quaternion(Vector3.UP, (to - from).normalized()))
	surface.append_from(capsule, 0, Transform3D(along, (from + to) / 2.0))
