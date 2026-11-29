class_name Ronaldo
extends CharacterBody3D
# Cristiano Ronaldo on foot: capsule physics, chase camera and a procedural
# walk / run / jump / SIUUU animation applied directly to the rig's bones
# (the downloaded model has a skeleton but no animation clips).
# Convention (same as the cars): the character's front is +Z.
#
# Animation tuning lives in _animate() - all angles are in radians.

signal mount_done
signal dismount_done

const MODEL_PATH := "res://models/ronaldo.glb"
const HEIGHT_M := 1.86
const MODEL_H_RATIO := 1.119   # full model height / (head bone -> toe bone) height
const SOLE_RATIO := 0.0208     # toe-bone height above the sole / full height
const WALK_SPEED := 1.7
const RUN_SPEED := 5.8
const SPRINT_MULT := 1.45
const GRAVITY := 24.0
const JUMP_V := 7.2
const SIU_TIME := 1.9
const MOUNT_T := 1.6
const DISMOUNT_T := 1.3
const ANKLE_H := 0.09
const RIDE_LEAN := 1.15       # torso lean (rad) when seated on the bike

# lower-case fragments used to find the rig's bones (Valve biped naming)
const BONE_PATTERNS := {
	"pelvis": "pelvis", "spine": "spine_0", "spine2": "spine2_", "head": "head",
	"r_thigh": "r_thigh", "r_calf": "r_calf", "r_foot": "r_foot", "r_toe": "r_toe",
	"l_thigh": "l_thigh", "l_calf": "l_calf", "l_foot": "l_foot",
	"r_arm": "r_upperarm", "r_fore": "r_forearm",
	"l_arm": "l_upperarm", "l_fore": "l_forearm",
	"r_hand": "r_hand", "l_hand": "l_hand", "l_toe": "l_toe",
}

var active := true
var move_input := Vector2.ZERO   # x: right, y: forward (relative to the camera)
var sprint := false
var want_jump := false
var exclude_rids: Array[RID] = []
var cam: Camera3D
var cam_yaw := 0.0
var cam_pitch := 0.3
var cam_dist := 4.4
var model_root: Node3D
var skel: Skeleton3D
var rig_ok := false

var _bone := {}
var _order: Array[int] = []
var _rest_basis: Array[Basis] = []
var _rest_pos: Array[Vector3] = []
var _cur_g: Array[Basis] = []
var _deltas := {}
var _pelvis := -1
var _up := Vector3.UP
var _fwd := Vector3.FORWARD
var _right := Vector3.RIGHT
var _leg_len := 31.0
var _bob := 0.0
var _phase := 0.0
var _t := 0.0
var _air := 0.0
var _siu := -1.0
var _orbit_idle := 99.0
var _cam_rig: Node3D
var _cam_d := 4.4
var _cam_target_d := 4.4
var _focus := Vector3.ZERO

# ---- riding a bike
# ride_state: 0 none, 1 walking to the bike, 2 mounting, 3 riding, 4 dismounting
var ride_state := 0
var anim_lock := false
var _bike: PlayerCar
var _home: Node
var _rt := 0.0
var _walk_t := 0.0
var _walk_dur := 0.5
var _start_pos := Vector3.ZERO
var _start_yaw := 0.0
var _cur_p: Array[Vector3] = []
var _ik := {}
var _aim := {}
var _pel_local := Vector3.ZERO
var _g2s := Transform3D.IDENTITY
var _ride_lean_s := 0.0

func _ready() -> void:
	floor_max_angle = deg_to_rad(65.0)   # lets the capsule roll up kerbs
	floor_snap_length = 0.45
	floor_stop_on_slope = true
	max_slides = 6
	var col := CollisionShape3D.new()
	var cs := CapsuleShape3D.new()
	cs.radius = 0.34
	cs.height = 1.78
	col.shape = cs
	col.position = Vector3(0, 0.89, 0)
	add_child(col)
	_build_model()
	_build_blob()
	_build_camera()

