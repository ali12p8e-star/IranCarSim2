class_name PlayerCar
extends VehicleBody3D
# Peugeot 405 vehicle: physics wheels, model + paint, cameras, lights, engine sound.
# NOTE: call setup() AFTER add_child().

signal car_hit(body: Node)
signal wheelie_finished(dist: float)

# Per-model settings (front = +Z, left = +X, origin on the ground between the wheels).
# "wheel_pat": how the model's wheel nodes are named ("*" = suffix match, else exact match).
const MODELS := {
	"p405": {
		"path": "res://models/peugeot405.glb", "scale": 1.5422, "offset": Vector3.ZERO,
		"wheel_pat": "*_wheel_%s",
		"wheel_r": 0.31, "wheel_x": 0.75, "wheel_y": 0.376, "wheel_zf": 1.377, "wheel_zr": -1.255,
		"box": Vector3(1.75, 1.1, 4.3), "box_pos": Vector3(0, 0.8, 0),
		"head_pos": Vector3(0, 0.75, 2.15), "tail_pos": Vector3(0, 0.85, -2.3),
		"cockpit": Vector3(0.37, 1.22, 0.05),
		"mass": 1100.0, "solid_body": false, "default_paint": "", "glass": false, "hide": [],
	},
	"pride": {
		"path": "res://models/pride.glb", "scale": 0.46, "offset": Vector3(0, 0.2024, 0),
		"wheel_pat": "%s_mesh",
		"wheel_r": 0.28, "wheel_x": 0.78, "wheel_y": 0.35, "wheel_zf": 1.366, "wheel_zr": -1.021,
		"box": Vector3(1.66, 1.0, 3.9), "box_pos": Vector3(0, 0.84, 0.1),
		"head_pos": Vector3(0, 0.7, 2.0), "tail_pos": Vector3(0, 0.7, -1.95),
		"cockpit": Vector3(0.31, 1.18, 0.1),
		"mass": 950.0, "solid_body": true, "default_paint": "#EDEDF0", "glass": true,
		"hide": ["broken", "dashindicators", "indicator_"],
	},
	"triumph": {
		"path": "res://models/triumph.glb", "mass": 230.0, "wheel_r": 0.29, "hub_y": 0.29, "zf": 0.8035, "zr": -0.8035,
		"steer_pivot": Vector3(0, 0.785, 0.6055), "steer_axis": Vector3(0, 0.9272, -0.3746),
		"seat": Vector3(0, 0.80, -0.15), "grip_l": Vector3(0.23, 0.88, 0.62), "grip_r": Vector3(-0.23, 0.88, 0.62),
		"peg_l": Vector3(0.245, 0.30, -0.15), "peg_r": Vector3(-0.245, 0.30, -0.15),
	},
}

static func model_cfg(spec: Dictionary) -> Dictionary:
	return MODELS[String(spec.get("model", "p405"))]

static func model_path(spec: Dictionary) -> String:
	return String(model_cfg(spec)["path"])

var is_bike := false
var wheelie_input := false
var half_ext := Vector2(0.9, 2.1)      # half width / half length of the body outline (for enter-distance)
var rider_root: Node3D                 # bikes only: frame the rider is parented to
var rider_lean := 0.0                  # bikes only: extra torso lean requested by the bike (rad)
var power := 2200.0
var top_kmh := 150.0
var gear := 1
var rpm := 900.0
var cams: Array[Camera3D] = []
var cam_index := 1
var wheel_nodes := {}
var tail_mat: StandardMaterial3D
var tail_light: OmniLight3D
var spot: SpotLight3D
var spot2: SpotLight3D
var lights_on := false
var orbit_yaw := 0.0
var orbit_pitch := 0.0
var _orbit_idle := 99.0
var _cam_base: Array[Vector3] = []
var _showroom := false
var cfg: Dictionary = {}
var head_mat: StandardMaterial3D
var _gen: AudioStreamGeneratorPlayback
var _phase := 0.0
var _lp := 0.0
var _freq := 45.0

func _mat(c: Color, metal: float = 0.0, rough: float = 0.8) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.albedo_color = c
	m.metallic = metal
	m.roughness = rough
	return m

