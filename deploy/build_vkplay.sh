#!/usr/bin/env bash
# Папка игры для магазина VK Play — из готовой Windows-сборки build/game (сначала: bash tools/build_game.sh).
#
#   bash deploy/build_vkplay.sh      → build/vkplay/b<N>/CivCity  (N — номер сборки из build/game/version.json)
#
# Внутри — те же файлы, что качает наш лаунчер (CivCity.exe и наборы .pck), и store.txt со словом «vkplay»: по нему игра
# понимает, что она из VK Play (scripts/store.gd) — без аккаунта CivCity и сетевых режимов, без ссылок на сайты.
# Эту папку загружает утилита VK Play (GameCenterUploader или bstool, см. .work/vkplay/plan.md): исполняемый файл
# в настройках «Дистрибутивов» — CivCity.exe, 64 бита.
# Ничего не удаляет и не перезаписывает: каждая сборка — своя папка. Файлы — жёсткими ссылками на build/game (место на
# диске не тратится; build_game.sh не пишет в старые файлы, а кладёт новые на их место — копия здесь не меняется).
set -uo pipefail

ROOT=$(cd "$(dirname "$0")/.." && pwd)
SRC=$ROOT/build/game
die() { echo "ОШИБКА: $*" >&2; exit 1; }

[ -f "$SRC/version.json" ] || die "нет сборки в $SRC — сначала bash tools/build_game.sh"
N=$(python -I -c "import json,sys;print(int(json.load(open(sys.argv[1]))['build']))" "$SRC/version.json") || die "не читается $SRC/version.json"
# в коде игры должна быть поддержка store.txt (scripts/store.gd), иначе VK Play получит обычную игру со входом
grep -a -q "scripts/store.gd" "$SRC/CivCity.pck" || die "сборка $N без scripts/store.gd — пересоберите игру из нужной ветки"
DST=$ROOT/build/vkplay/b$N/CivCity
[ -e "$DST" ] && die "уже есть $DST (эта сборка уже подготовлена)"
mkdir -p "$DST" || die "не создать $DST"

for f in CivCity.exe CivCity.pck CivCity_ui.pck CivCity_models.pck CivCity_kit.pck CivCity_art.pck CivCity_music.pck version.json; do
  [ -f "$SRC/$f" ] || die "в сборке нет $f"
  ln "$SRC/$f" "$DST/$f" 2>/dev/null || cp "$SRC/$f" "$DST/$f" || die "не скопировать $f"
done
printf 'vkplay\n' > "$DST/store.txt"

echo "Готово: CivCity для VK Play, сборка $N → $DST"
total=0
for f in "$DST"/*; do
  s=$(stat -c %s "$f"); total=$((total + s))
  printf '  %-20s %9.2f МБ\n' "$(basename "$f")" "$(echo "$s" | awk '{print $1/1048576}')"
done
printf '  всего %.0f МБ, файлов: %d\n' "$(echo "$total" | awk '{print $1/1048576}')" "$(ls "$DST" | wc -l)"
