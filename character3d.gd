extends RefCounted
# Pembuat karakter low-poly yang membulat, dipakai oleh world3d.gd.
# Pivot sendi: kaki di pinggul, badan di pinggul, lengan di bahu, kepala di leher.
# Opsi karakter (semua opsional):
#   color (baju), pants, skin, hair, shoes, scale
#   hairstyle: short, long, bun, spiky, ponytail, bald
#   outfit: tshirt, dress
#   hat: warna topi (bila diisi, karakter memakai topi)

static var _mats: Dictionary = {}


static func _col(v, d: String) -> Color:
	var fallback := Color.from_string(d, Color.WHITE)
	if v == null:
		return fallback
	return Color.from_string(str(v), fallback)


static func _mat(c: Color, rough := 0.85) -> StandardMaterial3D:
	var key := "%s|%s" % [c.to_html(true), rough]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.roughness = rough
	_mats[key] = m
	return m


static func _add(parent: Node3D, mesh: Mesh, c: Color, pos := Vector3.ZERO,
		scl := Vector3.ONE, rough := 0.85) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(c, rough)
	mi.position = pos
	mi.scale = scl
	parent.add_child(mi)
	return mi


static func _capsule(r: float, h: float) -> CapsuleMesh:
	var m := CapsuleMesh.new()
	m.radius = r
	m.height = maxf(h, r * 2.0)
	m.radial_segments = 14
	m.rings = 4
	return m


static func _sphere(r: float, seg := 18, rings := 9) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = seg
	m.rings = rings
	return m


static func _cyl(rb: float, rt: float, h: float, seg := 16) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.bottom_radius = rb
	m.top_radius = rt
	m.height = h
	m.radial_segments = seg
	m.rings = 1
	return m


static func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


