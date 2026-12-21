#!/bin/sh
# Обновить игру и программу комнат на своём сервере (Ubuntu, Caddy, вход по ключу).
#   tools/deploy_server.sh            собрать веб-версию и выложить
#   tools/deploy_server.sh setup      то же + первая настройка сервера (server/setup.sh), можно повторять
#   tools/deploy_server.sh firewall   включить брандмауэр (server/firewall.sh) и проверить вход
#   tools/deploy_server.sh rollback   вернуть предыдущую версию игры (на сервере хранятся три последних)
# Адрес берётся из tools/server.local (в git не попадает):
#   PVP_HOST=адрес, по которому заходят по SSH (root)
#   PVP_DOMAIN=имя для HTTPS, по нему открывают игру
#   PVP_KEY=файл ключа (необязательно, по умолчанию ~/.ssh/id_ed25519)
# Новая версия игры включается одним переключением ссылки, так что игрок не получит половину файлов.
# Программа комнат перезапускается, только если она изменилась: при этом идущие партии прерываются.
set -e
cd "$(dirname "$0")/.."
[ -f tools/server.local ] && . ./tools/server.local
if [ -z "$PVP_HOST" ] || [ -z "$PVP_DOMAIN" ]; then
	echo "нет tools/server.local с PVP_HOST и PVP_DOMAIN (см. комментарий в начале этого файла)"
	exit 1
fi
KEY="${PVP_KEY:-$HOME/.ssh/id_ed25519}"
remote() {
	ssh -o BatchMode=yes -o IdentitiesOnly=yes -o ConnectTimeout=15 -i "$KEY" "root@$PVP_HOST" "$@"
}
mode="${1:-}"

if [ "$mode" = firewall ]; then
	remote 'bash -s' <server/firewall.sh
	if remote 'echo "новый вход по ключу работает"'; then
		exit 0
	fi
	echo "ВНИМАНИЕ: новый вход не удался. Отключите брандмауэр в панели хостинга: ufw disable"
	exit 1
fi

if [ "$mode" = rollback ]; then
	remote 'prev=$(ls -1dt /srv/pvp/releases/* | sed -n 2p); [ -n "$prev" ] || { echo "предыдущей версии нет"; exit 1; }; ln -sfn "$prev" /srv/pvp/game.new && mv -T /srv/pvp/game.new /srv/pvp/game && echo "включена версия $prev"'
	exit
fi

tools/build_web.sh

echo "--- программа комнат"
local_sum=$(shasum -a 256 server/relay.py | cut -d' ' -f1)
remote_sum=$(remote 'sha256sum /opt/pvp/relay.py 2>/dev/null | cut -d" " -f1' || true)
relay_changed=0
if [ "$local_sum" != "$remote_sum" ]; then
	relay_changed=1
	remote 'mkdir -p /opt/pvp && cat >/opt/pvp/relay.py.new && chmod 644 /opt/pvp/relay.py.new && mv /opt/pvp/relay.py.new /opt/pvp/relay.py' <server/relay.py
	echo "relay.py обновлён"
else
	echo "relay.py без изменений"
fi

if [ "$mode" = setup ]; then
	echo "--- первая настройка сервера"
	remote 'bash -s' "$PVP_DOMAIN" <server/setup.sh
	relay_changed=0 # setup уже перезапустил службу
fi

echo "--- игра"
release=$(date +%Y%m%d-%H%M%S)
remote "mkdir -p /srv/pvp/releases/$release"
COPYFILE_DISABLE=1 tar --no-xattrs -C build/web -cf - . | remote "tar -xf - -C /srv/pvp/releases/$release && chmod -R a+rX /srv/pvp/releases/$release"
remote "ln -sfn /srv/pvp/releases/$release /srv/pvp/game.new && mv -T /srv/pvp/game.new /srv/pvp/game && ls -1dt /srv/pvp/releases/* | tail -n +4 | xargs -r rm -rf"
echo "выложена версия $release"

if [ "$relay_changed" = 1 ]; then
	remote 'systemctl restart pvp-relay'
	echo "служба комнат перезапущена (идущие партии прерваны)"
fi

echo "--- проверка"
tools/check_server.sh
