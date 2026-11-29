class_name TouchPad
extends Control
# Multi-touch driving controls: steer left/right, gas, brake, reverse toggle.

var steer := 0.0     # +1 = left
var gas := 0.0
var brake := false
var reverse := false
var wheelie := false
var bike_mode := false

var _touches := {}
var _rects := {}
var _sb_idle: StyleBoxFlat
var _sb_down: StyleBoxFlat

func _ready() -> void:
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	UIKit.fill(self)
	resized.connect(_layout)
	Game.settings_changed.connect(_layout)
	_layout()

func set_enabled(v: bool) -> void:
	visible = v
	set_process_input(v)
	if not v:
		_touches.clear()
		steer = 0.0
		gas = 0.0
		brake = false
		wheelie = false
	queue_redraw()

func set_bike_mode(v: bool) -> void:
	bike_mode = v
	_layout()

func toggle_reverse() -> void:
	reverse = not reverse
	queue_redraw()

func _layout() -> void:
	_rects.clear()
	var s: float = Game.settings["btn_scale"]
	var a: float = Game.settings["btn_alpha"]
	var m := 26.0
	var w := size.x
	var h := size.y
	if int(Game.settings["ctrl"]) == 0:
		var bw := 150.0 * s
		var bh := 125.0 * s
		_rects["l"] = Rect2(m, h - m - bh, bw, bh)
		_rects["r"] = Rect2(m + bw + 18.0, h - m - bh, bw, bh)
	var gw := 150.0 * s
	var gh := 230.0 * s
	_rects["gas"] = Rect2(w - m - gw, h - m - gh, gw, gh)
	var kw := 140.0 * s
	var kh := 150.0 * s
	_rects["brake"] = Rect2(w - m - gw - 18.0 - kw, h - m - kh, kw, kh)
	_rects["rev"] = Rect2(w - m - gw - 18.0 - kw, h - m - kh - 14.0 - 80.0 * s, kw, 80.0 * s)
	if bike_mode:
		_rects["wh"] = Rect2(w - m - gw, h - m - gh - 14.0 - 96.0 * s, gw, 96.0 * s)
	_sb_idle = UIKit.sbox(Color(0.1, 0.12, 0.18, a * 0.85), 26, Color(1, 1, 1, a * 0.5), 3, 0)
	_sb_down = UIKit.sbox(Color(0.15, 0.55, 0.95, minf(1.0, a + 0.2)), 26, Color(1, 1, 1, 0.9), 3, 0)
	queue_redraw()

func _hit(p: Vector2) -> String:
	for k in _rects:
		var rc: Rect2 = _rects[k]
		if rc.grow(10.0).has_point(p):
			return k
	return ""

func _apply() -> void:
	var vals := _touches.values()
	steer = 0.0
	if vals.has("l"):
		steer += 1.0
	if vals.has("r"):
		steer -= 1.0
	gas = 1.0 if vals.has("gas") else 0.0
	brake = vals.has("brake")
	wheelie = vals.has("wh")
	queue_redraw()

func _input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		var te := event as InputEventScreenTouch
		if te.pressed:
			var b := _hit(te.position)
			if b != "":
				_touches[te.index] = b
				if b == "rev":
					reverse = not reverse
				_apply()
		elif _touches.has(te.index):
			_touches.erase(te.index)
			_apply()
	elif event is InputEventScreenDrag:
		var de := event as InputEventScreenDrag
		var old: String = _touches.get(de.index, "")
		if old == "l" or old == "r":
			var b2 := _hit(de.position)
			if (b2 == "l" or b2 == "r") and b2 != old:
				_touches[de.index] = b2
				_apply()

func _draw() -> void:
	var font := ThemeDB.fallback_font
	var s: float = Game.settings["btn_scale"]
	var labels := {"l": "◀", "r": "▶", "gas": "گاز", "brake": "ترمز", "rev": "R" if reverse else "D", "wh": "تک‌چرخ"}
	var held := _touches.values()
	for k in _rects:
		var rc: Rect2 = _rects[k]
		var down: bool = held.has(k) or (k == "rev" and reverse)
		draw_style_box(_sb_down if down else _sb_idle, rc)
		var fs := int(42.0 * s) if (k == "l" or k == "r" or k == "rev") else int(34.0 * s)
		if k == "wh":
			fs = int(30.0 * s)
		var txt: String = labels[k]
		var ts := font.get_string_size(txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs)
		var base_y := rc.position.y + rc.size.y / 2.0 + (font.get_ascent(fs) - font.get_descent(fs)) / 2.0
		draw_string(font, Vector2(rc.position.x + (rc.size.x - ts.x) / 2.0, base_y), txt, HORIZONTAL_ALIGNMENT_LEFT, -1, fs, Color.WHITE)
