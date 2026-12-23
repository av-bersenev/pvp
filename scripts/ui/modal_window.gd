class_name ModalWindow
extends RefCounted
# Окно выбора: показать вопрос и дождаться ответа (ask). Решения игры идут через _decide доски, чтобы попасть в запись.
# Ответ приходит сигналом доски _modal_selected.

var board: Node2D # game_board.gd

const NEWBIE_ARTIFACTS: Array[String] = ["sword_of_honor", "hero_shield", "double_dragon", "spellbook"]

var overlay: ColorRect
var title_label: Label
var desc_label: Label
var art: TextureRect # картинка в шапке окна (атакующее чудище), обычно скрыта
var list_box: VBoxContainer
var grid_box: GridContainer
var card_grid: GridContainer # 1 колонка карточек (артефакты, герои)
var footer: VBoxContainer # кнопки под карточками («Закрыть», «Пропустить»), вне прокрутки
var hero_select: HeroSelect # экран выбора героя внутри modal_overlay
var artifact_select: ArtifactSelect # экран выбора артефакта внутри modal_overlay: стартового и на клетке
var inventory: InventoryPanel # инвентарь ходящего героя внутри modal_overlay
var inventory_head: Dictionary = {} # заполнено — следующее окно покажет инвентарь (HeroPanel.open)
var inventory_items: Array = []
var reward_choice: bool = false # открыт выбор артефакта на клетке или в портале
var window: PanelContainer # обычное окно с карточками и кнопками
var starter_line: String = "" # «Игрок 1 · Чарли» и портрет героя для экрана стартового артефакта
var starter_portrait: Texture2D
var draft_menu_button: Button # «← В главное меню» на экранах драфта (не входит в варианты выбора)
var draft_recommend_button: Button # «Рекомендуемый для новичка» на выборе стартового артефакта (тоже вне options)
var starter_choice: bool = false # открыт выбор стартового артефакта
var peek_back_button: Button

func _init(p_board: Node2D) -> void:
	board = p_board

