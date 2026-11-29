class_name CityBuilder
extends RefCounted
# Big realistic city: 11x11 road grid, textured asphalt + paved sidewalks, ~400 buildings
# (single draw call, procedural facades), parks with real grass tufts / plane trees /
# cypresses / bushes / benches, tree-lined streets, street lamps, and a wooded countryside belt.

const N := 5
const STEP := 80.0
const EXTENT := 440.0

const STONE: Array[Color] = [Color(0.82, 0.74, 0.60), Color(0.86, 0.82, 0.74), Color(0.84, 0.83, 0.80), Color(0.76, 0.66, 0.50)]
const BRICK: Array[Color] = [Color(0.58, 0.30, 0.20), Color(0.66, 0.42, 0.30), Color(0.50, 0.28, 0.22)]
const GLASS: Array[Color] = [Color(0.55, 0.68, 0.78), Color(0.50, 0.60, 0.65), Color(0.60, 0.62, 0.66)]
const CONCRETE: Array[Color] = [Color(0.62, 0.62, 0.60), Color(0.70, 0.68, 0.64), Color(0.55, 0.57, 0.58)]

static func _mat(c: Color, metal: float = 0.0, rough: float = 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	return m

static func _box(parent: Node, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

static func _mm(host: Node, mesh: Mesh, xf: Array[Transform3D], mat: Material, cols: Array = [], customs: Array = [], shadows: bool = true) -> void:
	if xf.is_empty():
		return
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	mm.use_colors = cols.size() > 0
	mm.use_custom_data = customs.size() > 0
	mm.mesh = mesh
	mm.instance_count = xf.size()
	for i in xf.size():
		mm.set_instance_transform(i, xf[i])
		if mm.use_colors:
			mm.set_instance_color(i, cols[i])
		if mm.use_custom_data:
			mm.set_instance_custom_data(i, customs[i])
	var inst := MultiMeshInstance3D.new()
	inst.multimesh = mm
	inst.material_override = mat
	if not shadows:
		inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	host.add_child(inst)

static func _add_tree(body: StaticBody3D, shape: CylinderShape3D, rng: RandomNumberGenerator, p: Vector3, xf: Array[Transform3D], cd: Array, smin: float, smax: float, collide: bool) -> void:
	var s := rng.randf_range(smin, smax)
	var hv := rng.randf_range(0.9, 1.15)
	xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(s, s * hv, s)), p))
	cd.append(Color(rng.randf_range(0.85, 1.1), rng.randf_range(0.9, 1.1), rng.randf_range(0.8, 1.05), rng.randf()))
	if collide:
		var cs := CollisionShape3D.new()
		cs.shape = shape
		cs.position = p + Vector3(0, 1.5, 0)
		body.add_child(cs)

static func _add_tuft(rng: RandomNumberGenerator, p: Vector3, xf: Array[Transform3D], cd: Array) -> void:
	var s := rng.randf_range(0.7, 1.6)
	xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * TAU) * Basis.from_scale(Vector3(s, s * rng.randf_range(0.8, 1.3), s)), p))
	var b := rng.randf_range(0.8, 1.2)
	cd.append(Color(b, b * rng.randf_range(0.95, 1.1), b * rng.randf_range(0.8, 1.0), rng.randf()))

static func _pick_type(rng: RandomNumberGenerator, h: float) -> int:
	if h > 42.0 and rng.randf() < 0.55:
		return 2
	var r := rng.randf()
	if r < 0.38:
		return 1
	if r < 0.70:
		return 0
	return 3

static func _facade_color(rng: RandomNumberGenerator, tp: int) -> Color:
	var arr: Array[Color] = STONE
	match tp:
		1:
			arr = BRICK
		2:
			arr = GLASS
		3:
			arr = CONCRETE
	var c := arr[rng.randi_range(0, arr.size() - 1)]
	var k := rng.randf_range(0.9, 1.08)
	return Color(c.r * k, c.g * k, c.b * k)

