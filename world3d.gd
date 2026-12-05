extends Node3D
# Dunia 3D sederhana untuk adegan JSON: karakter dari bentuk dasar (kapsul, bola, kotak),
# ruangan, benda, model .gltf, kamera, dan lampu. Dibuat dan dipanggil dari main.gd.
#
# Tipe item yang dikenal (semua posisi dalam meter, Y ke atas, depan karakter = +Z):
#   room3d    ruangan: size [w,h,d], floor, wall
#   box3d     benda: shape box|sphere|cylinder, pos, size, color, glow, rot, spin, to_pos
#   char3d    karakter: name, pos, rot_y, scale, skin, hair, hair_style, outfit, pants,
#             coat, glasses, pose
#   camera3d  kamera lebar: pos, look, to_pos, to_look, fov (boleh punya loc)
#   light3d   lampu titik: pos, color, to_color, energy, range, flash (kedip per detik)
#   model3d   model .gltf/.glb dari repo: src ("assets/Nama.gltf"), pos, rot, scale, spin
# Semua item 3D boleh punya: loc (tampil hanya di lokasi itu), start/end, from_line/to_line.
#
# Arahan sutradara, ditulis di item teks "narrate": true (satu per kalimat naskah):
#   speaker  siapa yang bicara          pose   gerak si pembicara (talk, smug, angry, panic,
#   shot     bidikan: wide, close, push,        eat, hold, walk, run, cheer, point, shrug,
#            pull, low, high, over, orbit,      laugh, facepalm, wave, think, scared)
#            track, back, two, top; boleh    anim  {"nama":"pose"} gerak karakter lain
#            "bidikan:nama"                  look  {"nama":"nama lain" atau "camera"}
#   loc      pindah lokasi                   at    {"nama":[x,y,z]} pindah seketika
#   bg       warna latar lokasi baru         move  {"nama":[x,y,z]} berjalan selama kalimat
#   cut      "fade" atau "flash"             fx    "shake" (kamera bergoyang)
#   fade_out true = layar menggelap di akhir kalimat

var chars := {}
var props: Array = []
var cams: Array = []
var lights: Array = []
var speech: Array = []
var duration := 5.0
var camera: Camera3D
var outline_mat: StandardMaterial3D
var model_cache := {}
var env: Environment
var overlay: ColorRect
var cur_bg := ""


func setup(bg: Color, total: float) -> void:
    duration = total
    env = Environment.new()
    env.background_mode = Environment.BG_COLOR
    env.background_color = bg
    env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
    env.ambient_light_color = Color(1, 1, 1)
    env.ambient_light_energy = 0.55
    var we := WorldEnvironment.new()
    we.environment = env
    add_child(we)
    var sun := DirectionalLight3D.new()
    sun.rotation_degrees = Vector3(-50, -30, 0)
    sun.light_energy = 0.9
    add_child(sun)
    camera = Camera3D.new()
    camera.fov = 50.0
    add_child(camera)
    camera.make_current()
    camera.look_at_from_position(Vector3(0, 1.6, 5.0), Vector3(0, 1.2, 0), Vector3.UP)
    get_viewport().msaa_3d = Viewport.MSAA_2X
    var layer := CanvasLayer.new()
    layer.layer = -1
    add_child(layer)
    overlay = ColorRect.new()
    overlay.size = Vector2(1280, 720)
    overlay.color = Color(0, 0, 0, 0)
    overlay.mouse_filter = Control.MOUSE_FILTER_IGNORE
    layer.add_child(overlay)
    outline_mat = StandardMaterial3D.new()
    outline_mat.albedo_color = Color(0.04, 0.04, 0.07)
    outline_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    outline_mat.cull_mode = BaseMaterial3D.CULL_FRONT


func add_item(item: Dictionary) -> void:
    match str(item.get("type", "")):
        "char3d":
            _add_char(item)
        "box3d":
            _add_prop(item)
        "room3d":
            _add_room(item)
        "camera3d":
            _add_camera(item)
        "light3d":
            _add_light(item)
        "model3d":
            _add_model(item)


# ---------- pembantu ----------

func _col(v, fallback: String) -> Color:
    if v == null:
        return Color.html(fallback)
    return Color.html(str(v))


func _vec(v, fallback: Vector3) -> Vector3:
    if typeof(v) == TYPE_ARRAY and v.size() >= 3:
        return Vector3(float(v[0]), float(v[1]), float(v[2]))
    return fallback


func _window(item: Dictionary) -> Vector2:
    return Vector2(float(item.get("start", 0.0)), float(item.get("end", duration)))


func _mat(c: Color) -> StandardMaterial3D:
    var m := StandardMaterial3D.new()
    m.albedo_color = c
    m.roughness = 0.85
    return m


func _part(parent: Node3D, mesh: Mesh, c: Color, pos: Vector3 = Vector3.ZERO, outline: bool = true) -> MeshInstance3D:
    var mi := MeshInstance3D.new()
    mi.mesh = mesh
    mi.material_override = _mat(c)
    mi.position = pos
    mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    parent.add_child(mi)
    if outline:
        var ol := MeshInstance3D.new()
        ol.mesh = mesh
        ol.material_override = outline_mat
        ol.scale = Vector3.ONE * 1.07
        ol.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
        mi.add_child(ol)
    return mi