# Окно выбора: заголовок, таймер, картинка, текст, варианты; поверх него экраны выбора героя и артефакта
func build() -> void:
	overlay = ColorRect.new()
	overlay.color = UITheme.SHADE
	overlay.position = Vector2.ZERO
	overlay.set_anchors_preset(Control.PRESET_FULL_RECT)
	overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	overlay.visible = false
	board.ui_layer.add_child(overlay)
	
	var panel := UITheme.center_panel(overlay, Vector2(1000, 1500), true)
	window = panel
	panel.add_theme_stylebox_override("panel", UITheme.window_style())
	
	var vbox := VBoxContainer.new()
	vbox.add_theme_constant_override("separation", 16)
	panel.add_child(vbox)
	
	title_label = Label.new()
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	title_label.add_theme_font_size_override("font_size", 40)
	title_label.add_theme_color_override("font_color", UITheme.GOLD_LIGHT)
	title_label.add_theme_stylebox_override("normal", UITheme.title_style())
	vbox.add_child(title_label)
	
	# Таймер внутри окна: само окно перекрывает плашку хода с основным таймером
	board.timer.box = VBoxContainer.new()
	board.timer.box.add_theme_constant_override("separation", 4)
	board.timer.box.visible = false
	vbox.add_child(board.timer.box)
	board.timer.label = Label.new()
	board.timer.label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	board.timer.label.add_theme_font_size_override("font_size", 26)
	board.timer.box.add_child(board.timer.label)
	var timer_track := Control.new()
	timer_track.custom_minimum_size = Vector2(0, 6)
	board.timer.box.add_child(timer_track)
	board.timer.bar = ColorRect.new()
	board.timer.bar.mouse_filter = Control.MOUSE_FILTER_IGNORE
	timer_track.add_child(board.timer.bar)
	board.timer.bar.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	
	art = UITheme.make_art(null, 160.0, false, UITheme.PARCHMENT)
	art.size_flags_horizontal = Control.SIZE_SHRINK_CENTER
	art.visible = false
	vbox.add_child(art)
	
	desc_label = Label.new()
	desc_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	desc_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	desc_label.add_theme_font_size_override("font_size", 31)
	desc_label.add_theme_color_override("font_color", UITheme.PARCHMENT)
	vbox.add_child(desc_label)
	
	var scroll := ScrollContainer.new()
	scroll.size_flags_vertical = Control.SIZE_EXPAND_FILL
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	vbox.add_child(scroll)
	
	var content_holder := VBoxContainer.new()
	content_holder.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	content_holder.add_theme_constant_override("separation", 14)
	scroll.add_child(content_holder)
	
	list_box = VBoxContainer.new()
	list_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list_box.add_theme_constant_override("separation", 14)
	content_holder.add_child(list_box)
	
	card_grid = GridContainer.new()
	card_grid.columns = 1
	card_grid.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	card_grid.add_theme_constant_override("h_separation", 16)
	card_grid.add_theme_constant_override("v_separation", 16)
	content_holder.add_child(card_grid)
	
	grid_box = GridContainer.new()
	grid_box.columns = 6
	grid_box.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	grid_box.add_theme_constant_override("h_separation", 10)
	grid_box.add_theme_constant_override("v_separation", 10)
	content_holder.add_child(grid_box)
	
	footer = VBoxContainer.new()
	footer.add_theme_constant_override("separation", 12)
	vbox.add_child(footer)
	
	hero_select = HeroSelect.new()
	hero_select.name = "HeroSelect"
	hero_select.visible = false
	hero_select.chosen.connect(answer)
	hero_select.back_pressed.connect(board.draft.leave_to_menu)
	overlay.add_child(hero_select) # последним: непрозрачный экран поверх обычного окна
	artifact_select = ArtifactSelect.new()
	artifact_select.name = "ArtifactSelect"
	artifact_select.visible = false
	artifact_select.chosen.connect(answer)
	artifact_select.back_pressed.connect(_on_select_back)
	overlay.add_child(artifact_select)
	inventory = InventoryPanel.new()
	inventory.name = "Inventory"
	inventory.visible = false
	inventory.chosen.connect(answer)
	inventory.closed.connect(func(): answer("__cancel__"))
	overlay.add_child(inventory)
	
	# Выход из драфта: отдельная кнопка вне options, чтобы не менять варианты выбора и ответы тестов
	draft_recommend_button = UITheme.make_button(I18n.t("draft.recommended"), "gold", 30)
	draft_recommend_button.set_meta("i18n_key", "draft.recommended")
	draft_recommend_button.visible = false
	draft_recommend_button.pressed.connect(_on_draft_recommend_pressed)
	vbox.add_child(draft_recommend_button)
	draft_menu_button = UITheme.make_button(I18n.t("draft.menu"), "stone", 28)
	draft_menu_button.set_meta("i18n_key", "draft.menu")
	draft_menu_button.visible = false
	draft_menu_button.pressed.connect(board.draft.leave_to_menu)
	vbox.add_child(draft_menu_button)

# Данные карточки артефакта: иллюстрация, название, метки типа применения, описание, причина недоступности
func artifact_card(aid: String, title: String, note: String = "") -> Dictionary:
	var a: Dictionary = GameData.ARTIFACTS[aid]
	return {"title": title, "tags": UITheme.artifact_tags(a["use"], a.get("dungeon_only", false)), "desc": GameData.artifact_desc(aid), "note": note, "icon": ArtAssets.artifact_icon(aid)}

func hero_card(hid: String) -> Dictionary:
	return {"title": GameData.hero_name(hid), "subtitle": "«%s»" % GameData.hero_ability(hid), "desc": GameData.hero_desc(hid),
		"icon": ArtAssets.hero_portrait(hid), "icon_round": true, "icon_size": 144.0}

