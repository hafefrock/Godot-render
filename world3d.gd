extends Node3D
# Dunia 3D untuk video: langit, tanah, benda, karakter low-poly, dan kamera.
# Dibuat oleh main.gd bila adegan punya "world", "props", "actors", atau "camera".
# Satuan: detik dan meter. Arah depan = -Z, kanan = +X, atas = +Y.
# Kamera bawaan melihat dari +Z ke arah -Z, jadi karakter yang menghadap kamera
# memakai "face": 180.

const RUN_SPEED := 3.6   # m/s; di atas ini anim "auto" menjadi lari
const CharacterBuilder := preload("res://character3d.gd")
const Scenery := preload("res://scenery3d.gd")

const PRESETS := {
	"day": {
		"sky_top": "#3F7FD0", "sky_horizon": "#BFE0F5", "ground": "#58944A",
		"sun_color": "#FFF1D6", "sun_energy": 0.95, "sun_pitch": -52.0, "sun_yaw": 35.0,
		"ambient": 0.5, "fog": "#C9E4F5", "fog_density": 0.0015,
	},
	"sunset": {
		"sky_top": "#3B3A7A", "sky_horizon": "#F59A5B", "ground": "#6A7A4A",
		"sun_color": "#FFB06A", "sun_energy": 1.0, "sun_pitch": -14.0, "sun_yaw": 60.0,
		"ambient": 0.5, "fog": "#E8956A", "fog_density": 0.003,
	},
	"night": {
		"sky_top": "#04081A", "sky_horizon": "#1B2A52", "ground": "#1F3A2A",
		"sun_color": "#9DB7FF", "sun_energy": 0.45, "sun_pitch": -45.0, "sun_yaw": 20.0,
		"ambient": 0.45, "fog": "#0E1630", "fog_density": 0.005,
	},
	"overcast": {
		"sky_top": "#8E9AA6", "sky_horizon": "#C9D1D8", "ground": "#6B8E5A",
		"sun_color": "#E8EDF2", "sun_energy": 0.6, "sun_pitch": -60.0, "sun_yaw": 20.0,
		"ambient": 0.8, "fog": "#C9D1D8", "fog_density": 0.004,
	},
}

const PROP_COLORS := {
	"box": "#B8B8B8", "road": "#4A4A52", "path": "#B9A27A", "sphere": "#D9534F",
	"cylinder": "#9AA5B1", "cone": "#E0A030", "tree": "#2F7D45", "house": "#C8553D",
	"rock": "#8A8A8A", "lamp": "#FFE08A", "cloud": "#FFFFFF", "mountain": "#6F7F8F",
	"bench": "#8B5E3C", "bush": "#3E8E4A", "fence": "#A9794A", "pond": "#3A8FD0", "flower": "#FF6B6B",
}

var cam: Camera3D
var cam_keys: Array = []
var actors: Dictionary = {}
var time_scale := 1.0
var _cfg: Dictionary = {}
var _mats: Dictionary = {}
var _actor_pos: Dictionary = {}
var _last_t := -1.0


# ---------------------------------------------------------------- util

func _dict(v) -> Dictionary:
	return v if typeof(v) == TYPE_DICTIONARY else {}


func _arr(v) -> Array:
	return v if typeof(v) == TYPE_ARRAY else []


func _v3(v, d := Vector3.ZERO) -> Vector3:
	if typeof(v) == TYPE_ARRAY and v.size() >= 3:
		return Vector3(float(v[0]), float(v[1]), float(v[2]))
	return d


func _col(v, d := "#ffffff") -> Color:
	var fallback := Color.from_string(d, Color.WHITE)
	if v == null:
		return fallback
	return Color.from_string(str(v), fallback)


func _mat(color: Color, emissive := false) -> StandardMaterial3D:
	var key := "%s|%s" % [color.to_html(true), emissive]
	if _mats.has(key):
		return _mats[key]
	var m := StandardMaterial3D.new()
	m.albedo_color = color
	m.roughness = 0.9
	if emissive:
		m.emission_enabled = true
		m.emission = color
		m.emission_energy_multiplier = 1.6
	_mats[key] = m
	return m


func _mesh(parent: Node3D, mesh: Mesh, color: Color, pos := Vector3.ZERO, emissive := false) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = mesh
	mi.material_override = _mat(color, emissive)
	mi.position = pos
	parent.add_child(mi)
	return mi


func _box(size: Vector3) -> BoxMesh:
	var m := BoxMesh.new()
	m.size = size
	return m


func _sphere(r: float, seg := 16, rings := 8) -> SphereMesh:
	var m := SphereMesh.new()
	m.radius = r
	m.height = r * 2.0
	m.radial_segments = seg
	m.rings = rings
	return m