func _sphere(r: float) -> SphereMesh:
    var m := SphereMesh.new()
    m.radius = r
    m.height = r * 2.0
    m.radial_segments = 24
    m.rings = 12
    return m


func _capsule(r: float, h: float) -> CapsuleMesh:
    var m := CapsuleMesh.new()
    m.radius = r
    m.height = maxf(h, r * 2.0)
    m.radial_segments = 20
    m.rings = 6
    return m


func _box(s: Vector3) -> BoxMesh:
    var m := BoxMesh.new()
    m.size = s
    return m


func _cyl(top: float, bottom: float, h: float) -> CylinderMesh:
    var m := CylinderMesh.new()
    m.top_radius = top
    m.bottom_radius = bottom
    m.height = h
    m.radial_segments = 20
    return m


func _torus(inner: float, outer: float) -> TorusMesh:
    var m := TorusMesh.new()
    m.inner_radius = inner
    m.outer_radius = outer
    m.rings = 16
    m.ring_segments = 8
    return m


# ---------- ruangan dan benda ----------

func _static_box(parent: Node3D, pos: Vector3, size: Vector3, c: Color) -> void:
    var n := Node3D.new()
    n.position = pos
    n.scale = size
    parent.add_child(n)
    _part(n, _box(Vector3.ONE), c, Vector3.ZERO, false)


func _add_room(item: Dictionary) -> void:
    var size := _vec(item.get("size"), Vector3(12, 4.5, 10))
    var floor_c := _col(item.get("floor"), "#4A4F5C")
    var wall_c := _col(item.get("wall"), "#2C3550")
    var t := 0.2
    var h := Node3D.new()
    add_child(h)
    _static_box(h, Vector3(0, -t / 2.0, 0), Vector3(size.x, t, size.z), floor_c)
    _static_box(h, Vector3(0, size.y / 2.0, -size.z / 2.0), Vector3(size.x, size.y, t), wall_c)
    _static_box(h, Vector3(-size.x / 2.0, size.y / 2.0, 0), Vector3(t, size.y, size.z), wall_c.darkened(0.12))
    _static_box(h, Vector3(size.x / 2.0, size.y / 2.0, 0), Vector3(t, size.y, size.z), wall_c.darkened(0.12))
    if item.get("ceiling", false):
        _static_box(h, Vector3(0, size.y + t / 2.0, 0), Vector3(size.x, t, size.z), wall_c.darkened(0.3))
    props.append({
        "node": h, "win": _window(item), "base": Vector3.ZERO, "to": Vector3.ZERO,
        "rot": Vector3.ZERO, "spin": 0.0, "loc": str(item.get("loc", "")),
    })


func _add_prop(item: Dictionary) -> void:
    var c := _col(item.get("color"), "#888888")
    var mesh: Mesh
    match str(item.get("shape", "box")):
        "sphere":
            mesh = _sphere(0.5)
        "cylinder":
            mesh = _cyl(0.5, 0.5, 1.0)
        _:
            mesh = _box(Vector3.ONE)
    var n := Node3D.new()
    n.scale = _vec(item.get("size"), Vector3.ONE)
    add_child(n)
    var mi := _part(n, mesh, c, Vector3.ZERO, bool(item.get("outline", false)))
    if item.get("glow", false):
        var m: StandardMaterial3D = mi.material_override
        m.emission_enabled = true
        m.emission = c
        m.emission_energy_multiplier = 1.6
    var base := _vec(item.get("pos"), Vector3.ZERO)
    props.append({
        "node": n, "win": _window(item), "base": base,
        "to": _vec(item.get("to_pos"), base),
        "rot": _vec(item.get("rot"), Vector3.ZERO),
        "spin": float(item.get("spin", 0.0)), "loc": str(item.get("loc", "")),
    })


func _add_camera(item: Dictionary) -> void:
    var pos := _vec(item.get("pos"), Vector3(0, 1.6, 5.0))
    var look := _vec(item.get("look"), Vector3(0, 1.2, 0))
    cams.append({
        "win": _window(item), "pos": pos, "to_pos": _vec(item.get("to_pos"), pos),
        "look": look, "to_look": _vec(item.get("to_look"), look),
        "fov": float(item.get("fov", 50.0)),
        "to_fov": float(item.get("to_fov", item.get("fov", 50.0))),
        "auto": bool(item.get("auto", false)), "loc": str(item.get("loc", "")),
    })


func _add_light(item: Dictionary) -> void:
    var l := OmniLight3D.new()
    l.omni_range = float(item.get("range", 10.0))
    l.position = _vec(item.get("pos"), Vector3(0, 3, 2))
    add_child(l)
    var c := _col(item.get("color"), "#FFFFFF")
    lights.append({
        "node": l, "win": _window(item), "color": c,
        "to_color": _col(item.get("to_color", item.get("color")), "#FFFFFF"),
        "energy": float(item.get("energy", 2.0)),
        "flash": float(item.get("flash", 0.0)), "loc": str(item.get("loc", "")),
    })


