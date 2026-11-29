extends Node3D
# Gameplay scene: free roam / prize race / parking. Mode and level come from Game.mode / Game.level.

const EXTENT := 440.0

var mode := "free"
var level := 1
var night := 0.0
var car: PlayerCar
var pad: TouchPad
var minimap: MiniMap
var layer: CanvasLayer
var hud: Control
var l_money: Label
var l_info: Label
var l_time: Label
var l_speed: Label
var l_gear: Label
var l_flash: Label
var rpm_bar: ProgressBar
var coins: Array = []
var traffic: Array = []
var checkpoints: Array[Vector3] = []
var cp_index := 0
var marker: MeshInstance3D
var time_left := 0.0
var finished := false
var hits := 0
var hit_cd := 0.0
var start_xf := Transform3D(Basis.IDENTITY, Vector3(0, 0.6, 0))
var slot_c := Vector3.ZERO
var slot_a := Vector3.RIGHT
var tol_across := 0.5
var tol_along := 0.9
var tol_angle := 10.0
var park_hold := 0.0
var zone_mat: StandardMaterial3D
var modal: Control
var flash_tw: Tween
var rng := RandomNumberGenerator.new()
var mat_glass: StandardMaterial3D
var mat_wheel: StandardMaterial3D
var mat_head: StandardMaterial3D
var mat_tail: StandardMaterial3D
var mat_pool: StandardMaterial3D
var mat_glow_head: StandardMaterial3D
var mat_glow_tail: StandardMaterial3D
var glow_quad: QuadMesh
var pool_quad: QuadMesh
var _drag_id := -1
var btn_light: Button
var btn_exit: Button
var player: Ronaldo
var foot: FootPad
var on_foot := false
var l_hint: Label
var npc_lod := 55.0
var coin_count := 0
var _npc_counter := 0

func _ready() -> void:
	mode = Game.mode
	level = Game.level
	var q: int = Game.settings["quality"]
	var tod: int = Game.settings["tod"]
	var atm := Atmos.apply(self, tod, q)
	night = atm["night"]
	npc_lod = [38.0, 55.0, 80.0][clampi(q, 0, 2)]
	_make_shared_mats()
	if mode == "park":
		_build_park()
	else:
		CityBuilder.build(self, night, q)
	_build_car()
	_build_hud()
	_set_on_foot(mode == "free")
	match mode:
		"free":
			l_info.text = "جهان آزاد – با رونالدو بگرد، سکه جمع کن و سوار ماشین شو"
			_spawn_coins(100)
			_spawn_traffic([5, 8, 12][clampi(q, 0, 2)])
			minimap.coins = coins
		"race":
			_setup_race()
		"park":
			minimap.visible = false
			flash("ماشین را داخل کادر سبز پارک کن", Color(0.5, 1, 0.6))
	var t := Timer.new()
	t.wait_time = 5.0
	t.autostart = true
	t.timeout.connect(Game.save_game)
	add_child(t)

func _make_shared_mats() -> void:
	mat_glass = _mat(Color(0.05, 0.08, 0.1), 0.8, 0.1)
	mat_wheel = _mat(Color(0.03, 0.03, 0.03), 0.0, 0.9)
	mat_head = _mat(Color(1, 1, 0.9))
	mat_head.emission_enabled = true
	mat_head.emission = Color(1, 1, 0.85)
	mat_head.emission_energy_multiplier = 2.5
	mat_tail = _mat(Color(0.6, 0.02, 0.02))
	mat_tail.emission_enabled = true
	mat_tail.emission = Color(1, 0.05, 0.05)
	mat_tail.emission_energy_multiplier = 1.5
	# fake (cheap) headlight look for traffic: glow halos + a light pool on the road ahead
	var gtex := _radial_tex()
	mat_glow_head = _glow_mat(gtex, Color(1.0, 0.95, 0.8, lerpf(0.4, 1.0, night)))
	mat_glow_tail = _glow_mat(gtex, Color(1.0, 0.1, 0.05, lerpf(0.35, 0.9, night)))
	mat_pool = StandardMaterial3D.new()
	mat_pool.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat_pool.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mat_pool.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mat_pool.cull_mode = BaseMaterial3D.CULL_DISABLED
	mat_pool.albedo_texture = _pool_tex()
	mat_pool.albedo_color = Color(1.0, 0.92, 0.72, 0.8)
	mat_pool.disable_receive_shadows = true
	glow_quad = QuadMesh.new()
	glow_quad.size = Vector2(1.5, 1.5)
	pool_quad = QuadMesh.new()
	pool_quad.size = Vector2(6.0, 17.0)

func _radial_tex() -> GradientTexture2D:
	var grad := Gradient.new()
	grad.colors = PackedColorArray([Color(1, 1, 1, 1.0), Color(1, 1, 1, 0.35), Color(1, 1, 1, 0.0)])
	grad.offsets = PackedFloat32Array([0.0, 0.3, 1.0])
	var gt := GradientTexture2D.new()
	gt.gradient = grad
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 64
	gt.height = 64
	return gt

