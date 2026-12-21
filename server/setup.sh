#!/bin/bash
# Настройка сервера для онлайна «ПвП» (Ubuntu; нужны root, Caddy и Python 3). Можно запускать повторно.
# Запускает tools/deploy_server.sh setup; сам по себе: ssh root@СЕРВЕР 'bash -s' ИМЯ_ДЛЯ_HTTPS < server/setup.sh
# Что делает:
#   - пользователь pvp без входа и без прав: от него работает программа комнат;
#   - служба pvp-relay (/opt/pvp/relay.py на 127.0.0.1:8765), сама перезапускается, память ограничена;
#   - Caddy: HTTPS на ИМЯ_ДЛЯ_HTTPS, файлы игры из /srv/pvp/game, запросы /rooms* передаёт программе комнат.
# Старую настройку Caddy сохраняет один раз как Caddyfile.до-pvp. Файлы игры кладёт deploy_server.sh.
set -euo pipefail
DOMAIN=${1:?укажите имя для HTTPS первым параметром}
[ -f /opt/pvp/relay.py ] || { echo "нет /opt/pvp/relay.py: сначала tools/deploy_server.sh setup"; exit 1; }

id pvp >/dev/null 2>&1 || useradd --system --home-dir /opt/pvp --shell /usr/sbin/nologin pvp
mkdir -p /srv/pvp/releases
# до первой выкладки игры /srv/pvp/game указывает на прежнюю тестовую страницу, если она есть
if [ ! -e /srv/pvp/game ] && [ -d /srv/pvptest ]; then
	ln -sfn /srv/pvptest /srv/pvp/game
fi

cat >/etc/systemd/system/pvp-relay.service <<'UNIT'
[Unit]
Description=PvP relay (комнаты онлайна)
After=network.target

[Service]
User=pvp
Environment=PYTHONDONTWRITEBYTECODE=1
ExecStart=/usr/bin/python3 -u /opt/pvp/relay.py --host 127.0.0.1 --port 8765
Restart=always
RestartSec=2
MemoryMax=300M
TasksMax=200
NoNewPrivileges=yes
ProtectSystem=strict
ProtectHome=yes
PrivateTmp=yes
PrivateDevices=yes
ProtectKernelTunables=yes
ProtectKernelModules=yes
ProtectControlGroups=yes
RestrictAddressFamilies=AF_INET AF_INET6
CapabilityBoundingSet=

[Install]
WantedBy=multi-user.target
UNIT
systemctl daemon-reload
systemctl enable pvp-relay >/dev/null 2>&1
systemctl restart pvp-relay

[ -f /etc/caddy/Caddyfile.до-pvp ] || cp /etc/caddy/Caddyfile /etc/caddy/Caddyfile.до-pvp
cat >/etc/caddy/Caddyfile.new <<CADDY
$DOMAIN {
	encode zstd gzip {
		match {
			header Content-Type text/*
			header Content-Type application/javascript*
			header Content-Type application/json*
			header Content-Type application/wasm*
		}
	}
	handle /rooms* {
		reverse_proxy 127.0.0.1:8765
	}
	handle {
		root * /srv/pvp/game
		header Cache-Control "no-cache"
		file_server
	}
}
CADDY
caddy validate --config /etc/caddy/Caddyfile.new --adapter caddyfile >/dev/null
mv /etc/caddy/Caddyfile.new /etc/caddy/Caddyfile
systemctl reload caddy

sleep 1
echo "служба комнат: $(systemctl is-active pvp-relay), Caddy: $(systemctl is-active caddy)"
