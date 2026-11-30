extends Node
## Трейлер для издателей: кадры игры С ИНТЕРФЕЙСОМ (стройка, карточки, исследования, форт Легиона).
## Игрок «играет» по сценарию: курсор (рисуем сами — системный в кадр не попадает) едет к кнопке или к месту на
## земле, щелчки идут настоящими событиями мыши (Input.parse_input_event) — игра отвечает как на игрока.
##   снимки для выбора видов:  bash /d/CivCity/.work/py/gpu_run.sh --fixed-fps 30 res://trailer_ui.tscn -- look
##   место для стройки:        ... -- find
##   клип:                     ... -- rec=build [out=файл.mp4] [frames=DIR]   (сцены: build, card, research)
## Картинка 1920×1080, интерфейс в масштабе игры (основа 1600×900), 30 кадров/с, время кадра фиксированное.

const W := 1920
const H := 1080
const FPS := 30
const SHOTS := "D:/CivCity/promo/video/public2/shots3"

var game
var rig: CameraRig
var args := {}
var out := "D:/CivCity/.work/trailer2/look"
# курсор и запись
var cursor: Node2D
var ring: Node2D
var mouse := Vector2(800, 700)        # в координатах интерфейса (1600×900)
var buttons := 0
var recording := false
var pipe: FileAccess
var pid := -1
var rec_n := 0
var rec_path := ""
var frames_dir := ""


func _ready() -> void:
	for a in OS.get_cmdline_user_args():
		var kv := a.trim_prefix("--").split("=", true, 1)
		args[kv[0]] = kv[1] if kv.size() > 1 else "1"
	out = str(args.get("out", out))
	var win := get_tree().root
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	win.size = Vector2i(W, H)
	DisplayServer.window_set_vsync_mode(DisplayServer.VSYNC_DISABLED)
	Engine.max_fps = 0
	var city := str(args.get("city", "promo"))
	if city == "new":
		Game.boot = {"new": "1", "nologin": "1", "hour": str(args.get("hour", "10.5"))}
	else:
		Game.boot = {"promo": "1", "hour": str(args.get("hour", "10.5"))}
	game = (load("res://main.tscn") as PackedScene).instantiate()
	add_child(game)
	while not game.ready_done:
		await _frames(5)
	game.can_save = false
	game.settings["autosave"] = false
	game.settings["advisor_off"] = true
	AudioServer.set_bus_mute(0, true)
	rig = game.rig
	await _frames(20)
	_quiet()
	if str(args.get("city", "")) == "new":
		_tutorial_off()
	_make_cursor()
	print("TRAILER_UI ready, viewport %s, window %s" % [get_viewport().get_visible_rect().size, win.size])
	if args.has("look"):
		DirAccess.make_dir_recursive_absolute(out)
		await _look()
	elif args.has("find"):
		DirAccess.make_dir_recursive_absolute(out)
		await _find_shots()
	elif args.has("rec"):
		await _rec_scene(str(args["rec"]))
	get_tree().quit()


func _frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func _sec(s: float) -> void:
	await _frames(maxi(1, int(round(s * FPS))))


## Без советника, всплывающих строк и значков над домами
func _quiet() -> void:
	var hud = game.hud
	if hud.advisor_panel:
		hud.advisor_panel.visible = false
	if hud.badge_layer:
		hud.badge_layer.visible = false
	hud.close_panels()


# ---------- курсор ----------

class Arrow extends Node2D:
	func _draw() -> void:
		var pts := PackedVector2Array([Vector2(0, 0), Vector2(0, 23), Vector2(5.6, 17.8), Vector2(9.6, 26.6), Vector2(13.2, 25.0), Vector2(9.4, 16.4), Vector2(16.6, 16.4)])
		var sh := PackedVector2Array()
		for p in pts:
			sh.append(p + Vector2(1.6, 2.2))
		draw_colored_polygon(sh, Color(0, 0, 0, 0.28))
		draw_colored_polygon(pts, Color("fffaf0"))
		var loop := pts.duplicate()
		loop.append(pts[0])
		draw_polyline(loop, Color("2a1a0c"), 1.6, true)


