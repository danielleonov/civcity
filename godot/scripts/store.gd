class_name Store
extends RefCounted
## Откуда у игрока эта сборка игры.
##  "" — обычная: сайт civcity.ru и наш лаунчер (или архив для Mac). Всё как всегда.
##  "vkplay" — сборка для магазина VK Play: та же игра, только рядом с CivCity.exe лежит файл store.txt со словом
##     vkplay (его кладёт deploy/build_vkplay.sh). Для проверок — ещё --store=vkplay после «--» или CIVCITY_STORE=vkplay.
##
## Правила VK Play (documentation.vkplay.ru, «Модерация и публикация», п. 11–14): вход в игру — только через их Игровой
## центр; никаких ссылок и призывов на другие сайты. Пока входа через VK Play нет, в этой сборке:
##  - нет аккаунта CivCity: город и настройки на компьютере, без облака (Account.nologin);
##  - нет боёв с городами (кнопка «Арена» в крепости), друзей и союза (вкладки «Журнала») — всё это живёт на сервере;
##  - название города хранится в сохранении, без сервера (LegionNet.set_city_name);
##  - нет ссылки на Telegram в «Об игре».
## Обновляет такую сборку сам Игровой центр VK Play (лаунчера и своей проверки обновлений в ней нет).

static var _id := "?"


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


## Есть ли аккаунт CivCity и всё, что живёт на сервере: облако, бои с городами, друзья, союзы, испытание недели
static func online() -> bool:
	return not vkplay()


## Можно ли звать игрока на наш сайт и в Telegram
static func links() -> bool:
	return not vkplay()
