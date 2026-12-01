class_name BattleView
extends Node2D
## The battle board. Every unit on the board has one persistent Card2D that is
## moved by tweens. Battle events are applied as their animations play.

signal finished(won: bool)

const CARD_SCENE := preload("res://Scenes/Card/card_2d.tscn")
## Picks one of the generated hit sounds with a random pitch each time.
const HIT_SFX := preload("res://assets/sfx/hit.tres")
const SHIFT_SFX := preload("res://assets/sfx/shift.tres")
## An attack that lands in an empty slot (either side).
const RIP_GAIN_SFX := preload("res://assets/sfx/rip_gain.wav")
const ALLY := BattleEvent.Side.ALLY
const ENEMY := BattleEvent.Side.ENEMY
const FAST_FIGHT_SPEED := 3.0
const SWAP_ARC := 70.0
const DEAL_OFFSET := 760.0
const DAMAGE_COLOR := Color(1, 0.86, 0.74)
const GAIN_COLOR := Color(0.55, 1, 0.45)
const STAT_LOSS_COLOR := Color(1, 0.4, 0.35)
const NOTICE_COLOR := Color(0.95, 0.92, 0.85)
## Every 10 damage in a single hit adds one tenth of shake, up to five tenths at 50.
const SHAKE_DAMAGE_STEP := 10
const SHAKE_MAX_TENTHS := 5
## Camera offset of a full-strength (10/10) shake, in pixels.
const SHAKE_FULL_STRENGTH := 40.0

var _battle: BattleState
var _cards: Dictionary = {}
var _selected_column: int = -1
var _busy: bool = false
var _shake_tween: Tween
var _rip_wobble: Tween

@onready var _background: Sprite2D = $Background
@onready var _camera: Camera2D = $Camera
@onready var _enemy_slots: SlotRow = $EnemySlots
@onready var _ally_slots: SlotRow = $AllySlots
@onready var _card_layer: Node2D = $Cards
@onready var _graveyard: GraveyardView = $Graveyard
@onready var _fx: Node2D = $Fx
@onready var _title: Label = $HUD/Title
@onready var _status: Label = $HUD/Status
@onready var _rip: Label = $HUD/RiP
@onready var _action: Button = $HUD/Action
@onready var _sacrifice: Button = $HUD/Sacrifice
@onready var _tips := $HUD/BattleTips


func _ready() -> void:
	get_viewport().size_changed.connect(_position_background)
	_position_background()


func display(battle: BattleState) -> void:
	_battle = battle
	_tips.display(battle.run)
	_title.text = battle.encounter.title
	_status.text = "Drag your cards to arrange them."
	for side: int in [ENEMY, ALLY]:
		var row := _row(side)
		for column in BattleState.COLUMN_COUNT:
			if row[column] != null:
				_add_card(row[column], side, _slot_position(side, column))
	await _deal_in()


func _position_background() -> void:
	var viewport_size := get_viewport_rect().size
	var texture_size := _background.texture.get_size()
	var fit := minf(viewport_size.x / texture_size.x, viewport_size.y / texture_size.y)
	_background.scale = Vector2.ONE * fit
	_background.position = viewport_size / 2.0 + _camera.offset


func _deal_in() -> void:
	_busy = true
	_refresh()
	var tweens: Array[Tween] = []
	var index := 0
	for unit: UnitState in _cards:
		var card: Card2D = _cards[unit]
		var home := card.global_position
		var offset := -DEAL_OFFSET if card.look == Card2D.Look.ENEMY else DEAL_OFFSET
		card.global_position = home + Vector2(0, offset)
		var tween := card.create_tween()
		tween.tween_interval(_t(0.08) * index)
		(
			tween
			. tween_property(card, "global_position", home, _t(0.5))
			. set_trans(Tween.TRANS_BACK)
			. set_ease(Tween.EASE_OUT)
		)
		tweens.append(tween)
		index += 1
	await _wait_all(tweens)
	_busy = false
	_refresh()


func _refresh() -> void:
	var arranging := _battle.round_number == 0
	for unit: UnitState in _cards:
		var card: Card2D = _cards[unit]
		var is_ally := card.look == Card2D.Look.ALLY
		card.clickable = is_ally and not _busy
		card.draggable = is_ally and arranging and not _busy
		card.hover_enabled = not _busy

	_refresh_rip()
	_graveyard.interactions_enabled = not _busy
	_graveyard.display(_battle.run, _battle.graveyard)

	_sacrifice.disabled = _busy or _selected_column == -1
	_sacrifice.text = (
		"Sacrifice %s" % _battle.allies[_selected_column].title()
		if not _sacrifice.disabled
		else "Sacrifice ally"
	)
	_action.disabled = _busy
	if _battle.run.army.is_empty():
		_action.text = "End run"
	elif arranging:
		_action.text = "Resolve round"
	elif _battle.enemies_defeated():
		_action.text = "Return to the city"
	else:
		_action.text = "Next round"