class Ring extends Node2D:
	var t := 1.0
	func _process(dt: float) -> void:
		if t < 1.0:
			t = minf(1.0, t + dt / 0.38)
			queue_redraw()
	func _draw() -> void:
		if t >= 1.0:
			return
		var r := 6.0 + 20.0 * t
		draw_arc(Vector2.ZERO, r, 0, TAU, 40, Color(1.0, 0.95, 0.78, 0.85 * (1.0 - t)), 2.6, true)


func _make_cursor() -> void:
	var layer := CanvasLayer.new()
	layer.layer = 128
	add_child(layer)
	ring = Ring.new()
	layer.add_child(ring)
	cursor = Arrow.new()
	cursor.scale = Vector2(1.05, 1.05)
	layer.add_child(cursor)
	cursor.visible = false
	cursor.position = mouse


func _to_window(p: Vector2) -> Vector2:
	return get_tree().root.get_final_transform() * p


func _send_motion(p: Vector2, rel: Vector2) -> void:
	var e := InputEventMouseMotion.new()
	var wp := _to_window(p)
	e.position = wp
	e.global_position = wp
	e.relative = rel * 1.2
	e.button_mask = buttons
	Input.parse_input_event(e)


func _send_button(idx: int, pressed: bool) -> void:
	var e := InputEventMouseButton.new()
	var wp := _to_window(mouse)
	e.position = wp
	e.global_position = wp
	e.button_index = idx
	e.pressed = pressed
	if pressed:
		buttons |= (1 << (idx - 1))
	else:
		buttons &= ~(1 << (idx - 1))
	e.button_mask = buttons
	Input.parse_input_event(e)


## Плавно ведём курсор (ускорение и торможение), по пути — события движения мыши
func _move(to: Vector2, sec: float) -> void:
	var from := mouse
	var n := maxi(1, int(round(sec * FPS)))
	for i in range(1, n + 1):
		var u := float(i) / n
		u = u * u * (3.0 - 2.0 * u)
		var p := from.lerp(to, u)
		# лёгкая дуга, как у руки
		p += Vector2(0, -sin(u * PI) * from.distance_to(to) * 0.06)
		_send_motion(p, p - mouse)
		mouse = p
		cursor.position = p
		await get_tree().process_frame


func _click(idx := MOUSE_BUTTON_LEFT) -> void:
	_send_button(idx, true)
	ring.position = mouse
	ring.t = 0.0
	cursor.scale = Vector2(0.92, 0.92)
	await _frames(3)
	_send_button(idx, false)
	cursor.scale = Vector2(1.05, 1.05)
	await _frames(3)


func _tap() -> void:
	ring.position = mouse
	ring.t = 0.0
	cursor.scale = Vector2(0.92, 0.92)
	await _frames(3)
	cursor.scale = Vector2(1.05, 1.05)
	await _frames(3)


func _drag(to: Vector2, sec: float) -> void:
	_send_button(MOUSE_BUTTON_LEFT, true)
	ring.position = mouse
	ring.t = 0.0
	await _frames(2)
	var from := mouse
	var n := maxi(1, int(round(sec * FPS)))
	for i in range(1, n + 1):
		var u := float(i) / n
		u = lerpf(u, u * u * (3.0 - 2.0 * u), 0.6)
		var p := from.lerp(to, u)
		_send_motion(p, p - mouse)
		mouse = p
		cursor.position = p
		await get_tree().process_frame
	await _frames(2)
	_send_button(MOUSE_BUTTON_LEFT, false)
	await _frames(2)


## Середина кнопки или окна — в координатах интерфейса
func _center(c: Control) -> Vector2:
	return c.get_global_transform_with_canvas() * (c.size / 2.0)


## Точка земли на экране (координаты интерфейса)
func _scr(p: Vector2, lift := 0.0) -> Vector2:
	var y: float = game.land.height_at(p.x, p.y) + lift
	return rig.cam.unproject_position(Vector3(p.x, y, p.y))


func _view(t: Vector3, yaw: float, pitch: float, d: float) -> void:
	t.y = maxf(1.0, game.land.height_at(t.x, t.z)) + t.y
	rig.set_view(t, yaw, pitch, d)


# ---------- запись ----------