# ------------------------------------------------------------ public api
func set_active(a: bool) -> void:
	active = a
	visible = a or ride_state == 3
	collision_layer = 1 if (a and not anim_lock) else 0
	collision_mask = 1 if (a and not anim_lock) else 0
	velocity = Vector3.ZERO
	move_input = Vector2.ZERO
	_siu = -1.0
	if a and cam != null:
		cam.make_current()

func teleport(p: Vector3) -> void:
	global_position = p
	velocity = Vector3.ZERO
	_focus = p + Vector3(0, 1.45, 0)
	if _cam_rig != null:
		_cam_rig.global_position = _focus

func face_dir(d: Vector3) -> void:
	if Vector2(d.x, d.z).length() > 0.01:
		rotation.y = atan2(d.x, d.z)

func set_view(dir: Vector3) -> void:
	if Vector2(dir.x, dir.z).length() > 0.01:
		cam_yaw = atan2(-dir.x, -dir.z)

func jump() -> void:
	if anim_lock or ride_state != 0:
		return
	want_jump = true

func celebrate() -> void:
	if _siu >= 0.0 or not active or anim_lock or ride_state != 0:
		return
	_siu = 0.0
	velocity.y = JUMP_V * 1.15

func orbit(dx: float, dy: float) -> void:
	cam_yaw -= dx * 0.006
	cam_pitch = clampf(cam_pitch + dy * 0.004, 0.02, 1.2)
	_orbit_idle = 0.0

# ------------------------------------------------------------ build
func _find_skel(n: Node) -> Skeleton3D:
	if n is Skeleton3D:
		return n as Skeleton3D
	for c in n.get_children():
		var r := _find_skel(c)
		if r != null:
			return r
	return null

func _build_model() -> void:
	model_root = Node3D.new()
	add_child(model_root)
	var packed: PackedScene = null
	if ResourceLoader.exists(MODEL_PATH):
		packed = load(MODEL_PATH) as PackedScene
	if packed == null:
		_build_fallback()
		return
	var inst := packed.instantiate() as Node3D
	model_root.add_child(inst)
	skel = _find_skel(inst)
	if skel == null:
		model_root.scale = Vector3.ONE * 0.026
		return
	_setup_rig(inst)

func _grest(key: String) -> Transform3D:
	return skel.get_bone_global_rest(int(_bone[key]))

func _setup_rig(inst: Node3D) -> void:
	var n := skel.get_bone_count()
	for key: String in BONE_PATTERNS:
		var pat: String = BONE_PATTERNS[key]
		for i in n:
			if skel.get_bone_name(i).to_lower().contains(pat):
				_bone[key] = i
				break
	for key: String in BONE_PATTERNS:
		if not _bone.has(key):
			push_warning("Ronaldo rig: bone not found for '%s'" % key)
			model_root.scale = Vector3.ONE * 0.026
			return
	_pelvis = int(_bone["pelvis"])
	_rest_basis.resize(n)
	_rest_pos.resize(n)
	_cur_g.resize(n)
	for i in n:
		var r := skel.get_bone_rest(i)
		_rest_basis[i] = r.basis.orthonormalized()
		_rest_pos[i] = r.origin
	var queue: Array[int] = []
	for i in n:
		if skel.get_bone_parent(i) == -1:
			queue.append(i)
	_order.clear()
	while not queue.is_empty():
		var b: int = queue.pop_front()
		_order.append(b)
		for c in skel.get_bone_children(b):
			queue.append(c)
	# body axes, measured from the rest pose (skeleton space)
	var pel := _grest("pelvis").origin
	var head := _grest("head").origin
	var toe := _grest("r_toe").origin
	_up = (head - pel).normalized()
	var rv := _grest("r_thigh").origin - _grest("l_thigh").origin
	rv -= _up * rv.dot(_up)
	_right = rv.normalized()
	_fwd = _up.cross(_right).normalized()
	_leg_len = (_grest("r_thigh").origin - _grest("r_foot").origin).length()
	# scale to a real height, turn the model so it faces +Z, put the soles on the ground
	var s2i := inst.global_transform.affine_inverse() * skel.global_transform
	var f_inst := s2i.basis * _fwd
	f_inst.y = 0.0
	var yaw_fix := 0.0
	if f_inst.length() > 0.01:
		yaw_fix = -atan2(f_inst.x, f_inst.z)
	var h_bones := (head - toe).dot(_up)
	var unit := (s2i.basis * _up).length()
	var sc := HEIGHT_M / maxf(h_bones * unit * MODEL_H_RATIO, 0.001)
	model_root.scale = Vector3.ONE * sc
	model_root.rotation.y = yaw_fix
	var toe_y := (s2i * toe).y
	model_root.position.y = -(toe_y * sc - SOLE_RATIO * HEIGHT_M)
	_cur_p.resize(n)
	_pel_local = to_local(skel.to_global(_grest("pelvis").origin))
	rig_ok = true

