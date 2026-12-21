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
		>"$LOG_DIR/net_${name}_$role$LOG_SUFFIX.log" 2>&1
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

# возврат в партию: одна сторона «закрывает вкладку» после N решений (--vanish), через секунду запускается заново
# (--rejoin) и доигрывает партию по записи сервера; журналы и решения обеих сторон обязаны совпасть побайтово
rejoin_case() {
	label=$1 seed=$2 leaver=$3 after=$4 turn=$5
	if [ "$leaver" = host ]; then stayer=join; else stayer=host; fi
	side "$stayer" "$seed" "rj$seed" --turn="$turn" &
	p_stay=$!
	(LOG_SUFFIX=_before; side "$leaver" "$seed" "rj$seed" --turn="$turn" --vanish="$after") &
	p_leave=$!
	wait "$p_leave"
	sleep 1
	side "$leaver" "$seed" "rj$seed" --turn="$turn" --rejoin=1 &
	p_back=$!
	wait "$p_stay" "$p_back" || failed=1
	if [ -s "$LOG_DIR/net_rj${seed}_host.txt" ] && cmp -s "$LOG_DIR/net_rj${seed}_host.txt" "$LOG_DIR/net_rj${seed}_join.txt"; then
		echo "$label: партия по сети №$seed доиграна после возвращения, обе стороны совпали"
	else
		echo "FAIL: $label"
		diff "$LOG_DIR/net_rj${seed}_host.txt" "$LOG_DIR/net_rj${seed}_join.txt" 2>&1 | head -10
		tail -3 "$LOG_DIR/net_rj${seed}_${leaver}.log"
		failed=1
	fi
}
rejoin_case "гость вернулся посреди партии" 1101 join 30 45
rejoin_case "хозяин вернулся посреди партии" 1102 host 40 0
rejoin_case "гость вернулся в драфте" 1103 join 3 30

# неявка и сдача: ещё один ретранслятор, где тишина соперника длится 6 секунд (в игре — 180).
# Одна сторона посреди партии «закрывает вкладку» (--vanish) или сдаётся (--surrender), вторая обязана получить победу.
if [ -z "$SERVER_URL" ]; then
	python3 -u server/relay.py --port 0 --forfeit-after 6 >"$LOG_DIR/relay2.log" 2>&1 &
	relay2=$!
	trap 'kill $relay $relay2 2>/dev/null' EXIT INT TERM
	url2=""
	for _ in 1 2 3 4 5 6 7 8 9 10; do
		url2=$(sed -n 's/^relay: //p' "$LOG_DIR/relay2.log")
		[ -n "$url2" ] && break
		sleep 0.3
	done
	url_main="$url"
	url="$url2"
	# название случая, номер партии, кто уходит (host|join), как (vanish|surrender), после скольких решений, что ждём в журнале
	forfeit_case() {
		label=$1 seed=$2 leaver=$3 how=$4 after=$5 expect=$6
		if [ "$leaver" = host ]; then stayer=join; else stayer=host; fi
		started=$(date +%s)
		side "$leaver" "$seed" "ff$seed" "--$how=$after" &
		p1=$!
		side "$stayer" "$seed" "ff$seed" &
		p2=$!
		wait "$p1" "$p2"
		took=$(( $(date +%s) - started ))
		if grep -q "КОНЕЦ ПО НЕЯВКЕ: итог на экране показан" "$LOG_DIR/net_ff${seed}_${stayer}.log" \
				&& grep -q "$expect" "$LOG_DIR/net_ff${seed}_${stayer}.log"; then
			echo "$label: победа присуждена за ${took} с"
		else
			echo "FAIL: $label"
			tail -4 "$LOG_DIR/net_ff${seed}_${stayer}.log"
			failed=1
		fi
	}
	forfeit_case "гость пропал посреди партии (неявка)" 1001 join vanish 25 "ПОБЕДА ПО НЕЯВКЕ: проиграл игрок 2 (silence)"
	forfeit_case "хозяин пропал посреди партии (неявка)" 1002 host vanish 26 "ПОБЕДА ПО НЕЯВКЕ: проиграл игрок 1 (silence)"
	forfeit_case "гость пропал в драфте (неявка)" 1003 join vanish 3 "ПОБЕДА ПО НЕЯВКЕ: проиграл игрок 2 (silence)"
	forfeit_case "гость сдался посреди партии" 1004 join surrender 25 "ПОБЕДА ПО НЕЯВКЕ: проиграл игрок 2 (left)"
	forfeit_case "хозяин сдался в драфте" 1005 host surrender 2 "ПОБЕДА ПО НЕЯВКЕ: проиграл игрок 1 (left)"
	url="$url_main"
fi

if grep -lE 'SCRIPT ERROR|Parse Error' "$LOG_DIR"/net_*.log; then
	grep -hE -A3 'SCRIPT ERROR|Parse Error' "$LOG_DIR"/net_*.log | head -20
	failed=1
fi
[ "$failed" = 0 ] || echo "Журналы: $LOG_DIR"
exit "$failed"