func _refresh_rip() -> void:
	_rip.text = "RiP  %d/%d" % [_battle.run.rp, _battle.run.max_rp]


## Snaps every card to the battle state: adds missing cards, frees cards of
## units that left the board and resets any leftover animation state.
func _sync() -> void:
	var on_board := {}
	for side: int in [ALLY, ENEMY]:
		var row := _row(side)
		for column in BattleState.COLUMN_COUNT:
			var unit := row[column]
			if unit == null:
				continue
			on_board[unit] = true
			var card: Card2D = _cards.get(unit)
			if card == null:
				card = _add_card(unit, side, _slot_position(side, column))
			card.global_position = _slot_position(side, column)
			card.rotation = 0.0
			card.scale = card.base_scale
			card.z_index = 0
			card.dimmed = false
			card.display(unit, _look(side))
	for unit: UnitState in _cards.keys():
		if not on_board.has(unit):
			(_cards[unit] as Card2D).queue_free()
			_cards.erase(unit)


func _add_card(unit: UnitState, side: int, at: Vector2) -> Card2D:
	var card := CARD_SCENE.instantiate() as Card2D
	_card_layer.add_child(card)
	card.slotted = true
	card.base_scale = (_ally_slots if side == ALLY else _enemy_slots).card_base_scale()
	card.global_position = at
	card.display(unit, _look(side))
	card.clicked.connect(_on_card_clicked.bind(unit))
	if side == ALLY:
		card.dragged.connect(_on_ally_dragged.bind(unit))
		card.dropped.connect(_on_ally_dropped.bind(unit))
		card.drag_cancelled.connect(_clear_drop_target)
	_cards[unit] = card
	return card


func _on_card_clicked(unit: UnitState) -> void:
	if _busy:
		return
	var column := _battle.allies.find(unit)
	if column == -1:
		return
	_selected_column = -1 if _selected_column == column else column
	_refresh()


func _on_ally_dragged(point: Vector2, unit: UnitState) -> void:
	var column := _ally_slots.column_at(point)
	_highlight_drop_target(column if column != -1 and _battle.allies[column] != unit else -1)


func _on_ally_dropped(point: Vector2, unit: UnitState) -> void:
	_clear_drop_target()
	var first := _battle.allies.find(unit)
	var column := _ally_slots.column_at(point)
	if _busy or _battle.round_number != 0 or column == -1 or first == column:
		(_cards[unit] as Card2D).restore_drag_position()
		return
	_swap_slots(first, column)


func _clear_drop_target() -> void:
	_ally_slots.highlighted = []


func _highlight_drop_target(column: int) -> void:
	var targets: Array[int] = []
	if column != -1:
		targets.append(column)
	_ally_slots.highlighted = targets


func _swap_slots(first: int, column: int) -> void:
	_selected_column = -1
	_battle.swap_allies(first, column)
	_busy = true
	_refresh()
	var tweens: Array[Tween] = []
	for slot: int in [first, column]:
		var unit := _battle.allies[slot]
		if unit != null:
			var arc := SWAP_ARC if slot == column else -SWAP_ARC
			tweens.append(
				(_cards[unit] as Card2D).move_to(_slot_position(ALLY, slot), _t(0.3), arc)
			)
	SoundManager.play_sfx(SHIFT_SFX)
	await _wait_all(tweens)
	_busy = false
	_refresh()


func _on_graveyard_dragged(_unit: UnitState, point: Vector2) -> void:
	var column := _ally_slots.column_at(point)
	_highlight_drop_target(column if _battle.can_raise_at(column) else -1)


func _on_graveyard_dropped(unit: UnitState, point: Vector2) -> void:
	_clear_drop_target()
	var column := _ally_slots.column_at(point)
	if _busy or not _battle.try_raise(unit, column):
		_graveyard.restore_drag_position(unit)
		return
	var from := _graveyard.card_global_position(unit)

	_busy = true
	var card := _add_card(unit, ALLY, from)
	card.hide_latest_mark()
	card.scale = Vector2.ONE * _graveyard.card_scale
	card.z_index = 10
	_refresh()
	var grow := card.create_tween()
	grow.tween_property(card, "scale", card.base_scale, _t(0.4))
	await _wait(card.move_to(_slot_position(ALLY, column), _t(0.4)))
	await _wait(card.pop(_t(0.25)))
	card.z_index = 0
	# The spent RiP flies from the counter into the card's new MARK.
	var rip_centre := _rip.global_position + _rip.size / 2
	var rip_color := _rip.get_theme_color("font_color")
	await _wait(card.receive_mark_sparks(self, rip_centre, rip_color, _t(0.6)))
	_busy = false
	_refresh()


