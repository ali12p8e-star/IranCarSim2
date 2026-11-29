class_name PlayerBike
extends PlayerCar
# Triumph motorbike. Same public API as PlayerCar (drive / cams / lights / gear / rpm),
# so world.gd and menu.gd treat it like a car.
#
# Physics : 2-wheel VehicleBody3D that is kept upright by a roll controller (PD torque).
# Visual  : the model hangs under  pitch pivot (rear tyre contact)  ->  lean pivot  ->  model.
#           Leaning into corners, squat / dive and WHEELIES are done on these pivots, so the
#           physics body never tips over.  Rider (Ronaldo) is parented to `rider_root`,
#           so he leans / pitches with the bike.
# Model   : models/triumph.glb is split in 4 nodes: body, fork (steers, carries wheel_f), wheel_r.

const G := 9.81
const ROLL_KP := 150.0     # (rad/s)^2 of the roll controller
const ROLL_KD := 21.0
const WHEEL_R := 0.29
const WHEELIE_MIN_KMH := 12.0

var _pitch_pivot: Node3D
var _lean_pivot: Node3D
var _vis: Node3D
var _fork: Node3D
var _wheel_f: Node3D
var _wheel_r: Node3D
var _vw_f: VehicleWheel3D
var _vw_r: VehicleWheel3D
var _steer_cmd := 0.0
var _steer_vis := 0.0
var _lean := 0.0
var _wh := 0.0            # wheelie angle, rad (front wheel up)
var _wh_v := 0.0
var _squat := 0.0
var _spin := 0.0
var _thr := 0.0
var _prev_v := 0.0
var _long_acc := 0.0
var wheelie_active := false
var wheelie_dist := 0.0

func setup(spec: Dictionary, _paint_hex: String, showroom: bool = false) -> void:
	_showroom = showroom
	cfg = model_cfg(spec)
	is_bike = true
	half_ext = Vector2(0.45, 1.2)
	power = float(spec["power"]) * 0.45
	top_kmh = spec["top"]
	mass = float(cfg["mass"])
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	center_of_mass = Vector3(0, 0.5, 0)
	inertia = Vector3(60.0, 45.0, 24.0)
	linear_damp = 0.05
	can_sleep = false
	_build_bike_wheels(float(spec["grip"]))
	_build_bike_visual()
	if showroom:
		freeze = true
		return
	var col := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(0.5, 0.95, 1.95)
	col.shape = bs
	col.position = Vector3(0, 0.72, 0)
	add_child(col)
	_build_bike_lights()
	_build_bike_cams()
	contact_monitor = true
	max_contacts_reported = 8
	body_entered.connect(func(b: Node) -> void: car_hit.emit(b))
	_setup_audio()

func _build_bike_wheels(grip: float) -> void:
	var hub_y: float = cfg["hub_y"]
	for k in ["f", "r"]:
		var vw := VehicleWheel3D.new()
		vw.position = Vector3(0.0, hub_y + 0.066, float(cfg["zf"]) if k == "f" else float(cfg["zr"]))
		vw.use_as_steering = (k == "f")
		vw.use_as_traction = (k == "r")
		vw.wheel_radius = WHEEL_R
		vw.wheel_rest_length = 0.12
		vw.suspension_travel = 0.10
		vw.suspension_max_force = 6000.0
		vw.suspension_stiffness = 90.0      # = g / (n_wheels * sag): 2 wheels instead of 4
		vw.damping_compression = 0.85
		vw.damping_relaxation = 1.0
		vw.wheel_friction_slip = grip
		add_child(vw)
		wheel_nodes[k] = vw
	_vw_f = wheel_nodes["f"]
	_vw_r = wheel_nodes["r"]

func _build_bike_visual() -> void:
	var zr: float = cfg["zr"]
	_pitch_pivot = Node3D.new()
	_pitch_pivot.position = Vector3(0, 0, zr)
	add_child(_pitch_pivot)
	_lean_pivot = Node3D.new()
	_pitch_pivot.add_child(_lean_pivot)
	_vis = Node3D.new()
	_vis.position = Vector3(0, 0, -zr)
	_lean_pivot.add_child(_vis)
	rider_root = Node3D.new()
	_vis.add_child(rider_root)
	var path: String = cfg["path"]
	var packed: PackedScene = null
	if ResourceLoader.exists(path):
		packed = load(path) as PackedScene
	if packed == null:
		_build_bike_fallback()
		return
	var model := packed.instantiate() as Node3D
	_vis.add_child(model)
	_fork = model.find_child("fork", true, false) as Node3D
	_wheel_f = model.find_child("wheel_f", true, false) as Node3D
	_wheel_r = model.find_child("wheel_r", true, false) as Node3D