func _rec_start(path: String) -> void:
	rec_path = path
	DirAccess.make_dir_recursive_absolute(path.get_base_dir())
	frames_dir = str(args.get("frames", "D:/CivCity/.work/trailer2/frames/" + path.get_file().get_basename()))
	DirAccess.make_dir_recursive_absolute(frames_dir)
	var a := PackedStringArray(["-y", "-hide_banner", "-loglevel", "error", "-f", "rawvideo", "-pix_fmt", "rgb24", "-s", "%dx%d" % [W, H],
		"-r", str(FPS), "-i", "-", "-c:v", "libx264", "-preset", "faster", "-crf", "14", "-pix_fmt", "yuv420p", "-movflags", "+faststart", path])
	var pr := OS.execute_with_pipe("ffmpeg", a)
	if pr.is_empty():
		push_error("ffmpeg не запустился")
		get_tree().quit(3)
		return
	pipe = pr["stdio"]
	pid = int(pr["pid"])
	rec_n = 0
	recording = true
	if not RenderingServer.frame_post_draw.is_connected(_post_draw):
		RenderingServer.frame_post_draw.connect(_post_draw)
	print("TRAILER_UI rec -> ", path)


func _post_draw() -> void:
	if not recording:
		return
	var img := get_viewport().get_texture().get_image()
	if img.get_format() != Image.FORMAT_RGB8:
		img.convert(Image.FORMAT_RGB8)
	if img.get_width() != W or img.get_height() != H:
		img.resize(W, H, Image.INTERPOLATE_LANCZOS)
	pipe.store_buffer(img.get_data())
	if rec_n % 15 == 0:
		var small := img.duplicate() as Image
		small.resize(640, 360, Image.INTERPOLATE_BILINEAR)
		small.save_jpg(frames_dir.path_join("%04d.jpg" % rec_n), 0.82)
	rec_n += 1


func _rec_stop() -> void:
	recording = false
	await _frames(2)
	pipe.flush()
	pipe.close()
	var t0 := Time.get_ticks_msec()
	while OS.is_process_running(pid) and Time.get_ticks_msec() - t0 < 120000:
		OS.delay_msec(100)
	print("TRAILER_UI rec done %s: %s, %d frames (%.1f s)" % [rec_path, "ok" if FileAccess.file_exists(rec_path) else "FAILED", rec_n, rec_n / float(FPS)])


func _rec_scene(name: String) -> void:
	var path := str(args.get("out", SHOTS.path_join(name + ".mp4")))
	match name:
		"build":
			await _scene_build(path)
		"card":
			await _scene_card(path)
		"research":
			await _scene_research(path)
		"fort":
			await _scene_fort(path)
		"battle":
			await _scene_battle(path)
		_:
			push_error("нет сцены " + name)


# ---------- место для стройки: прямая полоса свободной земли от края дороги ----------

var why := {}


func _free_strip(p0: Vector2, d: Vector2, length: float) -> bool:
	var land: Land = game.land
	var n := Vector2(-d.y, d.x)
	var h0 := land.height_at(p0.x, p0.y)
	var s := 1.5
	while s <= length:
		for w: float in [0.0, -2.5, -5.0, -7.0, 2.5, 5.0, 7.0]:
			var q := p0 + d * s + n * w
			var r := ""
			if land.occ_at(q) != 0:
				r = "occ"
			elif land.is_road(q):
				r = "road"
			elif absf(land.height_at(q.x, q.y) - h0) > 1.2:
				r = "slope"
			elif land.height_at(q.x, q.y) < Land.WATER_Y + 0.4:
				r = "water"
			if r != "":
				var key := "%s@%d" % [r, int(s / 5.0) * 5]
				why[key] = int(why.get(key, 0)) + 1
				return false
		s += 1.0
	return true


func _find_spots() -> Array:
	var land: Land = game.land
	var res := []
	var center := Vector2(192, 160)
	var L := float(args.get("len", "22"))
	for x in range(100, 290, 3):
		for z in range(60, 270, 3):
			var p := Vector2(x, z)
			if land.occ_at(p) != 0 or land.is_road(p):
				continue
			for d: Vector2 in [Vector2(1, 0), Vector2(-1, 0), Vector2(0, 1), Vector2(0, -1)]:
				if not _free_strip(p, d, L):
					continue
				# дорога начнётся от ближайшей улицы позади полосы (если она рядом) — новая улица примкнёт к городу
				var gap := 0
				for k in range(1, 9):
					if land.is_road(p - d * k):
						gap = k
						break
				var score := p.distance_to(center) + (30.0 if gap == 0 else gap * 2.0)
				res.append({"p": p - d * gap, "d": d, "gap": gap, "score": score})
	res.sort_custom(func(a, b): return a["score"] < b["score"])
	print("TRAILER_UI strip fails: ", why)
	return res