func _cyl(r_bottom: float, r_top: float, h: float, seg := 12) -> CylinderMesh:
	var m := CylinderMesh.new()
	m.bottom_radius = r_bottom
	m.top_radius = r_top
	m.height = h
	m.radial_segments = seg
	m.rings = 1
	return m


# ---------------------------------------------------------------- setup

func setup(data: Dictionary, duration: float) -> void:
	var world := _dict(data.get("world"))
	var timeline := float(world.get("timeline", 0.0))
	if bool(world.get("fit", false)) and timeline > 0.0 and duration > 0.0:
		time_scale = timeline / duration
	_build_environment(world)
	_build_ground()
	var avoid: Array = []
	for p in _arr(data.get("props")):
		if typeof(p) == TYPE_DICTIONARY:
			_build_prop(p)
			_note_avoid(p, avoid)
	Scenery.scatter(self, _cfg, avoid, _col(_cfg["ground"]))
	for a in _arr(data.get("actors")):
		if typeof(a) == TYPE_DICTIONARY:
			_build_actor(a)
	_build_camera(_dict(data.get("camera")))
	update(0.0)


func _build_environment(world: Dictionary) -> void:
	var preset := str(world.get("preset", "day"))
	if not PRESETS.has(preset):
		preset = "day"
	_cfg = PRESETS[preset].duplicate()
	_cfg["preset"] = preset
	for k in world:
		_cfg[k] = world[k]

	var sky_mat := ProceduralSkyMaterial.new()
	sky_mat.sky_top_color = _col(_cfg["sky_top"])
	sky_mat.sky_horizon_color = _col(_cfg["sky_horizon"])
	sky_mat.ground_horizon_color = _col(_cfg["sky_horizon"])
	sky_mat.ground_bottom_color = _col(_cfg["ground"]).darkened(0.35)
	var sky := Sky.new()
	sky.sky_material = sky_mat

	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	if str(_cfg.get("ambient_mode", "color")) == "sky":
		env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	else:
		# Cahaya sekitar berwarna datar: hasilnya sama di semua renderer.
		env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
		env.ambient_light_color = _col(_cfg["sky_horizon"]).lerp(_col(_cfg["ground"]), 0.35)
	env.ambient_light_energy = float(_cfg["ambient"])
	match str(_cfg.get("tonemap", "linear")):
		"filmic":
			env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
		"aces":
			env.tonemap_mode = Environment.TONE_MAPPER_ACES
		_:
			env.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	env.tonemap_exposure = float(_cfg.get("exposure", 1.0))
	if float(_cfg["fog_density"]) > 0.0:
		env.fog_enabled = true
		env.fog_light_color = _col(_cfg["fog"])
		env.fog_density = float(_cfg["fog_density"])
		env.fog_sky_affect = 0.0
	# Efek layar: bloom halus dan sedikit tambahan warna/kontras.
	if bool(_cfg.get("glow", true)):
		env.glow_enabled = true
		env.glow_intensity = float(_cfg.get("glow_intensity", 0.5))
		env.glow_bloom = float(_cfg.get("bloom", 0.04))
		env.glow_hdr_threshold = 0.9
	env.adjustment_enabled = true
	env.adjustment_saturation = float(_cfg.get("saturation", 1.04))
	env.adjustment_contrast = float(_cfg.get("contrast", 1.05))
	# Anti-aliasing: pinggir objek dan bayangan jadi halus.
	var vp := get_viewport()
	match str(_cfg.get("msaa", "4x")):
		"off":
			vp.msaa_3d = Viewport.MSAA_DISABLED
		"2x":
			vp.msaa_3d = Viewport.MSAA_2X
		"8x":
			vp.msaa_3d = Viewport.MSAA_8X
		_:
			vp.msaa_3d = Viewport.MSAA_4X
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)

	var sun := DirectionalLight3D.new()
	sun.light_color = _col(_cfg["sun_color"])
	sun.light_energy = float(_cfg["sun_energy"])
	sun.rotation_degrees = Vector3(float(_cfg["sun_pitch"]), float(_cfg["sun_yaw"]), 0.0)
	sun.shadow_enabled = bool(_cfg.get("shadows", true))
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = float(_cfg.get("shadow_distance", 45.0))
	sun.shadow_blur = 1.6
	add_child(sun)
	RenderingServer.directional_shadow_atlas_set_size(int(_cfg.get("shadow_size", 4096)), true)
	match str(_cfg.get("shadow_filter", "high")):
		"low":
			RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_LOW)
		"medium":
			RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_MEDIUM)
		_:
			RenderingServer.directional_soft_shadow_filter_set_quality(RenderingServer.SHADOW_QUALITY_SOFT_HIGH)