func _on_sacrifice_pressed() -> void:
	if _busy:
		return
	var event := _battle.sacrifice(_selected_column)
	if event == null:
		return
	var unit_title := event.unit.title()
	_selected_column = -1
	_busy = true
	_refresh()
	await _play_death(event)
	_status.text = "%s was sacrificed and gained a MARK." % unit_title
	_busy = false
	_refresh()
	_finish_if_no_revive()


func _on_action_pressed() -> void:
	if _busy:
		return
	if _battle.run.army.is_empty():
		_battle.clear_bonuses()
		finished.emit(false)
		return
	if _battle.enemies_defeated():
		_battle.clear_bonuses()
		finished.emit(true)
		return

	_selected_column = -1
	_busy = true
	_refresh()
	_status.text = ""
	var shifts := _battle.begin_round()
	for card: Card2D in _cards.values():
		card.display(card.unit, card.look)
	_show_blocked_shifts()
	await _play_shifts(shifts)
	await _play(_battle.plan_shift_deaths(shifts))
	var engagement := _battle.shift_enemies_into_range()
	for shift in engagement:
		var origin := _slot_position(shift.side, shift.column)
		FloatingText.spawn(_fx, "GERAPPAAA", NOTICE_COLOR, origin, Vector2.INF, _t(1.6))
	await _play_shifts(engagement)
	await _play(_battle.plan_bonuses())
	await _play(_battle.plan_team_hp())
	await _play(_battle.plan_attacks())
	_sync()
	_busy = false
	_refresh()
	_finish_if_no_revive()


func _finish_if_no_revive() -> void:
	var run := _battle.run
	if run.army.is_empty() and (not run.can_raise() or _battle.graveyard.is_empty()):
		_on_action_pressed()


func _play(events: Array[BattleEvent]) -> void:
	var bonus_tweens: Array[Tween] = []
	for event in events:
		match event.kind:
			BattleEvent.Kind.ATTACK:
				await _play_attack(event)
			BattleEvent.Kind.DEATH:
				await _play_death(event)
			BattleEvent.Kind.BONUS:
				bonus_tweens.append(_play_bonus(event))
			BattleEvent.Kind.HEAL:
				bonus_tweens.append(_play_heal(event))
	await _wait_all(bonus_tweens)


func _play_heal(event: BattleEvent) -> Tween:
	_battle.apply_heal(event)
	var card: Card2D = _cards[event.unit]
	card.display(event.unit, _look(event.side))
	var above := card.global_position + Vector2(0, -70)
	return FloatingText.spawn(_fx, "+%d HP" % event.amount, GAIN_COLOR, above, Vector2.INF, _t(1.6))


## All shifts of a round slide at once. Cards trading places arc past each other.
func _show_blocked_shifts() -> void:
	for blocked in _battle.last_blocked_shifts:
		var card: Card2D = _cards.get(blocked["unit"])
		if card == null:
			continue
		var blocker: UnitState = blocked["blocker"]
		var above := card.global_position + Vector2(0, -150)
		var message := "Can't shift the %s..." % blocker.title()
		FloatingText.spawn(_fx, message, NOTICE_COLOR, above, Vector2.INF, _t(1.6))


## A card that moves twice in a round (e.g. shifts, then gets swapped by a boss)
## waits for its first move before the next batch starts.
func _play_shifts(shifts: Array[BattleEvent]) -> void:
	var batch: Array[BattleEvent] = []
	for event in shifts:
		if batch.any(func(queued: BattleEvent) -> bool: return queued.unit == event.unit):
			await _play_shift_batch(batch)
			batch = []
		batch.append(event)
	await _play_shift_batch(batch)


func _play_shift_batch(shifts: Array[BattleEvent]) -> void:
	if shifts.is_empty():
		return
	var tweens: Array[Tween] = []
	for event in shifts:
		var card: Card2D = _cards[event.unit]
		var arc := 0.0
		if event.swapped:
			arc = SWAP_ARC if event.to_column > event.column else -SWAP_ARC
		elif absi(event.to_column - event.column) > 1:
			arc = SWAP_ARC
		tweens.append(card.move_to(_slot_position(event.side, event.to_column), _t(0.3), arc))
	SoundManager.play_sfx(SHIFT_SFX)
	await _wait_all(tweens)


func _play_bonus(event: BattleEvent) -> Tween:
	var unit := event.unit
	var before := Vector2i(unit.combat_attack(), unit.combat_hp())
	unit.set_battle_bonus(event.amount)
	var change := Vector2i(unit.combat_attack(), unit.combat_hp()) - before
	var card: Card2D = _cards[unit]
	card.display(unit, _look(event.side))
	var color := GAIN_COLOR if change.x > 0 else STAT_LOSS_COLOR
	var above := card.global_position + Vector2(0, -70)
	return FloatingText.spawn(
		_fx, "%+d/%+d" % [change.x, change.y], color, above, Vector2.INF, _t(1.6)
	)


