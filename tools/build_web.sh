#!/bin/bash
# Веб-версия игры для теста в браузере (не релиз).
#   tools/build_web.sh          собрать в build/web (нужны заготовки веб-сборки Godot 4.8)
#   tools/build_web.sh serve    собрать и запустить на http://127.0.0.1:8060/ (остановка: Ctrl+C)
# В режиме serve работает server/relay.py: он отдаёт и игру, и комнаты, так что можно открыть
# две вкладки, в одной создать комнату, во второй войти по коду или по ссылке `…/?room=КОД`.
# Особые заголовки сервера не нужны: сборка без потоков.
set -e
cd "$(dirname "$0")/.."
GODOT=${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}
rm -rf build/web && mkdir -p build/web
"$GODOT" --headless --path . --export-release "Web" build/web/index.html 2>&1 | grep -E 'ERROR|error' | grep -v 'Case mismatch\|file_access_unix' || true
[ -f build/web/index.pck ] || { echo "сборка не удалась"; exit 1; }
du -sh build/web | awk '{print "готово: build/web, "$1}'
if [ "$1" = "serve" ]; then
	echo "открой http://127.0.0.1:8060/ в Chrome или Safari, для игры вдвоём — две вкладки (Ctrl+C — остановить)"
	exec python3 server/relay.py --port 8060 --static build/web
fi
