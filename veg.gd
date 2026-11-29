class_name Veg
extends RefCounted
# Procedural, texture-light vegetation + ground surfaces (no external assets).
# Noise textures come from FastNoiseLite (native, fast); leaf / blade textures are
# painted once at load into tiny RGBA images. Meshes + materials are cached.

static var _tex := {}
static var _mesh := {}
static var _mat := {}

# ------------------------------------------------------------ noise textures
static func _noise_img(seed_v: int, freq: float, octaves: int, size: int) -> Image:
	var n := FastNoiseLite.new()
	n.seed = seed_v
	n.noise_type = FastNoiseLite.TYPE_SIMPLEX_SMOOTH
	n.fractal_type = FastNoiseLite.FRACTAL_FBM
	n.fractal_octaves = octaves
	n.frequency = freq
	return n.get_seamless_image(size, size)

static func noise_tex(key: String, seed_v: int, freq: float, octaves: int, size: int) -> ImageTexture:
	if _tex.has(key):
		return _tex[key]
	var img := _noise_img(seed_v, freq, octaves, size)
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_tex[key] = t
	return t

static func normal_tex(key: String, seed_v: int, freq: float, octaves: int, size: int, strength: float) -> ImageTexture:
	if _tex.has(key):
		return _tex[key]
	var img := _noise_img(seed_v, freq, octaves, size)
	img.bump_map_to_normal_map(strength)
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_tex[key] = t
	return t

