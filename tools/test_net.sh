#!/bin/sh
# Проверки онлайна на этом компьютере: ретранслятор, затем партии, где две копии игры без окон
# играют друг с другом (tests/net_client.gd). Журналы и решения обеих сторон сверяются побайтово.
# Ещё одна партия — с нарочно испорченным состоянием: расхождение должно быть замечено.
# Перед партиями — экран комнаты (tests/lobby.gd) против того же ретранслятора. Лимит хода
# задаёт создатель комнаты (по кругу 30, 45, 60 и «без лимита»): обе стороны обязаны получить его.
# GAMES=N — сколько партий, FIRST_SEED=N — номер первой. Код выхода 0 — всё зелёное.
# SERVER_URL=https://… — не поднимать свой ретранслятор, а играть через настоящий сервер (боевая проверка):
# проверки самого ретранслятора пропускаются, комнаты получают случайный префикс, опрос реже (POLL=секунды).
cd "$(dirname "$0")/.." || exit 1
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
LOG_DIR="${LOG_DIR:-$(mktemp -d)}"
GAMES="${GAMES:-4}"
FIRST_SEED="${FIRST_SEED:-501}"
POLL="${POLL:-0.02}"
ROOM_PREFIX=NET
if [ -n "$SERVER_URL" ]; then
	ROOM_PREFIX="N$(LC_ALL=C tr -dc 'A-Z0-9' </dev/urandom | head -c 4)"
	POLL="${POLL_REMOTE:-0.15}"
fi
export PYTHONDONTWRITEBYTECODE=1

if [ -z "$SKIP_IMPORT" ]; then
	"$GODOT" --headless --path . --import >"$LOG_DIR/net_import.log" 2>&1
fi

failed=0
if [ -n "$SERVER_URL" ]; then
	url="$SERVER_URL"
else
	if ! python3 server/test_relay.py >"$LOG_DIR/relay_test.log" 2>&1; then
		echo "FAIL: проверки ретранслятора"
		tail -20 "$LOG_DIR/relay_test.log"
		failed=1
	fi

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
		echo "FAIL: ретранслятор не запустился"
		exit 1
	fi
fi

# экран «Игра по сети»: создание, вход, ошибки, отмена, ссылка-приглашение
if perl -e 'alarm shift; exec @ARGV' 120 "$GODOT" --headless --path . --script res://tests/lobby.gd -- --server="$url" >"$LOG_DIR/net_lobby.log" 2>&1; then
	grep -h '^>>>' "$LOG_DIR/net_lobby.log"
else
	echo "FAIL: экран комнаты"
	grep -hE 'ПРОВАЛ|ERROR' "$LOG_DIR/net_lobby.log" | head -10
	failed=1
fi

side() { # роль, номер партии, имя журнала, прочие ключи
	role=$1
	seed=$2
	name=$3
	shift 3
	exec perl -e 'alarm shift; exec @ARGV' 180 "$GODOT" --headless --path . --script res://tests/net_client.gd -- \
		--role="$role" --seed="$seed" --server="$url" --room="$ROOM_PREFIX$name" --poll="$POLL" --out="$LOG_DIR/net_${name}_$role.txt" "$@" \
		>"$LOG_DIR/net_${name}_$role.log" 2>&1
}

games=""
i=0
while [ "$i" -lt "$GAMES" ]; do
	games="$games $((FIRST_SEED + i))"
	i=$((i + 1))
done

pids=""
n=0
for seed in $games; do
	turn=$(echo "30 45 60 0" | cut -d' ' -f$((n % 4 + 1)))
	n=$((n + 1))
	side host "$seed" "$seed" --turn="$turn" &
	pids="$pids $!"
	side join "$seed" "$seed" --turn="$turn" &
	pids="$pids $!"
done
for pid in $pids; do
	wait "$pid" || failed=1
done
for seed in $games; do
	a="$LOG_DIR/net_${seed}_host.txt"
	b="$LOG_DIR/net_${seed}_join.txt"
	if [ -s "$a" ] && cmp -s "$a" "$b"; then
		echo "партия по сети №$seed совпала у обеих сторон"
	else
		echo "FAIL: партия по сети №$seed"
		diff "$a" "$b" 2>&1 | head -10
		failed=1
	fi
	grep -h '^>>>' "$LOG_DIR/net_${seed}_host.log" "$LOG_DIR/net_${seed}_join.log"
done

# испорченная партия: одна сторона должна остановиться с расхождением, вторую после этого снимаем
side host 999 999 &
host=$!
side join 999 999 --sabotage=12 &
join=$!
while kill -0 "$host" 2>/dev/null && kill -0 "$join" 2>/dev/null; do
	sleep 0.3
done
sleep 1
kill "$host" "$join" 2>/dev/null
wait "$host" "$join" 2>/dev/null
if grep -q 'партии разошлись' "$LOG_DIR"/net_999_*.log; then
	echo "расхождение партий замечено"
else
	echo "FAIL: расхождение партий не замечено"
	tail -5 "$LOG_DIR"/net_999_*.log
	failed=1
fi

if grep -lE 'SCRIPT ERROR|Parse Error' "$LOG_DIR"/net_*.log; then
	grep -hE -A3 'SCRIPT ERROR|Parse Error' "$LOG_DIR"/net_*.log | head -20
	failed=1
fi
[ "$failed" = 0 ] || echo "Журналы: $LOG_DIR"
exit "$failed"
