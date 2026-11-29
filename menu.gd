extends Node3D
# Main menu: 3D showroom + bottom bar (garage / shop / start / settings).

var car: PlayerCar
var turntable: Node3D
var cam: Camera3D
var ui: Control
var money_label: Label
var name_label: Label
var desc_label: Label
var stat_box: VBoxContainer
var popup_root: Control
var t := 0.0

func _ready() -> void:
	_build_stage()
	_build_ui()
	_refresh_car()

func _process(delta: float) -> void:
	t += delta
	turntable.rotation.y += delta * 0.4
	cam.position = Vector3(4.6 + cos(t * 0.15) * 0.8, 1.5 + sin(t * 0.2) * 0.15, 5.6)
	cam.look_at(Vector3(0, 0.75, 0))
	money_label.text = "💰 " + Game.fmt(Game.money)

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_GO_BACK_REQUEST:
		if popup_root and is_instance_valid(popup_root):
			_close_popup()
		else:
			Game.save_game()
			get_tree().quit()

# ------------------------------------------------------------ stage
func _build_stage() -> void:
	var sm := ProceduralSkyMaterial.new()
	sm.sky_top_color = Color(0.04, 0.06, 0.12)
	sm.sky_horizon_color = Color(0.55, 0.6, 0.72)
	sm.ground_horizon_color = Color(0.3, 0.33, 0.4)
	sm.ground_bottom_color = Color(0.03, 0.04, 0.06)
	var sky := Sky.new()
	sky.sky_material = sm
	var env := Environment.new()
	env.background_mode = Environment.BG_SKY
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_energy = 0.9
	env.tonemap_mode = Environment.TONE_MAPPER_ACES
	env.glow_enabled = false
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var key := DirectionalLight3D.new()
	key.rotation_degrees = Vector3(-35, -40, 0)
	key.light_energy = 1.2
	key.shadow_enabled = false
	add_child(key)
	var fill := OmniLight3D.new()
	fill.position = Vector3(-5, 3, 4)
	fill.light_color = Color(0.4, 0.6, 1.0)
	fill.light_energy = 2.5
	fill.omni_range = 16.0
	add_child(fill)
	var rim := OmniLight3D.new()
	rim.position = Vector3(4, 2.5, -5)
	rim.light_color = Color(1.0, 0.6, 0.3)
	rim.light_energy = 3.5
	rim.omni_range = 16.0
	add_child(rim)
	var floor_mesh := MeshInstance3D.new()
	var cyl := CylinderMesh.new()
	cyl.top_radius = 7.0
	cyl.bottom_radius = 7.0
	cyl.height = 0.2
	floor_mesh.mesh = cyl
	var fm := StandardMaterial3D.new()
	fm.albedo_color = Color(0.06, 0.07, 0.09)
	fm.metallic = 0.8
	fm.roughness = 0.25
	floor_mesh.material_override = fm
	floor_mesh.position.y = -0.1
	add_child(floor_mesh)
	var ring := MeshInstance3D.new()
	var tor := TorusMesh.new()
	tor.inner_radius = 6.8
	tor.outer_radius = 7.0
	ring.mesh = tor
	var rm := StandardMaterial3D.new()
	rm.albedo_color = Color(0.1, 0.6, 1.0)
	rm.emission_enabled = true
	rm.emission = Color(0.1, 0.6, 1.0)
	rm.emission_energy_multiplier = 3.0
	ring.material_override = rm
	ring.position.y = 0.02
	add_child(ring)
	turntable = Node3D.new()
	turntable.rotation.y = 0.6
	add_child(turntable)
	cam = Camera3D.new()
	cam.fov = 45.0
	add_child(cam)
	cam.make_current()

func _refresh_car() -> void:
	if car and is_instance_valid(car):
		car.queue_free()
	var spec: Dictionary = Game.car_spec(Game.selected)
	car = PlayerBike.new() if String(spec.get("kind", "")) == "bike" else PlayerCar.new()
	turntable.add_child(car)
	car.setup(spec, Game.car_paint_hex(Game.selected), true)
	name_label.text = spec["name"]
	desc_label.text = spec["desc"]
	for c in stat_box.get_children():
		c.queue_free()
	_stat("قدرت", float(spec["power"]) / 4200.0)
	_stat("سرعت", float(spec["top"]) / 225.0)
	_stat("هندلینگ", float(spec["grip"]) / 3.9)

