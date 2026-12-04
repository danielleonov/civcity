class_name Store
extends RefCounted
## Откуда у игрока эта сборка игры.
##  "" — обычная: сайт civcity.ru и наш лаунчер (или архив для Mac). Всё как всегда.
##  "vkplay" — сборка для магазина VK Play: та же игра, только рядом с CivCity.exe лежит файл store.txt со словом
##     vkplay (его кладёт deploy/build_vkplay.sh). Для проверок — ещё --store=vkplay после «--» или CIVCITY_STORE=vkplay.
##
## Правила VK Play (documentation.vkplay.ru, «Модерация и публикация», п. 11–14): вход в игру — только через их Игровой
## центр; никаких ссылок и призывов на другие сайты. Поэтому в этой сборке:
##  - вход в аккаунт CivCity — сам, через VK Play: Игровой центр запускает игру с --sz_pers_id=<ID игрока>
##    --sz_token=<одноразовый код> («проброс авторизации» в кабинете VK Play, раздел «Дистрибутивы»), игра отдаёт их
##    серверу (POST /api/vkplay/login, server/vkplay.js), тот сверяет код с VK Play и пускает в аккаунт игрока
##    (заводит его при первом входе). Окна входа с почтой и паролем, «Выйти» и «Забыли пароль» нет (Account.vk_mode);
##  - со входом — облако, бои с городами, друзья, союзы, испытание недели — как у всех;
##  - запустили CivCity.exe мимо Игрового центра (кода нет) — игра без аккаунта: город на компьютере, без облака
##    (Account.nologin), без «Арены», друзей и союза, название города — в сохранении (LegionNet.set_city_name);
##  - нет ссылки на Telegram в «Об игре».
## Обновляет такую сборку сам Игровой центр VK Play (лаунчера и своей проверки обновлений в ней нет).

static var _id := "?"
static var _vk = null


## Имя магазина: "" (сайт и лаунчер) или "vkplay"
static func id() -> String:
	if _id != "?":
		return _id
	var s := ""
	for a in OS.get_cmdline_user_args():
		if a.begins_with("--store="):
			s = a.trim_prefix("--store=")
	if s == "":
		s = OS.get_environment("CIVCITY_STORE")
	if s == "" and not OS.has_feature("editor"):
		var p := OS.get_executable_path().get_base_dir().path_join("store.txt")
		if FileAccess.file_exists(p):
			s = FileAccess.get_file_as_string(p)
	_id = s.strip_edges().to_lower()
	return _id


static func vkplay() -> bool:
	return id() == "vkplay"


## Вход от Игрового центра VK Play: {"uid", "token"} или {} (не VK Play, или игру запустили мимо Игрового центра).
## Игровой центр кладёт их в обычную командную строку (не после «--»), проверки — после «--»
static func vk_auth() -> Dictionary:
	if _vk != null:
		return _vk
	var d := {}
	if vkplay():
		for a in OS.get_cmdline_args() + OS.get_cmdline_user_args():
			if a.begins_with("--sz_pers_id="):
				d["uid"] = a.trim_prefix("--sz_pers_id=").strip_edges()
			elif a.begins_with("--sz_token="):
				d["token"] = a.trim_prefix("--sz_token=").strip_edges()
		if String(d.get("uid", "")) == "" or String(d.get("token", "")) == "":
			d = {}
	_vk = d
	return d


## Есть ли аккаунт CivCity и всё, что живёт на сервере: облако, бои с городами, друзья, союзы, испытание недели
static func online() -> bool:
	return not vkplay() or not vk_auth().is_empty()


## Можно ли звать игрока на наш сайт и в Telegram
static func links() -> bool:
	return not vkplay()
