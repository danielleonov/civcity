class_name QaDrive
extends Node
## Автопроверка СОБРАННОЙ игры без человека (тестовые сцены в сборку не попадают). Работает только с аргументом
## --qa=…; в обычной игре attach() сразу выходит и ничего не создаёт.
##   CivCity.exe -- --menu --qa=login   --qa_mail=… --qa_pass=… [--qa_reg=1] --qa_out=DIR
##        меню: окно входа → (вкладка «Регистрация») → почта и пароль → «Войти» → «Играть» → новый город:
##        дорога и дома → сохранить → в облако → выход через «Выход» (как игрок)
##   CivCity.exe -- --menu --qa=restore --qa_mail=… --qa_pass=… --qa_expect=N --qa_out=DIR
##        пустая папка сохранений: вход → город скачан из облака → «Играть» → в городе N построек
##   CivCity.exe -- --menu --qa=legion --qa_out=DIR    (сессия от лаунчера: CIVCITY_SESSION)
##        «Играть» → город из облака → медальон «Легион» → «В бой!» → ×3 и «Авто» → итог → «В лагерь» → выход
##   CivCity.exe -- --menu --nologin --qa=credits --qa_out=DIR
##        титры из меню: «Создано Leonov Labs» и ссылка на Telegram
## Печатает строки «QA …» (в журнал godot.log), снимки — в qa_out. Последняя строка: «QA DONE fails=N».

const PacksScript := preload("res://scripts/packs.gd")

static var _inst: QaDrive = null
static var _checked := false

var args := {}
var game = null
var out := ""
var fails := 0
var _started := false


static func attach(g) -> void:
	if not _checked:
		_checked = true
		var a := {}
		for s in OS.get_cmdline_user_args():
			var kv := s.trim_prefix("--").split("=", true, 1)
			a[kv[0]] = kv[1] if kv.size() > 1 else "1"
		if not a.has("qa"):
			return
		_inst = QaDrive.new()
		_inst.name = "QaDrive"
		_inst.args = a
		(Engine.get_main_loop() as SceneTree).root.add_child.call_deferred(_inst)
	if _inst != null:
		_inst.game = g


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	out = str(args.get("qa_out", ""))
	if out != "":
		DirAccess.make_dir_recursive_absolute(out)
	print("QA start scenario=", args.get("qa"), " version=", ProjectSettings.get_setting("application/config/version", ""), " packs_missing=", PacksScript.missing)
	var t := get_tree().create_timer(float(args.get("qa_timeout", "420")), true, false, true)
	t.timeout.connect(func():
		print("QA FAIL timeout")
		print("QA DONE fails=", fails + 1)
		get_tree().quit(4))
	match str(args.get("qa")):
		"login":
			_login_flow()
		"restore":
			_restore_flow()
		"legion":
			_legion_flow()
		"credits":
			_credits_flow()
		"vkplay":
			_vkplay_flow()
		"vkplay_login":
			_vkplay_login_flow()
		_:
			print("QA FAIL unknown scenario")
			_done()


# ---------- помощники ----------

func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func check(what: String, ok: bool) -> bool:
	print(("QA ok   " if ok else "QA FAIL ") + what)
	if not ok:
		fails += 1
	return ok


func shot(n: String) -> void:
	await frames(3)
	if out == "":
		return
	var p := out.path_join(n + ".png")
	get_viewport().get_texture().get_image().save_png(p)
	print("QA shot ", p)


func _g():
	return game if game != null and is_instance_valid(game) else null


## Ждать, пока игра на сцене в одном из режимов и готова (после «Играть» сцена создаётся заново)
func wait_mode(modes: Array, sec: float, not_this = null) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < sec * 1000.0:
		var g = _g()
		if g != null and g != not_this and g.ready_done and g.mode in modes:
			return true
		await frames(5)
	return false


func wait_until(cond: Callable, sec: float) -> bool:
	var t0 := Time.get_ticks_msec()
	while Time.get_ticks_msec() - t0 < sec * 1000.0:
		if cond.call():
			return true
		await frames(5)
	return false


func center_of(c: Control) -> Vector2:
	return c.get_viewport().get_final_transform() * (c.get_global_transform_with_canvas() * (c.size / 2.0))


## Настоящий щелчок мышью по середине кнопки (через Input, как у игрока)
func click(c: Control) -> void:
	var p := center_of(c)
	var m := InputEventMouseMotion.new()
	m.position = p
	m.global_position = p
	Input.parse_input_event(m)
	await frames(3)
	for pressed: bool in [true, false]:
		var e := InputEventMouseButton.new()
		e.position = p
		e.global_position = p
		e.button_index = MOUSE_BUTTON_LEFT
		e.pressed = pressed
		Input.parse_input_event(e)
		await frames(3)