func _build_ground() -> void:
	var size := float(_cfg.get("ground_size", 400.0))
	var color := _col(_cfg["ground"])
	# Tekstur tanah: bercak besar + butiran halus, diulang tiap 16 m.
	var m := StandardMaterial3D.new()
	m.albedo_texture = Scenery.ground_texture(color)
	m.texture_filter = BaseMaterial3D.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS_ANISOTROPIC
	m.uv1_scale = Vector3(size / 16.0, size / 16.0, 1.0)
	m.roughness = 1.0
	var plane := PlaneMesh.new()
	plane.size = Vector2(size, size)
	var mi := MeshInstance3D.new()
	mi.mesh = plane
	mi.material_override = m
	add_child(mi)


# ---------------------------------------------------------------- benda

func _note_avoid(p: Dictionary, avoid: Array) -> void:
	# Catat area yang tidak boleh ditumbuhi rumput dan bunga (jalan, rumah, kolam, dll).
	var kind := str(p.get("type", "box"))
	var pos := _v3(p.get("pos"))
	var sc := float(p.get("scale", 1.0))
	var rot := deg_to_rad(float(p.get("rot", 0.0)))
	match kind:
		"road", "path", "box", "house", "fence", "bench":
			var sz := Vector3(1, 1, 1)
			if kind == "road":
				sz = Vector3(5, 0.02, 30)
			elif kind == "path":
				sz = Vector3(2, 0.02, 20)
			elif kind == "house":
				sz = Vector3(4, 2.6, 4)
			elif kind == "fence":
				sz = Vector3(float(p.get("length", 4.0)), 1, 0.3)
			elif kind == "bench":
				sz = Vector3(1.8, 1, 0.6)
			sz = _v3(p.get("size"), sz)
			var pad := 0.9 if kind == "house" else 0.15
			avoid.append({"t": "r", "x": pos.x, "z": pos.z, "rot": rot,
				"hx": sz.x * sc / 2.0 + pad, "hz": sz.z * sc / 2.0 + pad})
		"pond":
			avoid.append({"t": "c", "x": pos.x, "z": pos.z, "r": (float(p.get("radius", 3.0)) + 0.5) * sc})
		"tree", "rock", "bush", "lamp", "sphere", "cylinder", "cone":
			avoid.append({"t": "c", "x": pos.x, "z": pos.z, "r": 0.9 * sc})


