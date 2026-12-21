#!/bin/sh
# Быстрая проверка своего сервера снаружи: страница, движок, сертификат, создание и закрытие комнаты.
# Имя берётся из tools/server.local (PVP_DOMAIN) или первым параметром. Код выхода 0 — всё хорошо.
cd "$(dirname "$0")/.." || exit 1
[ -f tools/server.local ] && . ./tools/server.local
domain="${1:-$PVP_DOMAIN}"
[ -n "$domain" ] || { echo "нужно имя сервера: параметром или PVP_DOMAIN в tools/server.local"; exit 1; }
base="https://$domain"
failed=0
ok() { echo "ok:   $1"; }
bad() { echo "FAIL: $1"; failed=1; }

if curl -fsS -m 20 "$base/" 2>/dev/null | grep -q '<canvas'; then ok "страница игры открывается, сертификат принят"; else bad "страница игры не открылась"; fi
head=$(curl -sS -m 30 -o /dev/null -D - -H 'Accept-Encoding: zstd, gzip' "$base/index.wasm" 2>/dev/null | tr -d '\r')
echo "$head" | grep -qi '^content-type: application/wasm' && ok "движок отдаётся с правильным типом" || bad "у index.wasm не тот тип"
enc=$(echo "$head" | sed -n 's/^[Cc]ontent-[Ee]ncoding: //p')
[ -n "$enc" ] && ok "движок сжимается ($enc)" || bad "движок отдаётся без сжатия"

room=$(curl -sS -m 20 -X POST -H 'Content-Type: application/json' -d '{"build":"check","seed":1}' "$base/rooms" 2>/dev/null)
code=$(echo "$room" | python3 -c 'import json,sys; print(json.load(sys.stdin)["code"])' 2>/dev/null)
token=$(echo "$room" | python3 -c 'import json,sys; print(json.load(sys.stdin)["token"])' 2>/dev/null)
if [ -n "$code" ] && [ -n "$token" ]; then
	ok "комната создаётся ($code)"
	curl -sS -m 20 -X POST -H "X-Token: $token" -d '{}' "$base/rooms/$code/close" >/dev/null 2>&1
	status=$(curl -sS -m 20 -o /dev/null -w '%{http_code}' -H "X-Token: $token" "$base/rooms/$code?from=0" 2>/dev/null)
	[ "$status" = 404 ] && ok "комната закрывается" || bad "комната не закрылась (код $status)"
else
	bad "комната не создалась: $room"
fi
exit "$failed"