func _build_bike_fallback() -> void:
	var m := _mat(Color(0.12, 0.12, 0.14), 0.6, 0.4)
	var bm := MeshInstance3D.new()
	var b := BoxMesh.new()
	b.size = Vector3(0.28, 0.35, 1.5)
	bm.mesh = b
	bm.material_override = m
	bm.position = Vector3(0, 0.6, 0)
	_vis.add_child(bm)
	for z: float in [float(cfg["zf"]), float(cfg["zr"])]:
		var wm := MeshInstance3D.new()
		var c := CylinderMesh.new()
		c.top_radius = WHEEL_R
		c.bottom_radius = WHEEL_R
		c.height = 0.14
		wm.mesh = c
		wm.material_override = _mat(Color(0.03, 0.03, 0.03), 0.0, 0.9)
		wm.rotation_degrees = Vector3(0, 0, 90)
		wm.position = Vector3(0, WHEEL_R, z)
		_vis.add_child(wm)

func _build_bike_lights() -> void:
	spot = SpotLight3D.new()
	spot.position = Vector3(0, 0.88, 1.05)
	spot.rotation_degrees = Vector3(-3, 180, 0)
	spot.spot_range = 42.0
	spot.spot_angle = 30.0
	spot.spot_attenuation = 1.1
	spot.light_energy = 5.0
	spot.light_color = Color(1.0, 0.96, 0.85)
	spot.visible = false
	_vis.add_child(spot)
	tail_light = OmniLight3D.new()
	tail_light.position = Vector3(0, 0.82, -1.0)
	tail_light.light_color = Color(1, 0.05, 0.05)
	tail_light.omni_range = 3.0
	tail_light.light_energy = 0.4
	_vis.add_child(tail_light)

func _build_bike_cams() -> void:
	# 0: rider (over the shoulder), 1: chase, 2: close, 3: free orbit
	var offsets := [Vector3(0, 1.78, -0.7), Vector3(0, 2.1, -4.8), Vector3(2.6, 1.0, -2.8), Vector3(0, 1.8, -4.0)]
	for i in 4:
		var cam := Camera3D.new()
		cam.position = offsets[i]
		cam.fov = 75.0
		cam.far = 700.0
		if i == 0:
			cam.rotation_degrees = Vector3(-6, 180, 0)
		if i == 1:
			cam.rotation_degrees = Vector3(-10, 180, 0)
		if i == 2:
			cam.rotation_degrees.y = 140
		add_child(cam)
		cams.append(cam)
		_cam_base.append(offsets[i])
	cams[cam_index].make_current()

func reset_visual() -> void:
	_wh = 0.0
	_wh_v = 0.0
	_lean = 0.0
	_squat = 0.0
	_steer_vis = 0.0
	wheelie_active = false
	wheelie_dist = 0.0

# throttle: -1..1, steer: +1 = left
func drive(throttle: float, steer: float, braking: bool, delta: float) -> void:
	_thr = throttle
	_steer_cmd = steer
	var kmh := linear_velocity.length() * 3.6
	var v_fwd := linear_velocity.dot(global_transform.basis.z)
	var force := 0.0
	if throttle > 0.0:
		if kmh < top_kmh:
			force = throttle * power * lerpf(1.0, 0.5, clampf(kmh / top_kmh, 0.0, 1.0))
	elif throttle < 0.0:
		if v_fwd > -3.5:
			force = throttle * power * 0.3
	engine_force = force
	if braking:
		brake = 28.0
	elif absf(throttle) < 0.05:
		brake = 5.0 if kmh < 2.0 else 1.2
	else:
		brake = 0.0
	var span := maxf(top_kmh / 6.0, 20.0)
	gear = clampi(int(kmh / span) + 1, 1, 6)
	rpm = 1100.0 + fmod(kmh, span) / span * 5400.0 + absf(throttle) * 450.0
	_freq = 52.0 + (rpm - 900.0) / 6000.0 * 150.0
	if tail_light:
		tail_light.light_energy = 3.0 if braking else 0.4
	if cams.size() > 1:
		cams[1].fov = clampf(70.0 + kmh * 0.15, 70.0, 95.0)