func _build_prop(p: Dictionary) -> void:
	var kind := str(p.get("type", "box"))
	var root := Node3D.new()
	root.position = _v3(p.get("pos"))
	root.rotation_degrees.y = float(p.get("rot", 0.0))
	root.scale = Vector3.ONE * float(p.get("scale", 1.0))
	add_child(root)
	var color := _col(p.get("color"), PROP_COLORS.get(kind, "#CCCCCC"))
	var night: bool = _cfg.get("preset", "day") == "night"

	match kind:
		"box", "road", "path":
			var def := Vector3(1, 1, 1)
			if kind == "road":
				def = Vector3(5, 0.02, 30)
			elif kind == "path":
				def = Vector3(2, 0.02, 20)
			var sz := _v3(p.get("size"), def)
			_mesh(root, _box(sz), color, Vector3(0, sz.y / 2.0, 0))
			if kind == "road" and bool(p.get("lines", true)):
				for i in int(sz.z / 3.0):
					var zz := -sz.z / 2.0 + 1.5 + float(i) * 3.0
					_mesh(root, _box(Vector3(0.14, 0.012, 1.4)), Color("#F2F2F2"), Vector3(0, sz.y + 0.006, zz))
		"sphere":
			var r := float(p.get("radius", 0.5))
			_mesh(root, _sphere(r), color, Vector3(0, r, 0))
		"cylinder":
			var r := float(p.get("radius", 0.5))
			var h := float(p.get("height", 1.0))
			_mesh(root, _cyl(r, r, h), color, Vector3(0, h / 2.0, 0))
		"cone":
			var r := float(p.get("radius", 0.6))
			var h := float(p.get("height", 1.2))
			_mesh(root, _cyl(r, 0.0, h), color, Vector3(0, h / 2.0, 0))
		"tree":
			_mesh(root, _cyl(0.26, 0.2, 1.6, 8), _col(p.get("trunk"), "#6B4A2B"), Vector3(0, 0.8, 0))
			if str(p.get("shape", "pine")) == "round":
				_mesh(root, _sphere(1.3, 12, 7), color, Vector3(0, 2.7, 0))
				_mesh(root, _sphere(0.95, 12, 7), color.lightened(0.07), Vector3(0.75, 2.3, 0.3))
				_mesh(root, _sphere(0.9, 12, 7), color.darkened(0.05), Vector3(-0.7, 2.4, -0.35))
				_mesh(root, _sphere(0.8, 12, 7), color.lightened(0.1), Vector3(0.1, 3.4, -0.1))
			else:
				_mesh(root, _cyl(1.35, 0.0, 2.0, 8), color, Vector3(0, 2.3, 0))
				_mesh(root, _cyl(1.05, 0.0, 1.8, 8), color.lightened(0.06), Vector3(0, 3.3, 0))
				_mesh(root, _cyl(0.7, 0.0, 1.5, 8), color.lightened(0.12), Vector3(0, 4.2, 0))
		"house":
			var sz := _v3(p.get("size"), Vector3(4, 2.6, 4))
			var wall := _col(p.get("wall"), "#EADFCB")
			_mesh(root, _box(sz), wall, Vector3(0, sz.y / 2.0, 0))
			var roof_h := maxf(sz.x, sz.z) * 0.38
			var roof := PrismMesh.new()
			roof.size = Vector3(sz.x + 0.7, roof_h, sz.z + 0.7)
			_mesh(root, roof, color, Vector3(0, sz.y + roof_h / 2.0, 0))
			# Pintu dan jendela ada di sisi +Z (menghadap kamera bawaan).
			var fz := sz.z / 2.0
			var trim := Color("#F4F1EA")
			_mesh(root, _box(Vector3(1.1, 1.75, 0.08)), trim, Vector3(0, 0.875, fz + 0.01))
			_mesh(root, _box(Vector3(0.9, 1.6, 0.1)), Color("#5B3A29"), Vector3(0, 0.8, fz + 0.03))
			_mesh(root, _sphere(0.05, 8, 5), Color("#E0B040"), Vector3(0.3, 0.8, fz + 0.1))
			_mesh(root, _box(Vector3(1.6, 0.12, 0.7)), Color("#9A9A9A"), Vector3(0, 0.06, fz + 0.35))
			var lit := bool(p.get("lit", night))
			var glass := Color("#FFD98A") if lit else Color("#BFE3FF")
			for sx in [-1.0, 1.0]:
				var wp := Vector3(sx * sz.x * 0.3, sz.y * 0.62, fz)
				_mesh(root, _box(Vector3(1.05, 1.05, 0.08)), trim, wp + Vector3(0, 0, 0.01))
				_mesh(root, _box(Vector3(0.85, 0.85, 0.1)), glass, wp + Vector3(0, 0, 0.03), lit)
				_mesh(root, _box(Vector3(0.05, 0.85, 0.12)), trim, wp + Vector3(0, 0, 0.04))
				_mesh(root, _box(Vector3(0.85, 0.05, 0.12)), trim, wp + Vector3(0, 0, 0.04))
			_mesh(root, _box(Vector3(0.55, 1.3, 0.55)), Color("#8C4A3A"),
				Vector3(sz.x * 0.25, sz.y + roof_h * 0.6, -sz.z * 0.2))
		"rock":
			var mi := _mesh(root, _sphere(0.8, 7, 4), color, Vector3(0, 0.3, 0))
			mi.scale = Vector3(1.0, 0.7, 0.9)
			root.rotation_degrees.y += root.position.x * 37.0 + root.position.z * 17.0
		"lamp":
			_mesh(root, _cyl(0.07, 0.07, 3.2, 8), Color("#3A3A40"), Vector3(0, 1.6, 0))
			_mesh(root, _sphere(0.25, 12, 6), color, Vector3(0, 3.35, 0), true)
			if bool(p.get("light", night)):
				var omni := OmniLight3D.new()
				omni.position = Vector3(0, 3.3, 0)
				omni.light_color = color
				omni.light_energy = 1.6
				omni.omni_range = 9.0
				root.add_child(omni)
		"bench":
			_mesh(root, _box(Vector3(1.8, 0.1, 0.5)), color, Vector3(0, 0.5, 0))
			_mesh(root, _box(Vector3(1.8, 0.45, 0.08)), color, Vector3(0, 0.78, 0.22))
			for sx in [-0.75, 0.75]:
				_mesh(root, _box(Vector3(0.1, 0.5, 0.45)), Color("#4A3A2A"), Vector3(sx, 0.25, 0))
		"cloud":
			var parts := [
				[Vector3(0, 0, 0), 1.7], [Vector3(1.8, -0.25, 0.1), 1.25],
				[Vector3(-1.7, -0.3, 0.2), 1.35], [Vector3(0.4, 0.55, -0.4), 1.25],
			]
			for part in parts:
				var mi := _mesh(root, _sphere(part[1], 12, 6), color, part[0])
				mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		"mountain":
			var r := float(p.get("radius", 14.0))
			var h := float(p.get("height", 16.0))
			_mesh(root, _cyl(r, 0.0, h, 6), color, Vector3(0, h / 2.0, 0))
			_mesh(root, _cyl(r * 0.33, 0.0, h * 0.33, 6), Color("#F4F7FA"), Vector3(0, h * 0.835, 0))
			_mesh(root, _cyl(r * 0.55, 0.0, h * 0.68, 7), color.darkened(0.06), Vector3(r * 0.75, h * 0.34, r * 0.15))
		"bush":
			_mesh(root, _sphere(0.7, 10, 6), color, Vector3(0, 0.45, 0))
			_mesh(root, _sphere(0.5, 10, 6), color.lightened(0.08), Vector3(0.6, 0.35, 0.15))
			_mesh(root, _sphere(0.45, 10, 6), color.darkened(0.06), Vector3(-0.55, 0.32, -0.1))
		"fence":
			var length := maxf(float(p.get("length", 4.0)), 1.0)
			var posts := int(round(length)) + 1
			for i in posts:
				var fx := -length / 2.0 + length * float(i) / float(posts - 1)
				_mesh(root, _box(Vector3(0.1, 0.95, 0.1)), color, Vector3(fx, 0.475, 0))
			_mesh(root, _box(Vector3(length, 0.07, 0.04)), color.lightened(0.05), Vector3(0, 0.35, 0))
			_mesh(root, _box(Vector3(length, 0.07, 0.04)), color.lightened(0.05), Vector3(0, 0.7, 0))
		"pond":
			var r := float(p.get("radius", 3.0))
			_mesh(root, _cyl(r + 0.35, r + 0.35, 0.09, 28), Color("#8E8E8E"), Vector3(0, 0.04, 0))
			var water := MeshInstance3D.new()
			water.mesh = _cyl(r, r, 0.1, 28)
			var wm := StandardMaterial3D.new()
			wm.albedo_color = color
			wm.roughness = 0.12
			wm.metallic = 0.15
			water.material_override = wm
			water.position = Vector3(0, 0.05, 0)
			root.add_child(water)
		"flower":
			var palette := ["#FF6B6B", "#FFE066", "#FF8FB1", "#B58CFF", "#FFFFFF"]
			for i in 7:
				var fang := TAU * float(i) / 7.0
				var fp := Vector3(cos(fang) * 0.35, 0, sin(fang) * 0.35)
				_mesh(root, _cyl(0.012, 0.012, 0.35, 4), Color("#3C7A3A"), fp + Vector3(0, 0.175, 0))
				_mesh(root, _sphere(0.09, 8, 5), Color.from_string(palette[i % palette.size()], Color.WHITE), fp + Vector3(0, 0.38, 0))
		_:
			push_warning("Tipe benda tidak dikenal, dilewati: " + kind)
			root.queue_free()