# ---------- model .gltf / .glb ----------

func _scale3(v) -> Vector3:
    if typeof(v) == TYPE_ARRAY:
        return _vec(v, Vector3.ONE)
    if typeof(v) == TYPE_INT or typeof(v) == TYPE_FLOAT:
        return Vector3.ONE * float(v)
    return Vector3.ONE


func _load_model(src: String) -> Node:
    if model_cache.has(src):
        return model_cache[src]
    var path := src
    if not src.begins_with("/"):
        path = ProjectSettings.globalize_path("res://" + src.trim_prefix("res://"))
    var doc := GLTFDocument.new()
    var state := GLTFState.new()
    var err := doc.append_from_file(path, state, 0, path.get_base_dir())
    var root: Node = null
    if err == OK:
        root = doc.generate_scene(state)
    if root == null:
        push_warning("Model gagal dimuat, dilewati: " + src)
    else:
        _fix_materials(root)
    model_cache[src] = root
    return root


func _fix_materials(n: Node) -> void:
    # Warna titik (vertex color) di kit ini adalah topeng campuran, bukan warna: matikan.
    if n is MeshInstance3D:
        var mi := n as MeshInstance3D
        if mi.mesh != null:
            for i in range(mi.mesh.get_surface_count()):
                var m := mi.mesh.surface_get_material(i)
                if m is BaseMaterial3D:
                    (m as BaseMaterial3D).vertex_color_use_as_albedo = false
    for c in n.get_children():
        _fix_materials(c)


func _add_model(item: Dictionary) -> void:
    var tpl := _load_model(str(item.get("src", "")))
    if tpl == null:
        return
    var n := Node3D.new()
    n.scale = _scale3(item.get("scale"))
    add_child(n)
    n.add_child(tpl.duplicate())
    var base := _vec(item.get("pos"), Vector3.ZERO)
    props.append({
        "node": n, "win": _window(item), "base": base,
        "to": _vec(item.get("to_pos"), base),
        "rot": _vec(item.get("rot"), Vector3.ZERO),
        "spin": float(item.get("spin", 0.0)), "loc": str(item.get("loc", "")),
    })


# ---------- karakter ----------

func _add_hair(head: Node3D, style: String, c: Color) -> void:
    match style:
        "short", "spiky":
            var cap := _part(head, _sphere(0.31), c, Vector3(0, 0.13, -0.06))
            cap.scale = Vector3(1.0, 0.6, 1.0)
            if style == "spiky":
                for i in range(6):
                    var a := TAU * float(i) / 6.0
                    var spike := _part(head, _cyl(0.0, 0.07, 0.24), c, Vector3(sin(a) * 0.17, 0.33, cos(a) * 0.12 - 0.05))
                    spike.rotation = Vector3(cos(a) * 0.5, 0.0, -sin(a) * 0.5)
        "sides":
            for sx in [-1, 1]:
                var tuft := _part(head, _sphere(0.13), c, Vector3(0.27 * sx, 0.1, -0.03))
                tuft.scale = Vector3(1.0, 1.3, 1.0)
                var back := _part(head, _sphere(0.12), c, Vector3(0.15 * sx, 0.0, -0.26))
                back.scale = Vector3(1.0, 1.4, 1.0)
        "tuft":
            _part(head, _sphere(0.11), c, Vector3(0, 0.32, 0))


