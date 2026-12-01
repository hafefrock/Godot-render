extends RefCounted
# Detail dunia 3D: tanah bertekstur, rumput, dan bunga yang tersebar.
# Dipakai oleh world3d.gd. Semua acak memakai seed tetap, jadi hasil render selalu sama.

const FLOWER_COLORS := ["#FFFFFF", "#FFE066", "#FF8FB1", "#FF6B6B", "#B58CFF", "#FFA94D"]


static func _blocked(x: float, z: float, avoid: Array) -> bool:
	for a in avoid:
		if a["t"] == "c":
			var dx: float = x - a["x"]
			var dz: float = z - a["z"]
			if dx * dx + dz * dz < a["r"] * a["r"]:
				return true
		else:
			var d := Vector2(x - a["x"], z - a["z"]).rotated(a["rot"])
			if absf(d.x) < a["hx"] and absf(d.y) < a["hz"]:
				return true
	return false


static func ground_texture(color: Color) -> ImageTexture:
	# Tekstur tanah tanpa sambungan yang terlihat: bercak besar + butiran halus.
	var size := 256
	var coarse := FastNoiseLite.new()
	coarse.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	coarse.frequency = 0.012
	coarse.seed = 11
	var fine := FastNoiseLite.new()
	fine.noise_type = FastNoiseLite.TYPE_SIMPLEX
	fine.frequency = 0.09
	fine.seed = 23
	var img_c := coarse.get_seamless_image(size, size)
	var img_f := fine.get_seamless_image(size, size)
	var out := Image.create(size, size, false, Image.FORMAT_RGB8)
	for y in size:
		for x in size:
			var c: float = img_c.get_pixel(x, y).r - 0.5   # -0.5 .. 0.5
			var f: float = img_f.get_pixel(x, y).r - 0.5
			var k: float = c * 0.35 + f * 0.16
			var px := color.lightened(k) if k > 0.0 else color.darkened(-k)
			out.set_pixel(x, y, px)
	out.generate_mipmaps()
	return ImageTexture.create_from_image(out)


static func _tuft_mesh() -> ArrayMesh:
	# Satu rumpun = tiga helai runcing yang dimiringkan ke arah berbeda.
	var blade := CylinderMesh.new()
	blade.bottom_radius = 0.035
	blade.top_radius = 0.0
	blade.height = 0.4
	blade.radial_segments = 4
	blade.rings = 1
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 3:
		var yaw := TAU * float(i) / 3.0
		var tilt := 0.28 + 0.1 * float(i)
		var basis := Basis(Vector3.UP, yaw) * Basis(Vector3.RIGHT, tilt)
		var origin := Vector3(sin(yaw) * 0.04, 0.2, cos(yaw) * 0.04)
		st.append_from(blade, 0, Transform3D(basis, origin))
	return st.commit()


static func scatter(parent: Node3D, cfg: Dictionary, avoid: Array, ground: Color) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 20261201
	var center := Vector2(0.0, -8.0)
	var sc = cfg.get("scatter_center")
	if typeof(sc) == TYPE_ARRAY and sc.size() >= 2:
		center = Vector2(float(sc[0]), float(sc[1]))
	var radius := float(cfg.get("scatter_radius", 55.0))

	# Rumput
	var n_grass := int(cfg.get("grass", 2600))
	if n_grass > 0:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.use_colors = true
		mm.mesh = _tuft_mesh()
		var items: Array = []
		var tries := 0
		while items.size() < n_grass and tries < n_grass * 4:
			tries += 1
			var r := radius * pow(rng.randf(), 0.8)
			var ang := TAU * rng.randf()
			var x := center.x + cos(ang) * r
			var z := center.y + sin(ang) * r
			if _blocked(x, z, avoid):
				continue
			var s := rng.randf_range(0.7, 1.5)
			var t := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3(s, s, s)), Vector3(x, 0.0, z))
			var k := rng.randf_range(-0.3, 0.1)
			var col := ground.lightened(k) if k > 0.0 else ground.darkened(-k)
			items.append([t, col])
		mm.instance_count = items.size()
		for i in items.size():
			mm.set_instance_transform(i, items[i][0])
			mm.set_instance_color(i, items[i][1])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		var mat := StandardMaterial3D.new()
		mat.vertex_color_use_as_albedo = true
		mat.roughness = 1.0
		mmi.material_override = mat
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(mmi)

	# Bunga: tangkai tipis + kepala bunga berwarna
	var n_flower := int(cfg.get("flowers", 260))
	if n_flower > 0:
		var stem := CylinderMesh.new()
		stem.bottom_radius = 0.01
		stem.top_radius = 0.01
		stem.height = 0.26
		stem.radial_segments = 4
		stem.rings = 1
		var head := SphereMesh.new()
		head.radius = 0.07
		head.height = 0.12
		head.radial_segments = 8
		head.rings = 4
		var pts: Array = []
		var tries2 := 0
		while pts.size() < n_flower and tries2 < n_flower * 4:
			tries2 += 1
			var r2 := radius * 0.6 * pow(rng.randf(), 0.7)
			var a2 := TAU * rng.randf()
			var x2 := center.x + cos(a2) * r2
			var z2 := center.y + sin(a2) * r2
			if _blocked(x2, z2, avoid):
				continue
			pts.append(Vector3(x2, 0.0, z2))
		var mm_stem := MultiMesh.new()
		mm_stem.transform_format = MultiMesh.TRANSFORM_3D
		mm_stem.mesh = stem
		mm_stem.instance_count = pts.size()
		var mm_head := MultiMesh.new()
		mm_head.transform_format = MultiMesh.TRANSFORM_3D
		mm_head.use_colors = true
		mm_head.mesh = head
		mm_head.instance_count = pts.size()
		for i in pts.size():
			var p: Vector3 = pts[i]
			mm_stem.set_instance_transform(i, Transform3D(Basis.IDENTITY, p + Vector3(0, 0.13, 0)))
			mm_head.set_instance_transform(i, Transform3D(Basis.IDENTITY, p + Vector3(0, 0.27, 0)))
			mm_head.set_instance_color(i, Color(FLOWER_COLORS[rng.randi() % FLOWER_COLORS.size()]))
		var stem_node := MultiMeshInstance3D.new()
		stem_node.multimesh = mm_stem
		var stem_mat := StandardMaterial3D.new()
		stem_mat.albedo_color = Color("#3C7A3A")
		stem_node.material_override = stem_mat
		stem_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(stem_node)
		var head_node := MultiMeshInstance3D.new()
		head_node.multimesh = mm_head
		var head_mat := StandardMaterial3D.new()
		head_mat.vertex_color_use_as_albedo = true
		head_mat.roughness = 0.7
		head_node.material_override = head_mat
		head_node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parent.add_child(head_node)