func _glow_mat(tex: Texture2D, col: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.billboard_mode = BaseMaterial3D.BILLBOARD_ENABLED
	m.albedo_texture = tex
	m.albedo_color = col
	m.disable_receive_shadows = true
	return m

# light pool texture: v=0 is next to the car (bright), v=1 far ahead (faded), widening cone
func _pool_tex() -> ImageTexture:
	var w := 32
	var h := 64
	var img := Image.create(w, h, false, Image.FORMAT_RGBA8)
	for y in h:
		var v := (float(y) + 0.5) / float(h)
		var spread := 0.25 + 0.75 * v
		var along := pow(1.0 - v, 1.4) * minf(1.0, v * 12.0 + 0.25)
		for x in w:
			var u := (float(x) + 0.5) / float(w)
			var lat := clampf(1.0 - absf(u - 0.5) * 2.0 / spread, 0.0, 1.0)
			var a := pow(lat, 1.5) * along * 0.7
			img.set_pixel(x, y, Color(1, 1, 1, a))
	return ImageTexture.create_from_image(img)

func _mat(c: Color, metal: float = 0.0, rough: float = 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	return m

func _vis_box(parent: Node, size: Vector3, pos: Vector3, mat: Material) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	parent.add_child(mi)
	return mi

func _static_box(size: Vector3, pos: Vector3, mat: Material) -> StaticBody3D:
	var b := StaticBody3D.new()
	_vis_box(b, size, Vector3.ZERO, mat)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = size
	cs.shape = bs
	b.add_child(cs)
	b.position = pos
	add_child(b)
	return b

# generic traffic / parked car shell (front = +Z)
# One shared ArrayMesh with 5 surfaces (paint, glass, wheels, headlights, taillights):
# 5 draw calls per car instead of 11, which matters with 30+ traffic cars on a phone.
var _shell_mesh: ArrayMesh

func _add_box(st: SurfaceTool, size: Vector3, pos: Vector3) -> void:
	var bm := BoxMesh.new()
	bm.size = size
	st.append_from(bm, 0, Transform3D(Basis.IDENTITY, pos))

func _get_shell_mesh() -> ArrayMesh:
	if _shell_mesh != null:
		return _shell_mesh
	var am := ArrayMesh.new()
	var st := SurfaceTool.new()
	# surface 0: paint (body + roof)
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st, Vector3(1.78, 0.55, 4.3), Vector3(0, 0.55, 0))
	_add_box(st, Vector3(1.52, 0.04, 2.0), Vector3(0, 1.34, -0.25))
	st.commit(am)
	# surface 1: glass
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	_add_box(st, Vector3(1.5, 0.5, 2.3), Vector3(0, 1.08, -0.25))
	st.commit(am)
	# surface 2: wheels
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sx: float in [-0.9, 0.9]:
		for sz: float in [-1.35, 1.35]:
			_add_box(st, Vector3(0.22, 0.62, 0.62), Vector3(sx, 0.31, sz))
	st.commit(am)
	# surface 3: headlights
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sx2: float in [-0.62, 0.62]:
		_add_box(st, Vector3(0.5, 0.12, 0.05), Vector3(sx2, 0.62, 2.16))
	st.commit(am)
	# surface 4: taillights
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for sx3: float in [-0.62, 0.62]:
		_add_box(st, Vector3(0.5, 0.12, 0.05), Vector3(sx3, 0.62, -2.16))
	st.commit(am)
	_shell_mesh = am
	return am

# Near the camera NPC cars use the real Pride / Peugeot 405 models; far away the cheap box shell.
func _add_model_visual(body: Node3D, shell: MeshInstance3D, col: Color) -> void:
	_npc_counter += 1
	var id := "pride" if (_npc_counter * 37) % 10 < 6 else "p405"
	var kit: Dictionary = NpcCarKit.get_kit(id)
	if kit.is_empty():
		return
	var mm := MeshInstance3D.new()
	mm.mesh = kit["mesh"]
	NpcCarKit.apply_paint(mm, kit, id, col)
	mm.visibility_range_end = npc_lod
	mm.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	body.add_child(mm)
	shell.visibility_range_begin = npc_lod

func _car_shell(body: Node3D, col: Color, lit: bool = false) -> void:
	var mi := MeshInstance3D.new()
	mi.mesh = _get_shell_mesh()
	mi.set_surface_override_material(0, _mat(col, 0.6, 0.3))
	mi.set_surface_override_material(1, mat_glass)
	mi.set_surface_override_material(2, mat_wheel)
	mi.set_surface_override_material(3, mat_head)
	mi.set_surface_override_material(4, mat_tail)
	body.add_child(mi)
	_add_model_visual(body, mi, col)
	if lit:
		for sx: float in [-0.62, 0.62]:
			var gh := MeshInstance3D.new()
			gh.mesh = glow_quad
			gh.material_override = mat_glow_head
			gh.position = Vector3(sx, 0.64, 2.25)
			gh.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			body.add_child(gh)
			var gt := MeshInstance3D.new()
			gt.mesh = glow_quad
			gt.material_override = mat_glow_tail
			gt.position = Vector3(sx, 0.64, -2.25)
			gt.scale = Vector3(0.6, 0.6, 0.6)
			gt.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			body.add_child(gt)
		if night > 0.15:
			var pool := MeshInstance3D.new()
			pool.mesh = pool_quad
			pool.material_override = mat_pool
			pool.rotation_degrees = Vector3(-90, 0, 0)
			pool.position = Vector3(0, 0.12, 2.4 + 8.5)
			pool.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
			body.add_child(pool)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(1.8, 1.3, 4.4)
	cs.shape = bs
	cs.position.y = 0.75
	body.add_child(cs)

func _npc_color() -> Color:
	var a := rng.randf()
	rng.randf()   # keeps the random sequence (and parking layouts) identical to older versions
	return NpcCarKit.pick_color(a)

func _parked(pos: Vector3, yaw: float) -> void:
	var b := StaticBody3D.new()
	_car_shell(b, _npc_color())
	b.add_to_group("hazard")
	b.position = pos
	b.rotation.y = yaw
	add_child(b)

# ------------------------------------------------------------ car
func _build_car() -> void:
	var spec: Dictionary = Game.car_spec(Game.selected)
	car = PlayerBike.new() if String(spec.get("kind", "")) == "bike" else PlayerCar.new()
	add_child(car)
	car.transform = start_xf
	car.setup(spec, Game.car_paint_hex(Game.selected))
	car.set_headlights(night > 0.15)
	car.car_hit.connect(_on_car_hit)
	car.wheelie_finished.connect(_on_wheelie_finished)
	player = Ronaldo.new()
	add_child(player)
	player.mount_done.connect(_on_mount_done)
	player.exclude_rids.append(car.get_rid())
	_player_to_car_side()

func _player_to_car_side() -> void:
	var c := car.global_position
	var bx := car.global_transform.basis.x
	var bz := car.global_transform.basis.z
	var p := Vector3(c.x, 0.12, c.z) + bx * 2.7 + bz * 0.6
	player.teleport(p)
	player.face_dir(-bx)
	player.set_view(-bx)

func _on_wheelie_finished(dist: float) -> void:
	var bonus := int(dist) * 3
	Game.add_money(bonus)
	flash("تک‌چرخ %d متر!  +%d" % [int(dist), bonus], Color(1, 0.9, 0.3))

func _on_mount_done() -> void:
	_set_on_foot(false)
	flash("سوار شدی", Color(0.6, 1, 0.7))

func _on_car_hit(body: Node) -> void:
	if finished or hit_cd > 0.0:
		return
	if body.is_in_group("traffic"):
		hit_cd = 1.0
		if mode == "race":
			time_left -= 3.0
			flash("برخورد!  −۳ ثانیه", Color(1, 0.4, 0.4))
	elif body.is_in_group("hazard"):
		hit_cd = 0.7
		hits += 1
		flash("برخورد!", Color(1, 0.4, 0.4))

func _reset_car(to_start: bool = false) -> void:
	var pos := car.global_position
	var f := car.global_transform.basis.z
	f.y = 0.0
	if f.length() < 0.05:
		f = Vector3(0, 0, 1)
	f = f.normalized()
	var xf: Transform3D
	if to_start or absf(pos.x) > 900.0 or absf(pos.z) > 900.0 or pos.y < -5.0:
		xf = start_xf
	elif mode == "park":
		xf = Transform3D(Basis(Vector3.UP, atan2(f.x, f.z)), Vector3(pos.x, 1.0, pos.z))
	else:
		# snap to the nearest road, facing along it in the current heading
		var rx := clampf(roundf(pos.x / 80.0) * 80.0, -400.0, 400.0)
		var rz := clampf(roundf(pos.z / 80.0) * 80.0, -400.0, 400.0)
		var p := Vector3(pos.x, 1.0, pos.z)
		var dir := Vector3.ZERO
		if absf(pos.x - rx) <= absf(pos.z - rz):
			p.x = rx
			p.z = clampf(pos.z, -400.0, 400.0)
			dir = Vector3(0, 0, 1.0 if f.z >= 0.0 else -1.0)
		else:
			p.z = rz
			p.x = clampf(pos.x, -400.0, 400.0)
			dir = Vector3(1.0 if f.x >= 0.0 else -1.0, 0, 0)
		xf = Transform3D(Basis(Vector3.UP, atan2(dir.x, dir.z)), p)
	var rid := car.get_rid()
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_TRANSFORM, xf)
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_LINEAR_VELOCITY, Vector3.ZERO)
	PhysicsServer3D.body_set_state(rid, PhysicsServer3D.BODY_STATE_ANGULAR_VELOCITY, Vector3.ZERO)
	car.global_transform = xf
	car.linear_velocity = Vector3.ZERO
	car.angular_velocity = Vector3.ZERO
	car.reset_visual()
	car.engine_force = 0.0
	car.steering = 0.0
	car.sleeping = false