func _play_attack(event: BattleEvent) -> void:
	var attacker: Card2D = _cards.get(event.unit)
	var defender: Card2D = _cards.get(event.target)
	if attacker == null or defender == null:
		return
	var point := _slot_position(ENEMY if event.side == ALLY else ALLY, event.to_column)
	var on_impact := func() -> void:
		event.target.take_damage(event.amount)
		defender.hit(event.target.combat_hp(), _t(0.3))
		SoundManager.play_sfx(HIT_SFX)
		_shake(event.amount)
		var above := defender.global_position + Vector2(0, -70)
		FloatingText.spawn(_fx, "-%d" % event.amount, DAMAGE_COLOR, above, Vector2.INF, _t(0.8))
	await _wait(attacker.lunge(point, _t(0.4), on_impact))


## Shake strength in tenths for a hit: 1/10 from 10 damage, one more tenth for
## every further 10, capped at 5/10 from 50 damage.
static func shake_tenths(damage: int) -> int:
	return clampi(floori(float(damage) / SHAKE_DAMAGE_STEP), 0, SHAKE_MAX_TENTHS)


func _shake(damage: int) -> void:
	var tenths := shake_tenths(damage)
	if tenths <= 0:
		return
	if _shake_tween != null:
		_shake_tween.kill()
	var strength := SHAKE_FULL_STRENGTH * tenths / 10.0
	_shake_tween = create_tween()
	_shake_tween.tween_method(_apply_shake.bind(strength), 1.0, 0.0, _t(0.15 + 0.05 * tenths))
	_shake_tween.tween_callback(_set_shake_offset.bind(Vector2.ZERO))


func _apply_shake(decay: float, strength: float) -> void:
	_set_shake_offset(Vector2(randf_range(-1, 1), randf_range(-1, 1)) * strength * decay)


## Moves the camera; the background follows it so the whole art stays on screen
## and its edges never show while everything else shakes.
func _set_shake_offset(offset: Vector2) -> void:
	_camera.offset = offset
	_background.position = get_viewport_rect().size / 2.0 + offset


func _play_death(event: BattleEvent) -> void:
	var card: Card2D = _cards.get(event.unit)
	if card != null:
		_cards.erase(event.unit)
		await _wait(card.die(_t(0.35)))
		card.queue_free()
	var gained := _battle.apply_death(event)
	if gained == 0:
		_graveyard.display(_battle.run, _battle.graveyard)
	await _play_rip_gain(gained, _slot_position(event.side, event.column))


func _play_rip_gain(amount: int, from: Vector2) -> void:
	if amount == 0:
		return
	var to := _rip.global_position + _rip.size / 2
	# Sparks go above everything; Fx only holds labels.
	var sparks := RipSparks.spawn(self, from, to, _rip.get_theme_color("font_color"), _t(0.7))
	await _wait(sparks)
	SoundManager.play_sfx(RIP_GAIN_SFX)
	_refresh_rip()
	_wobble_rip()
	_graveyard.display(_battle.run, _battle.graveyard)


## A short springy pop on the RiP counter when gathered sparks reach it.
func _wobble_rip() -> void:
	if _rip_wobble != null:
		_rip_wobble.kill()
	_rip.pivot_offset = _rip.size / 2
	_rip_wobble = create_tween()
	for step: Vector2 in [Vector2(1.25, 0.08), Vector2(0.9, -0.06), Vector2(1.06, 0.03)]:
		_rip_wobble.tween_property(_rip, "scale", Vector2.ONE * step.x, _t(0.08))
		_rip_wobble.parallel().tween_property(_rip, "rotation", step.y, _t(0.08))
	_rip_wobble.tween_property(_rip, "scale", Vector2.ONE, _t(0.1))
	_rip_wobble.parallel().tween_property(_rip, "rotation", 0.0, _t(0.1))


func _row(side: int) -> Array[UnitState]:
	return _battle.allies if side == ALLY else _battle.enemies


func _slot_position(side: int, column: int) -> Vector2:
	var slots := _ally_slots if side == ALLY else _enemy_slots
	return slots.slot_position(column)


func _look(side: int) -> Card2D.Look:
	return Card2D.Look.ALLY if side == ALLY else Card2D.Look.ENEMY


func _t(seconds: float) -> float:
	return seconds / FAST_FIGHT_SPEED if GameEvents.fast_fight else seconds


## Awaits a tween, unless it already finished (awaiting a signal that will never
## fire again would hang the battle).
func _wait(tween: Tween) -> void:
	if tween != null and tween.is_valid() and tween.is_running():
		await tween.finished


func _wait_all(tweens: Array[Tween]) -> void:
	for tween in tweens:
		await _wait(tween)