func setup(spec: Dictionary, paint_hex: String, showroom: bool = false) -> void:
	_showroom = showroom
	cfg = model_cfg(spec)
	power = spec["power"]
	top_kmh = spec["top"]
	mass = float(cfg["mass"])
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.25, 0)
	linear_damp = 0.05
	can_sleep = false
	var grip: float = spec["grip"]
	_build_wheels(grip)
	if showroom:
		freeze = true
	else:
		var col := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		bs.size = cfg["box"]
		col.shape = bs
		col.position = cfg["box_pos"]
		add_child(col)
		for sx: float in [-0.55, 0.55]:
			var sp := SpotLight3D.new()
			sp.position = cfg["head_pos"] + Vector3(sx, 0.0, 0.0)
			sp.rotation_degrees = Vector3(-4, 180, 0)
			sp.spot_range = 42.0
			sp.spot_angle = 34.0
			sp.spot_attenuation = 1.1
			sp.light_energy = 4.0
			sp.light_color = Color(1.0, 0.96, 0.85)
			sp.visible = false
			add_child(sp)
			if spot == null:
				spot = sp
			else:
				spot2 = sp
		_build_cams()
		contact_monitor = true
		max_contacts_reported = 8
		body_entered.connect(func(b: Node) -> void: car_hit.emit(b))
		_setup_audio()
	_build_visual(paint_hex)

func reset_visual() -> void:
	pass

func set_headlights(on: bool) -> void:
	lights_on = on
	if spot:
		spot.visible = on
	if spot2:
		spot2.visible = on
	if head_mat:
		head_mat.emission_energy_multiplier = 2.5 if on else 0.0

func toggle_headlights() -> bool:
	set_headlights(not lights_on)
	return lights_on

# drag to look around (dx, dy in pixels); eases back behind the car after a short idle
func orbit(dx: float, dy: float) -> void:
	orbit_yaw = clampf(orbit_yaw - dx * 0.0055, -PI, PI)
	orbit_pitch = clampf(orbit_pitch + dy * 0.0035, -0.6, 0.9)
	_orbit_idle = 0.0

func _build_wheels(grip: float) -> void:
	var tire := _mat(Color(0.03, 0.03, 0.03), 0.0, 0.9)
	var rim := _mat(Color(0.75, 0.75, 0.8), 0.9, 0.25)
	var wr: float = cfg["wheel_r"]
	var wx: float = cfg["wheel_x"]
	var wy: float = cfg["wheel_y"]
	var zf: float = cfg["wheel_zf"]
	var zr: float = cfg["wheel_zr"]
	for p in [Vector3(wx, wy, zf), Vector3(-wx, wy, zf), Vector3(wx, wy, zr), Vector3(-wx, wy, zr)]:
		var w := VehicleWheel3D.new()
		var wkey: String = ("f" if p.z > 0 else "r") + ("l" if p.x > 0 else "r")
		w.position = p
		w.use_as_steering = p.z > 0
		w.use_as_traction = p.z < 0
		w.wheel_radius = wr
		w.wheel_rest_length = 0.12
		w.suspension_travel = 0.10
		w.suspension_max_force = 12000.0
		w.suspension_stiffness = 45.0
		w.damping_compression = 0.9
		w.damping_relaxation = 1.2
		w.wheel_friction_slip = grip
		var tm := MeshInstance3D.new()
		var cyl := CylinderMesh.new()
		cyl.top_radius = wr
		cyl.bottom_radius = wr
		cyl.height = 0.24
		tm.mesh = cyl
		tm.material_override = tire
		tm.rotation_degrees = Vector3(0, 0, 90)
		w.add_child(tm)
		var rm := MeshInstance3D.new()
		var rc := CylinderMesh.new()
		rc.top_radius = wr * 0.68
		rc.bottom_radius = wr * 0.68
		rc.height = 0.26
		rm.mesh = rc
		rm.material_override = rim
		rm.rotation_degrees = Vector3(0, 0, 90)
		w.add_child(rm)
		add_child(w)
		wheel_nodes[wkey] = w

func _build_cams() -> void:
	# 0: cockpit, 1: chase, 2: close, 3: free orbit
	var offsets := [cfg["cockpit"], Vector3(0, 3.2, -8.0), Vector3(3.5, 1.4, -4.0), Vector3(0, 2.5, -7.0)]
	for i in 4:
		var cam := Camera3D.new()
		cam.position = offsets[i]
		cam.fov = 75.0
		cam.far = 700.0
		if i == 0:
			cam.rotation_degrees = Vector3(0, 180, 0)
		if i == 1:
			cam.rotation_degrees = Vector3(-12, 180, 0)
		if i == 2:
			cam.rotation_degrees.y = 140
		add_child(cam)
		cams.append(cam)
		_cam_base.append(offsets[i])
	cams[cam_index].make_current()

func next_camera() -> void:
	if cams.is_empty():
		return
	cam_index = (cam_index + 1) % cams.size()
	cams[cam_index].make_current()

func _collect(node: Node, out: Array) -> void:
	for c in node.get_children():
		out.append(c)
		_collect(c, out)