# ---------------------------------------------------------------- karakter

func _build_actor(a: Dictionary) -> void:
	var id := str(a.get("id", "aktor%d" % actors.size()))
	var rig := _make_character(a)
	var node: Node3D = rig["root"]
	add_child(node)
	var keys := _parse_actor_keys(a)
	var actor := {
		"id": id, "node": node, "rig": rig, "keys": keys,
		"yaw": deg_to_rad(float(a.get("face", 180.0))),
		"phase": 0.0,
		"pose": {"ll": Vector3.ZERO, "lr": Vector3.ZERO, "al": Vector3.ZERO,
			"ar": Vector3.ZERO, "head": Vector3.ZERO, "body": Vector3.ZERO, "y": 0.0},
		"say": "",
	}
	actors[id] = actor


func _parse_actor_keys(a: Dictionary) -> Array:
	var out: Array = []
	var last_pos := _v3(a.get("pos"))
	for r in _arr(a.get("keys")):
		if typeof(r) != TYPE_DICTIONARY:
			continue
		if r.has("pos"):
			last_pos = _v3(r["pos"], last_pos)
		out.append({
			"t": float(r.get("t", 0.0)),
			"pos": last_pos,
			"anim": str(r.get("anim", "auto")),
			"face": r.get("face"),
			"say": str(r.get("say", "")),
		})
	if out.is_empty():
		out.append({"t": 0.0, "pos": last_pos, "anim": str(a.get("anim", "idle")),
			"face": null, "say": ""})
	out.sort_custom(func(x, y): return x["t"] < y["t"])
	return out


func _make_character(a: Dictionary) -> Dictionary:
	var rig := CharacterBuilder.build(a)
	var root: Node3D = rig["root"]
	# Nama di atas kepala (opsional) dan balon bicara.
	var name_text := str(a.get("label", ""))
	var tall := a.get("hat") != null or str(a.get("hairstyle", "")) in ["bun", "spiky"]
	var top := 2.25 if tall else 2.15
	if name_text != "":
		var tag := _label3d(name_text, 36, Color("#FFE08A"))
		tag.position = Vector3(0, top, 0)
		root.add_child(tag)
	var bubble := _label3d("", 44, Color.WHITE)
	bubble.width = 520.0
	bubble.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	bubble.position = Vector3(0, top + 0.3 if name_text != "" else top + 0.05, 0)
	bubble.visible = false
	root.add_child(bubble)
	rig["bubble"] = bubble
	return rig


