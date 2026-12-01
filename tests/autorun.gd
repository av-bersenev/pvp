extends SceneTree
# Headless-прогон автотеста: играет N партий подряд без окна и без участия человека.
# Запуск (из корня репозитория):
#   $GODOT --headless --path . --script res://tests/autorun.gd -- --games=15
# Ошибки скриптов (SCRIPT ERROR) печатаются движком в вывод — ищите их grep'ом.

const DEFAULT_GAMES: int = 15
const TEST_TIME_SCALE: float = 40.0
const MAX_FRAMES_PER_GAME: int = 200000 # защита от зависания одной партии

func _initialize() -> void:
	_run.call_deferred()

func _parse_games() -> int:
	for arg in OS.get_cmdline_user_args():
		if arg.begins_with("--games="):
			return maxi(1, arg.trim_prefix("--games=").to_int())
	return DEFAULT_GAMES

func _run() -> void:
	var games: int = _parse_games()
	var board = load("res://scenes/game_board.tscn").instantiate()
	root.add_child(board)
	await process_frame
	await process_frame
	# Первая партия стартует с ручного драфта — выбираем «Случайный драфт»
	board._modal_selected.emit("__random_all__")

	var finished: int = 0
	for g in games:
		while board.is_busy or board.is_modal_open:
			await process_frame
		board._on_auto_test_button_pressed()
		Engine.time_scale = TEST_TIME_SCALE
		var frames: int = 0
		while board.is_auto_test and frames < MAX_FRAMES_PER_GAME:
			frames += 1
			await process_frame
		if frames >= MAX_FRAMES_PER_GAME:
			push_error("Партия %d зависла (превышен лимит кадров)" % (g + 1))
			quit(1)
			return
		if board.game_over:
			finished += 1
		print(">>> ПАРТИЯ %d/%d ЗАВЕРШЕНА, game_over=%s" % [g + 1, games, board.game_over])

	print(">>> ИТОГ: доиграно %d из %d партий" % [finished, games])
	quit(0 if finished == games else 1)