func _build_fallback() -> void:
	var skin := StandardMaterial3D.new()
	skin.albedo_color = Color(0.85, 0.65, 0.5)
	var shirt := StandardMaterial3D.new()
	shirt.albedo_color = Color(0.95, 0.8, 0.1)
	var body := MeshInstance3D.new()
	var cm := CapsuleMesh.new()
	cm.radius = 0.27
	cm.height = 1.45
	body.mesh = cm
	body.material_override = shirt
	body.position = Vector3(0, 0.95, 0)
	model_root.add_child(body)
	var hd := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.15
	sm.height = 0.3
	hd.mesh = sm
	hd.material_override = skin
	hd.position = Vector3(0, 1.72, 0)
	model_root.add_child(hd)

func _build_blob() -> void:
	var g := Gradient.new()
	g.colors = PackedColorArray([Color(0, 0, 0, 0.55), Color(0, 0, 0, 0.0)])
	g.offsets = PackedFloat32Array([0.0, 1.0])
	var gt := GradientTexture2D.new()
	gt.gradient = g
	gt.fill = GradientTexture2D.FILL_RADIAL
	gt.fill_from = Vector2(0.5, 0.5)
	gt.fill_to = Vector2(1.0, 0.5)
	gt.width = 64
	gt.height = 64
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_texture = gt
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	m.disable_receive_shadows = true
	var q := QuadMesh.new()
	q.size = Vector2(1.2, 1.2)
	var mi := MeshInstance3D.new()
	mi.mesh = q
	mi.material_override = m
	mi.rotation_degrees = Vector3(-90, 0, 0)
	mi.position = Vector3(0, 0.04, 0)
	mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(mi)

func _build_camera() -> void:
	_cam_rig = Node3D.new()
	_cam_rig.top_level = true
	add_child(_cam_rig)
	cam = Camera3D.new()
	cam.fov = 68.0
	cam.near = 0.1
	cam.far = 700.0
	_cam_rig.add_child(cam)
	_focus = global_position + Vector3(0, 1.45, 0)
	_cam_rig.global_position = _focus

# ------------------------------------------------------------ loop
func _update_cam_collision() -> void:
	var from := _cam_rig.global_position
	var back := _cam_rig.global_transform.basis.z
	var ex: Array[RID] = []
	ex.append(get_rid())
	for r in exclude_rids:
		ex.append(r)
	var q := PhysicsRayQueryParameters3D.create(from, from + back * (cam_dist + 0.3), 1, ex)
	var hit := get_world_3d().direct_space_state.intersect_ray(q)
	if hit.is_empty():
		_cam_target_d = cam_dist
	else:
		var hp: Vector3 = hit["position"]
		_cam_target_d = clampf(from.distance_to(hp) - 0.3, 0.7, cam_dist)