func _physics_process(delta: float) -> void:
	if _showroom:
		return
	var b := global_transform.basis
	var f := b.z
	var kmh := linear_velocity.length() * 3.6
	var v_fwd := linear_velocity.dot(f)
	# ---- auto balance: keep the bike upright around its own forward axis
	var tgt := Vector3.UP - f * Vector3.UP.dot(f)
	if tgt.length() > 0.25:
		var ang := clampf(b.y.signed_angle_to(tgt.normalized(), f), -1.0, 1.0)
		var w := angular_velocity.dot(f)
		apply_torque(f * ((ang * ROLL_KP - w * ROLL_KD) * inertia.z))
	# ---- longitudinal acceleration (for squat / dive and wheelie power)
	var acc := (v_fwd - _prev_v) / maxf(delta, 0.0001)
	_prev_v = v_fwd
	_long_acc = lerpf(_long_acc, clampf(acc, -15.0, 15.0), 1.0 - exp(-8.0 * delta))
	# ---- wheelie: while the button is held, throttle and speed allow it, the front wheel is lifted
	var can_wh := wheelie_input and kmh > WHEELIE_MIN_KMH and kmh < top_kmh * 0.92 and _thr > 0.15 and absf(_lean) < 0.5
	var tgt_wh := 0.0
	if can_wh:
		tgt_wh = clampf(0.50 + (_thr - 0.6) * 0.5 + _long_acc * 0.012, 0.35, 0.95)
	_wh_v += (22.0 * (tgt_wh - _wh) - 7.5 * _wh_v) * delta
	_wh = clampf(_wh + _wh_v * delta, -0.05, 1.05)
	if _wh > 0.12:
		if not wheelie_active:
			wheelie_active = true
			wheelie_dist = 0.0
		wheelie_dist += maxf(v_fwd, 0.0) * delta
	elif wheelie_active and _wh < 0.06:
		wheelie_active = false
		if wheelie_dist > 10.0:
			wheelie_finished.emit(wheelie_dist)
		wheelie_dist = 0.0
	# ---- steering: angle limited so lateral acceleration stays ~8 m/s^2; front wheel in the air barely steers
	var v := maxf(absf(v_fwd), 1.0)
	var lim := clampf(atan(1.6 * 8.0 / (v * v)), 0.02, 0.55)
	if _wh > 0.1:
		lim *= 0.35
	steering = move_toward(steering, clampf(_steer_cmd, -1.0, 1.0) * lim, delta * 3.0)

func _process(delta: float) -> void:
	super._process(delta)
	if _pitch_pivot == null:
		return
	if not _showroom:
		var f := global_transform.basis.z
		var v_fwd := linear_velocity.dot(f)
		var lat := angular_velocity.y * v_fwd            # centripetal acceleration, + = turning left
		var lean_t := clampf(atan(lat / G), -0.7, 0.7) * 1.1
		if absf(v_fwd) < 1.5:
			lean_t = 0.0
		_lean = lerpf(_lean, lean_t, 1.0 - exp(-7.0 * delta))
		var sq_t := clampf(_long_acc * 0.006, -0.07, 0.05)
		_squat = lerpf(_squat, sq_t, 1.0 - exp(-6.0 * delta))
		_spin += v_fwd / WHEEL_R * delta
		_steer_vis = lerpf(_steer_vis, _vw_f.steering if _vw_f else 0.0, 1.0 - exp(-14.0 * delta))
		# rider: tuck in at speed, lean back in a wheelie
		var kmh := absf(v_fwd) * 3.6
		rider_lean = clampf(kmh / 200.0 * 0.2, 0.0, 0.2) - _wh * 0.25
	_pitch_pivot.rotation.x = -(_wh + _squat)
	_lean_pivot.rotation.z = -_lean
	if _fork != null:
		_fork.basis = Basis(cfg["steer_axis"] as Vector3, _steer_vis)
	if _wheel_f != null:
		_wheel_f.rotation.x = fmod(_spin, TAU)
	if _wheel_r != null:
		_wheel_r.rotation.x = fmod(_spin, TAU)
