#!/bin/sh
# Все проверки проекта одной командой: импорт, затем сценарии и два автопрогона (одновременно).
# Код выхода 0 — всё зелёное. Журналы лежат в $LOG_DIR (по умолчанию новая временная папка).
cd "$(dirname "$0")/.." || exit 1
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
LOG_DIR="${LOG_DIR:-$(mktemp -d)}"
LIMIT=900 # секунд на один прогон: зависший не должен ждать вечно

run() { # имя, аргументы Godot
	name=$1
	shift
	perl -e 'alarm shift; exec @ARGV' "$LIMIT" "$GODOT" --headless --path . "$@" >"$LOG_DIR/$name.log" 2>&1
	echo $? >"$LOG_DIR/$name.code"
}

report() { # имя
	code=$(cat "$LOG_DIR/$1.code")
	errors=$(grep -cE 'SCRIPT ERROR|Parse Error' "$LOG_DIR/$1.log")
	if [ "$code" = 0 ] && [ "$errors" = 0 ]; then status=OK; else status=FAIL; failed=1; fi
	printf '%-11s %-4s (код %s, SCRIPT ERROR: %s)\n' "$1" "$status" "$code" "$errors"
}

failed=0
run import --import
report import
if [ "$failed" != 0 ]; then
	grep -E 'SCRIPT ERROR|Parse Error' -A3 "$LOG_DIR/import.log" | head -20
	echo "Журналы: $LOG_DIR"
	exit 1
fi

run scenarios --script res://tests/scenarios.gd &
run autorun --script res://tests/autorun.gd -- --games=25 &
run autorun_ai --script res://tests/autorun.gd -- --games=10 --ai &
wait

for name in scenarios autorun autorun_ai; do report "$name"; done
grep -hE '>>> СЦЕНАРИИ|>>> ИТОГ|post_move|lair_escape' "$LOG_DIR"/scenarios.log "$LOG_DIR"/autorun.log
grep -hE '  FAIL|!!! ИНВАРИАНТ' "$LOG_DIR"/*.log | head -20
grep -hE 'SCRIPT ERROR' -A3 "$LOG_DIR"/*.log | head -20
echo "Журналы: $LOG_DIR"
if [ "$failed" = 0 ]; then echo "ВСЁ ЗЕЛЁНОЕ"; else echo "ЕСТЬ ОШИБКИ"; fi
exit "$failed"
