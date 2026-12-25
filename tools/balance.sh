#!/bin/sh
# Большой прогон баланса в несколько процессов: tools/balance.sh [всего партий] [процессов] [номер первой партии]
# Номера партий постоянные, поэтому с теми же числами и тем же кодом таблицы повторяются точно.
# --fixed-fps 60: движок не ждёт реального времени, партии те же до байта, прогон в несколько раз быстрее.
# Печатает общие таблицы. Код выхода 0 — все партии доиграны, инварианты целы, SCRIPT ERROR нет.
cd "$(dirname "$0")/.." || exit 1
GODOT="${GODOT:-/Applications/Godot.app/Contents/MacOS/Godot}"
LOG_DIR="${LOG_DIR:-$(mktemp -d)}"
TOTAL=${1:-500}
JOBS=${2:-4}
FIRST=${3:-1}
PER_JOB=$(((TOTAL + JOBS - 1) / JOBS))

files=""
i=1
while [ "$i" -le "$JOBS" ]; do
	"$GODOT" --headless --fixed-fps 60 --path . --script res://tests/autorun.gd -- --games="$PER_JOB" --seed=$((FIRST + (i - 1) * PER_JOB)) --no-defer --dump="$LOG_DIR/part$i.json" >"$LOG_DIR/part$i.log" 2>&1 &
	files="$files${files:+,}$LOG_DIR/part$i.json"
	i=$((i + 1))
done
wait

errors=$(cat "$LOG_DIR"/part*.log | grep -c 'SCRIPT ERROR')
"$GODOT" --headless --path . --script res://tests/autorun.gd -- --merge="$files"
code=$?
echo "SCRIPT ERROR: $errors. Журналы: $LOG_DIR"
[ "$code" = 0 ] && [ "$errors" = 0 ]
