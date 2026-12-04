#!/usr/bin/env bash
# Вход через VK Play на сервере: записать в /etc/civcity.env VKPLAY_APP (ID игры в VK Play, GMRID) и VKPLAY_SECRET
# («Секрет для API игр» из кабинета VK Play, «Системные свойства»; лежит в secrets/vkplay_api_secret.txt, в git не попадает).
# Секрет едет на сервер внутри скрипта через ssh (stdin): в командной строке и журналах его нет. Остальные строки файла
# остаются как были. Службу перезапускает deploy.sh server (или «restart» здесь):
#   bash deploy/set_vkplay_env.sh            — только записать
#   bash deploy/set_vkplay_env.sh restart    — записать и перезапустить службу civcity
# Проверка без сервера: CIVCITY_SSH=env CIVCITY_ENV_FILE=/tmp/x.env bash deploy/set_vkplay_env.sh
set -euo pipefail
cd "$(dirname "$0")/.."
HOST=${CIVCITY_HOST:-root@141.133.188.72}
KEY=${CIVCITY_KEY:-secrets/civcity2_ed25519}
SSH=${CIVCITY_SSH:-ssh -i $KEY -o BatchMode=yes -o UserKnownHostsFile=secrets/known_hosts $HOST}
E=${CIVCITY_ENV_FILE:-/etc/civcity.env}
APP=${VKPLAY_APP:-52488}
F=secrets/vkplay_api_secret.txt
[ -s "$F" ] || { echo "ОШИБКА: нет $F" >&2; exit 1; }
SECRET=$(tr -d ' \r\n' < "$F")
[[ "$SECRET" =~ ^[A-Za-z0-9]{8,64}$ ]] || { echo "ОШИБКА: в $F что-то не то" >&2; exit 1; }
[[ "$APP" =~ ^[0-9]{1,12}$ ]] || { echo "ОШИБКА: VKPLAY_APP — число" >&2; exit 1; }
RESTART=0; [ "${1:-}" = restart ] && RESTART=1
$SSH bash -s -- "$E" "$RESTART" <<EOF
set -e
E="\$1"
touch "\$E"; chmod 600 "\$E"
{ grep -v -e '^VKPLAY_APP=' -e '^VKPLAY_SECRET=' "\$E" || true; printf 'VKPLAY_APP=%s\nVKPLAY_SECRET=%s\n' '$APP' '$SECRET'; } > "\$E.new"
chmod 600 "\$E.new"; mv -f "\$E.new" "\$E"
echo "   \$E: VKPLAY_APP=$APP, VKPLAY_SECRET записан (${#SECRET} знаков)"
if [ "\$2" = 1 ]; then
  systemctl restart civcity; sleep 3; systemctl is-active civcity
  P=\$(sed -n 's/^PORT=//p' "\$E" | tail -1)
  curl -fsS --max-time 5 "http://127.0.0.1:\${P:-3000}/api/health"; echo
fi
EOF