func _add_char(item: Dictionary) -> void:
    var cname := str(item.get("name", "karakter" + str(chars.size())))
    var skin := _col(item.get("skin"), "#F1C27D")
    var hair := _col(item.get("hair"), "#2B1B0E")
    var outfit := _col(item.get("outfit"), "#3366CC")
    var pants := _col(item.get("pants"), "#2B2B3A")
    var sc := float(item.get("scale", 1.0))
    var base := _vec(item.get("pos"), Vector3.ZERO)

    var root := Node3D.new()
    root.scale = Vector3.ONE * sc
    add_child(root)

    var blob := MeshInstance3D.new()
    blob.mesh = _cyl(0.4, 0.4, 0.01)
    var bm := StandardMaterial3D.new()
    bm.albedo_color = Color(0, 0, 0, 0.35)
    bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
    bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
    blob.material_override = bm
    blob.position = Vector3(0, 0.012, 0)
    blob.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
    root.add_child(blob)

    var body := Node3D.new()
    root.add_child(body)

    _part(body, _capsule(0.28, 0.95), outfit, Vector3(0, 1.08, 0))
    if item.get("coat", false):
        _part(body, _box(Vector3(0.62, 0.5, 0.52)), outfit, Vector3(0, 0.62, 0))

    var legs := []
    for sx in [-1, 1]:
        var leg := Node3D.new()
        leg.position = Vector3(0.13 * sx, 0.68, 0)
        body.add_child(leg)
        _part(leg, _capsule(0.12, 0.72), pants, Vector3(0, -0.34, 0))
        _part(leg, _box(Vector3(0.2, 0.1, 0.32)), Color(0.08, 0.08, 0.1), Vector3(0, -0.66, 0.05))
        legs.append(leg)

    var arms := []
    for sx in [-1, 1]:
        var arm := Node3D.new()
        arm.position = Vector3(0.37 * sx, 1.4, 0)
        body.add_child(arm)
        _part(arm, _capsule(0.09, 0.6), outfit, Vector3(0, -0.28, 0))
        _part(arm, _sphere(0.095), skin, Vector3(0, -0.6, 0))
        arms.append(arm)

    var prop := Node3D.new()
    prop.position = Vector3(0, -0.66, 0.03)
    arms[1].add_child(prop)
    var food := _part(prop, _capsule(0.055, 0.24), Color("#C98A2B"))
    food.rotation_degrees = Vector3(70, 0, 20)
    prop.visible = false

    var head := Node3D.new()
    head.position = Vector3(0, 1.8, 0)
    body.add_child(head)
    _part(head, _sphere(0.3), skin)
    _part(head, _sphere(0.045), skin.darkened(0.12), Vector3(0, -0.02, 0.3), false)

    var eyes := []
    for sx in [-1, 1]:
        var eye := Node3D.new()
        eye.position = Vector3(0.11 * sx, 0.05, 0.25)
        head.add_child(eye)
        _part(eye, _sphere(0.075), Color.WHITE, Vector3.ZERO, false)
        _part(eye, _sphere(0.04), Color(0.05, 0.05, 0.08), Vector3(0, 0, 0.065), false)
        eyes.append(eye)

    var brows := []
    for sx in [-1, 1]:
        var br := _part(head, _box(Vector3(0.13, 0.03, 0.03)), hair.darkened(0.2), Vector3(0.11 * sx, 0.16, 0.27), false)
        brows.append(br)

    var mouth := _part(head, _box(Vector3(0.15, 0.025, 0.03)), Color(0.45, 0.1, 0.12), Vector3(0, -0.13, 0.275), false)

    if item.get("glasses", false):
        for sx in [-1, 1]:
            var g := _part(head, _torus(0.07, 0.095), Color(0.1, 0.1, 0.12), Vector3(0.11 * sx, 0.05, 0.31), false)
            g.rotation_degrees = Vector3(90, 0, 0)
        _part(head, _box(Vector3(0.08, 0.015, 0.015)), Color(0.1, 0.1, 0.12), Vector3(0, 0.06, 0.32), false)

    _add_hair(head, str(item.get("hair_style", "short")), hair)

    chars[cname] = {
        "root": root, "body": body, "head": head, "mouth": mouth,
        "arm_l": arms[0], "arm_r": arms[1], "leg_l": legs[0], "leg_r": legs[1],
        "eye_l": eyes[0], "eye_r": eyes[1], "brow_l": brows[0], "brow_r": brows[1],
        "prop": prop, "scale": sc, "base": base,
        "to": _vec(item.get("to_pos"), base), "win": _window(item),
        "pose": str(item.get("pose", "idle")), "rot_y": float(item.get("rot_y", 0.0)),
        "yaw": deg_to_rad(float(item.get("rot_y", 0.0))),
        "blink": float(cname.hash() % 97) / 29.0,
    }