# ------------------------------------------------------------ ground surfaces
# kind: grass | lawn | asphalt | paving | path
static func surface_mat(kind: String) -> ShaderMaterial:
	var key := "surf_" + kind
	if _mat.has(key):
		return _mat[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://surface.gdshader") as Shader
	m.set_shader_parameter("detail_tex", noise_tex("detail", 3, 0.012, 5, 512))
	m.set_shader_parameter("macro_tex", noise_tex("macro", 8, 0.006, 4, 512))
	m.set_shader_parameter("normal_tex", normal_tex("nrm", 5, 0.02, 4, 512, 6.0))
	match kind:
		"grass":
			m.set_shader_parameter("col_a", Color(0.17, 0.29, 0.08))
			m.set_shader_parameter("col_b", Color(0.30, 0.41, 0.13))
			m.set_shader_parameter("col_c", Color(0.50, 0.45, 0.25))
			m.set_shader_parameter("dry_amount", 0.5)
			m.set_shader_parameter("detail_scale", 0.4)
			m.set_shader_parameter("rough", 0.96)
		"lawn":
			m.set_shader_parameter("col_a", Color(0.14, 0.30, 0.07))
			m.set_shader_parameter("col_b", Color(0.26, 0.43, 0.12))
			m.set_shader_parameter("col_c", Color(0.42, 0.45, 0.2))
			m.set_shader_parameter("dry_amount", 0.2)
			m.set_shader_parameter("detail_scale", 0.5)
			m.set_shader_parameter("rough", 0.96)
		"asphalt":
			m.set_shader_parameter("col_a", Color(0.13, 0.13, 0.14))
			m.set_shader_parameter("col_b", Color(0.22, 0.22, 0.23))
			m.set_shader_parameter("col_c", Color(0.30, 0.30, 0.30))
			m.set_shader_parameter("dry_amount", 0.18)
			m.set_shader_parameter("detail_scale", 1.1)
			m.set_shader_parameter("macro_scale", 0.03)
			m.set_shader_parameter("fine_amount", 0.9)
			m.set_shader_parameter("normal_strength", 0.5)
			m.set_shader_parameter("rough", 0.86)
		"paving":
			m.set_shader_parameter("col_a", Color(0.50, 0.49, 0.47))
			m.set_shader_parameter("col_b", Color(0.62, 0.60, 0.57))
			m.set_shader_parameter("col_c", Color(0.45, 0.44, 0.40))
			m.set_shader_parameter("dry_amount", 0.3)
			m.set_shader_parameter("detail_scale", 0.9)
			m.set_shader_parameter("fine_amount", 0.5)
			m.set_shader_parameter("normal_strength", 0.35)
			m.set_shader_parameter("tile_size", 0.6)
			m.set_shader_parameter("grout", 0.02)
			m.set_shader_parameter("grout_col", Color(0.28, 0.28, 0.27))
			m.set_shader_parameter("rough", 0.9)
		_:
			m.set_shader_parameter("col_a", Color(0.50, 0.44, 0.34))
			m.set_shader_parameter("col_b", Color(0.62, 0.55, 0.43))
			m.set_shader_parameter("col_c", Color(0.40, 0.35, 0.27))
			m.set_shader_parameter("dry_amount", 0.4)
			m.set_shader_parameter("detail_scale", 1.4)
			m.set_shader_parameter("fine_amount", 1.0)
			m.set_shader_parameter("normal_strength", 1.0)
			m.set_shader_parameter("rough", 0.97)
	_mat[key] = m
	return m

# ------------------------------------------------------------ painted textures
static func leaf_tex(key: String, base: Color, count: int, lmin: float, lmax: float, wmin: float, wmax: float) -> ImageTexture:
	if _tex.has(key):
		return _tex[key]
	var s := 128
	var img := Image.create(s, s, false, Image.FORMAT_RGBA8)
	img.fill(Color(base.r * 0.6, base.g * 0.6, base.b * 0.6, 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var half := float(s) * 0.5
	for i in count:
		var ang := rng.randf() * TAU
		var rr := sqrt(rng.randf()) * half * 0.82
		var cx := half + cos(ang) * rr
		var cy := half + sin(ang) * rr
		var la := rng.randf() * TAU
		var ca := cos(la)
		var sa := sin(la)
		var L := rng.randf_range(lmin, lmax)
		var W := rng.randf_range(wmin, wmax)
		var depth := float(i) / float(count)
		var shade := lerpf(0.55, 1.15, depth) * rng.randf_range(0.85, 1.12)
		var tone := rng.randf()
		var col := Color(base.r * shade * lerpf(0.9, 1.25, tone), base.g * shade * lerpf(0.9, 1.1, tone), base.b * shade, 1.0)
		var r := int(ceilf(L)) + 1
		for yy in range(-r, r + 1):
			for xx in range(-r, r + 1):
				var u := float(xx) * ca + float(yy) * sa
				var v := -float(xx) * sa + float(yy) * ca
				var e := (u * u) / (L * L) + (v * v) / (W * W)
				if e < 1.0:
					var px := int(cx) + xx
					var py := int(cy) + yy
					if px >= 0 and px < s and py >= 0 and py < s:
						var rib := 1.0 + 0.18 * (1.0 - clampf(absf(v) / 1.2, 0.0, 1.0))
						img.set_pixel(px, py, Color(col.r * rib, col.g * rib, col.b * rib, 1.0))
	img.generate_mipmaps()
	var t := ImageTexture.create_from_image(img)
	_tex[key] = t
	return t

static func blade_tex() -> ImageTexture:
	if _tex.has("blade"):
		return _tex["blade"]
	var w := 64
	var h := 128
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	img.fill(Color(0.15, 0.3, 0.06, 0.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = 77
	for b in 16:
		var bx := rng.randf_range(6.0, float(w) - 6.0)
		var hg := rng.randf_range(60.0, 124.0)
		var tip := rng.randf_range(-16.0, 16.0)
		var wb := rng.randf_range(2.2, 4.2)
		var bright := rng.randf_range(0.8, 1.2)
		var dry := rng.randf() < 0.15
		for r in range(0, int(hg)):
			var t := float(r) / hg
			var cx := bx + tip * t * t
			var hw := wb * pow(1.0 - t, 0.8)
			var x0 := int(floorf(cx - hw))
			var x1 := int(ceilf(cx + hw))
			var py := h - 1 - r
			var c0 := Color(0.08, 0.17, 0.03)
			var c1 := Color(0.42, 0.55, 0.14)
			if dry:
				c1 = Color(0.62, 0.55, 0.26)
			var c := c0.lerp(c1, t)
			c = Color(c.r * bright, c.g * bright, c.b * bright, 1.0)
			for px in range(x0, x1 + 1):
				if px >= 0 and px < w and py >= 0 and py < h:
					img.set_pixel(px, py, c)
	img.generate_mipmaps()
	var tx := ImageTexture.create_from_image(img)
	_tex["blade"] = tx
	return tx

# ------------------------------------------------------------ materials
static func foliage_mat(kind: String) -> ShaderMaterial:
	var key := "fol_" + kind
	if _mat.has(key):
		return _mat[key]
	var m := ShaderMaterial.new()
	m.shader = load("res://foliage.gdshader") as Shader
	match kind:
		"plane":
			m.set_shader_parameter("albedo_tex", leaf_tex("leaf_plane", Color(0.22, 0.38, 0.10), 70, 8.0, 13.0, 4.0, 7.0))
			m.set_shader_parameter("wind", 0.45)
			m.set_shader_parameter("sway_height", 10.0)
		"cypress":
			m.set_shader_parameter("albedo_tex", leaf_tex("leaf_cypress", Color(0.07, 0.19, 0.10), 140, 4.0, 8.0, 1.8, 3.2))
			m.set_shader_parameter("wind", 0.15)
			m.set_shader_parameter("sway_height", 10.0)
		"bush":
			m.set_shader_parameter("albedo_tex", leaf_tex("leaf_bush", Color(0.18, 0.34, 0.09), 80, 6.0, 11.0, 3.0, 5.5))
			m.set_shader_parameter("wind", 0.25)
			m.set_shader_parameter("sway_height", 1.2)
		_:
			m.set_shader_parameter("albedo_tex", blade_tex())
			m.set_shader_parameter("is_grass", 1.0)
			m.set_shader_parameter("wind", 0.9)
			m.set_shader_parameter("cutoff", 0.5)
	_mat[key] = m
	return m

static func bark_mat(kind: String) -> StandardMaterial3D:
	var key := "bark_" + kind
	if _mat.has(key):
		return _mat[key]
	var m := StandardMaterial3D.new()
	m.albedo_texture = noise_tex("bark", 13, 0.05, 4, 128)
	m.uv1_scale = Vector3(3.0, 1.0, 1.0)
	m.roughness = 0.96
	if kind == "plane":
		m.albedo_color = Color(0.62, 0.56, 0.47)
	else:
		m.albedo_color = Color(0.36, 0.27, 0.19)
	_mat[key] = m
	return m

# ------------------------------------------------------------ geometry helpers
# Lathe a tube along a polyline. Returns the next free vertex index.
static func _tube(st: SurfaceTool, pts: Array[Vector3], radii: Array[float], sides: int, base: int, v0: float) -> int:
	var idx := base
	var rings := pts.size()
	var v := v0
	for j in rings:
		var p := pts[j]
		var t: Vector3
		if j == 0:
			t = pts[1] - pts[0]
		elif j == rings - 1:
			t = pts[j] - pts[j - 1]
		else:
			t = pts[j + 1] - pts[j - 1]
		t = t.normalized()
		var ref := Vector3.UP
		if absf(t.y) > 0.95:
			ref = Vector3.RIGHT
		var right := t.cross(ref).normalized()
		var up2 := right.cross(t).normalized()
		if j > 0:
			v += pts[j].distance_to(pts[j - 1]) * 0.35
		for k in range(sides + 1):
			var a := float(k) / float(sides) * TAU
			var dir := right * cos(a) + up2 * sin(a)
			st.set_normal(dir)
			st.set_uv(Vector2(float(k) / float(sides), v))
			st.add_vertex(p + dir * radii[j])
	var ring_len := sides + 1
	for j in range(rings - 1):
		for k in range(sides):
			var a0 := base + j * ring_len + k
			var b0 := a0 + 1
			var c0 := a0 + ring_len
			var d0 := c0 + 1
			st.add_index(a0)
			st.add_index(b0)
			st.add_index(c0)
			st.add_index(b0)
			st.add_index(d0)
			st.add_index(c0)
	idx = base + rings * ring_len
	return idx

# One double-sided leaf card. Returns the next free vertex index.
static func _card(st: SurfaceTool, c: Vector3, u: Vector3, v: Vector3, hw: float, hh: float, n: Vector3, base: int) -> int:
	var du := u * hw
	var dv := v * hh
	st.set_normal(n)
	st.set_uv(Vector2(0, 1))
	st.add_vertex(c - du - dv)
	st.set_normal(n)
	st.set_uv(Vector2(1, 1))
	st.add_vertex(c + du - dv)
	st.set_normal(n)
	st.set_uv(Vector2(1, 0))
	st.add_vertex(c + du + dv)
	st.set_normal(n)
	st.set_uv(Vector2(0, 0))
	st.add_vertex(c - du + dv)
	st.add_index(base)
	st.add_index(base + 1)
	st.add_index(base + 2)
	st.add_index(base)
	st.add_index(base + 2)
	st.add_index(base + 3)
	return base + 4

# Card lying tangent to a surface with normal n (random spin) or randomly oriented.
static func _basis_for(rng: RandomNumberGenerator, n: Vector3, tangent: bool) -> Array[Vector3]:
	var u: Vector3
	var v: Vector3
	if tangent:
		var r := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1)).normalized()
		u = n.cross(r)
		if u.length() < 0.05:
			u = n.cross(Vector3.RIGHT)
		u = u.normalized()
		v = u.cross(n).normalized()
	else:
		u = Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.4, 0.4), rng.randf_range(-1, 1)).normalized()
		var r2 := Vector3(rng.randf_range(-1, 1), rng.randf_range(-1, 1), rng.randf_range(-1, 1))
		v = (r2 - u * r2.dot(u)).normalized()
	var a := rng.randf() * TAU
	var u2 := u * cos(a) + v * sin(a)
	var v2 := -u * sin(a) + v * cos(a)
	return [u2, v2]

static func _finish(bark: SurfaceTool, leaf: SurfaceTool, has_bark: bool, bark_kind: String, fol_kind: String) -> ArrayMesh:
	var mesh := ArrayMesh.new()
	if has_bark:
		bark.commit(mesh)
		mesh.surface_set_material(0, bark_mat(bark_kind))
	leaf.commit(mesh)
	mesh.surface_set_material(mesh.get_surface_count() - 1, foliage_mat(fol_kind))
	return mesh

# ------------------------------------------------------------ trees
# kind: plane (چنار) | cypress (سرو) | bush | tuft. q = graphics quality 0..2
static func tree_mesh(kind: String, q: int) -> ArrayMesh:
	var key := "mesh_%s_%d" % [kind, q]
	if _mesh.has(key):
		return _mesh[key]
	var m: ArrayMesh
	match kind:
		"plane":
			m = _build_plane(q)
		"cypress":
			m = _build_cypress(q)
		"bush":
			m = _build_bush(q)
		_:
			m = _build_tuft()
	_mesh[key] = m
	return m

static func _build_plane(q: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var bark := SurfaceTool.new()
	bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaf := SurfaceTool.new()
	leaf.begin(Mesh.PRIMITIVE_TRIANGLES)
	var bi := 0
	var li := 0
	var th := 4.4
	var segs := 6
	var pts: Array[Vector3] = []
	var rad: Array[float] = []
	for k in range(segs + 1):
		var t := float(k) / float(segs)
		pts.append(Vector3(sin(t * 2.4 + 0.5) * 0.2 * t, t * th, cos(t * 2.0) * 0.14 * t))
		rad.append(lerpf(0.5, 0.3, t) * (1.0 + 0.4 * pow(1.0 - t, 6.0)))
	bi = _tube(bark, pts, rad, 8, bi, 0.0)
	var top := pts[segs]
	var crown_c := top + Vector3(0, 3.7, 0)
	var rx := 5.4
	var ry := 4.6
	var ends: Array[Vector3] = []
	var nb := 5
	for b in nb:
		var ang := float(b) / float(nb) * TAU + rng.randf_range(-0.4, 0.4)
		var out := Vector3(cos(ang), 0, sin(ang))
		var blen := rng.randf_range(2.6, 3.8)
		var rise := rng.randf_range(2.2, 3.6)
		var bp: Array[Vector3] = []
		var br: Array[float] = []
		for k in range(4):
			var t := float(k) / 3.0
			bp.append(top - Vector3(0, 0.2, 0) + out * (blen * t) + Vector3(0, rise * (1.0 - (1.0 - t) * (1.0 - t)), 0))
			br.append(lerpf(0.2, 0.045, t))
		bi = _tube(bark, bp, br, 5, bi, 0.0)
		ends.append(bp[3])
	var cards: int = [26, 38, 52][clampi(q, 0, 2)]
	for i in cards:
		var p: Vector3
		if i < ends.size() * 2:
			p = ends[i % ends.size()] + Vector3(rng.randf_range(-1.6, 1.6), rng.randf_range(-0.6, 1.4), rng.randf_range(-1.6, 1.6))
		else:
			var d := Vector3(rng.randf_range(-1, 1), rng.randf_range(-0.2, 1), rng.randf_range(-1, 1)).normalized()
			var k := pow(rng.randf(), 0.35)
			p = crown_c + Vector3(d.x * rx, d.y * ry, d.z * rx) * k
		p.y = maxf(p.y, top.y + 0.9)
		var n := Vector3((p.x - crown_c.x) / rx, (p.y - crown_c.y) / ry, (p.z - crown_c.z) / rx)
		n = (n.normalized() + Vector3(0, 0.25, 0)).normalized()
		var bs := _basis_for(rng, n, rng.randf() < 0.5)
		var sz := rng.randf_range(1.5, 2.1)
		li = _card(leaf, p, bs[0], bs[1], sz, sz, n, li)
	return _finish(bark, leaf, true, "plane", "plane")

static func _build_cypress(q: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 777
	var bark := SurfaceTool.new()
	bark.begin(Mesh.PRIMITIVE_TRIANGLES)
	var leaf := SurfaceTool.new()
	leaf.begin(Mesh.PRIMITIVE_TRIANGLES)
	var pts: Array[Vector3] = [Vector3(0, 0, 0), Vector3(0, 0.7, 0), Vector3(0, 1.6, 0)]
	var rad: Array[float] = [0.2, 0.14, 0.1]
	_tube(bark, pts, rad, 6, 0, 0.0)
	var li := 0
	var cards: int = [24, 34, 46][clampi(q, 0, 2)]
	var height := 9.0
	for i in cards:
		var t := float(i) / float(cards - 1)
		var hy := 0.9 + t * (height - 1.0)
		var prof := 1.25 * pow(sin(PI * clampf(hy / (height + 0.4), 0.03, 0.97)), 0.7) + 0.1
		var ang := rng.randf() * TAU
		var rr := prof * sqrt(rng.randf()) * 0.75
		var p := Vector3(cos(ang) * rr, hy, sin(ang) * rr)
		var n := Vector3(p.x, 0, p.z)
		if n.length() < 0.05:
			n = Vector3(cos(ang), 0, sin(ang))
		n = (n.normalized() + Vector3(0, 0.3 * (1.0 - t), 0)).normalized()
		var u := n.cross(Vector3.UP).normalized()
		var v := Vector3(0, 1, 0)
		if rng.randf() < 0.4:
			var a := rng.randf() * PI
			u = u * cos(a) + n * sin(a)
		var hw := rng.randf_range(0.8, 1.05)
		var hh := rng.randf_range(1.2, 1.6)
		li = _card(leaf, p, u, v, hw, hh, n, li)
	return _finish(bark, leaf, true, "cypress", "cypress")

static func _build_bush(q: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 99
	var bark := SurfaceTool.new()
	var leaf := SurfaceTool.new()
	leaf.begin(Mesh.PRIMITIVE_TRIANGLES)
	var li := 0
	var cards: int = [9, 13, 18][clampi(q, 0, 2)]
	for i in cards:
		var d := Vector3(rng.randf_range(-1, 1), rng.randf_range(0.0, 1), rng.randf_range(-1, 1)).normalized()
		var p := Vector3(d.x * 0.85, d.y * 0.75 + 0.1, d.z * 0.85) * pow(rng.randf(), 0.5)
		var n := (d + Vector3(0, 0.2, 0)).normalized()
		var bs := _basis_for(rng, n, rng.randf() < 0.6)
		var sz := rng.randf_range(0.5, 0.75)
		li = _card(leaf, p, bs[0], bs[1], sz, sz, n, li)
	return _finish(bark, leaf, false, "plane", "bush")

static func _build_tuft() -> ArrayMesh:
	var leaf := SurfaceTool.new()
	leaf.begin(Mesh.PRIMITIVE_TRIANGLES)
	var li := 0
	for k in 3:
		var a := float(k) * PI / 3.0
		var u := Vector3(cos(a), 0, sin(a))
		li = _card(leaf, Vector3(0, 0.26, 0), u, Vector3.UP, 0.36, 0.26, Vector3.UP, li)
	var mesh := ArrayMesh.new()
	leaf.commit(mesh)
	mesh.surface_set_material(0, foliage_mat("grass"))
	return mesh

# ------------------------------------------------------------ instancing
static func add_instances(host: Node3D, mesh: Mesh, xf: Array[Transform3D], customs: Array, range_end: float, shadows: bool = true) -> void:
	if xf.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_custom_data = true
	mm.mesh = mesh
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
		mm.set_instance_custom_data(i, customs[i])
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.visibility_range_end = range_end
	if not shadows:
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(inst)
