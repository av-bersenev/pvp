class_name OnlineMatch
extends RefCounted
# Партия по сети: ответы и команды соперника, отпечатки, потеря связи, победа по неявке, возвращение.
# Связь с сервером — NetSession (board.net); null — партия не сетевая, и этот файл ничего не делает.

var board: Node2D # game_board.gd

const NET_SILENT_NOTICE: float = 20.0 # с какой секунды тишины соперника показывать отсчёт до победы по неявке

var banner: Label # полоса «нет связи» / «соперник не на связи»
var _rejoin_cover: CanvasLayer # занавес «Возвращаем вас в партию…»
var _waiting: bool = false # уже ждём действие соперника

func _init(p_board: Node2D) -> void:
	board = p_board

# Вернуться в начатую партию: сервер хранит все решения, игра на этом устройстве проходит их заново
# (тем же повтором, что и в тестах) и на последнем решении переходит в обычную партию.
func rejoin() -> void:
	show_rejoin_cover(true)
	var record: Dictionary = {"seed": board.net.seed_value, "mode": "online", "ai_difficulty": board.ai_difficulty, "auto_draft": false,
		"decisions": board.net.log_entries()}
	var ok: bool = await board.replayer.replay_record(record)
	show_rejoin_cover(false)
	if not ok and board.net_error.is_empty():
		fail("запись партии не повторилась: " + board.replayer.replay_error, "online.rejoin_failed")
		return
	if not board.net.forfeit_entry().is_empty() and not board.game_over:
		on_forfeit(board.net.forfeit_entry())

# Занавес на время возврата: игра за ним быстро проходит запись партии
func show_rejoin_cover(on: bool) -> void:
	if not on:
		if _rejoin_cover != null:
			_rejoin_cover.queue_free()
			_rejoin_cover = null
		return
	if _rejoin_cover != null:
		return
	var layer := CanvasLayer.new()
	layer.layer = 50
	var back := ColorRect.new()
	back.color = UITheme.SLATE_DARK
	back.set_anchors_preset(Control.PRESET_FULL_RECT)
	back.mouse_filter = Control.MOUSE_FILTER_STOP
	layer.add_child(back)
	var label: Label = UITheme.make_label(I18n.t("online.rejoining"), 44, UITheme.PARCHMENT)
	label.set_anchors_preset(Control.PRESET_FULL_RECT)
	label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	label.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	back.add_child(label)
	board.add_child(layer)
	_rejoin_cover = layer

func setup(data: Dictionary) -> void:
	board.net = NetSession.new()
	board.add_child(board.net)
	board.net.setup(data)
	board.net.failed.connect(func(reason: String): fail("обмен прерван: " + reason, "online.lost"))
	board.net.forfeit.connect(on_forfeit)
	board.net.start_sync() # с этой минуты сервер знает, что мы на связи
	build_banner()
	board.game_mode = "online"
	board.next_seed = board.net.seed_value

# Игрок who играет на другом телефоне
func is_remote(who: int) -> bool:
	return board.net != null and who >= 0 and who != board.net.player

# Отправить сопернику только что записанное решение
func share_decision(extra: Dictionary = {}) -> void:
	var index: int = board.decision_log.entries.size() - 1
	var entry: Dictionary = board.decision_log.entries[index].duplicate()
	entry.merge(extra)
	board.net.send(index, entry)

# Ответ соперника на вопрос игры: ждём его из сети и записываем, как свой
func remote_answer(about: Dictionary, who: int, options: Array) -> Variant:
	board.status_label.text = I18n.t("online.wait_opponent")
	var entry: Dictionary = await board.net.wait_entry(board.decision_log.entries.size())
	if str(entry.get("c", "")) == "forfeit":
		await board._net_halt # партию заканчивает _on_net_forfeit
	var kind: String = str(about["kind"])
	var value: Variant = entry.get("v")
	var fits: bool = str(entry.get("a", "")) == kind and int(entry.get("p", -2)) == who and (board._is_cancel(value) \
		or options.any(func(o): return not o.get("disabled", false) and typeof(o["value"]) == typeof(value) and o["value"] == value))
	if not fits:
		if not entry.is_empty():
			fail("партии разошлись: на вопрос «%s» игроку %d пришло %s" % [kind, who, entry], "online.desync")
		await board._net_halt
	board.decision_log.add_answer(kind, who, value)
	return value