func _paint(mi: MeshInstance3D, col: Color, solid: bool = false) -> void:
	if mi.mesh == null:
		return
	for s in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(s)
		if m is BaseMaterial3D and String(m.resource_name).to_lower().contains("body"):
			var nm := (m as BaseMaterial3D).duplicate() as BaseMaterial3D
			nm.albedo_color = col
			if solid:
				nm.albedo_texture = null
				nm.metallic_texture = null
				nm.roughness_texture = null
				nm.ao_enabled = false
			nm.metallic = 0.6
			nm.roughness = 0.25
			nm.clearcoat_enabled = true
			nm.clearcoat = 1.0
			mi.set_surface_override_material(s, nm)

func _is_wheel_node(low: String, key: String) -> bool:
	var pat: String = cfg["wheel_pat"]
	if pat.begins_with("*"):
		return low.ends_with(pat.substr(1) % key)
	return low == (pat % key)

# transparent glass (the Pride model ships opaque windows, which would block the cockpit view)
func _glass_surfaces(mi: MeshInstance3D, gm: StandardMaterial3D) -> void:
	if mi.mesh == null:
		return
	for s in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(s)
		if m != null and String(m.resource_name).to_lower().contains("window"):
			mi.set_surface_override_material(s, gm)

func _light_surfaces(mi: MeshInstance3D) -> void:
	if mi.mesh == null:
		return
	for s in mi.mesh.get_surface_count():
		var m := mi.mesh.surface_get_material(s)
		if not (m is BaseMaterial3D):
			continue
		var mn := String(m.resource_name).to_lower()
		if mn.contains("brakelight"):
			if tail_mat == null:
				tail_mat = (m as BaseMaterial3D).duplicate() as StandardMaterial3D
				tail_mat.emission_enabled = true
				tail_mat.emission = Color(1.0, 0.15, 0.1)
				tail_mat.emission_texture = tail_mat.albedo_texture
				tail_mat.emission_energy_multiplier = 0.8
			mi.set_surface_override_material(s, tail_mat)
		elif mn.contains("headlight"):
			if head_mat == null:
				head_mat = (m as BaseMaterial3D).duplicate() as StandardMaterial3D
				head_mat.emission_enabled = true
				head_mat.emission = Color(1, 1, 0.9)
				head_mat.emission_texture = head_mat.albedo_texture
				head_mat.emission_energy_multiplier = 0.0
			mi.set_surface_override_material(s, head_mat)

func _build_visual(paint_hex: String) -> void:
	var path: String = cfg["path"]
	var packed: PackedScene = null
	if ResourceLoader.exists(path):
		packed = load(path) as PackedScene
	if packed == null:
		_build_fallback()
		return
	var model := packed.instantiate() as Node3D
	model.scale = Vector3.ONE * float(cfg["scale"])
	model.position = cfg["offset"]
	add_child(model)
	var hex := paint_hex if paint_hex != "" else String(cfg["default_paint"])
	var solid: bool = cfg["solid_body"]
	var gm: StandardMaterial3D = null
	if cfg["glass"]:
		gm = _mat(Color(0.08, 0.11, 0.14, 0.38), 0.5, 0.05)
		gm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	var hide_list: Array = cfg["hide"]
	var nodes: Array = []
	_collect(model, nodes)
	var src := {}
	for n in nodes:
		var low := String(n.name).to_lower()
		for h: String in hide_list:
			if low.contains(h) and n is Node3D:
				(n as Node3D).visible = false
		if n is MeshInstance3D:
			if low.contains("collision") or low.contains("shadow"):
				n.visible = false
			else:
				if hex != "":
					_paint(n, Color.html(hex), solid)
				if gm != null:
					_glass_surfaces(n, gm)
				if cfg["glass"]:
					_light_surfaces(n)
		for key in ["fl", "fr", "rl", "rr"]:
			if _is_wheel_node(low, key) and not (n is MeshInstance3D):
				src[key] = n
	if src.size() == 4:
		for key in src:
			var vw: VehicleWheel3D = wheel_nodes[key]
			for m in vw.get_children():
				(m as Node3D).visible = false
			var wn: Node3D = src[key]
			wn.reparent(vw, true)
			wn.position = Vector3.ZERO
	if not _showroom:
		tail_light = OmniLight3D.new()
		tail_light.position = cfg["tail_pos"]
		tail_light.light_color = Color(1, 0.05, 0.05)
		tail_light.omni_range = 4.0
		tail_light.light_energy = 0.4
		add_child(tail_light)

func _box(size: Vector3, pos: Vector3, mat: Material) -> void:
	var mi := MeshInstance3D.new()
	var bm := BoxMesh.new()
	bm.size = size
	mi.mesh = bm
	mi.material_override = mat
	mi.position = pos
	add_child(mi)

