#!/usr/bin/env bash
# Монтаж трейлера v3 для издателей (Remotion, promo/video/src/Promo3.tsx) из клипов public2/shots3.
#   bash promo/build_v3.sh                 # ролик 1920×1080 → promo/video/out/civcity-trailer-3.mp4
#   bash promo/build_v3.sh still 12.0      # один кадр (секунда) → .work/trailer2/stills/
#   bash promo/build_v3.sh vk              # для магазина VK Play: в финале без адреса сайта → out/civcity-trailer-3-vkplay.mp4
# Кадры Remotion рисует процессор (--gl=swangle); временные файлы — на диске D. Не запускать вместе с Godot.
set -eu
cd /d/CivCity/promo/video
export TEMP='D:\CivCity\.work\tmp' TMP='D:\CivCity\.work\tmp' TMPDIR='D:\CivCity\.work\tmp'
export npm_config_cache='D:/CivCity/.work/cache/npm' npm_config_update_notifier=false
mkdir -p /d/CivCity/.work/tmp out /d/CivCity/.work/trailer2/stills
CLI="node node_modules/@remotion/cli/remotion-cli.js"
if [ "${1:-}" = still ]; then
  f=$(python -c "print(round(float('$2')*30))")
  $CLI still src/index.ts Promo3 /d/CivCity/.work/trailer2/stills/t_$2.jpg --public-dir=public2 --gl=swangle --frame=$f --image-format=jpeg
  exit 0
fi
ENTRY=src/index.ts; ID=Promo3; OUTF=out/civcity-trailer-3.mp4
[ "${1:-}" = vk ] && { ENTRY=src/index_vk.tsx; ID=Promo3VK; OUTF=out/civcity-trailer-3-vkplay.mp4; }
$CLI render $ENTRY $ID $OUTF --public-dir=public2 --gl=swangle --codec=h264 --pixel-format=yuv420p --audio-codec=aac --audio-bitrate=256k --crf=18 --concurrency=4