# ------------------------------------------------------------ free roam
func _spawn_coins(n: int) -> void:
	rng.seed = 3
	var cm := CylinderMesh.new()
	cm.top_radius = 0.8
	cm.bottom_radius = 0.8
	cm.height = 0.18
	var mt := _mat(Color(1, 0.8, 0.1), 0.8, 0.3)
	mt.emission_enabled = true
	mt.emission = Color(1, 0.7, 0)
	mt.emission_energy_multiplier = 1.8
	for i in n:
		var a := Area3D.new()
		var m := MeshInstance3D.new()
		m.mesh = cm
		m.material_override = mt
		m.rotation_degrees.x = 90.0
		a.add_child(m)
		var c := CollisionShape3D.new()
		var cs := SphereShape3D.new()
		cs.radius = 1.8
		c.shape = cs
		a.add_child(c)
		var rk := float(rng.randi_range(-5, 5) * 80)
		var along := rng.randf_range(-400.0, 400.0)
		if rng.randf() < 0.5:
			a.position = Vector3(rk, 1.3, along)
		else:
			a.position = Vector3(along, 1.3, rk)
		coins.append(a)
		a.body_entered.connect(func(b: Node) -> void:
			if (b == car or b == player) and is_instance_valid(a):
				coins.erase(a)
				a.queue_free()
				Game.add_money(500)
				coin_count += 1
				flash("+500", Color(1, 0.85, 0.2))
				if on_foot and coin_count % 10 == 0:
					_do_siu()
		)
		add_child(a)

func _dir3(info: Dictionary) -> Vector3:
	var d: float = info["dir"]
	return Vector3(0, 0, d) if int(info["axis"]) == 0 else Vector3(d, 0, 0)

func _traffic_pos(info: Dictionary) -> Vector3:
	var right := _dir3(info).cross(Vector3.UP)
	var road: float = info["road"]
	var t: float = info["t"]
	var base := Vector3(road, 0.06, t) if int(info["axis"]) == 0 else Vector3(t, 0.06, road)
	return base + right * 3.5

