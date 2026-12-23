class_name ArtifactDef
extends RefCounted
# Один артефакт целиком: когда его нельзя сыграть, что он спрашивает, что делает, как им пользуется бот, где лежит
# в энциклопедии. Каждый артефакт — файл scripts/content/artifacts/<id>.gd с этой основой; берут его через Artifacts.of(id).
# Данные карточки (use, targets, charges…) — строка в GameData.ARTIFACTS, тексты — artifact.<id>.* в переводах,
# показ на поле — scripts/fx/. Объект один на всю игру и состояния не хранит: всё о партии приходит в ctx или state.

var id: String = "" # ставит Artifacts.of
# --- бот ---
var bot_value: float = 0.0 # полезность при выборе и порядок розыгрыша: больше — раньше (сейчас 1–20, без повторов)
var bot_reaction: int = 0 # порядок в окне реакции: больше — охотнее; 0 — в реакциях не участвует
var self_moves: Array = [] # на сколько клеток артефакт двигает своего героя: этим бот уходит из логова
# --- окна ---
var group: String = "" # раздел энциклопедии: move, dice, control, defense
var shelf: int = 0 # место в разделе
var action: String = "inv.apply" # надпись на кнопке инвентаря
var in_skipped_turn: bool = false # играется и в свой пропускаемый ход

func title() -> String:
	return GameData.artifact_name(id)

# --- ПРАВИЛА ---
# Своя причина, почему сейчас нельзя ("" — можно). Общие причины (чей ход, пропуск, Кукла Вуду) проверяет ArtifactRules
func block_reason(_state: GameState, _idx: int) -> String:
	return ""

# Спросить всё нужное до розыгрыша. null — игрок передумал, артефакт остаётся в руке
func choose(_ctx: RulesContext, _idx: int) -> Variant:
	return choice()

# Подействовать: артефакт уже ушёл из руки, соперник его не отменил. picked — ответ choose()
func apply(_ctx: RulesContext, _idx: int, _picked: Dictionary) -> void:
	pass

static func choice(value: Variant = null, cells: Array[int] = []) -> Dictionary:
	return {"value": value, "cells": cells}

# Вопрос «на сколько клеток» с показом мест на карте. whose — кого двигают, label — подпись варианта
func ask_shift(ctx: RulesContext, idx: int, whose: int, values: Array, sign_of: int, question: String) -> Variant:
	var opts := []
	var moves := []
	for v in values:
		var delta: int = v * sign_of
		opts.append({"label": I18n.t("choice.fwd_n" if delta > 0 else "choice.back_n") % absi(delta), "value": v})
		moves.append({"value": v, "delta": delta, "label": "%+d" % delta})
	opts.append({"label": I18n.t("ui.cancel"), "value": "__cancel__"})
	var ans = await ctx.view.ask_board({"kind": "param", "artifact": id}, title(), question, opts,
		ctx.view.move_marks(whose, moves, "self" if whose == idx else "enemy"), idx)
	return null if RulesContext.is_cancel(ans) else choice(ans)

# Подтверждение с показом мест на карте. Нужно только человеку: боты отвечают «да» (value) сразу
func ask_confirm(ctx: RulesContext, idx: int, value: int, label: String, question: String, marks: Array) -> Variant:
	var opts := [{"label": label, "value": value}, {"label": I18n.t("ui.cancel"), "value": "__cancel__"}]
	var ans = await ctx.view.ask_board({"kind": "param", "artifact": id, "auto": value, "ai": value}, title(), question, opts, marks, idx)
	return null if ans is String else choice(ans)

# Сдвинуть героя этим артефактом: показ движения выбирается по id
func shift(ctx: RulesContext, whose: int, delta: int) -> void:
	await ctx.view.pause(0.7)
	ctx.state.move_effect = id
	await MoveRules.move_player_to(ctx, whose, ctx.state.players[whose].step + delta)
	ctx.state.move_effect = ""

# Сопернику idx пропускать ещё turns ходов
func punish(ctx: RulesContext, idx: int, turns: int) -> void:
	ctx.state.players[1 - idx].skip_turns += turns
	ctx.impact(1 - idx, "skip", turns)

# --- БРОСОК (use: "roll") ---
# Предложить артефакт на своё выпавшее число raw; возвращает новое число
func on_roll(_ctx: RulesContext, _idx: int, raw: int) -> int:
	return raw

# Спросить хозяина броска, играть ли артефакт. true — сыгран (соперник мог и отменить: тогда state.roll_artifact пуст)
func play_on_roll(ctx: RulesContext, idx: int, raw: int, use_label: String, desc: String) -> bool:
	var opts: Array = [{"label": use_label, "value": true},
		{"label": I18n.t("modal.keep") % DiceRules.total(ctx.state.players[idx], raw), "value": false}]
	var ans = await ctx.view.ask({"kind": "own_roll", "artifact": id, "raw": raw}, ArtifactRules.title(ctx.state, idx, id), desc, opts, idx)
	if ans != true:
		return false
	ctx.state.roll_artifact = ""
	await ArtifactRules.use(ctx, idx, id, true)
	return true

# --- БОТ --- (board — сцена партии: оценки клеток считает BotAI)
# Насколько хорош вариант v на вопрос «сколько»; null — мнения нет
func bot_param(_board: Node, _who: int, _v: int) -> Variant:
	return null

# На сколько клеток пойдёт сам хозяин при варианте v; null — его не двигает
func bot_own_step(_me: PlayerState, _v: int) -> Variant:
	return null

# Есть ли смысл играть сейчас
func bot_worth(_board: Node, _idx: int) -> bool:
	return true

# Играть ли на своё выпавшее число
func bot_on_roll(_board: Node, _who: int, _raw: int) -> bool:
	return false

# Отвечать ли на бросок соперника, который стоит worth (см. BotAI.roll_value)
func bot_answers_roll(_worth: float) -> bool:
	return true

# --- ПОКАЗ ---
# Что знать эффекту на поле (scripts/fx/), кроме того, кто играет: клетки, чудище
func show_data(_state: GameState, _idx: int, _picked: Dictionary) -> Dictionary:
	return {}

# --- ОКНА ---
# Что артефакт даст прямо сейчас: строка под карточкой в инвентаре
func hint(_state: GameState, _idx: int) -> String:
	return ""