func _physics_process(delta: float) -> void:
	if not active:
		return
	_update_cam_collision()
	if anim_lock:
		return
	var mag := clampf(move_input.length(), 0.0, 1.0)
	if _siu >= 0.0:
		_siu += delta
		if _siu < 0.6:
			rotation.y += PI * delta / 0.6
		if _siu > SIU_TIME:
			_siu = -1.0
		mag = 0.0
	var want := Vector3.ZERO
	var spd := 0.0
	if mag > 0.08:
		var f := Vector3(-sin(cam_yaw), 0.0, -cos(cam_yaw))
		var r := Vector3(cos(cam_yaw), 0.0, -sin(cam_yaw))
		var d := f * move_input.y + r * move_input.x
		if d.length() > 0.001:
			want = d.normalized()
		if mag < 0.4:
			spd = lerpf(0.9, WALK_SPEED, mag / 0.4)
		else:
			spd = lerpf(WALK_SPEED, RUN_SPEED, clampf((mag - 0.4) / 0.5, 0.0, 1.0))
		if sprint:
			spd = RUN_SPEED * SPRINT_MULT
	var hv := Vector2(velocity.x, velocity.z)
	var target := Vector2(want.x, want.z) * spd
	hv = hv.move_toward(target, (34.0 if is_on_floor() else 10.0) * delta)
	velocity.x = hv.x
	velocity.z = hv.y
	if is_on_floor():
		if velocity.y < 0.0:
			velocity.y = 0.0
		if want_jump and _siu < 0.0:
			velocity.y = JUMP_V
	else:
		velocity.y -= GRAVITY * delta
	want_jump = false
	move_and_slide()
	if want != Vector3.ZERO:
		rotation.y = lerp_angle(rotation.y, atan2(want.x, want.z), 1.0 - exp(-14.0 * delta))

func _process(delta: float) -> void:
	_ride_tick(delta)
	if ride_state == 3 and not active:
		_t += delta
		_animate_ride(delta)
		return
	if not active:
		return
	_t += delta
	_orbit_idle += delta
	_focus = _focus.lerp(global_position + Vector3(0, 1.45, 0), 1.0 - exp(-16.0 * delta))
	_cam_d = lerpf(_cam_d, _cam_target_d, 1.0 - exp(-10.0 * delta))
	_cam_rig.global_position = _focus
	_cam_rig.rotation = Vector3(-cam_pitch, cam_yaw, 0.0)
	cam.position = Vector3(0, 0, _cam_d)
	_animate(delta)

# ------------------------------------------------------------ procedural animation
func _pose_bone(key: String, b: Basis) -> void:
	_deltas[int(_bone[key])] = b