func _spawn_traffic(n: int) -> void:
	rng.seed = 99 + level
	for i in n:
		var b := AnimatableBody3D.new()
		_car_shell(b, _npc_color(), true)
		b.add_to_group("traffic")
		var info := {"node": b, "axis": rng.randi_range(0, 1), "dir": 1.0 if rng.randf() < 0.5 else -1.0, "road": float(rng.randi_range(-N_ROADS, N_ROADS) * 80), "t": rng.randf_range(-EXTENT, EXTENT), "speed": rng.randf_range(7.0, 13.0)}
		var p := _traffic_pos(info)
		if Vector2(p.x, p.z).length() < 45.0:
			info["t"] = float(info["t"]) + 150.0
			p = _traffic_pos(info)
		var d := _dir3(info)
		b.rotation.y = atan2(d.x, d.z)
		b.position = p
		add_child(b)
		traffic.append(info)

const N_ROADS := 5

func _update_traffic(delta: float) -> void:
	var walker := Vector3.ZERO
	var has_walker := on_foot and player != null
	if has_walker:
		walker = player.global_position
	for info: Dictionary in traffic:
		var target: float = info["speed"]
		if has_walker:
			var dir3 := _dir3(info)
			var rel := walker - (info["node"] as Node3D).global_position
			var along := rel.dot(dir3)
			var lat := absf(rel.dot(dir3.cross(Vector3.UP)))
			if along > 0.0 and along < 18.0 and lat < 3.6:
				target = 0.0 if along < 9.0 else target * clampf((along - 9.0) / 9.0, 0.0, 1.0)
		var cur: float = info.get("v", info["speed"])
		cur = move_toward(cur, target, (14.0 if target < cur else 5.0) * delta)
		info["v"] = cur
		var t: float = float(info["t"]) + float(info["dir"]) * cur * delta
		if t > EXTENT:
			t = -EXTENT
		elif t < -EXTENT:
			t = EXTENT
		info["t"] = t
		(info["node"] as AnimatableBody3D).global_position = _traffic_pos(info)

# ------------------------------------------------------------ race
func _setup_race() -> void:
	var r := RandomNumberGenerator.new()
	r.seed = 1000 + level * 77
	var n := 3 + level
	var cur := Vector2i(0, 0)
	var total := 0.0
	for k in n:
		var nxt := cur
		var tries := 0
		while tries < 300:
			tries += 1
			nxt = Vector2i(r.randi_range(-4, 4), r.randi_range(-4, 4))
			var md := absi(nxt.x - cur.x) + absi(nxt.y - cur.y)
			if md >= 2 and md <= 3 + level / 2:
				break
		total += float(absi(nxt.x - cur.x) + absi(nxt.y - cur.y)) * 80.0
		checkpoints.append(Vector3(nxt.x * 80.0, 0, nxt.y * 80.0))
		cur = nxt
	var speed := lerpf(11.0, 21.0, float(level - 1) / 9.0)
	time_left = total / speed + 10.0
	_spawn_traffic(4 + 3 * level)
	marker = MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 6.0
	cm.bottom_radius = 6.0
	cm.height = 50.0
	cm.cap_top = false
	cm.cap_bottom = false
	var mm := StandardMaterial3D.new()
	mm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	mm.cull_mode = BaseMaterial3D.CULL_DISABLED
	mm.albedo_color = Color(0.2, 1.0, 0.5, 0.35)
	marker.mesh = cm
	marker.material_override = mm
	marker.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	marker.position = checkpoints[0] + Vector3(0, 25, 0)
	add_child(marker)
	minimap.targets = checkpoints
	flash("مرحله %d – %s" % [level, Game.diff_name(level)], Game.diff_color(level))

func _race_step() -> void:
	time_left -= get_physics_process_delta_time()
	if time_left <= 0.0:
		time_left = 0.0
		_end_race(false)
		return
	var tgt := checkpoints[cp_index]
	var d := Vector2(car.global_position.x - tgt.x, car.global_position.z - tgt.z).length()
	l_info.text = "چک‌پوینت %d / %d     فاصله: %d متر" % [cp_index + 1, checkpoints.size(), int(d)]
	if d < 11.0:
		cp_index += 1
		if cp_index >= checkpoints.size():
			_end_race(true)
		else:
			marker.position = checkpoints[cp_index] + Vector3(0, 25, 0)
			minimap.target_index = cp_index
			flash("چک‌پوینت %d" % cp_index, Color(0.5, 1, 0.6))

func _end_race(won: bool) -> void:
	if finished:
		return
	finished = true
	var btns := []
	if won:
		var rw := Game.race_reward(level)
		Game.add_money(rw)
		Game.race_done = maxi(Game.race_done, level)
		Game.save_game()
		if level < Game.MAX_LEVEL:
			btns.append(["مرحله بعد", _next_level, UIKit.ACCENT])
		btns.append(["تکرار مرحله", _restart])
		btns.append(["بازگشت به منو", _to_menu])
		_modal("پیروزی!", "جایزه: %s\nزمان باقی‌مانده: %d ثانیه" % [Game.fmt(rw), int(time_left)], btns)
	else:
		btns.append(["تلاش دوباره", _restart, UIKit.ACCENT])
		btns.append(["بازگشت به منو", _to_menu])
		_modal("زمان تمام شد", "به چک‌پوینت %d از %d رسیدی." % [cp_index, checkpoints.size()], btns)