func _pose_char(c: Dictionary, pose: String, speaking: bool, t: float, variant: int, walk_speed: float = 0.0) -> void:
    var body: Node3D = c["body"]
    var head: Node3D = c["head"]
    var mouth: Node3D = c["mouth"]
    var arm_l: Node3D = c["arm_l"]
    var arm_r: Node3D = c["arm_r"]
    var leg_l: Node3D = c["leg_l"]
    var leg_r: Node3D = c["leg_r"]
    var eye_l: Node3D = c["eye_l"]
    var eye_r: Node3D = c["eye_r"]
    var brow_l: Node3D = c["brow_l"]
    var brow_r: Node3D = c["brow_r"]
    var prop: Node3D = c["prop"]

    body.position = Vector3(0, sin(t * 2.0) * 0.012, 0)
    body.rotation = Vector3.ZERO
    head.rotation = Vector3.ZERO
    arm_l.rotation = Vector3(0, 0, -0.08 + sin(t * 1.7) * 0.03)
    arm_r.rotation = Vector3(0, 0, 0.08 - sin(t * 1.7) * 0.03)
    leg_l.rotation = Vector3.ZERO
    leg_r.rotation = Vector3.ZERO
    mouth.scale = Vector3.ONE
    eye_l.scale = Vector3.ONE
    eye_r.scale = Vector3.ONE
    brow_l.position = Vector3(-0.11, 0.16, 0.27)
    brow_r.position = Vector3(0.11, 0.16, 0.27)
    brow_l.rotation = Vector3.ZERO
    brow_r.rotation = Vector3.ZERO
    prop.visible = false

    match pose:
        "talk":
            head.rotation.z = sin(t * 2.2) * 0.06
            match variant % 4:
                0:
                    arm_r.rotation = Vector3(-0.9 + sin(t * 4.0) * 0.35, 0, 0.12)
                1:
                    arm_l.rotation = Vector3(-0.9 + sin(t * 4.5) * 0.35, 0, -0.12)
                2:
                    arm_l.rotation = Vector3(-0.6 + sin(t * 3.5) * 0.25, 0, -0.25)
                    arm_r.rotation = Vector3(-0.6 + sin(t * 3.5 + 1.0) * 0.25, 0, 0.25)
                _:
                    head.rotation.x = sin(t * 5.0) * 0.08
                    body.position.y += absf(sin(t * 5.0)) * 0.02
        "smug":
            head.rotation.z = sin(t * 1.5) * 0.05
            eye_l.scale = Vector3(1, 0.5, 1)
            eye_r.scale = Vector3(1, 0.5, 1)
            brow_r.position.y = 0.2
            brow_l.rotation.z = -0.25
            match variant % 3:
                0:
                    arm_r.rotation = Vector3(-0.7 + sin(t * 3.0) * 0.25, 0, 0.12)
                1:
                    arm_l.rotation = Vector3(-0.7 + sin(t * 3.0) * 0.25, 0, -0.12)
                _:
                    arm_l.rotation = Vector3(-0.3, 0, -0.5)
                    arm_r.rotation = Vector3(-0.3, 0, 0.5)
        "angry":
            brow_l.rotation.z = -0.45
            brow_r.rotation.z = 0.45
            brow_l.position.y = 0.14
            brow_r.position.y = 0.14
            body.rotation.x = 0.1
            arm_l.rotation = Vector3(0, 0, -0.35)
            arm_r.rotation = Vector3(-1.0 + sin(t * 7.0) * 0.2, 0, 0.3)
        "panic":
            body.position = Vector3(sin(t * 32.0) * 0.025, absf(sin(t * 14.0)) * 0.04, 0)
            arm_l.rotation = Vector3(0, 0, -(2.5 + sin(t * 26.0) * 0.25))
            arm_r.rotation = Vector3(0, 0, 2.5 + sin(t * 26.0 + 1.0) * 0.25)
            mouth.scale = Vector3(1.2, 7.0, 1.0)
            eye_l.scale = Vector3(1.35, 1.35, 1.0)
            eye_r.scale = Vector3(1.35, 1.35, 1.0)
            brow_l.rotation.z = 0.35
            brow_r.rotation.z = -0.35
            brow_l.position.y = 0.2
            brow_r.position.y = 0.2
        "eat":
            arm_r.rotation = Vector3(-2.0 + sin(t * 6.0) * 0.12, 0, 0.15)
            mouth.scale.y = 1.0 + absf(sin(t * 8.0)) * 2.5
            prop.visible = true
        "hold":
            arm_r.rotation = Vector3(-1.2, 0, 0.2)
            prop.visible = true
        "walk":
            var s := sin(t * 7.0)
            leg_l.rotation.x = s * 0.6
            leg_r.rotation.x = -s * 0.6
            arm_l.rotation = Vector3(-s * 0.5, 0, -0.08)
            arm_r.rotation = Vector3(s * 0.5, 0, 0.08)
            body.position.y = absf(s) * 0.04
        "run":
            var r := sin(t * 12.0)
            leg_l.rotation.x = r * 0.95
            leg_r.rotation.x = -r * 0.95
            arm_l.rotation = Vector3(-r * 0.9, 0, -0.1)
            arm_r.rotation = Vector3(r * 0.9, 0, 0.1)
            body.rotation.x = 0.25
            body.position.y = absf(r) * 0.09
        "cheer":
            body.position.y = absf(sin(t * 6.0)) * 0.15
            arm_l.rotation = Vector3(0, 0, -(2.7 + sin(t * 10.0) * 0.2))
            arm_r.rotation = Vector3(0, 0, 2.7 + sin(t * 10.0 + 1.0) * 0.2)
            mouth.scale.y = 4.0
        "point":
            body.rotation.x = 0.08
            arm_r.rotation = Vector3(-1.45 + sin(t * 5.0) * 0.05, 0, 0.1)
            brow_l.position.y = 0.19
        "shrug":
            head.rotation.z = 0.12
            arm_l.rotation = Vector3(-0.4, 0, -0.95 + sin(t * 3.0) * 0.06)
            arm_r.rotation = Vector3(-0.4, 0, 0.95 - sin(t * 3.0) * 0.06)
            brow_l.position.y = 0.2
            brow_r.position.y = 0.2
        "laugh":
            head.rotation.x = -0.28
            body.position.y = absf(sin(t * 12.0)) * 0.05
            mouth.scale = Vector3(1.4, 6.0, 1.0)
            eye_l.scale = Vector3(1, 0.3, 1)
            eye_r.scale = Vector3(1, 0.3, 1)
            arm_l.rotation = Vector3(-0.8, 0, -0.25)
            arm_r.rotation = Vector3(-0.8, 0, 0.25)
        "facepalm":
            head.rotation.x = 0.35
            eye_l.scale = Vector3(1, 0.4, 1)
            eye_r.scale = Vector3(1, 0.4, 1)
            arm_r.rotation = Vector3(-2.6, 0, -0.3)
        "wave":
            arm_r.rotation = Vector3(0, 0, 2.4 + sin(t * 9.0) * 0.35)
            mouth.scale.y = 2.0
        "think":
            head.rotation.z = 0.1
            arm_r.rotation = Vector3(-2.3, 0, -0.5)
            brow_r.position.y = 0.2
        "scared":
            body.position = Vector3(sin(t * 28.0) * 0.015, -0.08, 0)
            arm_l.rotation = Vector3(-1.2, 0, 0.5)
            arm_r.rotation = Vector3(-1.2, 0, -0.5)
            eye_l.scale = Vector3(1.3, 1.3, 1.0)
            eye_r.scale = Vector3(1.3, 1.3, 1.0)
            brow_l.rotation.z = 0.3
            brow_r.rotation.z = -0.3
            brow_l.position.y = 0.19
            brow_r.position.y = 0.19
            mouth.scale = Vector3(0.8, 3.0, 1.0)
        _:
            pass

    if speaking and pose != "eat" and pose != "panic" and pose != "laugh" and pose != "scared":
        mouth.scale.y = maxf(mouth.scale.y, 1.0 + absf(sin(t * 11.0)) * 4.5)

    # kaki tetap melangkah bila karakter sedang berpindah (panik sambil lari, dan sebagainya)
    if walk_speed > 0.05 and pose != "walk" and pose != "run":
        var fast := walk_speed > 3.2
        var sw := sin(t * (12.0 if fast else 7.0))
        var amp := 0.95 if fast else 0.6
        leg_l.rotation.x = sw * amp
        leg_r.rotation.x = -sw * amp
        body.position.y += absf(sw) * (0.08 if fast else 0.04)

    # kedip
    var ph := fmod(t + float(c["blink"]), 3.4)
    if ph < 0.12:
        eye_l.scale.y *= 0.1
        eye_r.scale.y *= 0.1