func _animate(delta: float) -> void:
	if not rig_ok:
		return
	if ride_state >= 2:
		_animate_ride(delta)
		return
	_ik.clear()
	_aim.clear()
	var v := Vector2(velocity.x, velocity.z).length()
	var grounded := is_on_floor() or ride_state == 1
	_air = move_toward(_air, 0.0 if grounded else 1.0, delta * (9.0 if grounded else 12.0))
	var ground_w := 1.0 - _air
	var mw := clampf(v / 1.1, 0.0, 1.0)              # 0 idle .. 1 moving
	var rk := clampf((v - 2.4) / 3.4, 0.0, 1.0)      # 0 walk .. 1 full run
	if grounded and v > 0.12:
		_phase += delta * clampf(v * lerpf(3.5, 2.7, rk), 2.5, 19.0)
	var siu_w := 0.0
	if _siu >= 0.0:
		siu_w = smoothstep(0.0, 0.2, _siu)
	var s := sin(_phase)
	var c := cos(_phase)
	var amp := lerpf(0.40, 0.92, rk) * mw * ground_w
	var knee := lerpf(0.55, 1.55, rk) * mw * ground_w
	var th_r := amp * s
	var th_l := -amp * s
	var kn_r := 0.04 + knee * maxf(0.0, c)
	var kn_l := 0.04 + knee * maxf(0.0, -c)
	# in the air: legs tucked / one knee up
	th_r = lerpf(th_r, 0.7, _air)
	th_l = lerpf(th_l, -0.25, _air)
	kn_r = lerpf(kn_r, 1.1, _air)
	kn_l = lerpf(kn_l, 0.5, _air)
	var spread := 0.22 * siu_w
	var arm_amp := lerpf(0.30, 0.95, rk) * mw * ground_w
	var elbow := 0.14 + lerpf(0.1, 1.3, rk) * mw
	var arm_down := lerpf(0.55, 0.05, _air)
	arm_down = lerpf(arm_down, -0.3, siu_w)
	var lean := lerpf(0.02, 0.2, rk) * mw * ground_w
	lean = lerpf(lean, -0.16, siu_w)   # chest out, leaning back
	for k in _bone:
		_deltas[int(_bone[k])] = Basis.IDENTITY
	_pose_bone("r_thigh", Basis(_right, th_r) * Basis(_fwd, -spread))
	_pose_bone("l_thigh", Basis(_right, th_l) * Basis(_fwd, spread))
	_pose_bone("r_calf", Basis(_right, -kn_r))
	_pose_bone("l_calf", Basis(_right, -kn_l))
	_pose_bone("r_foot", Basis(_right, -(th_r - kn_r) * 0.8 * ground_w))
	_pose_bone("l_foot", Basis(_right, -(th_l - kn_l) * 0.8 * ground_w))
	var sw := arm_amp * s * ground_w
	_pose_bone("r_arm", Basis(_right, -sw) * Basis(_fwd, arm_down))
	_pose_bone("l_arm", Basis(_right, sw) * Basis(_fwd, -arm_down))
	_pose_bone("r_fore", Basis(_right, elbow * (1.0 - siu_w * 0.8)))
	_pose_bone("l_fore", Basis(_right, elbow * (1.0 - siu_w * 0.8)))
	var breathe := 0.012 * sin(_t * 1.7)
	_pose_bone("spine", Basis(_right, -lean * 0.5 + breathe) * Basis(_up, -0.1 * s * mw * rk))
	_pose_bone("spine2", Basis(_right, -lean * 0.5 - breathe) * Basis(_up, -0.2 * s * mw * rk))
	_pose_bone("pelvis", Basis(_up, 0.14 * s * mw * (0.4 + rk)))
	_pose_bone("head", Basis(_right, lean * 0.7 - siu_w * 0.1) * Basis(_up, 0.12 * s * mw * rk))
	var drop := _leg_len * (1.0 - cos(maxf(absf(th_r), absf(th_l)))) * 0.75 * ground_w
	_bob = -drop
	_apply_pose()

func _aim_delta(i: int, child: int, pg: Basis, want: Vector3) -> Basis:
	var u_pre := (pg * _rest_basis[i]) * _rest_pos[child]
	if u_pre.length() < 0.00001 or want.length() < 0.00001:
		return Basis.IDENTITY
	return Basis(Quaternion(u_pre.normalized(), want.normalized()))