# Только показ вопроса и получение ответа. Решения игры идут через _decide, чтобы попасть в запись.
func ask(title: String, desc: String, options: Array, use_grid: bool = false, who: int = -1, header_art: Texture2D = null, hero_line: String = "", about: Dictionary = {}) -> Variant:
	board.picker.last_modal_options = options
	if board.is_auto_test:
		await board.get_tree().create_timer(0.15).timeout
		return board.ai_player.bot_answer(about, title, options, who)
	# Окно адресовано ИИ: решение принимает BotAI, человеку окно не показывается
	if board._is_ai_player(who):
		var ai_value: Variant = board.ai_player.bot_answer(about, title, options, who)
		await board.ai_player.announce(title, options, ai_value)
		return ai_value
	# Время хода уже вышло: за текущего игрока отвечает игра, артефакты не тратятся
	if board.timer.timed_out and who == board.current_turn:
		return timeout_choice(options, use_grid)
	
	board.player_info.close()
	board.cell_hints.close()
	board._modal_who = who
	board.timer.answer_on_timeout = draft_timeout_choice.bind(options, use_grid) if board._in_draft else timeout_choice.bind(options, use_grid)
	board.timer.start_reaction_timer()
	board.is_modal_open = true
	board.turn_screen.set_buttons_disabled(true)
	
	title_label.text = title
	desc_label.text = desc
	desc_label.visible = not desc.is_empty()
	art.texture = header_art
	art.visible = header_art != null
	
	for box in [list_box, grid_box, card_grid, footer]:
		for child in box.get_children():
			box.remove_child(child)
			child.queue_free()
	
	var has_cards: bool = options.any(func(o): return o.has("card"))
	list_box.visible = not use_grid
	grid_box.visible = use_grid
	card_grid.visible = has_cards
	var seen_card: bool = false
	
	for opt in options:
		var disabled: bool = opt.get("disabled", false)
		if opt.has("card"):
			seen_card = true
			var card: PanelContainer = UITheme.make_card(opt["card"], disabled)
			var cbtn: Button = card.get_child(card.get_child_count() - 1)
			cbtn.pressed.connect(answer.bind(opt["value"]))
			if opt.get("wide", false): # карточка во всю ширину над сеткой и подпись под ней
				list_box.add_child(card)
				var caption := UITheme.make_label(opt.get("caption", ""), 28, UITheme.GOLD_LIGHT)
				caption.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
				list_box.add_child(caption)
			else:
				card_grid.add_child(card)
			continue
		var btn := Button.new()
		btn.text = opt["label"]
		btn.disabled = disabled
		btn.custom_minimum_size = Vector2(130, 90) if use_grid else Vector2(0, 100)
		btn.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		var is_gold: bool = opt.get("gold", false) or (opt["value"] is String and opt["value"] == "__random_all__")
		UITheme.style_button(btn, "gold" if is_gold else "stone", 26)
		btn.pressed.connect(answer.bind(opt["value"]))
		if has_cards and seen_card:
			footer.add_child(btn)
		elif use_grid:
			grid_box.add_child(btn)
		else:
			list_box.add_child(btn) # при карточках — кнопки над ними
	
	draft_menu_button.visible = board._in_draft
	draft_recommend_button.visible = starter_choice
	peek_back_button.visible = false
	board.picker.modal_picks_cells = use_grid
	board.cam.refresh_view_ui()
	board.timer.refresh_modal_timer()
	# выбор героя показывается отдельным экраном; варианты и ответ — те же, что у обычного окна
	if not hero_line.is_empty():
		var free: Array = options.filter(func(o): return GameData.HEROES.has(str(o["value"]))).map(func(o): return o["value"])
		hero_select.open(hero_line, free, options.any(func(o): return str(o["value"]) == "__random_all__"))
	else:
		hero_select.close()
	# стартовый артефакт тоже отдельным экраном; варианты и ответ — те же, что у карточек
	if starter_choice or reward_choice:
		var shown: Array = options.filter(func(o): return not o.get("disabled", false) and GameData.ARTIFACTS.has(str(o["value"]))).map(func(o): return str(o["value"]))
		var recommended: String = ""
		for aid in NEWBIE_ARTIFACTS:
			if aid in shown:
				recommended = aid
				break
		artifact_select.open(starter_line, starter_portrait, shown, recommended, reward_choice)
	else:
		artifact_select.close()
	var bag: bool = not inventory_head.is_empty()
	if bag:
		inventory.open(inventory_head, inventory_items, false, 0)
	inventory_head = {}
	# инвентарь и выбор на клетке лежат поверх карты: обычное окно под ними не видно, затемнение слабее
	window.visible = not (bag or reward_choice)
	overlay.color = Color(UITheme.SHADE, 0.61) if bag or reward_choice else UITheme.SHADE
	board.timer.refresh_modal_timer() # экраны выбора только что открылись: время на них
	overlay.visible = true
	var chosen: Variant = await board._modal_selected
	overlay.visible = false
	hero_select.close()
	artifact_select.close()
	inventory.close()
	peek_back_button.visible = false
	board.picker.modal_picks_cells = false
	board.is_modal_open = false
	board._modal_who = -1
	board.cam.refresh_view_ui()
	return chosen