func _stat(title: String, v: float) -> void:
	var hb := HBoxContainer.new()
	hb.add_child(UIKit.label(title, 22, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT))
	hb.get_child(0).custom_minimum_size = Vector2(110, 0)
	var pb := ProgressBar.new()
	pb.show_percentage = false
	pb.max_value = 1.0
	pb.value = v
	pb.custom_minimum_size = Vector2(190, 18)
	pb.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	hb.add_child(pb)
	stat_box.add_child(hb)

# ------------------------------------------------------------ main UI
func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	ui = Control.new()
	ui.theme = Game.theme
	UIKit.fill(ui)
	ui.mouse_filter = Control.MOUSE_FILTER_IGNORE
	layer.add_child(ui)
	money_label = UIKit.label("", 34, Color(1, 0.85, 0.3), HORIZONTAL_ALIGNMENT_LEFT)
	UIKit.place(money_label, Control.PRESET_TOP_LEFT, 30, 18, 400, 70)
	ui.add_child(money_label)
	var title := UIKit.label("Iran Car Simulator", 30, Color(1, 1, 1, 0.8), HORIZONTAL_ALIGNMENT_RIGHT)
	UIKit.place(title, Control.PRESET_TOP_RIGHT, -500, 18, -30, 70)
	ui.add_child(title)
	var info := PanelContainer.new()
	UIKit.place(info, Control.PRESET_CENTER_LEFT, 30, -110, 380, 110)
	ui.add_child(info)
	var iv := VBoxContainer.new()
	iv.add_theme_constant_override("separation", 8)
	info.add_child(iv)
	name_label = UIKit.label("", 32, UIKit.ACCENT2, HORIZONTAL_ALIGNMENT_LEFT)
	iv.add_child(name_label)
	desc_label = UIKit.label("", 20, Color(1, 1, 1, 0.7), HORIZONTAL_ALIGNMENT_LEFT)
	iv.add_child(desc_label)
	stat_box = VBoxContainer.new()
	iv.add_child(stat_box)
	var bar := HBoxContainer.new()
	bar.add_theme_constant_override("separation", 18)
	UIKit.place(bar, Control.PRESET_BOTTOM_WIDE, 40, -130, -40, -24)
	ui.add_child(bar)
	var items := [
		["🚗  ماشین‌ها", open_garage, Color(0, 0, 0, 0), 1.0],
		["🏪  فروشگاه", open_shop, Color(0, 0, 0, 0), 1.0],
		["▶  شروع بازی", open_modes, UIKit.ACCENT2, 1.5],
		["⚙  تنظیمات", open_settings, Color(0, 0, 0, 0), 1.0],
	]
	for it in items:
		var b := UIKit.button(it[0], Vector2(0, 100), it[2])
		b.add_theme_font_size_override("font_size", 32)
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.size_flags_stretch_ratio = it[3]
		b.pressed.connect(it[1])
		bar.add_child(b)

func _toast(text: String) -> void:
	var l := UIKit.label(text, 34, Color(1, 0.4, 0.4))
	UIKit.place(l, Control.PRESET_TOP_WIDE, 0, 100, 0, 160)
	ui.add_child(l)
	var tw := create_tween()
	tw.tween_interval(1.2)
	tw.tween_property(l, "modulate:a", 0.0, 0.5)
	tw.tween_callback(l.queue_free)

func _close_popup() -> void:
	if popup_root and is_instance_valid(popup_root):
		popup_root.queue_free()
	popup_root = null

func _popup(title: String, size: Vector2) -> VBoxContainer:
	_close_popup()
	var p := UIKit.popup(ui, title, size, _close_popup)
	popup_root = p["root"]
	return p["body"]

func _wrap_row(row: Control) -> PanelContainer:
	var pc := PanelContainer.new()
	pc.add_theme_stylebox_override("panel", UIKit.sbox(Color(1, 1, 1, 0.06), 14, Color(0, 0, 0, 0), 0, 12))
	pc.add_child(row)
	return pc

