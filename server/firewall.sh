#!/bin/bash
# Брандмауэр: снаружи открыты только вход по SSH (22) и сайт (80, 443). Запускать на сервере от root.
# Сначала разрешаем 22, чтобы не запереть себя; после включения проверьте новый вход по ключу
# (tools/deploy_server.sh firewall делает это сам). Выключить: ufw disable.
set -euo pipefail
ufw allow 22/tcp
ufw allow 80/tcp
ufw allow 443/tcp
ufw allow 443/udp
ufw --force enable
ufw status verbose | head -12
