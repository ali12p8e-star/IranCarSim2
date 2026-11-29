extends Node
# Autoload "Game": save data, settings, car catalogue, level tables, scene switching.

signal settings_changed

const SAVE_PATH := "user://save_v2.json"
const MENU_SCENE := "res://menu.tscn"
const WORLD_SCENE := "res://world.tscn"
const LOADING_SCENE := "res://loading.tscn"
const MAX_LEVEL := 10
const PAINT_COST := 3000

const CAR_ORDER := ["pride", "glx", "slx", "turbo", "sport", "triumph"]
const CARS := {
	"pride": {"name": "پراید ۱۳۱", "price": 6000, "power": 1650.0, "top": 135.0, "grip": 3.0, "paint": "", "model": "pride", "desc": "ارزان، سبک و محبوب شهر"},
	"glx": {"name": "پژو ۴۰۵ GLX", "price": 12000, "power": 2200.0, "top": 150.0, "grip": 3.2, "paint": "", "desc": "مدل استاندارد ۱۳۷۳"},
	"slx": {"name": "پژو ۴۰۵ SLX", "price": 40000, "power": 2700.0, "top": 170.0, "grip": 3.4, "paint": "#1F4E9C", "desc": "موتور قوی‌تر و تعلیق بهتر"},
	"turbo": {"name": "پژو ۴۰۵ تیون‌شده", "price": 110000, "power": 3400.0, "top": 195.0, "grip": 3.6, "paint": "#C0392B", "desc": "تیون کامل موتور"},
	"sport": {"name": "پژو ۴۰۵ اسپرت", "price": 260000, "power": 4200.0, "top": 225.0, "grip": 3.9, "paint": "#222222", "desc": "سریع‌ترین ۴۰۵ ممکن"},
	"triumph": {"name": "موتور تریومف", "price": 85000, "power": 3400.0, "top": 185.0, "grip": 3.4, "paint": "", "model": "triumph", "kind": "bike", "desc": "موتور تریومف | تک‌چرخ بزن!"},
}
const PAINTS := ["", "#C0392B", "#1F4E9C", "#222222", "#D4AC0D", "#1E8449", "#7D3C98", "#B3B6B7"]
const DIFF_NAMES := ["آسان", "آسان", "متوسط", "متوسط", "سخت", "سخت", "خیلی سخت", "خیلی سخت", "حرفه‌ای", "حرفه‌ای"]
const DIFF_COLORS := [Color(0.4, 0.9, 0.5), Color(0.4, 0.9, 0.5), Color(1, 0.85, 0.3), Color(1, 0.85, 0.3), Color(1, 0.55, 0.2), Color(1, 0.55, 0.2), Color(1, 0.3, 0.3), Color(1, 0.3, 0.3), Color(0.85, 0.3, 1), Color(0.85, 0.3, 1)]

var money := 5000
var owned: Array = ["glx"]
var selected := "glx"
var paints := {}
var race_done := 0
var park_done := 0
var settings := {}
var mode := "free"
var level := 1
var next_scene := MENU_SCENE
var first_boot := true
var theme: Theme
var model_cache: Resource
var res_cache := {}   # keeps pre-loaded models alive so scenes can load() them instantly

func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	settings = _default_settings()
	load_game()
	_apply_fps()
	theme = UIKit.make_theme()
	apply_audio()

func _default_settings() -> Dictionary:
	return {"ctrl": 0, "btn_scale": 1.0, "btn_alpha": 0.75, "steer_sens": 1.0, "tilt_invert": false, "volume": 0.8, "quality": 0, "tod": 0, "fps": 1}

func apply_audio() -> void:
	var v: float = settings["volume"]
	AudioServer.set_bus_volume_db(0, linear_to_db(maxf(v, 0.0001)))

var _save_queued := false

func _apply_fps() -> void:
	Engine.max_fps = 60 if int(settings.get("fps", 1)) == 1 else 30

func apply_settings() -> void:
	apply_audio()
	_apply_fps()
	queue_save()
	settings_changed.emit()

# Debounced save (slider drags would otherwise write the file on every tick).
func queue_save() -> void:
	if _save_queued:
		return
	_save_queued = true
	await get_tree().create_timer(0.4).timeout
	_save_queued = false
	save_game()

func car_spec(id: String) -> Dictionary:
	return CARS[id]

func car_paint_hex(id: String) -> String:
	var spec: Dictionary = CARS[id]
	return String(paints.get(id, spec["paint"]))

func sell_value(id: String) -> int:
	var spec: Dictionary = CARS[id]
	return int(float(spec["price"]) * 0.6)

func add_money(n: int) -> void:
	money += n
	save_game()

func spend(n: int) -> bool:
	if money < n:
		return false
	money -= n
	save_game()
	return true

func fmt(n: int) -> String:
	var s := str(absi(n))
	var out := ""
	var c := 0
	for i in range(s.length() - 1, -1, -1):
		out = s[i] + out
		c += 1
		if c % 3 == 0 and i > 0:
			out = "," + out
	return ("-" if n < 0 else "") + out

func diff_name(lvl: int) -> String:
	return DIFF_NAMES[clampi(lvl, 1, MAX_LEVEL) - 1]

func diff_color(lvl: int) -> Color:
	return DIFF_COLORS[clampi(lvl, 1, MAX_LEVEL) - 1]

func stars_text(lvl: int) -> String:
	var n := int(ceil(lvl / 2.0))
	return "★".repeat(n) + "☆".repeat(5 - n)

func race_reward(lvl: int) -> int:
	return 3000 * lvl + 300 * lvl * lvl

func park_reward(lvl: int) -> int:
	return 2500 * lvl + 250 * lvl * lvl

func goto(path: String) -> void:
	get_tree().paused = false
	next_scene = path
	get_tree().change_scene_to_file(LOADING_SCENE)

# Atomic save: write a temp file, then rename over the real one, so killing the app
# mid-write can never leave a half-written (unreadable) save.
func save_game() -> void:
	var data := JSON.stringify({"money": money, "owned": owned, "selected": selected, "paints": paints, "race_done": race_done, "park_done": park_done, "settings": settings})
	var tmp := SAVE_PATH + ".tmp"
	var f := FileAccess.open(tmp, FileAccess.WRITE)
	if f == null:
		return
	f.store_string(data)
	f.close()
	if DirAccess.rename_absolute(tmp, SAVE_PATH) != OK:
		var f2 := FileAccess.open(SAVE_PATH, FileAccess.WRITE)
		if f2:
			f2.store_string(data)
			f2.close()

func load_game() -> void:
	if not FileAccess.file_exists(SAVE_PATH):
		return
	var d = JSON.parse_string(FileAccess.get_file_as_string(SAVE_PATH))
	if not (d is Dictionary):
		return
	money = int(d.get("money", money))
	var o = d.get("owned", owned)
	if o is Array:
		var clean: Array = []
		for cid in o:
			var cs := String(cid)
			if CARS.has(cs) and not clean.has(cs):
				clean.append(cs)
		if not clean.is_empty():
			owned = clean
	selected = String(d.get("selected", selected))
	if not owned.has(selected):
		selected = String(owned[0])
	var p = d.get("paints", {})
	if p is Dictionary:
		paints = p
	race_done = int(d.get("race_done", 0))
	park_done = int(d.get("park_done", 0))
	var s = d.get("settings", {})
	if s is Dictionary:
		for k in s:
			settings[k] = s[k]

func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST or what == NOTIFICATION_APPLICATION_PAUSED:
		save_game()