static func build(host: Node3D, night: float, quality: int) -> void:
	var q := clampi(quality, 0, 2)
	var tree_range: float = [110.0, 150.0, 190.0][q]
	var tuft_range: float = [30.0, 50.0, 75.0][q]
	var tuft_density: float = [0.05, 0.15, 0.30][q]
	var street_skip: float = [0.8, 0.55, 0.35][q]
	var body := StaticBody3D.new()
	host.add_child(body)
	var cyl := CylinderShape3D.new()
	cyl.radius = 0.5
	cyl.height = 3.0
	# ---- ground (wide textured meadow)
	var gm := MeshInstance3D.new()
	var plane := PlaneMesh.new()
	plane.size = Vector2(2000, 2000)
	gm.mesh = plane
	gm.material_override = Veg.surface_mat("grass")
	host.add_child(gm)
	var gcs := CollisionShape3D.new()
	var gbox := BoxShape3D.new()
	gbox.size = Vector3(2000, 1, 2000)
	gcs.shape = gbox
	gcs.position.y = -0.45
	body.add_child(gcs)
	# ---- roads
	var asphalt := Veg.surface_mat("asphalt")
	var line_mat := _mat(Color(0.92, 0.92, 0.88), 0.0, 0.75)
	var dash_mesh := BoxMesh.new()
	dash_mesh.size = Vector3(0.25, 0.01, 3.0)
	var zebra_mesh := BoxMesh.new()
	zebra_mesh.size = Vector3(0.7, 0.01, 3.0)
	var dashes: Array[Transform3D] = []
	var zebra: Array[Transform3D] = []
	for k in range(-N, N + 1):
		var p := float(k) * STEP
		_box(host, Vector3(14, 0.05, EXTENT * 2.0), Vector3(p, 0.025, 0), asphalt)
		_box(host, Vector3(EXTENT * 2.0, 0.05, 14), Vector3(0, 0.026, p), asphalt)
		var t := -EXTENT
		while t < EXTENT:
			var near := false
			for qq in range(-N, N + 1):
				if absf(t - qq * STEP) < 10.0:
					near = true
			if not near:
				dashes.append(Transform3D(Basis(), Vector3(p, 0.06, t)))
				dashes.append(Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(t, 0.06, p)))
			t += 7.0
	for a in range(-N, N + 1):
		for b in range(-N, N + 1):
			var cx := a * STEP
			var cz := b * STEP
			for s: float in [-1.0, 1.0]:
				for m in range(-4, 5):
					zebra.append(Transform3D(Basis(), Vector3(cx + m * 1.5, 0.062, cz + s * 10.5)))
					zebra.append(Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(cx + s * 10.5, 0.062, cz + m * 1.5)))
	_mm(host, dash_mesh, dashes, line_mat, [], [], false)
	_mm(host, zebra_mesh, zebra, line_mat, [], [], false)
	# ---- shared materials / meshes
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var bmat := ShaderMaterial.new()
	bmat.shader = load("res://building.gdshader") as Shader
	bmat.set_shader_parameter("night", night)
	bmat.set_shader_parameter("grain_tex", Veg.noise_tex("grain", 21, 0.03, 4, 256))
	var unit := BoxMesh.new()
	unit.size = Vector3.ONE
	var paving := Veg.surface_mat("paving")
	var lawn_mat := Veg.surface_mat("lawn")
	var path_mat := Veg.surface_mat("path")
	var plane_mesh := Veg.tree_mesh("plane", q)
	var cyp_mesh := Veg.tree_mesh("cypress", q)
	var bush_mesh := Veg.tree_mesh("bush", q)
	var tuft_mesh := Veg.tree_mesh("tuft", q)
	var b_xf: Array[Transform3D] = []
	var b_cd: Array = []
	var side_xf: Array[Transform3D] = []
	var lawn_xf: Array[Transform3D] = []
	var path_xf: Array[Transform3D] = []
	var bench_seat: Array[Transform3D] = []
	var bench_back: Array[Transform3D] = []
	var bench_base: Array[Transform3D] = []
	var tank_xf: Array[Transform3D] = []
	var rbox_xf: Array[Transform3D] = []
	var pole_xf: Array[Transform3D] = []
	var arm_xf: Array[Transform3D] = []
	var head_xf: Array[Transform3D] = []
	var halo_xf: Array[Transform3D] = []
	for i in range(-N, N):
		for j in range(-N, N):
			var c := Vector3(i * STEP + STEP / 2.0, 0, j * STEP + STEP / 2.0)
			var park := rng.randf() < 0.2
			var slab := Transform3D(Basis.from_scale(Vector3(66, 0.16 if not park else 0.1, 66)), c + Vector3(0, 0.08 if not park else 0.05, 0))
			var scs := CollisionShape3D.new()
			var sbs := BoxShape3D.new()
			sbs.size = Vector3(66, 0.16 if not park else 0.1, 66)
			scs.shape = sbs
			scs.position = slab.origin
			body.add_child(scs)
			var plane_xf: Array[Transform3D] = []
			var plane_cd: Array = []
			var cyp_xf: Array[Transform3D] = []
			var cyp_cd: Array = []
			var bush_xf: Array[Transform3D] = []
			var bush_cd: Array = []
			var tuft_xf: Array[Transform3D] = []
			var tuft_cd: Array = []
			if park:
				lawn_xf.append(slab)
				path_xf.append(Transform3D(Basis.from_scale(Vector3(62, 0.04, 3.2)), c + Vector3(0, 0.11, 0)))
				path_xf.append(Transform3D(Basis.from_scale(Vector3(3.2, 0.04, 62)), c + Vector3(0, 0.115, 0)))
				for gx in [-20.0, 0.0, 20.0]:
					for gz in [-20.0, 0.0, 20.0]:
						if gx == 0.0 or gz == 0.0:
							continue
						var tp: Vector3 = c + Vector3(gx + rng.randf_range(-4, 4), 0.1, gz + rng.randf_range(-4, 4))
						if rng.randf() < 0.3:
							_add_tree(body, cyl, rng, tp, cyp_xf, cyp_cd, 0.9, 1.2, true)
						else:
							_add_tree(body, cyl, rng, tp, plane_xf, plane_cd, 0.85, 1.25, true)
				# a few big trees on the lawn near the path crossing + shrubs
				for k in 4:
					var ang := float(k) / 4.0 * TAU + 0.6
					var bp: Vector3 = c + Vector3(cos(ang) * 9.0, 0.1, sin(ang) * 9.0)
					_add_tree(body, cyl, rng, bp, cyp_xf, cyp_cd, 0.8, 1.1, true)
				for k in 16:
					var bp2: Vector3 = c + Vector3(rng.randf_range(-29, 29), 0.1, rng.randf_range(-29, 29))
					if absf(bp2.x - c.x) < 2.8 or absf(bp2.z - c.z) < 2.8:
						continue
					_add_tree(body, cyl, rng, bp2, bush_xf, bush_cd, 0.8, 1.5, false)
				# benches facing the path
				for sx: float in [-1.0, 1.0]:
					for sz: float in [-1.0, 1.0]:
						var bpos := c + Vector3(sx * 2.8, 0.1, sz * 12.0)
						var yaw := PI / 2.0 * sx
						var bb := Basis(Vector3.UP, yaw)
						bench_seat.append(Transform3D(bb, bpos + Vector3(0, 0.5, 0)))
						bench_back.append(Transform3D(bb, bpos + bb * Vector3(0, 0.78, 0.22)))
						bench_base.append(Transform3D(bb, bpos + Vector3(0, 0.22, 0)))
				# real grass: thousands of wind-swaying tufts
				var ntuft := int(64.0 * 64.0 * tuft_density)
				for k in ntuft:
					var tx := rng.randf_range(-31.0, 31.0)
					var tz := rng.randf_range(-31.0, 31.0)
					if absf(tx) < 1.8 or absf(tz) < 1.8:
						continue
					_add_tuft(rng, c + Vector3(tx, 0.1, tz), tuft_xf, tuft_cd)
			else:
				side_xf.append(slab)
				for ox: float in [-16.0, 16.0]:
					for oz: float in [-16.0, 16.0]:
						if rng.randf() < 0.15:
							continue
						var pos: Vector3 = c + Vector3(ox, 0.16, oz)
						var bonus := maxf(0.0, 50.0 - c.length() / 8.0)
						var h := rng.randf_range(10.0, 40.0) + bonus * rng.randf()
						var w := rng.randf_range(20.0, 28.0)
						var d := rng.randf_range(20.0, 28.0)
						var tp := _pick_type(rng, h)
						var bc := _facade_color(rng, tp)
						var cdata := Color(bc.r, bc.g, bc.b, float(tp) + rng.randf() * 0.98)
						var base_h := h
						var top_y := h
						var tier := h > 30.0 and rng.randf() < 0.6
						if tier:
							base_h = h * 0.68
							var tier_h := h - base_h
							b_xf.append(Transform3D(Basis.from_scale(Vector3(w * 0.7, tier_h, d * 0.7)), pos + Vector3(0, base_h + tier_h / 2.0, 0)))
							b_cd.append(cdata)
						b_xf.append(Transform3D(Basis.from_scale(Vector3(w, base_h, d)), pos + Vector3(0, base_h / 2.0, 0)))
						b_cd.append(cdata)
						var cs := CollisionShape3D.new()
						var bs := BoxShape3D.new()
						bs.size = Vector3(w, base_h, d)
						cs.shape = bs
						cs.position = pos + Vector3(0, base_h / 2.0, 0)
						body.add_child(cs)
						# rooftop clutter
						var rx := w * 0.5 - 3.0
						var rz := d * 0.5 - 3.0
						if tier:
							rx = w * 0.35 - 2.0
							rz = d * 0.35 - 2.0
						if rng.randf() < 0.6:
							var rp := pos + Vector3(rng.randf_range(-rx, rx), top_y + 1.1, rng.randf_range(-rz, rz))
							tank_xf.append(Transform3D(Basis(), rp))
						if rng.randf() < 0.7:
							var rp2 := pos + Vector3(rng.randf_range(-rx, rx), top_y + 0.6, rng.randf_range(-rz, rz))
							rbox_xf.append(Transform3D(Basis(Vector3.UP, rng.randf() * PI) * Basis.from_scale(Vector3(rng.randf_range(1.4, 2.6), 1.2, rng.randf_range(1.2, 2.2))), rp2))
				# tree-lined sidewalks (with small grass tree pits)
				for e in 4:
					for t0: float in [-21.0, -10.5, 10.5, 21.0]:
						if rng.randf() < street_skip:
							continue
						var tt := t0 + rng.randf_range(-1.5, 1.5)
						var off := 31.6 + rng.randf_range(-0.2, 0.2)
						var sp: Vector3
						match e:
							0:
								sp = c + Vector3(tt, 0.16, -off)
							1:
								sp = c + Vector3(tt, 0.16, off)
							2:
								sp = c + Vector3(-off, 0.16, tt)
							_:
								sp = c + Vector3(off, 0.16, tt)
						var kr := rng.randf()
						if kr < 0.6:
							_add_tree(body, cyl, rng, sp, plane_xf, plane_cd, 0.8, 1.15, true)
						elif kr < 0.9:
							_add_tree(body, cyl, rng, sp, cyp_xf, cyp_cd, 0.8, 1.1, true)
						else:
							_add_tree(body, cyl, rng, sp, bush_xf, bush_cd, 1.0, 1.5, false)
						for k in [3, 5, 7][q]:
							var a2 := rng.randf() * TAU
							var r2 := rng.randf_range(0.5, 1.3)
							_add_tuft(rng, sp + Vector3(cos(a2) * r2, 0.0, sin(a2) * r2), tuft_xf, tuft_cd)
			Veg.add_instances(host, plane_mesh, plane_xf, plane_cd, tree_range)
			Veg.add_instances(host, cyp_mesh, cyp_xf, cyp_cd, tree_range)
			Veg.add_instances(host, bush_mesh, bush_xf, bush_cd, tuft_range * 1.5)
			Veg.add_instances(host, tuft_mesh, tuft_xf, tuft_cd, tuft_range, false)
			for lp: Vector2 in [Vector2(-30, -30), Vector2(30, -30), Vector2(-30, 30), Vector2(30, 30), Vector2(0, -30), Vector2(0, 30)]:
				var base := c + Vector3(lp.x, 0.16, lp.y)
				var dir := Vector3(lp.x, 0, lp.y).normalized()
				var yaw2 := atan2(-dir.z, dir.x)
				var lb := Basis(Vector3.UP, yaw2)
				pole_xf.append(Transform3D(Basis(), base + Vector3(0, 3.5, 0)))
				arm_xf.append(Transform3D(lb, base + Vector3(0, 7.0, 0) + dir * 0.75))
				head_xf.append(Transform3D(lb, base + Vector3(0, 6.95, 0) + dir * 1.5))
				halo_xf.append(Transform3D(Basis(), base + Vector3(0, 6.9, 0) + dir * 1.5))
	# ---- buildings / blocks / parks
	_mm(host, unit, b_xf, bmat, [], b_cd)
	_mm(host, unit, side_xf, paving)
	_mm(host, unit, lawn_xf, lawn_mat)
	_mm(host, unit, path_xf, path_mat, [], [], false)
	var wood := _mat(Color(0.36, 0.23, 0.13), 0.0, 0.8)
	var iron := _mat(Color(0.12, 0.12, 0.13), 0.5, 0.5)
	var seat_mesh := BoxMesh.new()
	seat_mesh.size = Vector3(1.7, 0.08, 0.5)
	var back_mesh := BoxMesh.new()
	back_mesh.size = Vector3(1.7, 0.45, 0.07)
	var base_mesh := BoxMesh.new()
	base_mesh.size = Vector3(1.5, 0.44, 0.3)
	_mm(host, seat_mesh, bench_seat, wood)
	_mm(host, back_mesh, bench_back, wood)
	_mm(host, base_mesh, bench_base, iron)
	var tank_mesh := CylinderMesh.new()
	tank_mesh.top_radius = 1.2
	tank_mesh.bottom_radius = 1.2
	tank_mesh.height = 2.2
	_mm(host, tank_mesh, tank_xf, _mat(Color(0.55, 0.58, 0.6), 0.6, 0.45))
	_mm(host, unit, rbox_xf, _mat(Color(0.5, 0.5, 0.5), 0.2, 0.7))
	# ---- lamps
	var pole_mesh := CylinderMesh.new()
	pole_mesh.top_radius = 0.07
	pole_mesh.bottom_radius = 0.12
	pole_mesh.height = 7.0
	var pole_mat := _mat(Color(0.2, 0.21, 0.22), 0.6, 0.45)
	_mm(host, pole_mesh, pole_xf, pole_mat)
	var arm_mesh := BoxMesh.new()
	arm_mesh.size = Vector3(1.5, 0.09, 0.09)
	_mm(host, arm_mesh, arm_xf, pole_mat)
	var bulb_mesh := BoxMesh.new()
	bulb_mesh.size = Vector3(0.9, 0.12, 0.38)
	var bulb := _mat(Color(1, 0.9, 0.6))
	bulb.emission_enabled = true
	bulb.emission = Color(1, 0.8, 0.5)
	bulb.emission_energy_multiplier = 1.5 + night * 4.0
	_mm(host, bulb_mesh, head_xf, bulb, [], [], false)
	if night > 0.01:
		var grad := Gradient.new()
		grad.colors = PackedColorArray([Color(1, 0.85, 0.55, 0.9), Color(1, 0.7, 0.35, 0.25), Color(1, 0.6, 0.3, 0.0)])
		grad.offsets = PackedFloat32Array([0.0, 0.35, 1.0])
		var gt := GradientTexture2D.new()
		gt.gradient = grad
		gt.fill = GradientTexture2D.FILL_RADIAL
		gt.fill_from = Vector2(0.5, 0.5)
		gt.fill_to = Vector2(1.0, 0.5)
		gt.width = 128
		gt.height = 128
		var hm := StandardMaterial3D.new()
		hm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		hm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		hm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
		hm.albedo_texture = gt
		hm.albedo_color = Color(1, 1, 1, minf(1.0, night))
		hm.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
		hm.disable_receive_shadows = true
		var quad := QuadMesh.new()
		quad.size = Vector2(8, 8)
		_mm(host, quad, halo_xf, hm, [], [], false)
	_build_outskirts(host, body, cyl, q, tree_range, tuft_range)