# two-bone IK (arm / leg) in skeleton space: bone `a` = upper, e["b"] = lower, e["e"] = end bone
func _solve_ik(a: int, pg: Basis, pos: Vector3) -> void:
	var e: Dictionary = _ik[a]
	var b: int = e["b"]
	var hnd: int = e["e"]
	var l1 := _rest_pos[b].length()
	var l2 := _rest_pos[hnd].length()
	var tp: Vector3 = _g2s * (e["T"] as Vector3)
	var hw: float = e.get("hw", 0.0)
	if hw > 0.0:
		tp = tp.lerp(pos + _g2s.basis * (e["hang"] as Vector3), hw)
	var pole := (_g2s.basis * (e["pole"] as Vector3)).normalized()
	var to_t := tp - pos
	var dist := clampf(to_t.length(), 0.001, (l1 + l2) * 0.998)
	var dir := to_t.normalized() if to_t.length() > 0.0001 else -_up
	var ad := (l1 * l1 - l2 * l2 + dist * dist) / (2.0 * dist)
	var h := sqrt(maxf(l1 * l1 - ad * ad, 0.0))
	var pp := pole - dir * pole.dot(dir)
	if pp.length() < 0.001:
		pp = dir.cross(_up)
	pp = pp.normalized()
	var mid := pos + dir * ad + pp * h
	_deltas[a] = _aim_delta(a, b, pg, mid - pos)
	_aim[b] = {"child": hnd, "target": pos + dir * dist}

func _apply_pose() -> void:
	_g2s = skel.global_transform.affine_inverse()
	for i in _order:
		var p := skel.get_bone_parent(i)
		var pg := Basis.IDENTITY
		var pp := Vector3.ZERO
		if p >= 0:
			pg = _cur_g[p]
			pp = _cur_p[p]
		var pos := pp + pg * _rest_pos[i]
		if i == _pelvis:
			pos += _up * _bob
		if _ik.has(i):
			_solve_ik(i, pg, pos)
		elif _aim.has(i):
			var en: Dictionary = _aim[i]
			var want: Vector3
			if en.has("dir"):
				want = en["dir"]
			else:
				want = (en["target"] as Vector3) - pos
			_deltas[i] = _aim_delta(i, int(en["child"]), pg, want)
		var loc := _rest_basis[i]
		if _deltas.has(i):
			var d: Basis = _deltas[i]
			loc = (pg.inverse() * d * pg) * _rest_basis[i]
			skel.set_bone_pose_rotation(i, loc.orthonormalized().get_rotation_quaternion())
		_cur_g[i] = pg * loc
		_cur_p[i] = pos
		if i == _pelvis:
			skel.set_bone_pose_position(i, _rest_pos[i] + pg.inverse() * (_up * _bob))

# ------------------------------------------------------------ riding a bike
# All positions below are in the bike's frame (front +Z, left +X, origin on the ground).
func begin_mount(bike: PlayerCar) -> void:
	if not rig_ok or bike.rider_root == null or ride_state != 0:
		return
	_bike = bike
	_home = get_parent()
	anim_lock = true
	velocity = Vector3.ZERO
	collision_layer = 0
	collision_mask = 0
	reparent(bike.rider_root, true)
	_start_pos = position
	_start_yaw = rotation.y
	var tg := _ride_targets(0.0)
	var dest: Vector3 = (tg["pelvis"] as Vector3) - Basis(Vector3.UP, float(tg["yaw"])) * _pel_local
	_walk_dur = clampf(Vector2(dest.x - _start_pos.x, dest.z - _start_pos.z).length() / 2.2, 0.3, 1.3)
	_walk_t = 0.0
	ride_state = 1

func begin_dismount(bike: PlayerCar) -> void:
	if not rig_ok or ride_state != 3:
		return
	_bike = bike
	anim_lock = true
	collision_layer = 0
	collision_mask = 0
	velocity = Vector3.ZERO
	_rt = 1.0
	ride_state = 4

# instantly seat the rider (race / parking modes start on the bike)
func snap_to_ride(bike: PlayerCar) -> void:
	if not rig_ok or bike.rider_root == null:
		return
	_bike = bike
	if ride_state == 0:
		_home = get_parent()
		reparent(bike.rider_root, true)
	ride_state = 3
	_rt = 1.0
	anim_lock = false
	active = false
	visible = true
	collision_layer = 0
	collision_mask = 0
	_animate_ride(0.0)