# ---------- per frame ----------

func update_world(time: float, delta: float = 0.033) -> void:
    # baris naskah: yang sedang diucapkan (cur_i) dan yang terakhir sudah mulai (eff_i)
    var cur_i := -1
    var eff_i := 0
    for i in range(speech.size()):
        var s: Dictionary = speech[i]
        if time >= float(s["start"]):
            eff_i = i
            if time < float(s["end"]):
                cur_i = i
    var loc := ""
    var bg := ""
    for i in range(mini(eff_i + 1, speech.size())):
        var s2: Dictionary = speech[i]
        if str(s2.get("loc", "")) != "":
            loc = str(s2["loc"])
        if str(s2.get("bg", "")) != "":
            bg = str(s2["bg"])
    if bg != "" and bg != cur_bg:
        cur_bg = bg
        env.background_color = Color.html(bg)
        RenderingServer.set_default_clear_color(Color.html(bg))

    for key in chars:
        _update_char(chars[key], str(key), time, delta, cur_i, eff_i)

    for p in props:
        var win: Vector2 = p["win"]
        var node: Node3D = p["node"]
        var tag: String = p["loc"]
        var on := time >= win.x and time < win.y and (tag == "" or loc == "" or tag == loc)
        node.visible = on
        if not on:
            continue
        var k := clampf((time - win.x) / maxf(win.y - win.x, 0.001), 0.0, 1.0)
        var base: Vector3 = p["base"]
        node.position = base.lerp(p["to"], k)
        var rot: Vector3 = p["rot"]
        node.rotation_degrees = Vector3(rot.x, rot.y + float(p["spin"]) * time, rot.z)

    for l in lights:
        var win: Vector2 = l["win"]
        var lt: OmniLight3D = l["node"]
        var tag: String = l["loc"]
        var on := time >= win.x and time < win.y and (tag == "" or loc == "" or tag == loc)
        lt.visible = on
        if not on:
            continue
        var k := clampf((time - win.x) / maxf(win.y - win.x, 0.001), 0.0, 1.0)
        var c1: Color = l["color"]
        lt.light_color = c1.lerp(l["to_color"], k)
        var e: float = l["energy"]
        var f: float = l["flash"]
        if f > 0.0:
            e *= 0.15 + 0.85 * (1.0 if sin(time * TAU * f) > 0.0 else 0.0)
        lt.light_energy = e

    _update_overlay(time)
    _update_camera(time, eff_i, loc)


func _update_overlay(time: float) -> void:
    var a := 0.0
    var col := Color.BLACK
    for i in range(speech.size()):
        var s: Dictionary = speech[i]
        var st := float(s["start"])
        var en := float(s["end"])
        var cut := str(s.get("cut", ""))
        if cut == "fade" and time >= st and time < st + 0.5:
            a = maxf(a, 1.0 - (time - st) / 0.5)
            col = Color.BLACK
        elif cut == "flash" and time >= st and time < st + 0.3:
            a = maxf(a, 1.0 - (time - st) / 0.3)
            col = Color.WHITE
        if bool(s.get("fade_out", false)):
            var hold := en
            if i + 1 < speech.size():
                hold = float((speech[i + 1] as Dictionary)["start"])
            if time >= en - 0.5 and time < hold:
                a = maxf(a, clampf((time - (en - 0.5)) / 0.5, 0.0, 1.0))
                col = Color.BLACK
    overlay.color = Color(col.r, col.g, col.b, clampf(a, 0.0, 1.0))


func _nearest_other(key: String, pos: Vector3) -> String:
    var best := ""
    var best_d := 1e9
    for k2 in chars:
        if str(k2) == key:
            continue
        var r: Node3D = chars[k2]["root"]
        var d := r.position.distance_to(pos)
        if d < best_d:
            best_d = d
            best = str(k2)
    return best