# Ход соперника: его действия приходят из сети по одному
func take_command() -> void:
	if _waiting or board.net == null or not board.net_error.is_empty() or board.game_over or board.is_busy \
			or not board._game_started or not is_remote(board.current_turn):
		return
	_waiting = true
	var entry: Dictionary = await board.net.wait_entry(board.decision_log.entries.size())
	# пока открыто меню или окно, чужое действие подождёт
	while board.is_modal_open or board.pause_menu.is_open or board.overlay_layer.get_child_count() > 0:
		await board.get_tree().process_frame
	_waiting = false
	if entry.is_empty() or str(entry.get("c", "")) == "forfeit": # пусто — обмен окончен; неявку обрабатывает _on_net_forfeit
		return
	if not entry.has("c") or str(entry.get("h", "")) != board.state_hash():
		fail("партии разошлись: перед действием соперника %s состояние другое" % entry, "online.desync")
		return
	var command: Dictionary = entry.duplicate()
	command.erase("h")
	await board._apply_command(command)

# Сервер дописал в партию победу по неявке или сдачу: партия окончена, все ждущие вопросы замирают
func on_forfeit(entry: Dictionary) -> void:
	if board.game_over or not board.net_error.is_empty():
		return
	var loser: int = int(entry.get("p", -1))
	var why: String = str(entry.get("why", "silence"))
	if loser < 0 or loser >= board.players.size():
		return
	board.net_error = "forfeit" # так же, как остановка по ошибке: решения и окна больше ничего не пишут, но без сообщения об ошибке
	board.game_over = true
	board.turn_screen.set_buttons_disabled(true)
	board.highlight_layer.clear()
	if board.is_modal_open:
		board._modal_selected.emit("__cancel__") # открытое окно или выбор клетки закрываем: итог важнее
	var mine: bool = loser == board.net.player
	var key: String = "online.forfeit_%s_%s" % ["lose" if mine else "win", "left" if why == "left" else "silence"]
	var note: String = I18n.t(key) % (board.net.forfeit_after / 60) if key.ends_with("lose_silence") else I18n.t(key)
	print("ПОБЕДА ПО НЕЯВКЕ: проиграл игрок %d (%s)" % [loser + 1, why])
	board.feed.push(I18n.t("log.forfeit_%s" % ("left" if why == "left" else "silence")) % board.players[loser].display_name())
	board.player_info.close()
	board.cell_hints.close()
	board.victory.show(board.players[1 - loser], note)
	board.turn_screen.prepare()

# Узкая полоса сверху: «нет связи» или «соперник не на связи, победа через…»; обновляется дважды в секунду
func build_banner() -> void:
	if banner != null:
		return
	banner = UITheme.make_label("", 26, UITheme.PARCHMENT)
	banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	banner.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	banner.set_anchors_preset(Control.PRESET_TOP_WIDE)
	banner.offset_top = 238.0
	banner.offset_bottom = 294.0
	banner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	banner.add_theme_stylebox_override("normal", UITheme.box(Color(UITheme.SLATE_DARK, 0.92), UITheme.GOLD, 3, 10, Vector4(24, 10, 24, 10)))
	banner.add_theme_color_override("font_color", UITheme.GOLD_LIGHT)
	banner.visible = false
	board.hud_layer.add_child(banner)
	var timer := Timer.new()
	timer.wait_time = 0.5
	timer.ignore_time_scale = true
	timer.timeout.connect(refresh_banner)
	banner.add_child(timer)
	timer.start()

func refresh_banner() -> void:
	if banner == null or board.net == null:
		return
	var text: String = status_text()
	banner.visible = not text.is_empty() and not board.game_over
	banner.text = text

# Что сказать игроку о связи; пусто — всё хорошо
func status_text() -> String:
	if board.net.offline_seconds() >= 4.0:
		return I18n.t("online.offline")
	var silent: float = board.net.silent_now()
	if silent >= NET_SILENT_NOTICE:
		var left: int = maxi(0, int(ceil(float(board.net.forfeit_after) - silent)))
		return I18n.t("online.peer_silent") % ("%d:%02d" % [left / 60, left % 60])
	return ""

# Подтверждение выхода из сетевой партии: выход — это сдача
func confirm_leave() -> bool:
	var was_modal: bool = board.is_modal_open
	board.is_modal_open = true
	var ok: bool = await UITheme.confirm(board.overlay_layer, I18n.t("online.leave_title"), I18n.t("online.leave_text") % (board.net.forfeit_after / 60), I18n.t("online.leave_yes"), I18n.t("online.leave_no"))
	board.is_modal_open = was_modal
	return ok

# Продолжать нельзя: показываем причину и отпускаем только в меню
func fail(log_text: String, message_key: String) -> void:
	if not board.net_error.is_empty():
		return
	OnlineSave.delete() # продолжать нечего: возвращаться в эту партию больше не из чего
	board.net_error = log_text
	print("СЕТЬ: " + log_text)
	board.turn_screen.set_buttons_disabled(true)
	await board.modal.ask(I18n.t("online.stopped"), I18n.t(message_key), [{"label": I18n.t("victory.menu"), "value": "menu"}])
	board.draft.leave_to_menu()