func _ride_tick(delta: float) -> void:
	match ride_state:
		1:
			_walk_t += delta / _walk_dur
			var k := smoothstep(0.0, 1.0, minf(_walk_t, 1.0))
			var tg := _ride_targets(0.0)
			var yaw_t: float = tg["yaw"]
			var dest: Vector3 = (tg["pelvis"] as Vector3) - Basis(Vector3.UP, yaw_t) * _pel_local
			var pos := _start_pos.lerp(dest, k)
			position = pos
			rotation = Vector3(0.0, lerp_angle(_start_yaw, yaw_t, k), 0.0)
			velocity = Vector3(Vector2(dest.x - _start_pos.x, dest.z - _start_pos.z).length() / _walk_dur * (1.0 - k * 0.5), 0.0, 0.0)
			if _walk_t >= 1.0:
				velocity = Vector3.ZERO
				_rt = 0.0
				ride_state = 2
		2:
			_rt = minf(_rt + delta / MOUNT_T, 1.0)
			if _rt >= 1.0:
				ride_state = 3
				anim_lock = false
				mount_done.emit()
		4:
			_rt = maxf(_rt - delta / DISMOUNT_T, 0.0)
			if _rt <= 0.0:
				_finish_dismount()

func _finish_dismount() -> void:
	ride_state = 0
	_ik.clear()
	_aim.clear()
	reparent(_home, true)
	var fwd := global_transform.basis.z
	var yaw := atan2(fwd.x, fwd.z)
	var gp := global_position
	global_transform = Transform3D(Basis(Vector3.UP, yaw), gp + Vector3(0, 0.06, 0))
	velocity = Vector3.ZERO
	anim_lock = false
	collision_layer = 1
	collision_mask = 1
	_bike = null
	dismount_done.emit()

func _kf(keys: Array, t: float) -> Vector3:
	if t <= float((keys[0] as Array)[0]):
		return (keys[0] as Array)[1]
	for i in range(1, keys.size()):
		var a: Array = keys[i - 1]
		var b: Array = keys[i]
		if t <= float(b[0]):
			var k := smoothstep(0.0, 1.0, (t - float(a[0])) / (float(b[0]) - float(a[0])))
			return (a[1] as Vector3).lerp(b[1], k)
	return (keys[keys.size() - 1] as Array)[1]

# Target pose for mount progress t (0 = standing at the bike's left side, 1 = seated).
func _ride_targets(t: float) -> Dictionary:
	var c: Dictionary = _bike.cfg
	var seat: Vector3 = c["seat"]
	var grip_l: Vector3 = c["grip_l"]
	var grip_r: Vector3 = c["grip_r"]
	var peg_l: Vector3 = c["peg_l"]
	var peg_r: Vector3 = c["peg_r"]
	var ph := _pel_local.y
	var sit := Vector3(0.0, seat.y + 0.11, seat.z)
	var wrist := Vector3(0.0, 0.02, -0.05)
	var ank := Vector3(0.0, 0.095, -0.08)
	var sz := seat.z
	var out := {}
	out["pelvis"] = _kf([[0.0, Vector3(0.72, ph, sz + 0.05)], [0.35, Vector3(0.64, ph, sz + 0.05)],
		[0.62, Vector3(0.30, ph + 0.10, sz + 0.02)], [0.86, Vector3(0.07, sit.y + 0.05, sz)], [1.0, sit]], t)
	out["yaw"] = lerpf(-PI * 0.5, 0.0, smoothstep(0.45, 0.92, t))
	out["lean"] = lerpf(0.12, RIDE_LEAN, smoothstep(0.5, 1.0, t))
	out["lf"] = _kf([[0.0, Vector3(0.66, ANKLE_H, sz + 0.24)], [0.7, Vector3(0.66, ANKLE_H, sz + 0.24)],
		[0.88, peg_l + ank + Vector3(0.05, 0.12, 0.0)], [1.0, peg_l + ank]], t)
	out["rf"] = _kf([[0.0, Vector3(0.66, ANKLE_H, sz - 0.22)], [0.3, Vector3(0.66, ANKLE_H, sz - 0.22)],
		[0.5, Vector3(0.42, 0.70, sz - 0.50)], [0.64, Vector3(0.10, 1.12, sz - 0.62)],
		[0.80, Vector3(-0.28, 0.85, sz - 0.30)], [1.0, peg_r + ank]], t)
	out["lh"] = _kf([[0.0, Vector3(0.32, seat.y + 0.20, sz + 0.28)], [0.62, Vector3(0.32, seat.y + 0.20, sz + 0.28)],
		[0.92, grip_l + wrist], [1.0, grip_l + wrist]], t)
	out["rh"] = grip_r + wrist
	out["lh_w"] = 1.0 - smoothstep(0.0, 0.2, t)
	out["rh_w"] = 1.0 - smoothstep(0.5, 0.9, t)
	return out