# ------------------------------------------------------------ parking
func _build_park() -> void:
	var lvl := level
	rng.seed = 500 + lvl * 31
	var asphalt: Material = Veg.surface_mat("asphalt")
	var concrete := _mat(Color(0.55, 0.55, 0.57), 0.0, 0.9)
	var white := _mat(Color(0.95, 0.95, 0.9), 0.0, 0.7)
	_static_box(Vector3(130, 1, 90), Vector3(0, -0.5, 0), asphalt)
	_static_box(Vector3(1400, 1, 1400), Vector3(0, -0.55, 0), Veg.surface_mat("grass"))
	_static_box(Vector3(132, 2, 1), Vector3(0, 1, 45.5), concrete)
	_static_box(Vector3(132, 2, 1), Vector3(0, 1, -45.5), concrete)
	_static_box(Vector3(1, 2, 92), Vector3(65.5, 1, 0), concrete)
	_static_box(Vector3(1, 2, 92), Vector3(-65.5, 1, 0), concrete)
	var t := float(lvl - 1) / 9.0
	tol_angle = lerpf(14.0, 6.0, t)
	time_left = lerpf(150.0, 70.0, t)
	var zone_size := Vector3.ONE
	var start_x := -48.0
	if lvl < 6:
		var w := lerpf(3.9, 2.55, minf(float(lvl - 1) / 4.0, 1.0))
		var depth := 5.4
		var row_z := 9.0
		var kt := rng.randi_range(-2, 2)
		slot_a = Vector3(0, 0, 1)
		slot_c = Vector3(kt * w, 0, row_z)
		tol_across = (w - 1.76) / 2.0 + 0.15
		tol_along = (depth - 4.41) / 2.0 + 0.45
		zone_size = Vector3(w - 0.2, 0.03, depth - 0.2)
		for k in range(-5, 6):
			_vis_box(self, Vector3(0.12, 0.02, depth), Vector3((k - 0.5) * w, 0.03, row_z), white)
		for k in range(-4, 5):
			if k == kt:
				continue
			if absi(k - kt) == 1 or rng.randf() < 0.65:
				_parked(Vector3(k * w, 0, row_z + rng.randf_range(-0.2, 0.2)), 0.0 if rng.randf() < 0.5 else PI)
		_static_box(Vector3(w * 10.0 + 4.0, 1.2, 0.8), Vector3(0, 0.6, row_z + depth / 2.0 + 0.5), concrete)
		if lvl >= 3:
			for k in range(-10, 11):
				if rng.randf() < 0.8:
					_parked(Vector3(k * 3.2, 0, -11.0), PI / 2.0 if rng.randf() < 0.5 else -PI / 2.0)
		start_x = -48.0
		start_xf = Transform3D(Basis(Vector3.UP, PI / 2.0 + rng.randf_range(-1.0, 1.0) * deg_to_rad((lvl - 1) * 3.0)), Vector3(start_x, 0.6, -2.0))
	else:
		var slen := lerpf(7.8, 5.5, float(lvl - 6) / 4.0)
		var row_z := 4.8
		var kx := rng.randf_range(-12.0, 12.0)
		slot_a = Vector3(1, 0, 0)
		slot_c = Vector3(kx, 0, row_z)
		tol_across = 0.55
		tol_along = (slen - 4.41) / 2.0 + 0.2
		zone_size = Vector3(slen - 0.2, 0.03, 2.4)
		for n in [-3, -2, -1, 1, 2, 3]:
			var off := (slen / 2.0 + 2.3) + (absf(float(n)) - 1.0) * 5.4
			var px := kx + off * signf(float(n))
			if absi(n) == 1 or rng.randf() < 0.75:
				_parked(Vector3(px, 0, row_z), PI / 2.0 if rng.randf() < 0.5 else -PI / 2.0)
		_static_box(Vector3(130, 0.6, 1.0), Vector3(0, 0.3, row_z + 1.3 + 0.7), concrete)
		start_xf = Transform3D(Basis(Vector3.UP, PI / 2.0), Vector3(maxf(kx - 30.0, -55.0), 0.6, -1.0))
	# target zone + beam
	zone_mat = StandardMaterial3D.new()
	zone_mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	zone_mat.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	zone_mat.albedo_color = Color(0.2, 0.8, 1.0, 0.4)
	_vis_box(self, zone_size, slot_c + Vector3(0, 0.04, 0), zone_mat).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var beam := MeshInstance3D.new()
	var cm := CylinderMesh.new()
	cm.top_radius = 0.3
	cm.bottom_radius = 0.3
	cm.height = 12.0
	beam.mesh = cm
	var bm := StandardMaterial3D.new()
	bm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	bm.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	bm.albedo_color = Color(0.2, 1.0, 0.5, 0.5)
	beam.material_override = bm
	beam.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	beam.position = slot_c + Vector3(0, 6, 0)
	add_child(beam)
	# cones
	var cone_mesh := CylinderMesh.new()
	cone_mesh.top_radius = 0.02
	cone_mesh.bottom_radius = 0.28
	cone_mesh.height = 0.7
	var cone_mat := _mat(Color(1, 0.45, 0.05), 0.0, 0.6)
	for i in mini(lvl - 1, 8):
		var p := Vector3(rng.randf_range(-28.0, 28.0), 0.36, rng.randf_range(-4.5, 3.5))
		if absf(p.x - start_xf.origin.x) < 8.0:
			continue
		var rb := RigidBody3D.new()
		rb.mass = 6.0
		var mi := MeshInstance3D.new()
		mi.mesh = cone_mesh
		mi.material_override = cone_mat
		rb.add_child(mi)
		var cs := CollisionShape3D.new()
		var cy := CylinderShape3D.new()
		cy.radius = 0.25
		cy.height = 0.7
		cs.shape = cy
		rb.add_child(cs)
		rb.add_to_group("hazard")
		rb.position = p
		add_child(rb)
	# lights for dusk / night
	if night > 0.15:
		for lp: Vector2 in [Vector2(-40, -25), Vector2(40, -25), Vector2(-40, 25), Vector2(40, 25), Vector2(0, 25)]:
			_static_box(Vector3(0.25, 8.0, 0.25), Vector3(lp.x, 4.0, lp.y), concrete)
			var ol := OmniLight3D.new()
			ol.position = Vector3(lp.x, 8.0, lp.y)
			ol.omni_range = 40.0
			ol.light_energy = 3.0
			ol.light_color = Color(1, 0.85, 0.6)
			add_child(ol)

