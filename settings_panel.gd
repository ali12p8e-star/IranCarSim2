class_name SettingsPanel
extends Control
# Settings popup (used in main menu and pause menu).

signal closed(reload_needed: bool)

var reload_needed := false
var _grid: GridContainer

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	UIKit.fill(self)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	var p := UIKit.popup(self, "تنظیمات", Vector2(1000, 600), _close)
	var body: VBoxContainer = p["body"]
	var inner := UIKit.scroll(body)
	_grid = GridContainer.new()
	_grid.columns = 2
	_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_theme_constant_override("h_separation", 24)
	_grid.add_theme_constant_override("v_separation", 18)
	inner.add_child(_grid)
	_row("نوع کنترل فرمان", _choice("ctrl", ["دکمه‌ای  ◀ ▶", "شتاب‌سنج (کج‌کردن گوشی)"]))
	_row("معکوس کردن شتاب‌سنج", _check("tilt_invert"))
	_row("اندازه دکمه‌ها", _slider("btn_scale", 0.7, 1.4, 0.05))
	_row("شفافیت دکمه‌ها", _slider("btn_alpha", 0.3, 1.0, 0.05))
	_row("حساسیت فرمان", _slider("steer_sens", 0.5, 1.5, 0.05))
	_row("صدا", _slider("volume", 0.0, 1.0, 0.05))
	_row("کیفیت گرافیک", _choice("quality", ["کم", "متوسط", "بالا"]))
	_row("سقف فریم (۳۰ = روان‌تر روی گوشی ضعیف)", _choice("fps", ["۳۰", "۶۰"]))
	_row("زمان روز", _choice("tod", ["روز", "غروب", "شب"]))
	var note := UIKit.label("تغییر کیفیت و زمان روز با شروع مجدد مرحله اعمال می‌شود.", 20, Color(1, 1, 1, 0.6))
	note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inner.add_child(note)

func _close() -> void:
	closed.emit(reload_needed)
	queue_free()

func _apply_setting(key: String, v: Variant) -> bool:
	Game.settings[key] = v
	if key == "quality" or key == "tod":
		reload_needed = true
	Game.apply_settings()
	return true

func _row(title: String, ctrl: Control) -> void:
	var l := UIKit.label(title, 26, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
	l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_child(l)
	ctrl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_grid.add_child(ctrl)

func _choice(key: String, opts: Array) -> Control:
	var hb := HBoxContainer.new()
	hb.add_theme_constant_override("separation", 8)
	var grp := ButtonGroup.new()
	var cur := int(Game.settings[key])
	for i in opts.size():
		var b := UIKit.button(String(opts[i]), Vector2(0, 56))
		b.toggle_mode = true
		b.button_group = grp
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.button_pressed = (i == cur)
		b.pressed.connect(func() -> void: _apply_setting(key, i))
		hb.add_child(b)
	return hb

func _slider(key: String, mn: float, mx: float, step: float) -> Control:
	var hb := HBoxContainer.new()
	var s := UIKit.slider(mn, mx, step, float(Game.settings[key]))
	s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	hb.add_child(s)
	var lb := UIKit.label("%d%%" % int(s.value * 100.0), 22)
	lb.custom_minimum_size = Vector2(80, 0)
	hb.add_child(lb)
	s.value_changed.connect(func(v: float) -> void:
		lb.text = "%d%%" % int(v * 100.0)
		_apply_setting(key, v)
	)
	return hb

func _check(key: String) -> Control:
	var cb := CheckButton.new()
	cb.text = "فعال"
	cb.focus_mode = Control.FOCUS_NONE
	cb.button_pressed = bool(Game.settings[key])
	cb.toggled.connect(func(on: bool) -> void: _apply_setting(key, on))
	return cb