func _find_shots() -> void:
	var spots := _find_spots()
	print("TRAILER_UI spots: %d" % spots.size())
	var taken := []
	var k := 0
	for s: Dictionary in spots:
		var far := true
		for t: Vector2 in taken:
			if t.distance_to(s["p"]) < 25.0:
				far = false
		if not far:
			continue
		taken.append(s["p"])
		var v := _build_view(s)
		print("TRAILER_UI spot %d at %s dir %s gap %d" % [k, str(s["p"]), str(s["d"]), int(s["gap"])])
		_view(v[0], v[1], v[2], v[3])
		await _frames(25)
		await _shot("spot_%d" % k)
		k += 1
		if k >= 8:
			break


## Вид на полосу: камера сбоку от будущей улицы, со стороны поля; точка взгляда чуть ближе к камере —
## улица и дома за ней выше меню стройки внизу экрана. Возвращает [точка, поворот, наклон, расстояние, n к камере]
func _build_view(s: Dictionary) -> Array:
	var p: Vector2 = s["p"]
	var d: Vector2 = s["d"]
	var mid := p + d * 12.0
	var n := Vector2(-d.y, d.x)
	if n.dot(mid - Vector2(192, 160)) < 0.0:
		n = -n
	var yaw := rad_to_deg(atan2(n.x, n.y))
	var t := mid + n * float(args.get("near", "3.0"))
	return [Vector3(t.x, 0, t.y), yaw, float(args.get("pitch", "38")), float(args.get("dist", "30")), n]


func _shot(name: String) -> void:
	await RenderingServer.frame_post_draw
	var img := get_viewport().get_texture().get_image()
	var fn := out.path_join(name + ".jpg")
	img.save_jpg(fn, 0.9)
	print("TRAILER_UI shot %s %dx%d" % [fn, img.get_width(), img.get_height()])


# ---------- сцена: дорога и дома вдоль неё ----------

func _scene_build(path: String) -> void:
	var spots := _find_spots()
	if spots.is_empty():
		push_error("нет места для стройки")
		return
	var s: Dictionary = spots[clampi(int(args.get("spot", "1")), 0, spots.size() - 1)]
	var p0: Vector2 = s["p"]
	var d: Vector2 = s["d"]
	var v := _build_view(s)
	var to_cam: Vector2 = v[4]
	_view(v[0], v[1], v[2], v[3])
	game.brush_line = true                     # дорога — прямой линией от точки до точки
	game.city.money = maxf(game.city.money, 20000.0)
	game.hud.set_speed(1.0)
	await _sec(1.5)
	cursor.visible = true
	mouse = Vector2(760, 600)
	cursor.position = mouse
	_rec_start(path)
	await _sec(0.4)
	# 1. кисть «Дороги» слева внизу
	await _move(_center(game.hud.road_groups["roads"]), 0.8)
	await _sec(0.12)
	await _click()
	await _sec(0.35)
	# 2. дорога: от края улицы — в поле
	var a := p0 + d * 0.6
	var b := p0 + d * 24.0
	await _move(_scr(a), 0.7)
	await _sec(0.1)
	await _drag(_scr(b), 1.25)
	await _sec(0.35)
	# 3. «Очень быстро» — стройка успеет в кадре
	var fast: Control = game.hud.speed_btns[3][0]
	await _move(_center(fast), 0.75)
	await _click()
	await _sec(0.25)
	# 4. «Жильё» → «Дом плебеев»
	await _move(_center(game.hud.cats["housing"]), 0.8)
	await _click()
	await _sec(0.35)
	var card: Control = game.hud._card_or_cat("housing", "house_pleb")
	if card != null:
		await _move(_center(card), 0.5)
		await _click()
	else:
		game.hud.select_build("house_pleb")
	await _sec(0.3)
	# 5. дома в ряд по дальней стороне новой улицы (ближнюю закрыло бы меню)
	var far := -to_cam
	var placed := 0
	var along := 3.5
	while placed < int(args.get("houses", "4")) and along < 23.0:
		var want := p0 + d * along + far * 3.6
		var pl: Dictionary = game.placement("house_pleb", want)
		if pl["err"] == "":
			await _move(_scr(want), 0.42)
			await _sec(0.06)
			await _click()
			placed += 1
			await _sec(0.2)
			along += 4.6
		else:
			along += 0.8
	await _sec(0.25)
	await _click(MOUSE_BUTTON_RIGHT)           # убрать инструмент
	await _move(mouse + Vector2(160, 90), 0.8)
	cursor.visible = false
	await _sec(float(args.get("tail", "4.5")))
	print("TRAILER_UI build placed %d houses" % placed)
	await _rec_stop()