func _label3d(text: String, size: int, color: Color) -> Label3D:
	var l := Label3D.new()
	l.text = text
	l.font_size = size
	l.pixel_size = 0.006
	l.outline_size = 14
	l.modulate = color
	l.outline_modulate = Color.BLACK
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.no_depth_test = true
	l.vertical_alignment = VERTICAL_ALIGNMENT_BOTTOM
	return l


# ---------------------------------------------------------------- kamera

func _build_camera(c: Dictionary) -> void:
	cam = Camera3D.new()
	cam.near = 0.1
	cam.far = 800.0
	add_child(cam)
	cam.current = true
	var prev_pos := Vector3(0, 2.2, 8.5)
	var prev_look := Vector3(0, 1.2, 0)
	var prev_fov := 60.0
	for r in _arr(c.get("keys")):
		if typeof(r) != TYPE_DICTIONARY:
			continue
		var orbit = r.get("orbit")
		prev_pos = _v3(r.get("pos"), prev_pos)
		prev_look = _v3(r.get("look"), prev_look)
		prev_fov = float(r.get("fov", prev_fov))
		cam_keys.append({
			"t": float(r.get("t", 0.0)),
			"pos": prev_pos, "look": prev_look, "fov": prev_fov,
			"has_look": r.has("look"),
			"follow": str(r.get("follow", "")),
			"offset": _v3(r.get("offset"), Vector3(0, 2.5, 7.0)),
			"look_actor": str(r.get("look_actor", "")),
			"look_offset": _v3(r.get("look_offset"), Vector3(0, 1.2, 0)),
			"orbit": orbit if typeof(orbit) == TYPE_DICTIONARY else null,
			"cut": bool(r.get("cut", false)),
		})
	if cam_keys.is_empty():
		cam_keys.append({"t": 0.0, "pos": prev_pos, "look": prev_look, "fov": prev_fov,
			"has_look": true, "follow": "", "offset": Vector3.ZERO, "look_actor": "",
			"look_offset": Vector3.ZERO, "orbit": null, "cut": false})
	cam_keys.sort_custom(func(x, y): return x["t"] < y["t"])


func _point(v, d: Vector3) -> Vector3:
	if typeof(v) == TYPE_STRING and _actor_pos.has(v):
		return _actor_pos[v]
	return _v3(v, d)


func _cam_state(k: Dictionary, t: float) -> Dictionary:
	var pos: Vector3 = k["pos"]
	var look: Vector3 = k["look"]
	var follow: String = k["follow"]
	var look_actor: String = k["look_actor"]
	if follow != "" and _actor_pos.has(follow):
		pos = _actor_pos[follow] + k["offset"]
		if not k["has_look"] and look_actor == "":
			look_actor = follow
	if look_actor != "" and _actor_pos.has(look_actor):
		look = _actor_pos[look_actor] + k["look_offset"]
	if k["orbit"] != null:
		var o: Dictionary = k["orbit"]
		var center := _point(o.get("target"), Vector3.ZERO)
		var ang := deg_to_rad(float(o.get("angle", 0.0)) + float(o.get("speed", 15.0)) * (t - float(k["t"])))
		pos = center + Vector3(sin(ang) * float(o.get("radius", 7.0)), float(o.get("height", 3.0)), cos(ang) * float(o.get("radius", 7.0)))
		look = center + Vector3(0, float(o.get("look_height", 1.2)), 0)
	return {"pos": pos, "look": look, "fov": float(k["fov"])}


func _update_camera(t: float) -> void:
	var i := 0
	for j in cam_keys.size():
		if float(cam_keys[j]["t"]) <= t:
			i = j
		else:
			break
	var a: Dictionary = cam_keys[i]
	var state := _cam_state(a, t)
	if i < cam_keys.size() - 1:
		var b: Dictionary = cam_keys[i + 1]
		if not bool(b["cut"]):
			var dur := maxf(float(b["t"]) - float(a["t"]), 0.0001)
			var w := smoothstep(0.0, 1.0, clampf((t - float(a["t"])) / dur, 0.0, 1.0))
			var sb := _cam_state(b, t)
			state = {
				"pos": state["pos"].lerp(sb["pos"], w),
				"look": state["look"].lerp(sb["look"], w),
				"fov": lerpf(state["fov"], sb["fov"], w),
			}
	var pos: Vector3 = state["pos"]
	var look: Vector3 = state["look"]
	var sway := float(_cfg.get("sway", 0.6))
	if sway > 0.0:
		pos += Vector3(sin(t * 0.9) * 0.04, sin(t * 1.3) * 0.03, cos(t * 0.7) * 0.03) * sway
		look += Vector3(sin(t * 0.6 + 1.0) * 0.05, sin(t * 0.8) * 0.03, 0.0) * sway
	cam.fov = state["fov"]
	var dir := look - pos
	if dir.length() < 0.001:
		look = pos + Vector3(0, 0, -1)
		dir = look - pos
	var up := Vector3.UP
	if absf(dir.normalized().dot(Vector3.UP)) > 0.999:
		up = Vector3.FORWARD
	cam.look_at_from_position(pos, look, up)


