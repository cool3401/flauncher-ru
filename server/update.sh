#!/bin/sh
# Обновляет зеркало для клиентов «Дома TV»:
#  1) ru.m3u — свободные каналы из открытого списка iptv-org
#  2) последние APK SmartTube и v2rayNG (официальные релизы с GitHub,
#     скачиваются СЕРВЕРОМ один раз — клиент на GitHub не ходит)
# Запускается cron'ом контейнера (раз в час) и вручную.

set -u
HTML=/usr/share/nginx/html
mkdir -p "$HTML/iptv" "$HTML/apps"

# --- IPTV плейлист -------------------------------------------------------
wget -q -T 30 -O "$HTML/iptv/ru.m3u.tmp" \
  "https://iptv-org.github.io/iptv/countries/ru.m3u" \
  && mv "$HTML/iptv/ru.m3u.tmp" "$HTML/iptv/ru.m3u" \
  && echo "$(date -u +%FT%TZ) ru.m3u updated" >> /var/log/update.log

# --- SmartTube (официальный релиз, armeabi-v7a) --------------------------
SMARTTUBE_JSON=$(wget -q -T 30 -O - \
  "https://api.github.com/repos/yuliskov/SmartTube/releases/latest")
SMARTTUBE_URL=$(printf '%s' "$SMARTTUBE_JSON" \
  | tr ',' '\n' | grep 'browser_download_url' \
  | grep 'armeabi-v7a' | grep '\.apk' | head -1 \
  | sed 's/.*"browser_download_url": *"//; s/"//')
if [ -n "${SMARTTUBE_URL:-}" ]; then
  wget -q -T 120 -O "$HTML/apps/smarttube.apk.tmp" "$SMARTTUBE_URL" \
    && mv "$HTML/apps/smarttube.apk.tmp" "$HTML/apps/smarttube.apk" \
    && echo "$(date -u +%FT%TZ) smarttube.apk updated ($SMARTTUBE_URL)" >> /var/log/update.log
fi

# --- v2rayNG (официальный релиз, armeabi-v7a) ----------------------------
V2RAYNG_JSON=$(wget -q -T 30 -O - \
  "https://api.github.com/repos/2dust/v2rayNG/releases/latest")
V2RAYNG_URL=$(printf '%s' "$V2RAYNG_JSON" \
  | tr ',' '\n' | grep 'browser_download_url' \
  | grep 'armeabi-v7a' | grep '\.apk' | grep -v '\.sig' | head -1 \
  | sed 's/.*"browser_download_url": *"//; s/"//')
if [ -n "${V2RAYNG_URL:-}" ]; then
  wget -q -T 120 -O "$HTML/apps/v2rayng.apk.tmp" "$V2RAYNG_URL" \
    && mv "$HTML/apps/v2rayng.apk.tmp" "$HTML/apps/v2rayng.apk" \
    && echo "$(date -u +%FT%TZ) v2rayng.apk updated ($V2RAYNG_URL)" >> /var/log/update.log
fi

# --- manifest для приложения --------------------------------------------
SMARTTUBE_VER=$(printf '%s' "$SMARTTUBE_JSON" | tr ',' '\n' | grep '"tag_name"' | head -1 | sed 's/.*: *"//; s/".*//')
V2RAYNG_VER=$(printf '%s' "$V2RAYNG_JSON" | tr ',' '\n' | grep '"tag_name"' | head -1 | sed 's/.*: *"//; s/".*//')
UPDATED=$(date -u +%FT%TZ)

cat > "$HTML/manifest.json.tmp" <<EOF
{
  "updated": "$UPDATED",
  "iptv": {"url": "/iptv/ru.m3u"},
  "ads": {"enabled": false, "preRollEveryLaunches": 5, "preRollSeconds": 8},
  "apps": {
    "SmartTube": {"apk": "/apps/smarttube.apk", "version": "${SMARTTUBE_VER:-unknown}"},
    "v2rayNG": {"apk": "/apps/v2rayng.apk", "version": "${V2RAYNG_VER:-unknown}"}
  }
}
EOF
mv "$HTML/manifest.json.tmp" "$HTML/manifest.json"
echo "$(date -u +%FT%TZ) manifest updated" >> /var/log/update.log