# Чем закрыть окно по истечении времени: оставить бросок, пропустить реакцию, отменить выбор,
# а обязательный выбор награды — случайный доступный артефакт
func timeout_choice(options: Array, use_grid: bool) -> Variant:
	var values: Array = []
	for o in options:
		if not o.get("disabled", false):
			values.append(o["value"])
	for key in ["__keep__", "__pass__", "__cancel__"]:
		if values.has(key):
			return key
	if values.has(false):
		return false
	if use_grid or values.is_empty():
		return "__cancel__"
	return board.rng_choices.pick(values)

# Время на выбор в драфте вышло: стартовый артефакт — рекомендуемый для новичка, иначе как обычно
func draft_timeout_choice(options: Array, use_grid: bool) -> Variant:
	if starter_choice:
		var shown: Array = options.filter(func(o): return not o.get("disabled", false)).map(func(o): return o["value"])
		for aid in NEWBIE_ARTIFACTS:
			if aid in shown:
				return aid
	return timeout_choice(options, use_grid)

# «Назад» на экране артефакта: в драфте — в меню, на клетке — посмотреть на карту
func _on_select_back() -> void:
	if starter_choice:
		board.draft.leave_to_menu()
	else:
		peek()

func answer(val: Variant) -> void:
	board._modal_selected.emit(val)

# Во время выбора клетки или артефакта-награды обзор прячет окно, пока игрок не вернётся к выбору
func peek() -> void:
	if board.is_modal_open and overlay.visible:
		overlay.visible = false
		peek_back_button.visible = true

func _on_peek_back_pressed() -> void:
	if board.is_modal_open:
		overlay.visible = true
	peek_back_button.visible = false

func build_peek_button() -> void:
	peek_back_button = Button.new()
	peek_back_button.text = I18n.t("hud.back_to_choice")
	peek_back_button.set_meta("i18n_key", "hud.back_to_choice")
	peek_back_button.size = Vector2(600, 90)
	UITheme.style_button(peek_back_button, "gold", 30)
	peek_back_button.visible = false
	peek_back_button.pressed.connect(_on_peek_back_pressed)
	board.hud_layer.add_child(peek_back_button)

func _on_draft_recommend_pressed() -> void:
	if not starter_choice or board.picker.last_modal_options.is_empty():
		return
	var shown: Array = board.picker.last_modal_options.map(func(o): return o["value"])
	var pick: String = shown[0]
	for aid in NEWBIE_ARTIFACTS:
		if aid in shown:
			pick = aid
			break
	board._modal_selected.emit(pick)
