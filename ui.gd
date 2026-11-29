class_name UIKit
extends RefCounted
# Small helpers to build styled UI from code.

const ACCENT := Color(0.1, 0.55, 0.95)
const ACCENT2 := Color(1.0, 0.62, 0.1)

static func sbox(c: Color, r: int = 16, border: Color = Color(0, 0, 0, 0), bw: int = 0, m: int = 14) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = c
	s.set_corner_radius_all(r)
	s.border_color = border
	s.set_border_width_all(bw)
	s.set_content_margin_all(float(m))
	return s

static func circle_tex(sz: int, col: Color) -> ImageTexture:
	var img := Image.create(sz, sz, false, Image.FORMAT_RGBA8)
	var c := Vector2(sz / 2.0, sz / 2.0)
	for y in sz:
		for x in sz:
			var d := Vector2(x + 0.5, y + 0.5).distance_to(c)
			img.set_pixel(x, y, Color(col, clampf(sz / 2.0 - d, 0.0, 1.0)))
	return ImageTexture.create_from_image(img)

static func make_theme() -> Theme:
	var t := Theme.new()
	var fp := "res://fonts/Vazirmatn.ttf"
	if ResourceLoader.exists(fp):
		t.default_font = load(fp)
	t.default_font_size = 26
	t.set_stylebox("normal", "Button", sbox(Color(0.13, 0.16, 0.22, 0.95), 16, Color(1, 1, 1, 0.14), 2))
	t.set_stylebox("hover", "Button", sbox(Color(0.18, 0.22, 0.3, 0.95), 16, Color(1, 1, 1, 0.25), 2))
	t.set_stylebox("pressed", "Button", sbox(ACCENT, 16, Color(1, 1, 1, 0.4), 2))
	t.set_stylebox("disabled", "Button", sbox(Color(0.1, 0.11, 0.14, 0.8), 16, Color(1, 1, 1, 0.06), 2))
	t.set_stylebox("focus", "Button", StyleBoxEmpty.new())
	t.set_color("font_color", "Button", Color.WHITE)
	t.set_color("font_hover_color", "Button", Color.WHITE)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(1, 1, 1, 0.35))
	t.set_stylebox("panel", "PanelContainer", sbox(Color(0.06, 0.08, 0.12, 0.95), 24, Color(1, 1, 1, 0.16), 2, 18))
	t.set_color("font_color", "Label", Color.WHITE)
	t.set_color("font_outline_color", "Label", Color(0, 0, 0, 0.55))
	t.set_constant("outline_size", "Label", 4)
	# slider
	var track := sbox(Color(1, 1, 1, 0.18), 6, Color(0, 0, 0, 0), 0, 0)
	track.content_margin_top = 6.0
	track.content_margin_bottom = 6.0
	t.set_stylebox("slider", "HSlider", track)
	var fillbox := sbox(ACCENT, 6, Color(0, 0, 0, 0), 0, 0)
	fillbox.content_margin_top = 6.0
	fillbox.content_margin_bottom = 6.0
	t.set_stylebox("grabber_area", "HSlider", fillbox)
	t.set_stylebox("grabber_area_highlight", "HSlider", fillbox)
	t.set_icon("grabber", "HSlider", circle_tex(44, Color.WHITE))
	t.set_icon("grabber_highlight", "HSlider", circle_tex(48, ACCENT2))
	t.set_icon("grabber_disabled", "HSlider", circle_tex(44, Color(1, 1, 1, 0.3)))
	# tabs
	t.set_stylebox("tab_selected", "TabContainer", sbox(ACCENT, 12, Color(0, 0, 0, 0), 0, 10))
	t.set_stylebox("tab_unselected", "TabContainer", sbox(Color(0.13, 0.16, 0.22), 12, Color(0, 0, 0, 0), 0, 10))
	t.set_stylebox("tab_hovered", "TabContainer", sbox(Color(0.18, 0.22, 0.3), 12, Color(0, 0, 0, 0), 0, 10))
	t.set_stylebox("panel", "TabContainer", StyleBoxEmpty.new())
	t.set_color("font_selected_color", "TabContainer", Color.WHITE)
	t.set_color("font_unselected_color", "TabContainer", Color(1, 1, 1, 0.7))
	t.set_color("font_hovered_color", "TabContainer", Color.WHITE)
	# progress bar
	t.set_stylebox("background", "ProgressBar", sbox(Color(1, 1, 1, 0.15), 8, Color(0, 0, 0, 0), 0, 0))
	t.set_stylebox("fill", "ProgressBar", sbox(ACCENT2, 8, Color(0, 0, 0, 0), 0, 0))
	return t