func _update_char(c: Dictionary, key: String, time: float, delta: float, cur_i: int, eff_i: int) -> void:
    var win: Vector2 = c["win"]
    var root: Node3D = c["root"]
    var on := time >= win.x and time < win.y
    root.visible = on
    if not on:
        return

    # posisi: "at" = pindah seketika di awal kalimat, "move" = berjalan selama kalimat itu
    var pos: Vector3 = c["base"]
    var walking := false
    var walk_dir := Vector3.ZERO
    var walk_speed := 0.0
    for i in range(mini(eff_i + 1, speech.size())):
        var s: Dictionary = speech[i]
        if typeof(s.get("at")) == TYPE_DICTIONARY and s["at"].has(key):
            pos = _vec(s["at"][key], pos)
        if typeof(s.get("move")) == TYPE_DICTIONARY and s["move"].has(key):
            var tgt := _vec(s["move"][key], pos)
            var st := float(s["start"])
            var en := float(s["end"])
            if i < eff_i or time >= en:
                pos = tgt
            elif time >= st:
                var k := clampf((time - st) / maxf(en - st, 0.001), 0.0, 1.0)
                var d := tgt - pos
                walk_dir = d
                walk_speed = d.length() / maxf(en - st, 0.001)
                walking = d.length() > 0.05
                pos = pos.lerp(tgt, k)
    root.position = pos

    # siapa bicara dan pose
    var line: Dictionary = {}
    var speaker := ""
    if cur_i >= 0:
        line = speech[cur_i]
        speaker = str(line.get("speaker", ""))
    var is_speaking := speaker != "" and speaker == key
    var pose: String = c["pose"]
    if is_speaking:
        var lp := str(line.get("pose", ""))
        if lp != "":
            pose = lp
        elif pose == "idle" or pose == "walk":
            pose = "talk"
    elif typeof(line.get("anim")) == TYPE_DICTIONARY and line["anim"].has(key):
        pose = str(line["anim"][key])
    if walking and (pose == "idle" or pose == "walk" or pose == "talk" or pose == "run" or pose == "smug"):
        pose = "run" if walk_speed > 3.2 else "walk"

    # menghadap: arah jalan, atau lawan bicara
    var yaw: float = c["yaw"]
    var target_yaw := yaw
    if walking:
        target_yaw = atan2(walk_dir.x, walk_dir.z)
    else:
        var look_name := ""
        if typeof(line.get("look")) == TYPE_DICTIONARY and line["look"].has(key):
            look_name = str(line["look"][key])
        if look_name == "camera":
            target_yaw = atan2(camera.position.x - pos.x, camera.position.z - pos.z)
        else:
            var other := ""
            if look_name != "" and chars.has(look_name):
                other = look_name
            elif cur_i >= 0:
                if is_speaking:
                    other = _nearest_other(key, pos)
                elif speaker != "" and chars.has(speaker):
                    other = speaker
            if other != "":
                var op: Vector3 = (chars[other]["root"] as Node3D).position
                var dd := op - pos
                if dd.length() > 0.01:
                    target_yaw = atan2(dd.x, dd.z)
    yaw = lerp_angle(yaw, target_yaw, 1.0 - exp(-8.0 * delta))
    c["yaw"] = yaw
    root.rotation.y = yaw

    var variant := cur_i if cur_i >= 0 else 0
    _pose_char(c, pose, is_speaking, time, variant, walk_speed if walking else 0.0)


# ---------- kamera ----------

func _head_of(cname: String) -> Dictionary:
    var c: Dictionary = chars[cname]
    var r: Node3D = c["root"]
    var sc: float = c["scale"]
    var yaw: float = c["yaw"]
    var b := Basis(Vector3.UP, yaw)
    return {
        "head": r.position + Vector3(0, 1.65 * sc, 0),
        "fwd": b * Vector3(0, 0, 1), "right": b * Vector3(1, 0, 0),
        "sc": sc, "pos": r.position,
    }


func _first_char() -> String:
    for k2 in chars:
        return str(k2)
    return ""


func _cam_item(time: float, loc: String) -> Dictionary:
    var chosen: Dictionary = {}
    for cm in cams:
        var win: Vector2 = cm["win"]
        var tag: String = cm["loc"]
        if time >= win.x and time < win.y and (tag == "" or loc == "" or tag == loc):
            if chosen.is_empty() or tag != "" or str(chosen["loc"]) == "":
                chosen = cm
    return chosen


func _wide_shot(item: Dictionary, time: float) -> Dictionary:
    if item.is_empty():
        return {"pos": Vector3(0, 1.6, 5.0), "look": Vector3(0, 1.2, 0), "fov": 50.0}
    var cwin: Vector2 = item["win"]
    var k := clampf((time - cwin.x) / maxf(cwin.y - cwin.x, 0.001), 0.0, 1.0)
    var p0: Vector3 = item["pos"]
    var l0: Vector3 = item["look"]
    return {
        "pos": p0.lerp(item["to_pos"], k), "look": l0.lerp(item["to_look"], k),
        "fov": lerpf(float(item["fov"]), float(item["to_fov"]), k),
    }


