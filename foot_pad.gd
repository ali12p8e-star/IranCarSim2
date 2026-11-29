class_name FootPad
extends Control
# On-foot controls: floating joystick (left half of the screen) and
# jump / sprint / SIUUU / enter-car buttons (right side). Multi-touch.

signal jump_pressed
signal siu_pressed
signal enter_pressed

var move := Vector2.ZERO     # x: right, y: forward (screen up), length <= 1
var sprint := false
var can_enter := false

var _joy_id := -1
var _joy_center := Vector2.ZERO
var _joy_pos := Vector2.ZERO
var _touches := {}           # finger index -> button name
var _rects := {}
var _t := 0.0
var _sb_idle: StyleBoxFlat
var _sb_down: StyleBoxFlat
var _sb_enter: StyleBoxFlat

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIKit.fill(self)
	resized.connect(_layout)
	Game.settings_changed.connect(_layout)
	_layout()

func set_enabled(v: bool) -> void:
	visible = v
	set_process_input(v)
	set_process(v)
	if not v:
		_joy_id = -1
		_touches.clear()
		move = Vector2.ZERO
		sprint = false
	queue_redraw()

func _joy_radius() -> float:
	return 100.0 * float(Game.settings["btn_scale"])

func _idle_center() -> Vector2:
	return Vector2(size.x * 0.14 + 40.0, size.y - 190.0)

func _layout() -> void:
	_rects.clear()
	var s: float = Game.settings["btn_scale"]
	var a: float = Game.settings["btn_alpha"]
	var m := 26.0
	var w := size.x
	var h := size.y
	var jd := 132.0 * s
	_rects["jump"] = Rect2(w - m - jd, h - m - jd, jd, jd)
	var sd := 108.0 * s
	_rects["sprint"] = Rect2(w - m - jd - 18.0 - sd, h - m - sd, sd, sd)
	var kd := 96.0 * s
	_rects["siu"] = Rect2(w - m - kd - 6.0, h - m - jd - 16.0 - kd, kd, kd)
	var ew := 270.0 * s
	var eh := 88.0 * s
	_rects["enter"] = Rect2(w - m - jd - 18.0 - sd - 24.0 - ew, h - m - eh - 120.0 * s, ew, eh)
	_sb_idle = UIKit.sbox(Color(0.1, 0.12, 0.18, a * 0.85), 200, Color(1, 1, 1, a * 0.5), 3, 0)
	_sb_down = UIKit.sbox(Color(0.15, 0.55, 0.95, minf(1.0, a + 0.2)), 200, Color(1, 1, 1, 0.9), 3, 0)
	_sb_enter = UIKit.sbox(Color(0.1, 0.65, 0.3, 0.92), 28, Color(1, 1, 1, 0.9), 3, 0)
	queue_redraw()

# Which control sits under this screen point? "" = free screen (camera drag).
func classify(p: Vector2) -> String:
	for k: String in _rects:
		if k == "enter" and not can_enter:
			continue
		var rc: Rect2 = _rects[k]
		if rc.grow(10.0).has_point(p):
			return k
	if p.x < size.x * 0.5 and p.y > size.y * 0.22:
		return "joy"
	return ""

func _apply() -> void:
	sprint = _touches.values().has("sprint")
	queue_redraw()

func _update_move() -> void:
	var r := _joy_radius()
	var v := _joy_pos - _joy_center
	if v.length() > r:
		# the stick follows the thumb, so you can swing around without lifting it
		_joy_center = _joy_pos - v.normalized() * r
		v = _joy_pos - _joy_center
	var n := Vector2(v.x, -v.y) / r
	if n.length() < 0.12:
		n = Vector2.ZERO
	move = n.limit_length(1.0)
	queue_redraw()

func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		var te := event as InputEventScreenTouch
		if te.pressed:
			var c := classify(te.position)
			if c == "joy":
				if _joy_id == -1:
					_joy_id = te.index
					_joy_center = te.position
					_joy_pos = te.position
					_update_move()
			elif c != "":
				_touches[te.index] = c
				if c == "jump":
					jump_pressed.emit()
				elif c == "siu":
					siu_pressed.emit()
				elif c == "enter":
					enter_pressed.emit()
				_apply()
		else:
			if te.index == _joy_id:
				_joy_id = -1
				move = Vector2.ZERO
			if _touches.has(te.index):
				_touches.erase(te.index)
				_apply()
			queue_redraw()
	elif event is InputEventScreenDrag:
		var de := event as InputEventScreenDrag
		if de.index == _joy_id:
			_joy_pos = de.position
			_update_move()

func _process(delta: float) -> void:
	_t += delta
	if can_enter:
		queue_redraw()

func _draw() -> void:
	var font := get_theme_default_font()
	var s: float = Game.settings["btn_scale"]
	var a: float = Game.settings["btn_alpha"]
	# joystick
	var r := _joy_radius()
	var base := _joy_center if _joy_id != -1 else _idle_center()
	var knob := base
	if _joy_id != -1:
		knob = _joy_pos
		var off := _joy_pos - base
		if off.length() > r:
			knob = base + off.normalized() * r
	var ga := a if _joy_id != -1 else a * 0.45
	draw_circle(base, r, Color(0.08, 0.1, 0.16, ga * 0.55))
	draw_arc(base, r, 0.0, TAU, 48, Color(1, 1, 1, ga * 0.7), 3.0)
	draw_arc(base, r * 0.45, 0.0, TAU, 32, Color(1, 1, 1, ga * 0.25), 2.0)
	draw_circle(knob, r * 0.42, Color(0.25, 0.6, 1.0, minf(1.0, ga + 0.15)))
	draw_arc(knob, r * 0.42, 0.0, TAU, 32, Color(1, 1, 1, 0.8), 3.0)
	# buttons
	var held := _touches.values()
	var labels := {"jump": "پرش", "sprint": "دویدن", "siu": "SIUUU", "enter": "🚗  سوار شو"}
	for k: String in _rects:
		if k == "enter" and not can_enter:
			continue
		var rc: Rect2 = _rects[k]
		var down: bool = held.has(k)
		var sb := _sb_idle
		if k == "enter":
			sb = _sb_enter
			var pulse := 1.0 + 0.04 * sin(_t * 7.0)
			var c2 := rc.get_center()
			rc = Rect2(c2 - rc.size * pulse / 2.0, rc.size * pulse)
		elif down:
			sb = _sb_down
		draw_style_box(sb, rc)
		var fs := int(30.0 * s) if k != "siu" else int(24.0 * s)
		if k == "enter":
			fs = int(32.0 * s)
		var txt: String = labels[k]
		var ts := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var base_y := rc.position.y + rc.size.y / 2.0 + (font.get_ascent(fs) - font.get_descent(fs)) / 2.0
		draw_string(font, Vector2(rc.position.x + (rc.size.x - ts.x) / 2.0, base_y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