func _park_step(delta: float) -> void:
	time_left -= delta
	if time_left <= 0.0:
		time_left = 0.0
		_end_park(false)
		return
	var d := car.global_position - slot_c
	var across := d.dot(slot_a.cross(Vector3.UP))
	var along := d.dot(slot_a)
	var f := car.global_transform.basis.z
	f.y = 0.0
	f = f.normalized()
	var ang := rad_to_deg(acos(clampf(absf(f.dot(slot_a)), 0.0, 1.0)))
	var ok := absf(across) <= tol_across and absf(along) <= tol_along and ang <= tol_angle
	l_info.text = "مرحله %d  •  برخورد: %d" % [level, hits]
	if ok:
		zone_mat.albedo_color = Color(0.2, 1.0, 0.4, 0.5)
		if car.linear_velocity.length() < 0.8:
			park_hold += delta
			l_info.text = "ثابت نگه دار...  %d%%" % int(minf(park_hold, 1.0) * 100.0)
		else:
			park_hold = 0.0
			l_info.text = "ترمز کن و توقف کن!"
		if park_hold >= 1.0:
			_end_park(true)
	else:
		park_hold = 0.0
		zone_mat.albedo_color = Color(1.0, 0.6, 0.2, 0.4) if (absf(across) <= tol_across * 2.0 and absf(along) <= tol_along * 2.0) else Color(0.2, 0.8, 1.0, 0.4)

func _end_park(won: bool) -> void:
	if finished:
		return
	finished = true
	var btns := []
	if won:
		var stars := 3 if hits == 0 else (2 if hits <= 2 else 1)
		var rw := int(Game.park_reward(level) * (0.7 + 0.1 * stars))
		Game.add_money(rw)
		Game.park_done = maxi(Game.park_done, level)
		Game.save_game()
		if level < Game.MAX_LEVEL:
			btns.append(["مرحله بعد", _next_level, UIKit.ACCENT])
		btns.append(["تکرار مرحله", _restart])
		btns.append(["بازگشت به منو", _to_menu])
		_modal("پارک عالی!", "%s\nجایزه: %s\nبرخورد: %d" % ["★".repeat(stars) + "☆".repeat(3 - stars), Game.fmt(rw), hits], btns)
	else:
		btns.append(["تلاش دوباره", _restart, UIKit.ACCENT])
		btns.append(["بازگشت به منو", _to_menu])
		_modal("زمان تمام شد", "این بار نشد، دوباره امتحان کن.", btns)

# ------------------------------------------------------------ HUD
func _build_hud() -> void:
	layer = CanvasLayer.new()
	layer.layer = 10
	add_child(layer)
	hud = Control.new()
	hud.theme = Game.theme
	UIKit.fill(hud)
	hud.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(hud)
	pad = TouchPad.new()
	hud.add_child(pad)
	foot = FootPad.new()
	hud.add_child(foot)
	foot.jump_pressed.connect(func() -> void: player.jump())
	foot.siu_pressed.connect(_do_siu)
	foot.enter_pressed.connect(_try_enter_car)
	l_money = UIKit.label("", 30, Color(1, 0.85, 0.3), HORIZONTAL_ALIGNMENT_LEFT)
	UIKit.place(l_money, Control.PRESET_TOP_LEFT, 24, 14, 400, 56)
	hud.add_child(l_money)
	l_time = UIKit.label("", 50, Color.WHITE)
	UIKit.place(l_time, Control.PRESET_TOP_WIDE, 0, 8, 0, 70)
	hud.add_child(l_time)
	l_info = UIKit.label("", 28, Color(0.8, 1, 0.9))
	UIKit.place(l_info, Control.PRESET_TOP_WIDE, 0, 70, 0, 112)
	hud.add_child(l_info)
	l_flash = UIKit.label("", 54, Color.WHITE)
	l_flash.modulate.a = 0.0
	UIKit.place(l_flash, Control.PRESET_TOP_WIDE, 0, 200, 0, 280)
	hud.add_child(l_flash)
	l_speed = UIKit.label("0 km/h", 56, Color.WHITE)
	UIKit.place(l_speed, Control.PRESET_BOTTOM_WIDE, 0, -128, 0, -56)
	hud.add_child(l_speed)
	l_gear = UIKit.label("D1", 30, UIKit.ACCENT2)
	UIKit.place(l_gear, Control.PRESET_BOTTOM_WIDE, 0, -56, 0, -16)
	hud.add_child(l_gear)
	rpm_bar = ProgressBar.new()
	rpm_bar.show_percentage = false
	rpm_bar.max_value = 7000.0
	UIKit.place(rpm_bar, Control.PRESET_CENTER_BOTTOM, -130, -168, 130, -148)
	hud.add_child(rpm_bar)
	var hb := HBoxContainer.new()
	hb.alignment = BoxContainer.ALIGNMENT_END
	hb.add_theme_constant_override("separation", 10)
	var cam_b := UIKit.button("📷", Vector2(84, 64))
	cam_b.pressed.connect(func() -> void: car.next_camera())
	hb.add_child(cam_b)
	btn_light = UIKit.button("💡", Vector2(84, 64))
	btn_light.pressed.connect(func() -> void:
		var on := car.toggle_headlights()
		flash("چراغ‌ها روشن" if on else "چراغ‌ها خاموش", Color(1, 0.95, 0.6))
	)
	hb.add_child(btn_light)
	btn_exit = UIKit.button("🚪", Vector2(84, 64))
	btn_exit.pressed.connect(_try_exit_car)
	hb.add_child(btn_exit)
	var rst_b := UIKit.button("↺", Vector2(84, 64))
	rst_b.pressed.connect(func() -> void:
		if on_foot:
			_player_to_car_side()
		else:
			_reset_car()
	)
	hb.add_child(rst_b)
	var pause_b := UIKit.button("II", Vector2(84, 64))
	pause_b.pressed.connect(_pause)
	hb.add_child(pause_b)
	UIKit.place(hb, Control.PRESET_TOP_RIGHT, -560, 12, -20, 76)
	hud.add_child(hb)
	l_hint = UIKit.label("", 28, Color(1, 1, 0.8))
	UIKit.place(l_hint, Control.PRESET_CENTER_BOTTOM, -330, -330, 330, -280)
	hud.add_child(l_hint)
	minimap = MiniMap.new()
	minimap.car = car
	UIKit.place(minimap, Control.PRESET_TOP_LEFT, 24, 66, 234, 276)
	hud.add_child(minimap)