# ------------------------------------------------------------ garage
func open_garage() -> void:
	var body := _popup("ماشین‌های من", Vector2(1000, 600))
	var list := UIKit.scroll(body)
	for id: String in Game.owned:
		var spec: Dictionary = Game.car_spec(id)
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_child(UIKit.label(spec["name"], 30, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT))
		info.add_child(UIKit.label("قدرت %d  |  سرعت %d km/h  |  هندلینگ %.1f" % [int(spec["power"]), int(spec["top"]), float(spec["grip"])], 20, Color(0.75, 0.8, 0.9), HORIZONTAL_ALIGNMENT_LEFT))
		row.add_child(info)
		if id == Game.selected:
			row.add_child(UIKit.label("✔ در حال استفاده", 24, Color(0.4, 1, 0.5)))
		else:
			var b := UIKit.button("انتخاب", Vector2(180, 60), UIKit.ACCENT)
			b.pressed.connect(func() -> void:
				Game.selected = id
				Game.save_game()
				_refresh_car()
				open_garage()
			)
			row.add_child(b)
		list.add_child(_wrap_row(row))
	if String(Game.car_spec(Game.selected).get("kind", "")) == "bike":
		return
	body.add_child(UIKit.label("رنگ ماشین (هزینه هر تغییر: %s)" % Game.fmt(Game.PAINT_COST), 24, Color(1, 1, 1, 0.8)))
	var sw := HBoxContainer.new()
	sw.alignment = BoxContainer.ALIGNMENT_CENTER
	sw.add_theme_constant_override("separation", 10)
	body.add_child(sw)
	var cur := Game.car_paint_hex(Game.selected)
	for hex: String in Game.PAINTS:
		var col := Color.html(hex) if hex != "" else Color(0.85, 0.85, 0.88)
		var b := Button.new()
		b.custom_minimum_size = Vector2(72, 60)
		b.focus_mode = Control.FOCUS_NONE
		var bw := 5 if hex == cur else 1
		var bc := Color.WHITE if hex == cur else Color(1, 1, 1, 0.3)
		for sn in ["normal", "hover", "pressed"]:
			b.add_theme_stylebox_override(sn, UIKit.sbox(col, 12, bc, bw, 0))
		if hex == "":
			b.text = "اصلی"
			b.add_theme_color_override("font_color", Color.BLACK)
			b.add_theme_color_override("font_hover_color", Color.BLACK)
			b.add_theme_color_override("font_pressed_color", Color.BLACK)
			b.add_theme_font_size_override("font_size", 20)
		b.pressed.connect(func() -> void: _paint(hex))
		sw.add_child(b)

func _paint(hex: String) -> void:
	if Game.car_paint_hex(Game.selected) == hex:
		return
	if not Game.spend(Game.PAINT_COST):
		_toast("پول کافی نیست")
		return
	Game.paints[Game.selected] = hex
	Game.save_game()
	_refresh_car()
	open_garage()

# ------------------------------------------------------------ shop
func open_shop() -> void:
	var body := _popup("فروشگاه ماشین", Vector2(1000, 600))
	body.add_child(UIKit.label("موجودی: " + Game.fmt(Game.money), 28, Color(1, 0.85, 0.3)))
	var tabs := TabContainer.new()
	tabs.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(tabs)
	var buy_page := VBoxContainer.new()
	buy_page.name = "خرید"
	buy_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_child(buy_page)
	var sell_page := VBoxContainer.new()
	sell_page.name = "فروش"
	sell_page.size_flags_vertical = Control.SIZE_EXPAND_FILL
	tabs.add_child(sell_page)
	var buy := UIKit.scroll(buy_page)
	var sell := UIKit.scroll(sell_page)
	var any := false
	for id: String in Game.CAR_ORDER:
		if Game.owned.has(id):
			continue
		any = true
		var spec: Dictionary = Game.car_spec(id)
		var price := int(spec["price"])
		var row := HBoxContainer.new()
		row.add_theme_constant_override("separation", 14)
		var info := VBoxContainer.new()
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		info.add_child(UIKit.label(spec["name"], 30, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT))
		info.add_child(UIKit.label("%s | قدرت %d | سرعت %d km/h" % [spec["desc"], int(spec["power"]), int(spec["top"])], 20, Color(0.75, 0.8, 0.9), HORIZONTAL_ALIGNMENT_LEFT))
		row.add_child(info)
		var b := UIKit.button("خرید  " + Game.fmt(price), Vector2(260, 60), UIKit.ACCENT2)
		b.disabled = Game.money < price
		b.pressed.connect(func() -> void:
			if Game.spend(price):
				Game.owned.append(id)
				Game.save_game()
				open_shop()
		)
		row.add_child(b)
		buy.add_child(_wrap_row(row))
	if not any:
		buy.add_child(UIKit.label("همه ماشین‌ها را خریده‌اید!", 28))
	for id: String in Game.owned:
		var spec2: Dictionary = Game.car_spec(id)
		var row2 := HBoxContainer.new()
		row2.add_theme_constant_override("separation", 14)
		var l := UIKit.label(spec2["name"], 30, Color.WHITE, HORIZONTAL_ALIGNMENT_LEFT)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row2.add_child(l)
		var sb := UIKit.button("فروش  " + Game.fmt(Game.sell_value(id)), Vector2(260, 60), Color(0.75, 0.25, 0.25))
		sb.disabled = Game.owned.size() <= 1
		sb.pressed.connect(func() -> void:
			if Game.owned.size() <= 1:
				return
			Game.owned.erase(id)
			Game.paints.erase(id)
			if Game.selected == id:
				Game.selected = String(Game.owned[0])
				_refresh_car()
			Game.add_money(Game.sell_value(id))
			open_shop()
		)
		row2.add_child(sb)
		sell.add_child(_wrap_row(row2))
	sell.add_child(UIKit.label("حداقل یک ماشین باید داشته باشی.", 20, Color(1, 1, 1, 0.55)))