# ---------- сцена: карточка дома и мастерской ----------

## Камера так, чтобы постройка была левее середины: справа откроется карточка
func _frame_left(p: Vector2, yaw: float, pitch: float, dist: float, shift: float) -> void:
	var y := deg_to_rad(yaw)
	var right := Vector2(cos(y), -sin(y))
	var t := p + right * shift
	_view(Vector3(t.x, 0, t.y), yaw, pitch, dist)


func _pick_house() -> Dictionary:
	var c: City = game.city
	var best := {}
	var want := Vector2(float(args.get("hx", "182")), float(args.get("hz", "150")))
	var bd := 1.0e9
	for id in c.buildings:
		var b: Dictionary = c.buildings[id]
		if b["type"] != "house_pleb" or int(b.get("tier", 1)) < 2 or (b.get("families", []) as Array).size() < 2:
			continue
		var dd := (b["pos"] as Vector2).distance_to(want)
		if dd < bd:
			bd = dd
			best = b
	return best


func _near_work(h: Dictionary, r: float) -> Dictionary:
	var c: City = game.city
	var best := {}
	var bd := r
	for id in c.buildings:
		var b: Dictionary = c.buildings[id]
		var d: Dictionary = c.def(b)
		if not d.has("jobs") or b["type"].begins_with("house"):
			continue
		var dd := (b["pos"] as Vector2).distance_to(h["pos"])
		if dd < bd:
			bd = dd
			best = b
	return best


func _scene_card(path: String) -> void:
	var h := _pick_house()
	if h.is_empty():
		push_error("нет дома для карточки")
		return
	var w := _near_work(h, 26.0)
	var hp: Vector2 = h["pos"]
	var mid := hp if w.is_empty() else hp.lerp(w["pos"], 0.5)
	var yaw := float(args.get("yaw", "30"))
	_frame_left(mid, yaw, float(args.get("pitch", "36")), float(args.get("dist", "24")), float(args.get("shift", "5")))
	game.hud.set_speed(1.0)
	await _sec(1.5)
	cursor.visible = true
	mouse = Vector2(560, 640)
	cursor.position = mouse
	print("TRAILER_UI card house %d at %s, work %s" % [int(h["id"]), str(hp), "-" if w.is_empty() else "%s at %s" % [w["type"], str(w["pos"])]])
	_rec_start(path)
	await _sec(0.35)
	# 1. щелчок по дому — карточка с семьями и нуждами
	await _move(_scr(hp, 2.2), 0.8)
	await _sec(0.12)
	await _tap()
	game.hud.open_info(h)
	await _sec(0.5)
	# по строкам карточки: семьи, нужды
	var panel: Control = game.hud.info_panel
	var r := panel.get_global_rect()
	await _move(Vector2(r.position.x + r.size.x * 0.35, r.position.y + r.size.y * 0.42), 0.8)
	await _sec(0.5)
	await _move(Vector2(r.position.x + r.size.x * 0.5, r.position.y + r.size.y * 0.66), 0.6)
	await _sec(0.7)
	# 2. мастерская рядом — работники
	if not w.is_empty():
		await _move(_scr(w["pos"], 1.6), 0.8)
		await _sec(0.1)
		await _tap()
		game.hud.open_info(w)
		await _sec(0.5)
		r = panel.get_global_rect()
		await _move(Vector2(r.position.x + r.size.x * 0.45, r.position.y + r.size.y * 0.7), 0.8)
		await _sec(1.1)
	await _click(MOUSE_BUTTON_RIGHT)
	await _sec(0.6)
	cursor.visible = false
	await _sec(0.3)
	await _rec_stop()


# ---------- сцена: исследования ----------