func flash(text: String, col: Color = Color.WHITE) -> void:
	l_flash.text = text
	l_flash.add_theme_color_override("font_color", col)
	l_flash.modulate.a = 1.0
	if flash_tw:
		flash_tw.kill()
	flash_tw = create_tween()
	flash_tw.tween_interval(1.4)
	flash_tw.tween_property(l_flash, "modulate:a", 0.0, 0.6)

# ------------------------------------------------------------ on foot <-> in car
func _set_on_foot(v: bool) -> void:
	on_foot = v
	player.set_active(v)
	pad.set_bike_mode(car.is_bike)
	pad.set_enabled(not v)
	foot.set_enabled(v)
	btn_exit.visible = (not v) and mode == "free"
	l_speed.visible = not v
	l_gear.visible = not v
	rpm_bar.visible = not v
	l_hint.text = ""
	if not v and car.is_bike and player.ride_state != 3:
		player.snap_to_ride(car)
	minimap.car = player if v else car
	minimap.car2 = car if v else null
	if not v and not car.cams.is_empty():
		car.cams[car.cam_index].make_current()

# distance (m) from the player to the car's body outline
func _dist_to_car() -> float:
	var lp := car.to_local(player.global_position)
	var dx := maxf(absf(lp.x) - car.half_ext.x, 0.0)
	var dz := maxf(absf(lp.z) - car.half_ext.y, 0.0)
	return Vector2(dx, dz).length()

func _try_enter_car() -> void:
	if not on_foot or finished or player.anim_lock:
		return
	if _dist_to_car() > 2.4:
		flash("به ماشین نزدیک‌تر شو", Color(1, 0.8, 0.4))
		return
	if car.is_bike:
		player.begin_mount(car)   # walks to the bike, swings a leg over, then mount_done fires
		return
	_set_on_foot(false)
	flash("سوار شدی", Color(0.6, 1, 0.7))

func _find_exit_spot() -> Vector3:
	var space := get_world_3d().direct_space_state
	var ex: Array[RID] = []
	ex.append(car.get_rid())
	var cb := car.global_transform.basis
	for off: Vector3 in [Vector3(2.3, 0, 0), Vector3(-2.3, 0, 0), Vector3(0, 0, -3.8), Vector3(0, 0, 3.8)]:
		var c := car.global_position + cb * off
		var down := PhysicsRayQueryParameters3D.create(c + Vector3(0, 3.0, 0), c + Vector3(0, -3.0, 0), 1, ex)
		var hit := space.intersect_ray(down)
		if hit.is_empty():
			continue
		var gp: Vector3 = hit["position"]
		var chest := PhysicsRayQueryParameters3D.create(car.global_position + Vector3(0, 0.9, 0), gp + Vector3(0, 0.9, 0), 1, ex)
		if space.intersect_ray(chest).is_empty():
			return gp + Vector3(0, 0.08, 0)
	return car.global_position + cb.x * 2.3 + Vector3(0, 1.0, 0)

func _try_exit_car() -> void:
	if on_foot or finished or mode != "free" or player.anim_lock:
		return
	if car.linear_velocity.length() * 3.6 > 9.0:
		flash("اول ماشین را متوقف کن", Color(1, 0.5, 0.4))
		return
	if car.is_bike:
		var bf := car.global_transform.basis.z
		bf.y = 0.0
		_set_on_foot(true)
		player.set_view(bf)
		player.begin_dismount(car)
		return
	var spot := _find_exit_spot()
	var out_dir := spot - car.global_position
	out_dir.y = 0.0
	_set_on_foot(true)
	player.teleport(spot)
	player.face_dir(out_dir)
	var fw := car.global_transform.basis.z
	fw.y = 0.0
	player.set_view(fw)

func _do_siu() -> void:
	if not on_foot or finished:
		return
	player.celebrate()
	flash("SIUUUUU!", Color(1, 0.9, 0.3))

# ------------------------------------------------------------ menus
func _modal(title: String, text: String, buttons: Array) -> void:
	_close_modal()
	get_tree().paused = true
	modal = UIKit.modal(hud, title, text, buttons)

func _close_modal() -> void:
	if modal and is_instance_valid(modal):
		modal.queue_free()
	modal = null