func find_button(root: Node, text: String) -> Button:
	if root == null:
		return null
	for b in root.find_children("*", "Button", true, false):
		var bt := b as Button
		if bt.is_visible_in_tree() and not bt.disabled and bt.text.strip_edges() == text:
			return bt
	return null


func _done() -> void:
	print("QA DONE fails=", fails)
	await frames(2)
	get_tree().quit(0 if fails == 0 else 1)


func _city_line(g) -> String:
	var c = g.city
	return "buildings=%d pop=%d day=%d money=%d level=%d" % [c.buildings.size(), int(c.stats.get("pop", 0)), int(c.day), int(c.money), int(c.level)]


## Окно входа в меню: почта, пароль, «Войти»/«Создать аккаунт» — щелчками
func _sign_in(register: bool) -> bool:
	if not await wait_mode(["menu"], 120.0):
		return check("меню открылось", false)
	await frames(30)
	var acc := Account.me()
	var lg: Control = acc.ui._login if acc.ui and is_instance_valid(acc.ui) else null
	check("в меню окно входа вместо кнопок", lg != null and is_instance_valid(lg) and lg.visible)
	if lg == null:
		return false
	await shot("01_login")
	if register:
		var tab := lg.find_child("tab_reg", true, false) as Button
		if tab:
			await click(tab)
			await frames(6)
		var cb := lg.find_child("consent", true, false) as CheckBox
		check("галочка согласия есть и пустая по умолчанию", cb != null and not cb.button_pressed)
		await shot("01_register")
	var em := lg.find_child("email", true, false) as LineEdit
	var pw := lg.find_child("pass", true, false) as LineEdit
	var go := lg.find_child("go", true, false) as Button
	if not check("поля входа на месте", em != null and pw != null and go != null):
		return false
	em.text = str(args.get("qa_mail", ""))
	pw.text = str(args.get("qa_pass", ""))
	if register:
		# без галочки аккаунт не создаётся — подсказка вместо запроса на сервер
		await click(go)
		await frames(6)
		var er := lg.find_child("err", true, false) as Label
		check("без галочки согласия — подсказка, аккаунт не создан", er != null and er.visible and er.text.contains("галочк") and not acc.signed_in())
		var cb2 := lg.find_child("consent", true, false) as CheckBox
		if cb2:
			await click(cb2)
			await frames(4)
		check("галочка согласия поставлена щелчком", cb2 != null and cb2.button_pressed)
		await shot("01_register_ok")
	await click(go)
	var ok := await wait_until(func(): return acc.signed_in(), 25.0)
	check("вошли (%s)" % ("регистрация" if register else "вход"), ok)
	if not ok:
		var err := lg.find_child("err", true, false) as Label if is_instance_valid(lg) else null
		print("QA login error: ", err.text if err else "?")
		await shot("01_login_failed")
		return false
	await wait_until(func(): return acc.synced or acc.net == "offline" or acc.net == "old", 25.0)
	await frames(20)
	print("QA account net=", acc.net, " synced=", acc.synced, " cloud_save=", acc.cloud_save != null)
	await shot("02_signed_in")
	return true


## «Играть» в меню → город (новый или свой). Возвращает режим или ""
func _press_play() -> String:
	var g = _g()
	var b := find_button(g.hud.menu_root if g and g.hud else null, "Играть")
	if not check("кнопка «Играть» в меню", b != null):
		return ""
	await click(b)
	if not await wait_mode(["new", "play"], 120.0, g):
		check("город открылся после «Играть»", false)
		return ""
	await frames(60)
	return str(_g().mode)


func _quit_like_player() -> void:
	# «Выход» = Account.quit_game(): город уходит в облако, потом выход (как кнопка в меню и крестик окна)
	var g = _g()
	if g and g.can_save:
		g.save()
	var acc := Account.me()
	await acc._upload_wait(12.0)
	check("город в облаке (ничего не ждёт отправки)", not acc.pending())
	print("QA cloud base=", acc.cloud.get("base"), " net=", acc.net)
	await _done()


# ---------- сценарии ----------