func _scene_research(path: String) -> void:
	var c: City = game.city
	_view(Vector3(186, 0, 118), float(args.get("yaw", "20")), 42.0, 40.0)
	game.hud.set_speed(1.0)
	await _sec(1.5)
	cursor.visible = true
	mouse = Vector2(900, 520)
	cursor.position = mouse
	_rec_start(path)
	await _sec(0.3)
	var btn: Control = game.hud.top_btns["research"]
	await _move(_center(btn), 0.9)
	await _sec(0.1)
	await _click()
	await _sec(1.0)
	var tree = game.hud.research_tree
	# два-три доступных исследования: навести, потом изучить одно
	var avail := []
	for id in tree.cards:
		var card: Control = tree.cards[id]
		if card.is_visible_in_tree() and c.can_research(id) == "" and tree.is_on_scroll(card):
			avail.append(id)
	print("TRAILER_UI research available: ", avail)
	if avail.size() >= 1:
		var first: Control = tree.cards[avail[0]]
		if avail.size() >= 2:
			await _move(_center(tree.cards[avail[1]]), 0.7)
			await _sec(0.7)
		await _move(_center(first), 0.6)
		await _sec(0.6)
		await _click()
		await _sec(0.5)
		var yes: Control = tree.confirm_yes
		if is_instance_valid(yes) and yes.is_visible_in_tree():
			await _move(_center(yes), 0.5)
			await _sec(0.15)
			await _click()
			await _sec(1.4)
		print("TRAILER_UI researched %s: %s" % [avail[0], str(c.research.has(avail[0]))])
	else:
		await _sec(2.0)
	await _click(MOUSE_BUTTON_RIGHT)
	await _sec(0.5)
	cursor.visible = false
	await _sec(0.3)
	await _rec_stop()


func _rec_stop_safe() -> void:
	if recording:
		await _rec_stop()


# ---------- снимки для выбора видов ----------

const Fixture = preload("res://scripts/test_fort_fixture.gd")


## Форт для съёмки: комнаты разных уровней, бойцы в Штабе, новички у ворот
func _fort_setup() -> void:
	var lg: Legion = game.city.legion
	lg.flags["camp_open"] = true
	game.city.money = maxf(game.city.money, 30000.0)
	for t: Array in [["hq", 3], ["barracks", 2], ["kitchen", 2], ["store", 2], ["forge", 2], ["smelter", 1], ["tannery", 1], ["infirmary", 1]]:
		Fixture.set_level(lg, t[0], t[1])
	Fixture.gate(lg, 3)
	for i in int(args.get("soldiers", "5")):
		Fixture.recruit(lg)
	Fixture.gate(lg, 3)
	game.city.changed.emit()


func _look() -> void:
	var c: City = game.city
	print("TRAILER_UI city level %d money %.0f buildings %d legion_v %d" % [c.level, c.money, c.buildings.size(), int(c.legion_v)])
	if str(args.get("city", "")) == "new":
		# исследования в начале игры
		if game.hud.research_panel == null:
			game.hud._research_panel()
		game.hud.research_panel.show()
		await _frames(40)
		await _shot("r_0")
		game.hud.close_panels()
		await _frames(5)
		_fort_setup()
		var camp := CampUI.of(game.hud)
		camp.open()
		await _frames(120)
		await _shot("f_0")
		var lg: Legion = c.legion
		var pf := lg.fort_slot_plot("forge")
		if not pf.is_empty():
			camp.show_plot(int(pf["id"]))
			await _frames(30)
			await _shot("f_1_card")
			camp._upgrade_room()
			await _frames(60)
			await _shot("f_2_upgrade")
		print("TRAILER_UI fort plots: ", (lg.fort.get("plots", []) as Array).size())
		camp.close()
		await _frames(5)
	print("TRAILER_UI look done")


## Обучение города и форта закрыто, без записи настроек на диск
func _tutorial_off() -> void:
	var tut = game.tutorial
	if tut != null:
		tut.step = tut.STEPS.size()
		game.city.tips["tut"] = -1
		game.city.tips["tut_id"] = ""
		game.city.tips["ui"] = 3
		game.settings["tut_done"] = true
		tut.card.hide()
		tut.camera_keys.hide()
		tut.next_btn.hide()
		game.hud.clear_badge("tutorial_target")
		game.hud._hide_guidance_pointer(true)
		game.hud.apply_reveal(3)
		game.hud.refresh()
	var lg: Legion = game.city.legion
	lg.finish_fort_guide()
	lg.flags["fort_lessons_off"] = true
	lg.flags["tut"] = "done"


