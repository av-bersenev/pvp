#!/bin/sh
# Партия по сети на одном Mac: ретранслятор и два окна игры, левое создаёт комнату, правое входит.
# Закройте оба окна — ретранслятор остановится сам.
cd "$(dirname "$0")/.." || exit 1
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
LOG_DIR="$(mktemp -d)"
export PYTHONDONTWRITEBYTECODE=1

python3 -u server/relay.py --port 0 >"$LOG_DIR/relay.log" 2>&1 &
relay=$!
trap 'kill $relay 2>/dev/null' EXIT INT TERM
url=""
for _ in 1 2 3 4 5 6 7 8 9 10; do
	url=$(sed -n 's/^relay: //p' "$LOG_DIR/relay.log")
	[ -n "$url" ] && break
	sleep 0.3
done
if [ -z "$url" ]; then
	echo "Ретранслятор не запустился:"
	cat "$LOG_DIR/relay.log"
	exit 1
fi

window() { # роль, положение окна
	"$GODOT" --path . --resolution 450x800 --position "$2" -- --online="$1" --room="$room" --server="$url"
}

room="L$(date +%H%M%S)"
window host 60,80 >"$LOG_DIR/host.log" 2>&1 &
a=$!
window join 540,80 >"$LOG_DIR/join.log" 2>&1 &
b=$!
echo "Открыты два окна, журналы: $LOG_DIR"
wait $a $b