func _pause() -> void:
	if finished or (modal and is_instance_valid(modal)):
		return
	_modal("توقف", "مرحله %d" % level if mode != "free" else "جهان آزاد", [
		["ادامه", _resume, UIKit.ACCENT],
		["شروع مجدد", _restart],
		["تنظیمات", _open_settings],
		["بازگشت به منو", _to_menu],
	])

func _resume() -> void:
	_close_modal()
	get_tree().paused = false

func _restart() -> void:
	Game.save_game()
	Game.goto(Game.WORLD_SCENE)

func _next_level() -> void:
	Game.level = mini(level + 1, Game.MAX_LEVEL)
	Game.goto(Game.WORLD_SCENE)

func _to_menu() -> void:
	Game.save_game()
	Game.goto(Game.MENU_SCENE)

func _open_settings() -> void:
	_close_modal()
	var sp := SettingsPanel.new()
	hud.add_child(sp)
	sp.closed.connect(func(reload: bool) -> void:
		if reload:
			_restart()
		else:
			_pause()
	)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		if car != null:
			_pause()

func _unhandled_key_input(event: InputEvent) -> void:
	var ke := event as InputEventKey
	if ke == null or not ke.pressed or ke.echo:
		return
	match ke.keycode:
		KEY_R:
			pad.toggle_reverse()
		KEY_C:
			car.next_camera()
		KEY_L:
			car.toggle_headlights()
		KEY_E:
			if on_foot:
				_try_enter_car()
			else:
				_try_exit_car()
		KEY_SPACE:
			if on_foot:
				player.jump()
		KEY_V:
			_do_siu()
		KEY_ESCAPE:
			_pause()

func _ui_hit(p: Vector2) -> bool:
	if on_foot:
		return foot.classify(p) != ""
	return pad._hit(p) != ""

# drag anywhere (not on a control) to look around
func _input(event: InputEvent) -> void:
	if car == null or pad == null or get_tree().paused:
		return
	if event is InputEventScreenTouch:
		var te := event as InputEventScreenTouch
		if te.pressed:
			if _drag_id == -1 and not _ui_hit(te.position):
				_drag_id = te.index
		elif te.index == _drag_id:
			_drag_id = -1
	elif event is InputEventScreenDrag:
		var de := event as InputEventScreenDrag
		if de.index == _drag_id:
			if on_foot:
				player.orbit(de.relative.x, de.relative.y)
			else:
				car.orbit(de.relative.x, de.relative.y)

# ------------------------------------------------------------ loop
func _foot_step(delta: float) -> void:
	var mv := foot.move
	var kx := 0.0
	var ky := 0.0
	if Input.is_key_pressed(KEY_D) or Input.is_key_pressed(KEY_RIGHT):
		kx += 1.0
	if Input.is_key_pressed(KEY_A) or Input.is_key_pressed(KEY_LEFT):
		kx -= 1.0
	if Input.is_key_pressed(KEY_W) or Input.is_key_pressed(KEY_UP):
		ky += 1.0
	if Input.is_key_pressed(KEY_S) or Input.is_key_pressed(KEY_DOWN):
		ky -= 1.0
	mv = (mv + Vector2(kx, ky)).limit_length(1.0)
	player.move_input = mv
	player.sprint = foot.sprint or Input.is_key_pressed(KEY_SHIFT)
	foot.can_enter = (not finished) and _dist_to_car() < 2.4
	car.drive(0.0, 0.0, true, delta)   # parked: handbrake on
	var pp := player.global_position
	if pp.y < -5.0 or absf(pp.x) > 900.0 or absf(pp.z) > 900.0:
		_player_to_car_side()
	_update_traffic(delta)


func _process(delta: float) -> void:
	var kmh := car.linear_velocity.length() * 3.6
	l_speed.text = "%d km/h" % int(kmh)
	l_gear.text = "R" if pad.reverse else "D%d" % car.gear
	rpm_bar.value = car.rpm
	l_money.text = "💰 " + Game.fmt(Game.money)
	if on_foot:
		if foot.can_enter:
			l_hint.text = "برای سوار شدن «سوار شو» را بزن  (E)"
		else:
			l_hint.text = "ماشین تو: %d متر" % int(_dist_to_car())
	if mode != "free":
		l_time.text = "⏱ %d" % int(ceil(time_left))
		l_time.add_theme_color_override("font_color", Color(1, 0.35, 0.3) if time_left < 10.0 else Color.WHITE)
	for c in coins:
		if is_instance_valid(c):
			(c as Node3D).rotate_y(delta * 2.0)

func _physics_process(delta: float) -> void:
	hit_cd = maxf(0.0, hit_cd - delta)
	if on_foot:
		_foot_step(delta)
		return
	var throttle := Input.get_axis("ui_down", "ui_up")
	if pad.gas > 0.0:
		throttle = -pad.gas if pad.reverse else pad.gas
	var braking := Input.is_key_pressed(KEY_SPACE) or pad.brake
	car.wheelie_input = Input.is_key_pressed(KEY_W) or pad.wheelie
	var steer := Input.get_axis("ui_right", "ui_left")
	if int(Game.settings["ctrl"]) == 1:
		var acc := Input.get_accelerometer()
		var tilt := clampf(acc.y / 5.0, -1.0, 1.0)
		if absf(tilt) < 0.06:
			tilt = 0.0
		if bool(Game.settings["tilt_invert"]):
			tilt = -tilt
		steer += tilt
	else:
		steer += pad.steer
	steer *= float(Game.settings["steer_sens"])
	car.drive(throttle, steer, braking, delta)
	if car.global_position.y < -5.0 or absf(car.global_position.x) > 900.0 or absf(car.global_position.z) > 900.0:
		_reset_car(true)
	_update_traffic(delta)
	if finished:
		return
	if mode == "race":
		_race_step()
	elif mode == "park":
		_park_step(delta)