func _build_fallback() -> void:
	var col := Color.html(Game.car_paint_hex(Game.selected)) if Game.car_paint_hex(Game.selected) != "" else Color(0.92, 0.92, 0.95)
	var paint := _mat(col, 0.7, 0.2)
	var glass := _mat(Color(0.04, 0.07, 0.1), 0.9, 0.05)
	_box(Vector3(1.76, 0.5, 4.4), Vector3(0, 0.5, 0), paint)
	_box(Vector3(1.5, 0.5, 2.0), Vector3(0, 1.0, -0.2), glass)
	_box(Vector3(1.5, 0.06, 1.6), Vector3(0, 1.28, -0.2), paint)
	tail_mat = _mat(Color(0.6, 0.02, 0.02))
	tail_mat.emission_enabled = true
	tail_mat.emission = Color(1, 0.05, 0.05)
	_box(Vector3(0.5, 0.13, 0.06), Vector3(-0.64, 0.66, -2.2), tail_mat)
	_box(Vector3(0.5, 0.13, 0.06), Vector3(0.64, 0.66, -2.2), tail_mat)

# throttle: -1..1 (negative = reverse), steer: +1 = left
func drive(throttle: float, steer: float, braking: bool, delta: float) -> void:
	var kmh := linear_velocity.length() * 3.6
	var v_fwd := linear_velocity.dot(global_transform.basis.z)
	var force := 0.0
	if throttle > 0.0:
		force = throttle * power if kmh < top_kmh else 0.0
	elif throttle < 0.0:
		force = throttle * power * 0.55 if v_fwd > -9.0 else 0.0
	engine_force = force
	if braking:
		brake = 60.0
	elif absf(throttle) < 0.05:
		brake = 8.0 if kmh < 2.0 else 2.0
	else:
		brake = 0.0
	var lim := 0.5 / (1.0 + kmh / 80.0)
	steering = move_toward(steering, clampf(steer, -1.0, 1.0) * lim, delta * 3.0)
	var span := maxf(top_kmh / 5.0, 20.0)
	gear = clampi(int(kmh / span) + 1, 1, 5)
	rpm = 900.0 + fmod(kmh, span) / span * 4800.0 + absf(throttle) * 400.0
	_freq = 38.0 + (rpm - 900.0) / 5200.0 * 130.0
	var braked := braking
	if tail_mat:
		tail_mat.emission_energy_multiplier = 4.0 if braked else 0.8
	if tail_light:
		tail_light.light_energy = 3.0 if braked else 0.4
	if cams.size() > 1:
		cams[1].fov = clampf(70.0 + kmh * 0.15, 70.0, 95.0)

func _setup_audio() -> void:
	var p := AudioStreamPlayer.new()
	var g := AudioStreamGenerator.new()
	g.mix_rate = 11025.0
	g.buffer_length = 0.12
	p.stream = g
	p.volume_db = -12.0
	add_child(p)
	p.play()
	_gen = p.get_stream_playback() as AudioStreamGeneratorPlayback

func _update_cams(delta: float) -> void:
	if cams.is_empty():
		return
	_orbit_idle += delta
	if _orbit_idle > 2.5:
		var k := clampf(delta * 3.0, 0.0, 1.0)
		orbit_yaw = lerpf(orbit_yaw, 0.0, k)
		orbit_pitch = lerpf(orbit_pitch, 0.0, k)
	var cam := cams[cam_index]
	if cam_index == 0:
		cam.rotation_degrees = Vector3(clampf(rad_to_deg(orbit_pitch), -35.0, 40.0), 180.0 - rad_to_deg(orbit_yaw), 0.0)
		return
	var v: Vector3 = _cam_base[cam_index]
	var d := Vector2(v.x, v.z).length()
	var a := atan2(v.x, v.z) + orbit_yaw
	var elev := clampf(atan2(v.y, d) + orbit_pitch, 0.05, 1.3)
	var r := v.length()
	cam.position = Vector3(cos(elev) * r * sin(a), sin(elev) * r, cos(elev) * r * cos(a))
	cam.look_at(to_global(Vector3(0, 1.0, 0)), Vector3.UP)

func _process(delta: float) -> void:
	_update_cams(delta)
	if _gen == null:
		return
	var n := _gen.get_frames_available()
	var inc := _freq / 11025.0
	for i in n:
		_phase = fmod(_phase + inc, 1.0)
		var s := (_phase * 2.0 - 1.0) * 0.5 + sin(_phase * TAU * 2.0) * 0.25
		_lp += (s - _lp) * 0.3
		_gen.push_frame(Vector2(_lp, _lp) * 0.4)