func _login_flow() -> void:
	if not await _sign_in(args.has("qa_reg")):
		await _done()
		return
	var m := await _press_play()
	if m == "":
		await _done()
		return
	check("новый город (режим new)", m == "new")
	var g = _g()
	var c = g.city
	# дорога от станции и дома вдоль неё — как первые шаги игрока
	g.land.paint_line(Vector2(185, 104), Vector2(185, 136), 1.3, Land.Kind.ROAD, true)
	g.people.refresh(g.land.road_chunks.keys())
	var n := 0
	for z in range(112, 136, 2):
		for side in [-4.0, 4.0]:
			if n >= 3:
				break
			var pl: Dictionary = g.placement("house_pleb", Vector2(185 + side, z))
			if pl["err"] == "":
				c.place("house_pleb", pl["pos"], pl["yaw"], pl["variant"], pl["color"])
				n += 1
	g.rig.set_view(Vector3(186, 2, 116), 20, 48, 46)
	await frames(90)
	check("поставлены 3 дома", n == 3)
	print("QA city ", _city_line(g))
	await shot("03_new_city")
	await _quit_like_player()


func _restore_flow() -> void:
	if not await _sign_in(false):
		await _done()
		return
	var acc := Account.me()
	check("город скачан из облака в пустую папку", FileAccess.file_exists(GamePaths.save_dir().path_join("city.json")))
	var m := await _press_play()
	if m == "":
		await _done()
		return
	check("свой город (режим play)", m == "play")
	var g = _g()
	print("QA city ", _city_line(g))
	if args.has("qa_expect"):
		check("в городе %s построек, как в облаке" % args["qa_expect"], g.city.buildings.size() == int(args["qa_expect"]))
	await shot("03_restored")
	print("QA account net=", acc.net, " synced=", acc.synced)
	await _quit_like_player()


## Титры из главного меню: кто сделал игру и ссылка на канал (запуск с --nologin, без окна входа)
func _credits_flow() -> void:
	if not await wait_mode(["menu"], 120.0):
		check("меню открылось", false)
		await _done()
		return
	await frames(20)
	var hud = _g().hud
	hud._menu_credits()
	await frames(40)
	var found := false
	for n in hud.credits_panel.find_children("*", "Label", true, false):
		if (n as Label).text == "Создано Leonov Labs":
			found = true
	check("в титрах — «Создано Leonov Labs»", found)
	check("в титрах — ссылка на Telegram", hud.credits_panel.find_children("*", "LinkButton", true, false).size() > 0)
	await shot("01_credits")
	await _done()