# ---------- сцена: форт Легиона — комнаты, бойцы, улучшение кухни ----------

func _room_point(camp: CampUI, id: int) -> Vector2:
	var cut = camp.diorama
	var r: Rect2 = cut.plot_footprint(id)
	return (cut as Control).get_global_transform_with_canvas() * r.get_center()


func _find_button(root: Node, prefix: String) -> Button:
	for b in root.find_children("*", "Button", true, false):
		var bt := b as Button
		if bt.is_visible_in_tree() and not bt.disabled and bt.text.strip_edges().begins_with(prefix):
			return bt
	return null


func _scene_fort(path: String) -> void:
	_fort_setup()
	var lg: Legion = game.city.legion
	var camp := CampUI.of(game.hud)
	camp.open()
	await _sec(4.0)
	var room := lg.fort_slot_plot(str(args.get("room", "kitchen")))
	if room.is_empty():
		push_error("нет комнаты")
		return
	var rid := int(room["id"])
	lg.fort["money"] = float(args.get("denarii", "15000"))   # на улучшение кухни хватит
	cursor.visible = true
	mouse = Vector2(1000, 420)
	cursor.position = mouse
	_rec_start(path)
	await _sec(0.6)
	# по форту: бойцы в Штабе, комнаты
	var hq := lg.fort_slot_plot("hq")
	if not hq.is_empty():
		await _move(_room_point(camp, int(hq["id"])) + Vector2(40, 10), 0.9)
		await _sec(0.4)
	# комната — щелчок, над ней кнопки
	await _move(_room_point(camp, rid), 0.8)
	await _sec(0.1)
	await _click()
	await _sec(0.5)
	var up := _find_button(camp, I18n.t("Улучшить"))
	if up != null:
		await _move(_center(up), 0.6)
		await _click()
		await _sec(0.6)
	else:
		camp.show_plot(rid)
		await _sec(0.5)
	var ub: Button = camp.upgrade_button
	if is_instance_valid(ub) and ub.is_visible_in_tree():
		await _move(_center(ub), 0.7)
		await _sec(0.15)
		await _click()
		await _sec(0.6)
	print("TRAILER_UI fort upgrade running: ", not (lg.fort_plot(rid)["up"] as Dictionary).is_empty())
	if camp.card != null and is_instance_valid(camp.card) and camp.card.visible:
		camp._hide_card()
	await _sec(0.3)
	await _move(_room_point(camp, rid) + Vector2(160, -60), 0.9)
	await _sec(2.2)
	cursor.visible = false
	await _sec(0.3)
	await _rec_stop()


# ---------- сцена: бой Легиона (как promo в BATTLE30: герой и пятеро против галлов) ----------

func _battle_setup() -> Dictionary:
	var rng := RandomNumberGenerator.new()
	rng.seed = 28
	game.city.hero = Hero.random(rng, 0)
	var legion: Legion = game.city.legion
	var setup := legion.make_battle(legion.stage_info(0, 2, 5), 28)
	setup.erase("tutorial")
	var hero := Legion.hero_unit_stats(3, 4, 2)
	hero["hero"] = true
	var squad: Array[Dictionary] = [hero]
	for kind: String in ["legionary", "legionary", "archer", "cavalry", "priest"]:
		squad.append(Legion.unit_stats(kind, 3))
	var gauls: Array[Dictionary] = []
	for kind: String in ["vercingetorix", "gaul", "gaul", "gaul", "gaulArcher", "druid", "boar"]:
		gauls.append(Legion.enemy_stats(kind, 1.05))
	for unit: Dictionary in squad + gauls:
		unit["hp"] = roundi(float(unit["hp"]) * 2.7)
	setup["squad"] = squad
	setup["waves"] = [gauls]
	setup["packs"] = []
	setup["hero_look"] = Hero.battle_look(game.city, 2)
	return setup


func _scene_battle(path: String) -> void:
	game.hero_screen_auto = false
	var battle = LegionBattle.open(game, _battle_setup(), Callable(), {"speed": 1.0})
	var guard := 0
	while battle.phase != "intro" and guard < 90 * FPS:
		await _frames(1)
		guard += 1
	await _sec(float(args.get("lead", "1.0")))
	_rec_start(path)
	await _sec(float(args.get("dur", "11")))
	await _rec_stop()
	print("TRAILER_UI battle phase at end: ", battle.phase)
