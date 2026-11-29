extends Control
# Loading screen: animated road + skyline, progress bar, tips. Loads the next scene in a thread.

var model_path := ""
var extra_paths: Array[String] = []
const TIPS := [
	"نکته: با دکمه R بین دنده جلو و عقب جابه‌جا شو.",
	"نکته: در مسابقه، برخورد با ماشین‌ها زمان را کم می‌کند.",
	"نکته: در پارکینگ، آرام و با دنده عقب وارد جای پارک شو.",
	"نکته: سکه‌های طلایی جهان آزاد، ۵۰۰ تومان پول دارند.",
	"نکته: از فروشگاه می‌توانی ماشین قوی‌تر بخری.",
	"نکته: در جهان آزاد رونالدو پیاده شروع می‌کند؛ به ماشین نزدیک شو و «سوار شو» را بزن.",
	"نکته: دکمهٔ SIUUU رونالدو را به جشن گل می‌اندازد!",
	"نکته: ماشین‌های ترافیک جلوی عابر پیاده می‌ایستند.",
	"نکته: در تنظیمات می‌توانی زمان روز و کیفیت گرافیک را عوض کنی.",
]

var t := 0.0
var shown := 0.0
var target := ""
var min_time := 1.0
var done := false
var bar: ProgressBar
var pct: Label
var tip: Label

func _ready() -> void:
	theme = Game.theme
	UIKit.fill(self)
	target = Game.next_scene
	model_path = PlayerCar.model_path(Game.car_spec(Game.selected))
	min_time = 2.4 if Game.first_boot else 1.0
	Game.first_boot = false
	ResourceLoader.load_threaded_request(target)
	if ResourceLoader.exists(model_path):
		ResourceLoader.load_threaded_request(model_path)
	if target == Game.WORLD_SCENE:
		for ep: String in ["res://models/ronaldo.glb", "res://models/pride.glb", "res://models/peugeot405.glb", "res://models/triumph.glb"]:
			if ep != model_path and ResourceLoader.exists(ep):
				ResourceLoader.load_threaded_request(ep)
				extra_paths.append(ep)
	var title := UIKit.label("شبیه‌ساز رانندگی ایران", 68, Color.WHITE)
	UIKit.place(title, Control.PRESET_TOP_WIDE, 0, 60, 0, 150)
	add_child(title)
	var credit := UIKit.label("سازنده: علی‌اکبر احمدی‌زاده", 26, Color(1, 1, 1, 0.85), HORIZONTAL_ALIGNMENT_LEFT)
	UIKit.place(credit, Control.PRESET_TOP_LEFT, 26, 16, 560, 58)
	add_child(credit)
	var sub := UIKit.label("PEUGEOT 405  |  PRIDE  |  TRIUMPH", 36, UIKit.ACCENT2)
	UIKit.place(sub, Control.PRESET_TOP_WIDE, 0, 150, 0, 200)
	add_child(sub)
	pct = UIKit.label("0%", 28)
	UIKit.place(pct, Control.PRESET_BOTTOM_WIDE, 0, -120, 0, -85)
	add_child(pct)
	bar = ProgressBar.new()
	bar.show_percentage = false
	bar.max_value = 1.0
	UIKit.place(bar, Control.PRESET_CENTER_BOTTOM, -330, -78, 330, -60)
	add_child(bar)
	tip = UIKit.label(TIPS[randi() % TIPS.size()], 24, Color(1, 1, 1, 0.75))
	UIKit.place(tip, Control.PRESET_BOTTOM_WIDE, 0, -50, 0, -10)
	add_child(tip)

func _process(delta: float) -> void:
	t += delta
	if done:
		return
	var arr := []
	var st := ResourceLoader.load_threaded_get_status(target, arr)
	var real := 0.0
	if st == ResourceLoader.THREAD_LOAD_LOADED:
		real = 1.0
	elif arr.size() > 0:
		real = float(arr[0])
	shown = minf(shown + delta * 0.6, real)
	bar.value = shown
	pct.text = "%d%%" % int(shown * 100.0)
	queue_redraw()
	if done:
		return
	if st == ResourceLoader.THREAD_LOAD_FAILED:
		done = true
		get_tree().change_scene_to_file(target)
	elif shown >= 0.999 and t >= min_time:
		done = true
		if ResourceLoader.exists(model_path):
			Game.model_cache = ResourceLoader.load_threaded_get(model_path)
		for ep2 in extra_paths:
			Game.res_cache[ep2] = ResourceLoader.load_threaded_get(ep2)
		var packed := ResourceLoader.load_threaded_get(target) as PackedScene
		get_tree().change_scene_to_packed(packed)

func _draw() -> void:
	var s := size
	var top := Color(0.05, 0.08, 0.2)
	var bot := Color(0.9, 0.45, 0.25)
	draw_polygon(PackedVector2Array([Vector2(0, 0), Vector2(s.x, 0), Vector2(s.x, s.y * 0.72), Vector2(0, s.y * 0.72)]), PackedColorArray([top, top, bot, bot]))
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var x := 0.0
	var ground := s.y * 0.72
	while x < s.x:
		var w := rng.randf_range(50.0, 110.0)
		var h := rng.randf_range(80.0, 260.0)
		draw_rect(Rect2(x, ground - h, w, h), Color(0.07, 0.09, 0.14))
		var wy := ground - h + 12.0
		while wy < ground - 14.0:
			var wx := x + 8.0
			while wx < x + w - 12.0:
				if rng.randf() < 0.35:
					draw_rect(Rect2(wx, wy, 7, 9), Color(1, 0.8, 0.4, 0.85))
				wx += 16.0
			wy += 20.0
		x += w + 4.0
	draw_rect(Rect2(0, ground, s.x, s.y - ground), Color(0.08, 0.08, 0.1))
	var off := fmod(t * 420.0, 130.0)
	var xx := -off
	while xx < s.x:
		draw_rect(Rect2(xx, s.y * 0.88, 70, 8), Color(0.9, 0.9, 0.8))
		xx += 130.0
	# car
	var cx := s.x * 0.5
	var cy := s.y * 0.8 + sin(t * 18.0) * 1.5
	draw_colored_polygon(PackedVector2Array([Vector2(cx + 120, cy - 8), Vector2(cx + 420, cy - 30), Vector2(cx + 420, cy + 30), Vector2(cx + 120, cy + 22)]), Color(1, 0.9, 0.5, 0.12))
	draw_rect(Rect2(cx - 110, cy - 38, 230, 46), Color(0.92, 0.92, 0.95))
	draw_colored_polygon(PackedVector2Array([Vector2(cx - 70, cy - 38), Vector2(cx - 40, cy - 72), Vector2(cx + 50, cy - 72), Vector2(cx + 85, cy - 38)]), Color(0.85, 0.85, 0.9))
	draw_colored_polygon(PackedVector2Array([Vector2(cx - 58, cy - 40), Vector2(cx - 36, cy - 66), Vector2(cx + 44, cy - 66), Vector2(cx + 72, cy - 40)]), Color(0.1, 0.15, 0.22))
	draw_rect(Rect2(cx + 108, cy - 28, 12, 10), Color(1, 0.95, 0.7))
	draw_rect(Rect2(cx - 112, cy - 28, 8, 10), Color(0.9, 0.1, 0.1))
	for wxp in [cx - 62.0, cx + 66.0]:
		draw_circle(Vector2(wxp, cy + 10), 22.0, Color(0.04, 0.04, 0.04))
		draw_circle(Vector2(wxp, cy + 10), 11.0, Color(0.7, 0.7, 0.75))