# ---------------------------------------------------------------- animasi

func update(t_real: float) -> void:
	var t := t_real * time_scale
	var first := _last_t < 0.0
	var dt := 0.0 if first else clampf(t - _last_t, 0.0, 0.5)
	_last_t = t

	# Lintasan 1: posisi semua karakter (kamera dan "face" bisa merujuk karakter lain).
	_actor_pos = {}
	for id in actors:
		var s := _sample_actor(actors[id], t)
		actors[id]["sample"] = s
		_actor_pos[id] = s["pos"]
	# Lintasan 2: pose, arah hadap, dan balon bicara.
	for id in actors:
		_apply_actor(actors[id], t, dt, first)
	_update_camera(t)


func _sample_actor(a: Dictionary, t: float) -> Dictionary:
	var keys: Array = a["keys"]
	var i := 0
	for j in keys.size():
		if float(keys[j]["t"]) <= t:
			i = j
		else:
			break
	var k: Dictionary = keys[i]
	var pos: Vector3 = k["pos"]
	var vel := Vector3.ZERO
	if i < keys.size() - 1:
		var nk: Dictionary = keys[i + 1]
		var dur := maxf(float(nk["t"]) - float(k["t"]), 0.0001)
		var w := clampf((t - float(k["t"])) / dur, 0.0, 1.0)
		pos = pos.lerp(nk["pos"], w)
		vel = (nk["pos"] - k["pos"]) / dur
	vel.y = 0.0
	var speed := vel.length()
	if speed > 25.0:   # loncatan posisi = teleportasi, bukan lari
		vel = Vector3.ZERO
		speed = 0.0
	return {"pos": pos, "vel": vel, "speed": speed, "key": k}


func _face_yaw(f, pos: Vector3, current: float) -> float:
	var target := pos
	if typeof(f) == TYPE_FLOAT or typeof(f) == TYPE_INT:
		return deg_to_rad(float(f))
	elif typeof(f) == TYPE_STRING and _actor_pos.has(f):
		target = _actor_pos[f]
	elif typeof(f) == TYPE_ARRAY:
		target = _v3(f, pos)
	var d := target - pos
	if Vector2(d.x, d.z).length() < 0.01:
		return current
	return atan2(-d.x, -d.z)


func _apply_actor(a: Dictionary, t: float, dt: float, first: bool) -> void:
	var s: Dictionary = a["sample"]
	var rig: Dictionary = a["rig"]
	var key: Dictionary = s["key"]
	var speed: float = s["speed"]
	var anim := str(key["anim"])
	if anim == "auto":
		anim = "run" if speed > RUN_SPEED else ("walk" if speed > 0.05 else "idle")

	var stride := 2.6 if anim == "run" else 1.5
	var rate := speed * TAU / stride if speed > 0.05 else (11.0 if anim == "run" else 6.0)
	a["phase"] = float(a["phase"]) + dt * rate

	var target_yaw: float = a["yaw"]
	if speed > 0.05:
		var v: Vector3 = s["vel"]
		target_yaw = atan2(-v.x, -v.z)
	elif key["face"] != null:
		target_yaw = _face_yaw(key["face"], s["pos"], target_yaw)
	a["yaw"] = target_yaw if first else lerp_angle(float(a["yaw"]), target_yaw, clampf(dt * 9.0, 0.0, 1.0))

	var target := _pose_target(anim, t, float(a["phase"]))
	var cur: Dictionary = a["pose"]
	var f := 1.0 if first else clampf(dt * 16.0, 0.0, 1.0)
	for k in target:
		if typeof(target[k]) == TYPE_VECTOR3:
			cur[k] = cur[k].lerp(target[k], f)
		else:
			cur[k] = lerpf(cur[k], target[k], f)

	rig["ll"].rotation = cur["ll"]
	rig["lr"].rotation = cur["lr"]
	rig["al"].rotation = cur["al"]
	rig["ar"].rotation = cur["ar"]
	rig["head"].rotation = cur["head"]
	rig["body"].rotation = cur["body"]
	var root: Node3D = rig["root"]
	root.position = (s["pos"] as Vector3) + Vector3(0, float(cur["y"]), 0)
	root.rotation.y = float(a["yaw"])

	var say := str(key["say"])
	if say != a["say"]:
		a["say"] = say
		var bubble: Label3D = rig["bubble"]
		bubble.text = say
		bubble.visible = say != ""