func _shot(preset: String, cname: String, k: float, wide: Dictionary) -> Dictionary:
    if cname == "" or not chars.has(cname):
        return wide
    var h := _head_of(cname)
    var head: Vector3 = h["head"]
    var fwd: Vector3 = h["fwd"]
    var right: Vector3 = h["right"]
    var sc: float = h["sc"]
    # sisi samping yang menghadap ke arah +Z (ke penonton), supaya tidak terhalang lawan bicara
    var rs := right
    if right.z < 0.0:
        rs = -right
    var pos := Vector3.ZERO
    var look := head
    var fov := 40.0
    match preset:
        "close":
            pos = head + fwd * 1.3 * sc + rs * 1.7 * sc + Vector3(0, 0.1, 0)
            fov = 36.0
        "push":
            pos = head + fwd * lerpf(3.0, 0.9, k) * sc + rs * lerpf(2.6, 1.5, k) * sc + Vector3(0, 0.15, 0)
            fov = 40.0
        "pull":
            pos = head + fwd * lerpf(0.9, 3.0, k) * sc + rs * lerpf(1.5, 2.8, k) * sc + Vector3(0, 0.15, 0)
            fov = 42.0
        "low":
            pos = head + fwd * 1.2 * sc + rs * 1.6 * sc + Vector3(0, -1.15 * sc, 0)
            look = head + Vector3(0, 0.1, 0)
            fov = 46.0
        "high":
            pos = head + fwd * 1.2 * sc + rs * 1.6 * sc + Vector3(0, 1.7, 0)
            look = head - Vector3(0, 0.4, 0)
            fov = 45.0
        "over":
            var other := _nearest_other(cname, h["pos"])
            if other == "":
                pos = head + fwd * 1.3 * sc + rs * 1.7 * sc
                fov = 36.0
            else:
                var o := _head_of(other)
                var ofwd: Vector3 = o["fwd"]
                var oright: Vector3 = o["right"]
                var ohead: Vector3 = o["head"]
                pos = ohead - ofwd * 2.1 + oright * 0.7 + Vector3(0, 0.45, 0)
                fov = 44.0
        "orbit":
            var a := atan2(fwd.x, fwd.z) - 0.6 + k * 1.2
            pos = head + Vector3(sin(a) * 3.0, 0.2, cos(a) * 3.0)
            fov = 45.0
        "track":
            pos = head + Vector3(3.2, 0.1, 3.2)
            look = head + fwd * 1.0
            fov = 50.0
        "back":
            pos = head - fwd * 2.4 * sc + right * 0.3 + Vector3(0, 0.3, 0)
            look = head + fwd * 3.0
            fov = 50.0
        "two", "top":
            var sum := Vector3.ZERO
            for k2 in chars:
                sum += (chars[k2]["root"] as Node3D).position
            var ctr := sum / float(maxi(chars.size(), 1))
            var far := 0.0
            for k3 in chars:
                far = maxf(far, (chars[k3]["root"] as Node3D).position.distance_to(ctr))
            if preset == "two":
                pos = ctr + Vector3(0, 1.5, maxf(4.2, far * 2.2 + 3.0))
                look = ctr + Vector3(0, 1.3, 0)
                fov = 50.0
            else:
                pos = ctr + Vector3(0, 10.0, 5.0)
                look = ctr
                fov = 50.0
        _:
            return wide
    pos.y = maxf(pos.y, 0.2)
    return {"pos": pos, "look": look, "fov": fov}


func _update_camera(time: float, eff_i: int, loc: String) -> void:
    var item := _cam_item(time, loc)
    var wide := _wide_shot(item, time)
    var res := wide
    var shaking := false
    if speech.size() > 0:
        var s: Dictionary = speech[eff_i]
        var st := float(s["start"])
        var en := float(s["end"])
        var k := clampf((time - st) / maxf(en - st, 0.001), 0.0, 1.0)
        var speaker := str(s.get("speaker", ""))
        var spec := str(s.get("shot", ""))
        if spec == "":
            if speaker == "" or not bool(item.get("auto", false)):
                spec = "wide"
            else:
                var cyc := ["close", "over", "push", "two"]
                spec = str(cyc[eff_i % cyc.size()])
        var parts := spec.split(":")
        var preset := parts[0]
        var cname := speaker
        if parts.size() > 1:
            cname = parts[1]
        if cname == "" or not chars.has(cname):
            cname = _first_char()
        res = _shot(preset, cname, k, wide)
        shaking = str(s.get("fx", "")) == "shake" and time < en
    var cpos: Vector3 = res["pos"]
    var clook: Vector3 = res["look"]
    cpos += Vector3(sin(time * 0.7) * 0.03, sin(time * 0.9) * 0.02, 0)
    if shaking:
        cpos += Vector3(sin(time * 47.0) * 0.05, sin(time * 53.0) * 0.05, 0)
        clook += Vector3(sin(time * 41.0) * 0.05, 0, 0)
    camera.fov = float(res["fov"])
    camera.look_at_from_position(cpos, clook, Vector3.UP)