## Сборка для VK Play (store.txt рядом с CivCity.exe, store.gd): без входа и окна входа, без ссылки на Telegram, без
## вкладок «Друзья»/«Союз» и кнопки «Арена»; название города — без сервера. Снимки окон — для страницы магазина.
##   CivCity.exe -- --menu --qa=vkplay --qa_out=DIR [--qa_size=2560x1080] [--qa_minimize=1]
func _vkplay_flow() -> void:
	_qa_window()
	if not await wait_mode(["menu"], 120.0):
		check("меню открылось", false)
		await _done()
		return
	var acc := Account.me()
	check("сборка VK Play (store.txt)", Store.vkplay() and not Store.online() and not Store.links())
	check("без аккаунта CivCity: вход не нужен и не спрошен", acc.nologin and not acc.required() and acc.ui == null and not acc.signed_in())
	await frames(30)
	await shot("01_menu")
	var hud = _g().hud
	hud._menu_credits()
	await frames(40)
	var links := 0
	for lb in hud.credits_panel.find_children("*", "LinkButton", true, false):
		if (lb as LinkButton).is_visible_in_tree():
			links += 1
	check("в «Об игре» нет ссылок на другие сайты", links == 0)
	await shot("02_credits")
	hud.credits_panel.hide()
	await frames(20)
	var m := await _press_play()
	if m == "":
		await _done()
		return
	var g = _g()
	hud = g.hud
	print("QA city ", _city_line(g))
	# новый город: экран «Ваш герой» — «В город!» (старый город без героя — «Позже»)
	await wait_until(func(): return bool(g.hero_offer_done) or find_button(get_tree().root, "В город!") != null or find_button(get_tree().root, "Позже") != null, 10.0)
	await shot("03_hero")
	for t in ["В город!", "Позже"]:
		var hb := find_button(get_tree().root, t)
		if hb != null:
			await click(hb)
			await frames(30)
			break
	await wait_until(func(): return bool(g.hero_offer_done), 10.0)
	_qa_window()
	await frames(150)
	await shot("04_city")
	if args.has("qa_minimize"):
		var f0 := Engine.get_process_frames()
		DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_MINIMIZED)
		await get_tree().create_timer(3.0, true, false, true).timeout
		_qa_window()
		await get_tree().create_timer(2.0, true, false, true).timeout
		await frames(30)
		check("свернули и развернули окно — игра идёт (кадров: %d)" % (Engine.get_process_frames() - f0), Engine.get_process_frames() - f0 > 30)
		await shot("05_after_minimize")
	# журнал: вкладки без «Друзья» и «Союз»
	var sto = g.get("stories")
	if sto != null:
		sto.ui.open_journal("chron")
	await frames(30)
	var tabs: Node = hud.journal_panel.find_child("tabs", true, false) if hud.journal_panel != null else null
	check("журнал без вкладок «Друзья» и «Союз»", tabs != null and tabs.get_node_or_null("tab_friends") == null and tabs.get_node_or_null("tab_union") == null and tabs.get_node_or_null("tab_chron") != null)
	await shot("06_journal")
	hud._close_windows()
	await frames(10)
	# исследования (как кнопка на панели)
	if hud.research_panel != null:
		hud._toggle(hud.research_panel)
	await frames(40)
	await shot("07_research")
	hud._close_windows()
	await frames(10)
	# название города — без сервера, сразу в сохранении
	var res := []
	LegionNet.me().set_city_name("Новая Капуя", func(msg: String, offline: bool): res.append([msg, offline]))
	await wait_until(func(): return not res.is_empty(), 5.0)
	check("название города сохранилось без сервера", not res.is_empty() and String(res[0][0]) == "" and String(g.city.name) == "Новая Капуя")
	await frames(20)
	await shot("08_named")
	if g.can_save:
		g.save()
	# крепость Легиона — как щелчок игрока по медальону «Легион»; в ней нет кнопки «Арена»
	var lg: Legion = g.city.legion
	var lu := LegionUi.of(hud)
	print("QA legion v3=", lg.v3(), " open=", lg.window_open(), " medallion=", lu != null and lu.btn_wrap.visible)
	if lg.window_open() and lu != null:
		lu.toggle()
		await frames(90)
		if lg.v3():
			var cu := CampUI.of(hud)
			var arena: Node = cu.find_child("FortArena", true, false) if cu != null else null
			check("в крепости нет кнопки «Арена»", arena != null and not (arena as Control).visible)
		else:                                       # старое окно «Легион» (сохранения до Легиона 3.0)
			var shown := []
			for k in ["pvp", "events"]:
				if lu.tabs.has(k) and (lu.tabs[k] as Button).visible:
					shown.append(k)
			check("в окне «Легион» нет вкладок «Против городов» и «События»", lu.visible and shown.is_empty())
		await shot("09_fort")
	else:
		print("QA fort locked: ", lg.lock_text())
		if lu != null and lu.btn_wrap.visible:
			lu.toggle()                             # щелчок по серому медальону: только подсказка, без окна
			await frames(60)
			check("щелчок по закрытому «Легиону» — подсказка, игра идёт", CampUI.of(hud) == null or not CampUI.of(hud).visible)
			await shot("09_fort_locked")
	await _done()