func _pose_target(anim: String, t: float, phase: float) -> Dictionary:
	# Sudut dalam radian. Rotasi X positif = anggota badan ayun ke depan (-Z).
	# Rotasi Z: lengan kanan (+X) terangkat ke samping bila positif, lengan kiri kebalikannya.
	var p := {
		"ll": Vector3.ZERO, "lr": Vector3.ZERO,
		"al": Vector3(0, 0, -0.08), "ar": Vector3(0, 0, 0.08),
		"head": Vector3.ZERO, "body": Vector3.ZERO, "y": 0.0,
	}
	match anim:
		"walk":
			var s := sin(phase)
			p["ll"] = Vector3(s * 0.5, 0, 0)
			p["lr"] = Vector3(-s * 0.5, 0, 0)
			p["al"] = Vector3(-s * 0.45, 0, -0.06)
			p["ar"] = Vector3(s * 0.45, 0, 0.06)
			p["body"] = Vector3(-0.04, sin(phase) * 0.06, 0)
			p["y"] = -0.1 * absf(s)
		"run":
			var s := sin(phase)
			p["ll"] = Vector3(s * 0.95, 0, 0)
			p["lr"] = Vector3(-s * 0.95, 0, 0)
			p["al"] = Vector3(-s * 0.9, 0, -0.1)
			p["ar"] = Vector3(s * 0.9, 0, 0.1)
			p["body"] = Vector3(-0.22, sin(phase) * 0.1, 0)
			p["y"] = 0.05 - 0.14 * absf(s)
		"wave":
			p["ar"] = Vector3(0, 0, 2.7 + sin(t * 10.0) * 0.3)
			p["head"] = Vector3(0, 0, -0.08)
			p["y"] = sin(t * 2.0) * 0.005
		"cheer":
			p["al"] = Vector3(0, 0, -(2.65 + sin(t * 9.0) * 0.2))
			p["ar"] = Vector3(0, 0, 2.65 + sin(t * 9.0 + 1.0) * 0.2)
			p["head"] = Vector3(0.25, 0, 0)
			p["y"] = absf(sin(t * 4.5)) * 0.25
			p["ll"] = Vector3(0.15, 0, 0)
			p["lr"] = Vector3(-0.15, 0, 0)
		"jump":
			var u := fmod(t * 1.1, 1.0)
			p["y"] = 4.0 * u * (1.0 - u) * 0.9
			p["al"] = Vector3(0, 0, -2.4)
			p["ar"] = Vector3(0, 0, 2.4)
			p["ll"] = Vector3(0.45, 0, 0)
			p["lr"] = Vector3(-0.2, 0, 0)
		"dance":
			var s := sin(t * 6.0)
			p["ll"] = Vector3(s * 0.25, 0, 0)
			p["lr"] = Vector3(-s * 0.25, 0, 0)
			p["al"] = Vector3(0, 0, -(1.8 + s * 0.6))
			p["ar"] = Vector3(0, 0, 1.8 - s * 0.6)
			p["body"] = Vector3(0, sin(t * 3.0) * 0.35, sin(t * 6.0) * 0.06)
			p["head"] = Vector3(0, 0, s * 0.12)
			p["y"] = absf(s) * 0.08
		"sit":
			p["ll"] = Vector3(1.5, 0, 0)
			p["lr"] = Vector3(1.5, 0, 0)
			p["al"] = Vector3(0.8, 0, -0.12)
			p["ar"] = Vector3(0.8, 0, 0.12)
			p["y"] = -0.78
		"sad":
			p["head"] = Vector3(-0.5, 0, 0)
			p["body"] = Vector3(-0.18, 0, 0)
			p["al"] = Vector3(0.12, 0, -0.05)
			p["ar"] = Vector3(0.12, 0, 0.05)
			p["y"] = sin(t * 1.4) * 0.004
		"point":
			p["ar"] = Vector3(1.55, 0, 0.08)
			p["head"] = Vector3(0, -0.15, 0)
		"talk":
			p["ar"] = Vector3(0.7 + sin(t * 4.0) * 0.35, 0, 0.25)
			p["al"] = Vector3(0.3 + sin(t * 3.0 + 1.0) * 0.2, 0, -0.18)
			p["head"] = Vector3(sin(t * 5.0) * 0.05, sin(t * 2.5) * 0.18, 0)
			p["y"] = sin(t * 2.0) * 0.005
		_:
			p["al"] = Vector3(sin(t * 1.5) * 0.04, 0, -0.08)
			p["ar"] = Vector3(-sin(t * 1.5) * 0.04, 0, 0.08)
			p["head"] = Vector3(0, sin(t * 0.8) * 0.15, 0)
			p["y"] = sin(t * 2.0) * 0.005
	return p
