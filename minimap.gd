class_name MiniMap
extends Control
# Rotating mini-map: forward is always up.

var car: Node3D
var car2: Node3D   # parked car marker while the player is on foot
var targets: Array = []
var target_index := 0
var coins: Array = []
var radius_m := 230.0
const N := 5
const STEP := 80.0
const EXTENT := 440.0

func _ready() -> void:
	clip_contents = true
	mouse_filter = Control.MOUSE_FILTER_IGNORE

func _process(_d: float) -> void:
	queue_redraw()

func _m(p: Vector3, cp: Vector3, f: Vector3, r: Vector3, k: float) -> Vector2:
	var d := p - cp
	return size / 2.0 + Vector2(d.dot(r), -d.dot(f)) * k

func _draw() -> void:
	if car == null or not is_instance_valid(car):
		return
	var half := size / 2.0
	var k := half.x / radius_m
	draw_rect(Rect2(Vector2.ZERO, size), Color(0.05, 0.07, 0.1, 0.8))
	var f := car.global_transform.basis.z
	f.y = 0.0
	if f.length() < 0.01:
		f = Vector3(0, 0, 1)
	f = f.normalized()
	var r := f.cross(Vector3.UP)
	var cp := car.global_position
	var road_col := Color(0.38, 0.4, 0.46)
	for i in range(-N, N + 1):
		var p := float(i) * STEP
		draw_line(_m(Vector3(p, 0, -EXTENT), cp, f, r, k), _m(Vector3(p, 0, EXTENT), cp, f, r, k), road_col, 14.0 * k)
		draw_line(_m(Vector3(-EXTENT, 0, p), cp, f, r, k), _m(Vector3(EXTENT, 0, p), cp, f, r, k), road_col, 14.0 * k)
	for c in coins:
		if is_instance_valid(c):
			var cm := _m((c as Node3D).global_position, cp, f, r, k)
			if Rect2(Vector2.ZERO, size).has_point(cm):
				draw_circle(cm, 3.0, Color(1, 0.85, 0.2))
	var maxr := half.x - 12.0
	for i in range(target_index, mini(target_index + 2, targets.size())):
		var m := _m(targets[i], cp, f, r, k)
		var off := m - half
		if off.length() > maxr:
			m = half + off.normalized() * maxr
		if i == target_index:
			draw_circle(m, 9.0, Color(0.2, 1.0, 0.5, 0.9))
			draw_arc(m, 12.0, 0.0, TAU, 20, Color.WHITE, 2.0)
		else:
			draw_circle(m, 5.0, Color(1, 1, 1, 0.6))
	if car2 != null and is_instance_valid(car2):
		var cm2 := _m(car2.global_position, cp, f, r, k)
		var off2 := cm2 - half
		if off2.length() > maxr:
			cm2 = half + off2.normalized() * maxr
		draw_rect(Rect2(cm2 - Vector2(8, 8), Vector2(16, 16)), Color(0.2, 0.6, 1.0))
		draw_rect(Rect2(cm2 - Vector2(8, 8), Vector2(16, 16)), Color.WHITE, false, 2.0)
	draw_colored_polygon(PackedVector2Array([half + Vector2(0, -12), half + Vector2(9, 10), half + Vector2(0, 5), half + Vector2(-9, 10)]), Color(1, 0.85, 0.2))
	draw_rect(Rect2(Vector2.ZERO, size), Color(1, 1, 1, 0.35), false, 3.0)