## Сборка для VK Play, запущенная Игровым центром (--sz_pers_id/--sz_token, store.gd): вход сам, без окна входа и «Выйти»;
## облако, «Друзья»/«Союз» и название города — через сервер. --qa_expect=fail — VK Play не принял код: окна входа нет,
## играем, город на компьютере. Сервер — проверочный (--api=…, VKPLAY_GAS — поддельная проверка .work/vkplay/py/fake_gas.js).
##   CivCity.exe -- --menu --store=vkplay --qa=vkplay_login --sz_pers_id=ID --sz_token=КОД --api=URL --qa_out=DIR
func _vkplay_login_flow() -> void:
	_qa_window()
	if not await wait_mode(["menu"], 120.0):
		check("меню открылось", false)
		await _done()
		return
	var acc := Account.me()
	var fail := str(args.get("qa_expect", "")) == "fail"
	check("сборка VK Play с входом от Игрового центра", Store.vkplay() and Store.online() and not Store.links() and acc.vk_mode() and not acc.nologin and acc.required())
	await wait_until(func(): return (acc.signed_in() and (acc.synced or acc.net == "offline")) or acc.vk_error != "", 30.0)
	print("QA vk signed_in=%s email=%s net=%s synced=%s error=%s" % [acc.signed_in(), acc.email, acc.net, acc.synced, acc.vk_error])
	if fail:
		check("код не принят: без входа, причина написана, повторять не будем", not acc.signed_in() and acc.vk_error != "" and acc.vk_used)
	else:
		check("вошли через VK Play сами (vkplay:ID) и сверили облако", acc.signed_in() and acc.email == acc.vk_email() and acc.synced)
	var lgw = acc.ui._login if acc.ui != null and is_instance_valid(acc.ui) else null
	check("окна входа нет", lgw == null or not is_instance_valid(lgw) or not lgw.visible)
	var hud = _g().hud
	var line: Node = hud.menu_root.find_child("acc_line", true, false) if hud.menu_root != null else null
	var who := line.find_child("acc_who", true, false) as Label if line != null else null
	check("в меню — «VK Play», без «Выйти»", who != null and who.text == "VK Play" and line.find_child("acc_out", true, false) == null)
	await frames(30)
	await shot("01_menu")
	hud._menu_credits()
	await frames(40)
	var links := 0
	for lb in hud.credits_panel.find_children("*", "LinkButton", true, false):
		if (lb as LinkButton).is_visible_in_tree():
			links += 1
	check("в «Об игре» нет ссылок на другие сайты", links == 0)
	hud.credits_panel.hide()
	await frames(20)
	var m := await _press_play()
	if m == "":
		await _done()
		return
	var g = _g()
	hud = g.hud
	print("QA city ", _city_line(g))
	await wait_until(func(): return bool(g.hero_offer_done) or find_button(get_tree().root, "В город!") != null or find_button(get_tree().root, "Позже") != null, 10.0)
	await frames(30)                                # окно «Ваш герой» должно встать на место (как в _vkplay_flow со снимком)
	for t in ["В город!", "Позже"]:
		var hb := find_button(get_tree().root, t)
		if hb != null:
			await click(hb)
			await frames(30)
			break
	await wait_until(func(): return bool(g.hero_offer_done), 10.0)
	_qa_window()
	await frames(150)
	await shot("02_city")
	# журнал: «Друзья» и «Союз» есть (вход через VK Play — всё серверное как у всех)
	var sto = g.get("stories")
	if sto != null:
		sto.ui.open_journal("friends")
	await frames(40)
	var tabs: Node = hud.journal_panel.find_child("tabs", true, false) if hud.journal_panel != null else null
	check("журнал с вкладками «Друзья» и «Союз»", tabs != null and tabs.get_node_or_null("tab_friends") != null and tabs.get_node_or_null("tab_union") != null)
	var asks := false
	for l in hud.journal_panel.find_children("*", "Label", true, false):
		if (l as Label).is_visible_in_tree() and (l as Label).text.contains("Меню → Настройки"):
			asks = true
	check("нигде не просят войти через «Настройки»", not asks)
	await shot("03_friends")
	hud._close_windows()
	await frames(10)
	# название города — через сервер (без входа — просьба про VK Play, не про почту)
	var res := []
	var names := ["Новая Капуя", "Верхняя Остия", "Малая Тибура", "Светлая Анция", "Тихие Кумы", "Дальняя Ариция"]
	var nm: String = names[int(acc.vk.get("uid", "0")) % names.size()]          # на проверочном сервере названия не повторяются
	LegionNet.me().set_city_name(nm, func(msg: String, offline: bool): res.append([msg, offline]))
	await wait_until(func(): return not res.is_empty(), 20.0)
	print("QA name ", nm, " ", res)
	if fail:
		check("название без входа — просьба про VK Play", not res.is_empty() and String(res[0][0]).contains("VK Play"))
	else:
		check("название города сохранилось на сервере", not res.is_empty() and String(res[0][0]) == "" and String(g.city.name) == nm)
	# облако: сохранить и отправить
	if g.can_save:
		g.save()
	if not fail:
		await acc.save_now()
		await wait_until(func(): return not acc.pending() and acc.cloud.get("base") != null, 30.0)
		print("QA cloud base=%s pending=%s data=%d synced=%s busy=%s status=%d fail=%s net=%s can_save=%s" % [str(acc.cloud.get("base")), acc.pending(),
			acc._data.length(), acc.synced, acc._busy, acc._last_status, acc.up_fail, acc.net, g.can_save])
		check("город ушёл в облако", acc.cloud.get("base") != null and not acc.pending())
	# настройки: «Вы вошли через VK Play», без «Выйти из аккаунта»
	hud._open_settings()
	await frames(30)
	var box := hud.settings_panel.find_child("acc_box", true, false) as Control
	var out := hud.settings_panel.find_child("acc_out", true, false) as Control
	var txt := hud.settings_panel.find_child("acc_text", true, false) as Label
	print("QA settings box=%s out=%s text=%s" % [box != null and box.visible, out != null and out.visible, txt.text if txt else ""])
	check("в настройках — вход через VK Play, без «Выйти из аккаунта»", box != null and box.visible and out != null and not out.visible and txt != null and txt.text.contains("VK Play"))
	await shot("04_settings")
	hud._close_windows()
	await _done()