static func fill(c: Control) -> void:
	c.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)

static func place(c: Control, preset: Control.LayoutPreset, l: float, t: float, r: float, b: float) -> void:
	c.set_anchors_preset(preset)
	c.offset_left = l
	c.offset_top = t
	c.offset_right = r
	c.offset_bottom = b

static func label(text: String, size: int = 26, col: Color = Color.WHITE, align: HorizontalAlignment = HORIZONTAL_ALIGNMENT_CENTER) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", col)
	l.horizontal_alignment = align
	l.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	return l

static func button(text: String, min_size: Vector2 = Vector2(0, 64), col: Color = Color(0, 0, 0, 0)) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = min_size
	b.focus_mode = Control.FOCUS_NONE
	if col.a > 0.0:
		b.add_theme_stylebox_override("normal", sbox(col, 16, Color(1, 1, 1, 0.25), 2))
		b.add_theme_stylebox_override("hover", sbox(col.lightened(0.15), 16, Color(1, 1, 1, 0.4), 2))
		b.add_theme_stylebox_override("pressed", sbox(col.darkened(0.2), 16, Color(1, 1, 1, 0.4), 2))
	return b

static func slider(mn: float, mx: float, step: float, val: float) -> HSlider:
	var s := HSlider.new()
	s.min_value = mn
	s.max_value = mx
	s.step = step
	s.value = val
	s.custom_minimum_size = Vector2(200, 48)
	s.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	return s

static func scroll(body: Control) -> VBoxContainer:
	var sc := ScrollContainer.new()
	sc.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	body.add_child(sc)
	var inner := VBoxContainer.new()
	inner.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	inner.add_theme_constant_override("separation", 12)
	sc.add_child(inner)
	return inner

static func popup(parent: Control, title: String, size: Vector2, on_close: Callable = Callable()) -> Dictionary:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	fill(dim)
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(dim)
	var cc := CenterContainer.new()
	fill(cc)
	dim.add_child(cc)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = size
	cc.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 12)
	panel.add_child(v)
	var head := HBoxContainer.new()
	v.add_child(head)
	var close := button("✕", Vector2(70, 58))
	head.add_child(close)
	var t := label(title, 34, ACCENT2)
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	head.add_child(t)
	head.add_child(Control.new())
	if on_close.is_valid():
		close.pressed.connect(on_close)
	else:
		close.pressed.connect(dim.queue_free)
	var body := VBoxContainer.new()
	body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_theme_constant_override("separation", 10)
	v.add_child(body)
	return {"root": dim, "body": body, "close": close}

# Simple modal: title, text, list of [label, Callable, optional Color]
static func modal(parent: Control, title: String, text: String, buttons: Array) -> Control:
	var dim := ColorRect.new()
	dim.color = Color(0, 0, 0, 0.6)
	fill(dim)
	dim.process_mode = Node.PROCESS_MODE_ALWAYS
	dim.mouse_filter = Control.MOUSE_FILTER_STOP
	parent.add_child(dim)
	var cc := CenterContainer.new()
	fill(cc)
	dim.add_child(cc)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(620, 0)
	cc.add_child(panel)
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", 14)
	panel.add_child(v)
	v.add_child(label(title, 44, ACCENT2))
	var tl := label(text, 28)
	tl.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	v.add_child(tl)
	for b in buttons:
		var col: Color = b[2] if b.size() > 2 else Color(0, 0, 0, 0)
		var btn := button(b[0], Vector2(0, 68), col)
		btn.pressed.connect(b[1])
		v.add_child(btn)
	return dim
