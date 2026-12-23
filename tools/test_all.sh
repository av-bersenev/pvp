#!/bin/sh
# Все проверки проекта одной командой: импорт, затем одновременно сценарии, правила без сцены, два автопрогона
# со случайными номерами партий (каждая ещё и повторяется по записи решений) и партии с постоянными
# номерами, журнал которых сверяется с tests/golden/; одновременно с ними — онлайн (tools/test_net.sh).
# Код выхода 0 — всё зелёное. Журналы лежат в $LOG_DIR (по умолчанию новая временная папка).
# --update-golden перезаписывает эталонные журналы: только после осознанной правки правил, бота или текстов лога.
cd "$(dirname "$0")/.." || exit 1
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
LOG_DIR="${LOG_DIR:-$(mktemp -d)}"
LIMIT=900 # секунд на один прогон: зависший не должен ждать вечно
UPDATE=0
[ "$1" = "--update-golden" ] && UPDATE=1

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
run rules --script res://tests/rules.gd &
run autorun --script res://tests/autorun.gd -- --games=25 --replay &
run autorun_ai --script res://tests/autorun.gd -- --games=10 --ai --replay &
run hotseat --script res://tests/autorun.gd -- --games=20 --seed=1 --journal="$LOG_DIR/hotseat.txt" --trace="$LOG_DIR/hotseat.trace" --viewlog="$LOG_DIR/hotseat.view" &
run ai_novice --script res://tests/autorun.gd -- --games=10 --seed=1001 --ai --novice --journal="$LOG_DIR/ai_novice.txt" --trace="$LOG_DIR/ai_novice.trace" --viewlog="$LOG_DIR/ai_novice.view" &
run solo --script res://tests/autorun.gd -- --games=1 --seed=20 --journal="$LOG_DIR/solo.txt" &
{ SKIP_IMPORT=1 LOG_DIR="$LOG_DIR" tools/test_net.sh >"$LOG_DIR/net.log" 2>&1; echo $? >"$LOG_DIR/net.code"; } &
wait

for name in scenarios rules autorun autorun_ai hotseat ai_novice solo net; do report "$name"; done
grep -E 'по сети|расхождение|FAIL' "$LOG_DIR/net.log"

# последняя партия серии, сыгранная отдельно, обязана совпасть: иначе партию не повторить по номеру
if ! sed -n '/^=== НОВАЯ ПАРТИЯ №20 /,$p' "$LOG_DIR/hotseat.txt" | cmp -s - "$LOG_DIR/solo.txt"; then
	echo "FAIL: партия №20 отдельно и в серии идёт по-разному"
	failed=1
fi

mkdir -p tests/golden
for name in hotseat ai_novice; do
	if [ "$UPDATE" = 1 ]; then
		if [ "$failed" = 0 ]; then
			cp "$LOG_DIR/$name.txt" "tests/golden/$name.txt"
			cp "$LOG_DIR/$name.trace" "tests/golden/$name.trace"
			cp "$LOG_DIR/$name.view" "tests/golden/$name.view"
			echo "эталоны $name перезаписаны"
		fi
	else
		if cmp -s "tests/golden/$name.txt" "$LOG_DIR/$name.txt"; then
			echo "журнал $name совпал с эталоном"
		else
			echo "FAIL: журнал $name разошёлся с эталоном:"
			diff "tests/golden/$name.txt" "$LOG_DIR/$name.txt" | head -10
			failed=1
		fi
		# отпечатки состояния по ходу партий: тут видно, что перенос состояния ничего не поменял
		if cmp -s "tests/golden/$name.trace" "$LOG_DIR/$name.trace"; then
			echo "отпечатки состояния $name совпали с эталоном"
		else
			echo "FAIL: отпечатки состояния $name разошлись с эталоном (первые отличия):"
			diff "tests/golden/$name.trace" "$LOG_DIR/$name.trace" | head -6
			failed=1
		fi
		# обращения правил к экрану («пульт»): порядок эффектов, пауз и вопросов не должен меняться при переносе правил
		if cmp -s "tests/golden/$name.view" "$LOG_DIR/$name.view"; then
			echo "обращения к экрану $name совпали с эталоном"
		else
			echo "FAIL: обращения к экрану $name разошлись с эталоном (первые отличия):"
			diff "tests/golden/$name.view" "$LOG_DIR/$name.view" | head -6
			failed=1
		fi
	fi
done
grep -hE '>>> СЦЕНАРИИ|БЕЗ СЦЕНЫ|>>> НОМЕРА|>>> ИТОГ|post_move|lair_escape' "$LOG_DIR"/scenarios.log "$LOG_DIR"/rules.log "$LOG_DIR"/autorun.log "$LOG_DIR"/autorun_ai.log
grep -hE '  FAIL|!!! ИНВАРИАНТ' "$LOG_DIR"/*.log | head -20
grep -hE 'SCRIPT ERROR' -A3 "$LOG_DIR"/*.log | head -20
echo "Журналы: $LOG_DIR"
if [ "$failed" = 0 ]; then echo "ВСЁ ЗЕЛЁНОЕ"; else echo "ЕСТЬ ОШИБКИ"; fi
exit "$failed"