## --qa_size=ШxВ: окно такого размера (21:9 — 1680x720); игра при входе в город сама ставит своё — повторяем
func _qa_window() -> void:
	if not args.has("qa_size"):
		return
	var wh := str(args["qa_size"]).split("x")
	DisplayServer.window_set_mode(DisplayServer.WINDOW_MODE_WINDOWED)
	DisplayServer.window_set_size(Vector2i(int(wh[0]), int(wh[1])))
	DisplayServer.window_set_position(Vector2i(40, 40))


func _legion_flow() -> void:
	if not await wait_mode(["menu"], 120.0):
		check("меню открылось", false)
		await _done()
		return
	var acc := Account.me()
	await wait_until(func(): return acc.synced or acc.net == "offline", 25.0)
	check("сессия лаунчера: вошли без окна входа", acc.signed_in() and acc.launcher)
	await frames(20)
	await shot("01_menu")
	var m := await _press_play()
	if m == "":
		await _done()
		return
	var g = _g()
	print("QA city ", _city_line(g))
	# старый город без своего героя: сначала экран «Ваш герой» — как игрок, «Позже»
	await wait_until(func(): return bool(g.hero_offer_done) or find_button(get_tree().root, "Позже") != null, 10.0)
	var later := find_button(get_tree().root, "Позже")
	if later != null:
		await click(later)
		await wait_until(func(): return bool(g.hero_offer_done), 10.0)
		await frames(20)
		check("экран «Ваш герой» закрыт кнопкой «Позже»", bool(g.hero_offer_done))
	var lg: Legion = g.city.legion
	var ui := LegionUi.of(g.hud)
	check("медальон «Легион» виден", ui != null and ui.btn_wrap.visible)
	if ui == null:
		await _done()
		return
	await click(ui.btn)
	await frames(20)
	check("окно «Легион» открылось щелчком", ui.visible)
	await shot("02_legion_window")
	var fight := find_button(ui, "В бой!")
	if fight == null:
		fight = find_button(ui, "Повторить бой")
	if not check("кнопка «В бой!»", fight != null):
		await _done()
		return
	var p0: int = lg.progress
	var closed := []
	lg.battle_closed.connect(func(o): closed.append(o))
	await click(fight)
	var opened := await wait_until(func(): return LegionBattle.current != null, 10.0)
	check("3D-бой открылся", opened)
	if not opened:
		await _done()
		return
	var b: LegionBattle = LegionBattle.current
	await wait_until(func(): return b.phase == "fight", 30.0)
	await frames(30)
	var x3 := find_button(b, "×3")
	if x3:
		await click(x3)
	var auto := find_button(b, "Авто")
	if auto and not auto.button_pressed:
		await click(auto)
	await frames(240)
	await shot("03_battle")
	var res := await wait_until(func(): return b.phase == "result", 200.0)
	check("бой закончился, экран итога", res)
	await frames(60)
	await shot("04_result")
	var back := find_button(b, "В лагерь")
	if check("кнопка «В лагерь»", back != null):
		await click(back)
	# окно «Легион» открывается снова за пару кадров после battle_closed — бой отпускает себя после этого
	await wait_until(func(): return not closed.is_empty() and LegionBattle.current == null, 15.0)
	check("бой закрылся, город вернулся", not closed.is_empty() and LegionBattle.current == null and g.hud.visible)
	var o: Dictionary = closed[0] if not closed.is_empty() else {}
	print("QA battle win=", o.get("win"), " alive=", o.get("alive"), "/", o.get("total"), " reward=", o.get("reward"), " progress ", p0, "->", lg.progress)
	await frames(60)
	await shot("05_after")
	# «Против городов»: отряд обороны уходит на сервер, список соперников (живые города и «вольные»)
	if ui.visible and ui.tabs.has("pvp"):
		await click(ui.tabs["pvp"])
		var listed := await wait_until(func(): return find_button(ui, "Напасть") != null, 20.0)
		check("«Против городов»: список соперников с сервера", listed)
		await frames(20)
		await shot("06_pvp")
	await _quit_like_player()