func _animate_ride(delta: float) -> void:
	if not rig_ok or _bike == null or _bike.rider_root == null:
		return
	var tg := _ride_targets(_rt)
	var yaw: float = tg["yaw"]
	var yb := Basis(Vector3.UP, yaw)
	if ride_state >= 2:
		transform = Transform3D(yb, (tg["pelvis"] as Vector3) - yb * _pel_local)
	_g2s = skel.global_transform.affine_inverse()
	var mount := _bike.rider_root.global_transform
	var seated := smoothstep(0.7, 1.0, _rt)
	_ride_lean_s = lerpf(_ride_lean_s, _bike.rider_lean, 1.0 - exp(-5.0 * delta)) if delta > 0.0 else _bike.rider_lean
	var lean: float = float(tg["lean"]) + _ride_lean_s * seated
	for k in _bone:
		_deltas[int(_bone[k])] = Basis.IDENTITY
	_pose_bone("pelvis", Basis(_right, -lean * 0.25))
	_pose_bone("spine", Basis(_right, -lean * 0.40))
	_pose_bone("spine2", Basis(_right, -lean * 0.35))
	_pose_bone("head", Basis(_right, lean * 0.85))
	_ik.clear()
	_aim.clear()
	var hang := yb * Vector3(0.0, -0.64, 0.10)
	var kn_f := Vector3(0.4, 0.35, 1.0)
	_ik[int(_bone["l_arm"])] = {"b": int(_bone["l_fore"]), "e": int(_bone["l_hand"]), "T": mount * (tg["lh"] as Vector3),
		"pole": mount.basis * Vector3(0.8, -0.3, -0.2), "hw": float(tg["lh_w"]), "hang": mount.basis * hang}
	_ik[int(_bone["r_arm"])] = {"b": int(_bone["r_fore"]), "e": int(_bone["r_hand"]), "T": mount * (tg["rh"] as Vector3),
		"pole": mount.basis * Vector3(-0.8, -0.3, -0.2), "hw": float(tg["rh_w"]), "hang": mount.basis * hang}
	_ik[int(_bone["l_thigh"])] = {"b": int(_bone["l_calf"]), "e": int(_bone["l_foot"]), "T": mount * (tg["lf"] as Vector3),
		"pole": mount.basis * kn_f}
	_ik[int(_bone["r_thigh"])] = {"b": int(_bone["r_calf"]), "e": int(_bone["r_foot"]), "T": mount * (tg["rf"] as Vector3),
		"pole": mount.basis * Vector3(-kn_f.x, kn_f.y, kn_f.z)}
	var toe_dir := _g2s.basis * (mount.basis * (yb * Vector3(0.0, -0.15, 1.0)))
	_aim[int(_bone["l_foot"])] = {"child": int(_bone["l_toe"]), "dir": toe_dir}
	_aim[int(_bone["r_foot"])] = {"child": int(_bone["r_toe"]), "dir": toe_dir}
	_bob = 0.0
	_apply_pose()