# ------------------------------------------------------------ modes / levels
func open_modes() -> void:
	var body := _popup("انتخاب حالت بازی", Vector2(1040, 520))
	var row := HBoxContainer.new()
	row.size_flags_vertical = Control.SIZE_EXPAND_FILL
	row.add_theme_constant_override("separation", 18)
	body.add_child(row)
	row.add_child(_mode_card("🌍  جهان آزاد", "رانندگی آزاد در شهر بزرگ\nسکه جمع کن و پول دربیار", func() -> void:
		Game.mode = "free"
		Game.level = 1
		Game.goto(Game.WORLD_SCENE)
	))
	row.add_child(_mode_card("🏁  مسابقه جایزه‌دار", "از چک‌پوینت‌ها عبور کن قبل از\nتمام شدن زمان. هر مرحله سخت‌تر!\nپیشرفت: %d / %d" % [Game.race_done, Game.MAX_LEVEL], func() -> void: open_levels("race")))
	row.add_child(_mode_card("🅿  پارک کردن", "ماشین را دقیق در جای پارک\nبگذار. هر مرحله تنگ‌تر و سخت‌تر!\nپیشرفت: %d / %d" % [Game.park_done, Game.MAX_LEVEL], func() -> void: open_levels("park")))

func _mode_card(title: String, desc: String, cb: Callable) -> Button:
	var b := UIKit.button(title + "\n\n" + desc, Vector2(300, 320), Color(0.12, 0.18, 0.3))
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	b.add_theme_font_size_override("font_size", 26)
	b.pressed.connect(cb)
	return b

func open_levels(m: String) -> void:
	var title := "مسابقه جایزه‌دار" if m == "race" else "پارک کردن"
	var body := _popup(title + " – انتخاب مرحله", Vector2(1040, 600))
	var done := Game.race_done if m == "race" else Game.park_done
	var grid := GridContainer.new()
	grid.columns = 5
	grid.add_theme_constant_override("h_separation", 12)
	grid.add_theme_constant_override("v_separation", 12)
	grid.size_flags_vertical = Control.SIZE_EXPAND_FILL
	body.add_child(grid)
	for lvl in range(1, Game.MAX_LEVEL + 1):
		var locked := lvl > done + 1
		var reward := Game.race_reward(lvl) if m == "race" else Game.park_reward(lvl)
		var extra := ""
		if m == "race":
			extra = "%d چک‌پوینت" % (3 + lvl)
		else:
			extra = "عمودی" if lvl < 6 else "موازی"
		var txt := "مرحله %d\n%s\n%s\n%s\n💰 %s" % [lvl, Game.diff_name(lvl), Game.stars_text(lvl), extra, Game.fmt(reward)]
		if locked:
			txt = "🔒\nمرحله %d" % lvl
		elif lvl <= done:
			txt += "\n✔"
		var b := UIKit.button(txt, Vector2(176, 200), Color(0.12, 0.16, 0.26))
		b.disabled = locked
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		b.add_theme_font_size_override("font_size", 20)
		var dc := Game.diff_color(lvl)
		b.add_theme_color_override("font_color", dc)
		b.add_theme_color_override("font_hover_color", dc)
		b.add_theme_color_override("font_pressed_color", dc)
		b.pressed.connect(func() -> void:
			Game.mode = m
			Game.level = lvl
			Game.goto(Game.WORLD_SCENE)
		)
		grid.add_child(b)

func open_settings() -> void:
	_close_popup()
	var sp := SettingsPanel.new()
	ui.add_child(sp)
	popup_root = sp
