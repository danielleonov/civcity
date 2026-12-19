extends Node3D
## Как игрок видит исследования на экране 1920×1080: окно и подсказки при настоящем наведении мыши.
## Кадры: out=<папка>; уровень города: lvl=<0..7>.

var out := "D:/CivCity/.work/research_fix/shots/"
var level := 3
var play := false
var game: Game
var shots := 0


func _ready() -> void:
	for arg: String in OS.get_cmdline_user_args():
		if arg.begins_with("out="):
			out = arg.trim_prefix("out=").trim_suffix("/") + "/"
		elif arg.begins_with("lvl="):
			level = int(arg.trim_prefix("lvl="))
		elif arg == "play":
			play = true
	get_window().mode = Window.MODE_WINDOWED
	get_window().size = Vector2i(1920, 1080)
	Game.boot = {"play": "1"} if play else {"new": "1", "legion": "0"}
	game = (load("res://main.tscn") as PackedScene).instantiate() as Game
	game.can_save = false
	add_child(game)
	_run()


func frames(n: int) -> void:
	for i in n:
		await get_tree().process_frame


func seconds(s: float) -> void:
	await get_tree().create_timer(s, true, false, true).timeout


func shot(name: String) -> void:
	await frames(4)
	await RenderingServer.frame_post_draw
	var file := out + "%02d_%s.png" % [shots, name]
	shots += 1
	var img := get_viewport().get_texture().get_image()
	img.save_png(file)
	print("LOOK SHOT ", file, " ", img.get_size())


func hover(at: Vector2) -> void:
	var ev := InputEventMouseMotion.new()
	ev.position = at
	ev.global_position = at
	get_viewport().warp_mouse(at)
	get_viewport().push_input(ev, true)
	await frames(2)
	get_viewport().push_input(ev, true)


func center(c: Control) -> Vector2:
	return (c.get_global_transform_with_canvas() * Rect2(Vector2.ZERO, c.size)).get_center()


func _run() -> void:
	var waited := 0
	while not game.ready_done and waited < 18000:
		await frames(5)
		waited += 5
	DirAccess.make_dir_recursive_absolute(out)
	if not play:
		await seconds(3.0)
		await shot("tutorial_first_step")
	game.can_save = false
	game.settings["autosave"] = false
	game.settings["advisor_off"] = true
	game.rank_cine.force = false
	game.tutorial.step = Tutorial.STEPS.size()
	game.tutorial.card.hide()
	var hud: Hud = game.hud
	var city: City = game.city
	city.tips["tut"] = -1
	city.tips["ui"] = 3
	city.tips["rank_pressed"] = true
	if not play:
		city.level = level
		city.rp = 400
		var done := {}
		for r: Dictionary in Defs.RESEARCH:
			if int(r["lvl"]) < level and done.size() < 25:
				done[r["id"]] = true
		city.research = done
		hud.apply_reveal(level + 1)
	print("LOOK city level ", city.level, " rp ", city.rp, " research ", city.research.size())
	hud.set_speed(0.0)
	game._set_hour(10.5)
	I18n.set_lang("ru")
	await frames(30)
	print("LOOK window ", get_window().size, " root ", hud.root.size, " vp ", get_viewport().get_visible_rect().size)
	# наведение на кнопку исследований и на очки исследований наверху
	var rb: Control = hud.top_btns.get("research")
	if rb != null:
		await hover(center(rb))
		await seconds(1.2)
		await shot("hover_top_button")
	if hud.hover_rp != null:
		await hover(center(hud.hover_rp))
		await seconds(1.2)
		await shot("hover_rp")
	await hover(Vector2(5, 540))
	await seconds(0.3)
	hud._top_action("research")
	await seconds(2.0)
	var tree = hud.research_tree
	print("LOOK panel pos ", hud.research_panel.position, " size ", hud.research_panel.size, " scale ", hud.research_panel.scale)
	await shot("open")
	# карточки разного вида
	var picks := {}
	for id: String in tree.cards.keys():
		var card: Control = tree.cards[id]
		if not tree.is_on_scroll(card):
			continue
		var r := Defs.research(id)
		if city.research_done(id):
			picks["done"] = picks.get("done", id)
		elif int(r["lvl"]) > city.level:
			picks["locked"] = picks.get("locked", id)
		else:
			picks["open"] = picks.get("open", id)
	for kind: String in ["done", "open", "locked"]:
		if not picks.has(kind):
			continue
		var id: String = picks[kind]
		await hover(center(tree.cards[id]))
		await seconds(1.0)
		print("LOOK hover ", kind, " ", id, " popup ", tree.popup.visible, " pos ", tree.popup.position, " size ", tree.popup.size, " scale ", tree.popup.scale)
		await shot("hover_" + kind + "_" + id)
	# вкладки «закрыто»
	var tabs: Node = hud.research_panel.find_child("ResearchTabs", true, false)
	if tabs != null and tabs.get_child_count() > 1:
		await hover(center(tabs.get_child(1) as Control))
		await seconds(1.5)
		await shot("hover_locked_tab")
	# дальше по свитку: несколько рангов
	for rank in [2, 4, 6]:
		tree.select_rank(rank)
		await seconds(1.0)
		await shot("rank_%d" % rank)
		for id: String in tree.cards.keys():
			var card: Control = tree.cards[id]
			if tree.is_on_scroll(card) and int(Defs.research(id)["lvl"]) == rank:
				await hover(center(card))
				await seconds(1.0)
				print("LOOK hover rank", rank, " ", id, " popup ", tree.popup.visible, " size ", tree.popup.size, " scale ", tree.popup.scale)
				await shot("rank_%d_hover_%s" % [rank, id])
				break
	print("LOOK DONE shots=", shots)
	get_tree().quit(0)