# Woods and meadows around the city so the horizon isn't an empty flat plane.
static func _build_outskirts(host: Node3D, body: StaticBody3D, cyl: CylinderShape3D, q: int, tree_range: float, tuft_range: float) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 2024
	var plane_mesh := Veg.tree_mesh("plane", q)
	var cyp_mesh := Veg.tree_mesh("cypress", q)
	var bush_mesh := Veg.tree_mesh("bush", q)
	var tuft_mesh := Veg.tree_mesh("tuft", q)
	var per_chunk: int = [5, 9, 14][q]
	var patch_tufts: int = [60, 110, 180][q]
	for cx in range(-9, 9):
		for cz in range(-9, 9):
			var mx := cx * 120.0 + 60.0
			var mz := cz * 120.0 + 60.0
			var ring := maxf(absf(mx), absf(mz))
			if ring < 500.0 or ring > 740.0:
				continue
			var plane_xf: Array[Transform3D] = []
			var plane_cd: Array = []
			var cyp_xf: Array[Transform3D] = []
			var cyp_cd: Array = []
			var bush_xf: Array[Transform3D] = []
			var bush_cd: Array = []
			var tuft_xf: Array[Transform3D] = []
			var tuft_cd: Array = []
			for k in per_chunk:
				var p := Vector3(mx + rng.randf_range(-58, 58), 0.0, mz + rng.randf_range(-58, 58))
				if maxf(absf(p.x), absf(p.z)) < 450.0:
					continue
				var r := rng.randf()
				if r < 0.55:
					_add_tree(body, cyl, rng, p, plane_xf, plane_cd, 0.9, 1.5, true)
				elif r < 0.8:
					_add_tree(body, cyl, rng, p, cyp_xf, cyp_cd, 0.9, 1.3, true)
				else:
					_add_tree(body, cyl, rng, p, bush_xf, bush_cd, 1.0, 2.0, false)
			if rng.randf() < 0.4:
				var pc := Vector3(mx + rng.randf_range(-40, 40), 0.0, mz + rng.randf_range(-40, 40))
				if maxf(absf(pc.x), absf(pc.z)) > 460.0:
					for k in patch_tufts:
						var a := rng.randf() * TAU
						var rr := sqrt(rng.randf()) * 16.0
						_add_tuft(rng, pc + Vector3(cos(a) * rr, 0.0, sin(a) * rr), tuft_xf, tuft_cd)
			Veg.add_instances(host, plane_mesh, plane_xf, plane_cd, tree_range + 40.0)
			Veg.add_instances(host, cyp_mesh, cyp_xf, cyp_cd, tree_range + 40.0)
			Veg.add_instances(host, bush_mesh, bush_xf, bush_cd, tuft_range * 1.5)
			Veg.add_instances(host, tuft_mesh, tuft_xf, tuft_cd, tuft_range, false)