static func build(a: Dictionary) -> Dictionary:
	var shirt := _col(a.get("color"), "#E74C3C")
	var skin := _col(a.get("skin"), "#E8B98F")
	var hair := _col(a.get("hair"), "#2B1B12")
	var pants := _col(a.get("pants"), "#2C3E50")
	var shoes := _col(a.get("shoes"), "#1E1E24")
	var outfit := str(a.get("outfit", "tshirt"))
	var style := str(a.get("hairstyle", "short"))

	var root := Node3D.new()
	root.scale = Vector3.ONE * float(a.get("scale", 1.0))

	# ---- Kaki (pivot di pinggul, tinggi 0,8 m)
	var legs := {}
	for side in [-1, 1]:
		var leg := Node3D.new()
		leg.position = Vector3(side * 0.12, 0.8, 0)
		root.add_child(leg)
		var leg_color := skin if outfit == "dress" else pants
		_add(leg, _capsule(0.085, 0.74), leg_color, Vector3(0, -0.38, 0))
		_add(leg, _sphere(0.1, 12, 6), shoes, Vector3(0, -0.725, -0.05), Vector3(1.0, 0.75, 1.75))
		legs[side] = leg

	# ---- Badan (pivot di pinggul supaya bisa condong)
	var body := Node3D.new()
	body.position = Vector3(0, 0.8, 0)
	root.add_child(body)
	_add(body, _capsule(0.2, 0.68), shirt, Vector3(0, 0.38, 0), Vector3(1.2, 1.0, 0.85))
	if outfit == "dress":
		_add(body, _cyl(0.38, 0.2, 0.46, 20), shirt, Vector3(0, -0.02, 0), Vector3(1.0, 1.0, 0.85))
	else:
		_add(body, _sphere(0.2, 16, 8), pants, Vector3(0, 0.05, 0), Vector3(1.15, 0.72, 0.85))
	_add(body, _cyl(0.06, 0.07, 0.12, 12), skin, Vector3(0, 0.74, 0))   # leher

	# ---- Lengan (pivot di bahu)
	var arms := {}
	for side in [-1, 1]:
		var arm := Node3D.new()
		arm.position = Vector3(side * 0.31, 0.6, 0)
		body.add_child(arm)
		_add(arm, _capsule(0.082, 0.32), shirt, Vector3(0, -0.12, 0))
		_add(arm, _capsule(0.062, 0.42), skin, Vector3(0, -0.36, 0))
		_add(arm, _sphere(0.068, 12, 6), skin, Vector3(0, -0.57, 0))
		arms[side] = arm

	# ---- Kepala (pivot di leher)
	var head := Node3D.new()
	head.position = Vector3(0, 0.76, 0)
	body.add_child(head)
	_add(head, _sphere(0.22), skin, Vector3(0, 0.24, 0), Vector3(1.0, 1.05, 1.0))
	for sx in [-1.0, 1.0]:
		# telinga, mata (putih + pupil), alis, pipi
		_add(head, _sphere(0.045, 10, 6), skin, Vector3(sx * 0.215, 0.24, 0.0), Vector3(0.5, 1.0, 0.8))
		_add(head, _sphere(0.05, 12, 8), Color("#FAFAFA"), Vector3(sx * 0.085, 0.27, -0.185), Vector3(1.0, 1.15, 0.55), 0.4)
		_add(head, _sphere(0.028, 10, 6), Color("#1B1B22"), Vector3(sx * 0.085, 0.27, -0.205), Vector3(1.0, 1.0, 0.6), 0.3)
		var brow := _add(head, _box(Vector3(0.07, 0.014, 0.014)), hair.darkened(0.1), Vector3(sx * 0.085, 0.335, -0.188))
		brow.rotation.z = -sx * 0.18
		_add(head, _sphere(0.035, 10, 6), skin.lerp(Color("#FF7A7A"), 0.35), Vector3(sx * 0.135, 0.18, -0.162), Vector3(1.0, 0.7, 0.35))
	_add(head, _sphere(0.03, 10, 6), skin.darkened(0.06), Vector3(0, 0.225, -0.205), Vector3(1.0, 1.0, 0.9))   # hidung
	_add(head, _sphere(0.03, 10, 6), Color("#8F3A3A"), Vector3(0, 0.15, -0.2), Vector3(1.7, 0.35, 0.4), 0.5)   # mulut

	# ---- Rambut
	var cap := func() -> void:
		_add(head, _sphere(0.235, 16, 8), hair, Vector3(0, 0.30, 0.035))
	match style:
		"bald":
			pass
		"long":
			cap.call()
			_add(head, _capsule(0.17, 0.62), hair, Vector3(0, 0.02, 0.1), Vector3(1.15, 1.0, 0.75))
		"bun":
			cap.call()
			_add(head, _sphere(0.095, 12, 8), hair, Vector3(0, 0.50, 0.05))
		"spiky":
			cap.call()
			for i in 6:
				var ang := TAU * float(i) / 6.0
				var spike := _add(head, _cyl(0.055, 0.0, 0.17, 6), hair,
					Vector3(sin(ang) * 0.12, 0.47, cos(ang) * 0.12 + 0.03))
				spike.rotation = Vector3(cos(ang) * 0.5, 0, -sin(ang) * 0.5)
			_add(head, _cyl(0.06, 0.0, 0.2, 6), hair, Vector3(0, 0.52, 0.03))
		"ponytail":
			cap.call()
			var tail := _add(head, _capsule(0.06, 0.36), hair, Vector3(0, 0.22, 0.26))
			tail.rotation.x = 0.55
		_:
			cap.call()

	if a.get("hat") != null:
		var hat := _col(a.get("hat"), "#C0392B")
		_add(head, _cyl(0.24, 0.235, 0.11, 18), hat, Vector3(0, 0.42, 0.01))
		_add(head, _cyl(0.2, 0.2, 0.06, 18), hat, Vector3(0, 0.485, 0.01))
		_add(head, _box(Vector3(0.3, 0.02, 0.2)), hat.darkened(0.1), Vector3(0, 0.375, -0.2))

	return {"root": root, "ll": legs[-1], "lr": legs[1], "al": arms[-1], "ar": arms[1],
		"head": head, "body": body}
