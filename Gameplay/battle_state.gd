class_name BattleState
extends RefCounted

const COLUMN_COUNT := DeckRun.MAX_UNITS
## HP a TEAM_HP unit gives every other unit on its side each round.
const TEAM_HP_BONUS := 3

var run: DeckRun
var encounter: EncounterDefinition
var allies: Array[UnitState] = []
var enemies: Array[UnitState] = []
## The run's graveyard, shared across battles.
var graveyard: Array[UnitState]:
	get:
		return run.graveyard
var round_number: int = 0
## Units on both rows that changed column in the latest round.
var last_shift_count: int = 0
## Target shifts the latest round refused: {"unit": mover, "blocker": unit in the way}.
var last_blocked_shifts: Array[Dictionary] = []


func _init(
	deck_run: DeckRun, battle_encounter: EncounterDefinition, enemy_pool: Array[UnitDefinition] = []
) -> void:
	run = deck_run
	encounter = battle_encounter
	allies.resize(COLUMN_COUNT)
	enemies.resize(COLUMN_COUNT)
	if run.cleared_encounters.is_empty():
		for unit in run.army:
			if run.starting_slots.has(unit):
				allies[run.starting_slots[unit]] = unit
	for unit in run.army:
		if not allies.has(unit):
			allies[allies.find(null)] = unit
	var lineup := run.enemy_lineup(encounter, enemy_pool)
	var enemy_count := mini(lineup.size(), COLUMN_COUNT)
	var first_column := floori((COLUMN_COUNT - enemy_count) / 2.0)
	for index in enemy_count:
		if lineup[index] != null:
			enemies[first_column + index] = UnitState.new(
				lineup[index], encounter.portrait_gradient
			)


func enemies_defeated() -> bool:
	return enemies_remaining() == 0


func enemies_remaining() -> int:
	return enemies.size() - enemies.count(null)


func swap_allies(first: int, second: int) -> void:
	if round_number != 0:
		return
	var unit := allies[first]
	allies[first] = allies[second]
	allies[second] = unit


## Starts the round, expires graveyard bonuses, and moves both formations.
func begin_round() -> Array[BattleEvent]:
	var events: Array[BattleEvent] = []
	if run.army.is_empty() or enemies_defeated():
		return events

	round_number += 1
	last_blocked_shifts.clear()
	for unit in run.army:
		if unit.definition.ability == UnitDefinition.Ability.GRAVEYARD:
			unit.set_battle_bonus(0)
	_shift_row(allies, BattleEvent.Side.ALLY, events)
	_shift_row(enemies, BattleEvent.Side.ENEMY, events)
	_shift_to_targets(allies, enemies, BattleEvent.Side.ALLY, events)
	_shift_to_targets(enemies, allies, BattleEvent.Side.ENEMY, events)
	last_shift_count = events.size()
	return events


func plan_shift_deaths(shifts: Array[BattleEvent]) -> Array[BattleEvent]:
	var events: Array[BattleEvent] = []
	var moved := shifts.map(func(event: BattleEvent) -> UnitState: return event.unit)
	for side: int in [BattleEvent.Side.ALLY, BattleEvent.Side.ENEMY]:
		var row := allies if side == BattleEvent.Side.ALLY else enemies
		for column in COLUMN_COUNT:
			var unit := row[column]
			if (
				unit != null
				and unit.definition.ability == UnitDefinition.Ability.DIE_IF_BLOCKED
				and not unit.is_poop_warrior()
				and not moved.has(unit)
			):
				events.append(BattleEvent.new(BattleEvent.Kind.DEATH, side, unit, column))
	return events


func plan_bonuses() -> Array[BattleEvent]:
	var events: Array[BattleEvent] = []
	for side: int in [BattleEvent.Side.ALLY, BattleEvent.Side.ENEMY]:
		var row := allies if side == BattleEvent.Side.ALLY else enemies
		var marks := 0
		var mammals := 0
		for unit in row:
			if unit != null:
				marks += unit.marks
				mammals += int(unit.faction() == UnitDefinition.Faction.MAMMAL)
		for column in COLUMN_COUNT:
			var unit := row[column]
			if unit == null or unit.is_poop_warrior():
				continue
			var ability := unit.definition.battle_ability(side == BattleEvent.Side.ENEMY)
			var bonus := _round_bonus(ability, unit, row, column, marks, mammals)
			if bonus != unit.battle_bonus:
				events.append(BattleEvent.new(BattleEvent.Kind.BONUS, side, unit, column, bonus))
	return events


## Ash Crow and Darius grant lasting HP to their eligible teammates each round.
func plan_team_hp() -> Array[BattleEvent]:
	var events: Array[BattleEvent] = []
	for side: int in [BattleEvent.Side.ALLY, BattleEvent.Side.ENEMY]:
		var row := allies if side == BattleEvent.Side.ALLY else enemies
		for giver in row:
			if giver == null or giver.is_poop_warrior():
				continue
			var ability := giver.definition.battle_ability(side == BattleEvent.Side.ENEMY)
			if (
				ability
				not in [UnitDefinition.Ability.TEAM_HP, UnitDefinition.Ability.SHIFT_BIRD_HP]
			):
				continue
			for column in COLUMN_COUNT:
				var unit := row[column]
				if unit == null or unit == giver:
					continue
				var amount := TEAM_HP_BONUS
				if ability == UnitDefinition.Ability.SHIFT_BIRD_HP:
					if unit.faction() != UnitDefinition.Faction.BIRD:
						continue
					amount = 2
				events.append(BattleEvent.new(BattleEvent.Kind.HEAL, side, unit, column, amount))
	return events


func apply_heal(event: BattleEvent) -> void:
	event.unit.hp += event.amount


func _round_bonus(
	ability: UnitDefinition.Ability,
	unit: UnitState,
	row: Array[UnitState],
	column: int,
	marks: int,
	mammals: int,
) -> int:
	var bonus := 0
	match ability:
		UnitDefinition.Ability.GRAVEYARD:
			bonus = graveyard.size()
		UnitDefinition.Ability.ARMY_MARKS:
			bonus = marks - unit.marks
		UnitDefinition.Ability.OWN_MARKS:
			bonus = 3 * unit.marks
		UnitDefinition.Ability.ALLIES_TO_RIGHT:
			for index in range(column + 1, COLUMN_COUNT):
				if row[index] != null:
					bonus += 1
		UnitDefinition.Ability.MAMMAL_PACK:
			bonus = mammals - 1
	return bonus


## Plans attacks from the current formations. If all lanes are open, the
## nearest opposing pair trades blows across lanes to keep the fight moving.
## While a SOAK_DAMAGE unit lives, every hit on its side lands on it instead.
## Damage adds up over the round, so a unit hit twice dies once, and units that
## already fell this round neither attack nor get hit again.
func plan_attacks() -> Array[BattleEvent]:
	var events: Array[BattleEvent] = []
	if run.army.is_empty() or enemies_defeated():
		return events
	var damage: Dictionary[UnitState, int] = {}
	var dead: Dictionary[UnitState, bool] = {}
	var cross_lane := _cross_lane_pair()
	var cross_dueled := false
	for column in COLUMN_COUNT:
		var ally := _alive(allies[column], dead)
		var enemy := _alive(enemies[column], dead)
		if column == cross_lane.x:
			if ally != null:
				_plan_duel(column, cross_lane.y, events, damage, dead)
				cross_dueled = true
			elif cross_lane.y < column and _alive(enemies[cross_lane.y], dead) != null:
				# The cross-lane ally fell before its duel; its partner strikes alone.
				_plan_solo(cross_lane.y, false, events, damage, dead)
		elif column == cross_lane.y:
			var duel_ahead := cross_lane.x > column and _alive(allies[cross_lane.x], dead) != null
			if enemy != null and not cross_dueled and not duel_ahead:
				_plan_solo(column, false, events, damage, dead)
		elif ally != null and enemy != null:
			_plan_duel(column, column, events, damage, dead)
		elif ally != null:
			_plan_solo(column, true, events, damage, dead)
		elif enemy != null:
			_plan_solo(column, false, events, damage, dead)
	return events


func _alive(unit: UnitState, dead: Dictionary[UnitState, bool]) -> UnitState:
	return null if unit == null or dead.has(unit) else unit


## A unit with nobody across can only strike an opposing soaker.
func _plan_solo(
	column: int,
	is_ally: bool,
	events: Array[BattleEvent],
	damage: Dictionary[UnitState, int],
	dead: Dictionary[UnitState, bool],
) -> void:
	_plan_deaths([_plan_strike(column, -1, is_ally, events, damage, dead)], events, damage, dead)


## Both sides strike before anyone falls, so a defender killed by the attack
## still retaliates.
func _plan_duel(
	ally_column: int,
	enemy_column: int,
	events: Array[BattleEvent],
	damage: Dictionary[UnitState, int],
	dead: Dictionary[UnitState, bool],
) -> void:
	var attack := _plan_strike(ally_column, enemy_column, true, events, damage, dead)
	var retaliation := _plan_strike(enemy_column, ally_column, false, events, damage, dead)
	_plan_deaths([attack, retaliation], events, damage, dead)


## One unit strikes the unit in `target_column` (-1 for none). A living
## SOAK_DAMAGE unit on the other side takes the hit instead.
func _plan_strike(
	column: int,
	target_column: int,
	is_ally: bool,
	events: Array[BattleEvent],
	damage: Dictionary[UnitState, int],
	dead: Dictionary[UnitState, bool],
) -> BattleEvent:
	var side := BattleEvent.Side.ALLY if is_ally else BattleEvent.Side.ENEMY
	var attacker := (allies if is_ally else enemies)[column]
	var targets := enemies if is_ally else allies
	var soaker := _soaker_column(targets, not is_ally, dead)
	if soaker != -1:
		target_column = soaker
	if target_column == -1:
		return null
	var target: UnitState = targets[target_column]
	var event := _attack_event(side, attacker, target, column)
	event.to_column = target_column
	events.append(event)
	damage[target] = damage.get(target, 0) + event.amount
	if (
		attacker.is_poop_warrior()
		or attacker.definition.battle_ability(not is_ally) != UnitDefinition.Ability.EXTRA_STRIKES
	):
		return event
	# One more hit on the same target per MARK, until the target is sure to fall.
	for extra in attacker.marks:
		if damage[target] >= target.combat_hp():
			break
		var again := _attack_event(side, attacker, target, column)
		again.to_column = event.to_column
		events.append(again)
		damage[target] += again.amount
	return event


## The column of the living SOAK_DAMAGE unit in `row`, or -1.
func _soaker_column(
	row: Array[UnitState], row_is_ally: bool, dead: Dictionary[UnitState, bool]
) -> int:
	for column in COLUMN_COUNT:
		var unit := _alive(row[column], dead)
		if (
			unit != null
			and not unit.is_poop_warrior()
			and (
				unit.definition.battle_ability(not row_is_ally)
				== UnitDefinition.Ability.SOAK_DAMAGE
			)
		):
			return column
	return -1


## Adds a DEATH event for each struck unit whose planned damage reaches its HP.
func _plan_deaths(
	strikes: Array[BattleEvent],
	events: Array[BattleEvent],
	damage: Dictionary[UnitState, int],
	dead: Dictionary[UnitState, bool],
) -> void:
	for strike in strikes:
		if strike == null:
			continue
		var target := strike.target
		if target == null or dead.has(target) or target.combat_hp() > damage[target]:
			continue
		dead[target] = true
		var target_side := (
			BattleEvent.Side.ENEMY
			if strike.side == BattleEvent.Side.ALLY
			else BattleEvent.Side.ALLY
		)
		events.append(
			BattleEvent.new(BattleEvent.Kind.DEATH, target_side, target, strike.to_column)
		)


func _cross_lane_pair() -> Vector2i:
	var closest := Vector2i(-1, -1)
	var distance := COLUMN_COUNT
	for ally_column in COLUMN_COUNT:
		if allies[ally_column] == null:
			continue
		if enemies[ally_column] != null:
			return Vector2i(-1, -1)
		for enemy_column in COLUMN_COUNT:
			var gap := absi(enemy_column - ally_column)
			if enemies[enemy_column] != null and gap < distance:
				closest = Vector2i(ally_column, enemy_column)
				distance = gap
	return closest


## Returns the actual RiP gained at the time of death.
func apply_death(event: BattleEvent) -> int:
	var unit := event.unit
	var is_ally := event.side == BattleEvent.Side.ALLY
	var row := allies if is_ally else enemies
	if row[event.column] != unit:
		return 0
	row[event.column] = null
	unit.hp = 0
	unit.set_battle_bonus(0)
	if event.sacrificed:
		unit.marks += 1
	run.bury(unit)
	if is_ally:
		run.army.erase(unit)
		return 0
	return run.add_rp(1) if unit.marks == 0 else 0


func sacrifice(column: int) -> BattleEvent:
	if not _valid_column(column) or allies[column] == null:
		return null
	var event := BattleEvent.new(
		BattleEvent.Kind.DEATH, BattleEvent.Side.ALLY, allies[column], column
	)
	event.sacrificed = true
	return event


func clear_bonuses() -> void:
	for unit in run.army:
		unit.set_battle_bonus(0)


func can_raise_at(column: int) -> bool:
	return _valid_column(column) and allies[column] == null and run.can_raise()


func try_raise(unit: UnitState, column: int) -> bool:
	if not can_raise_at(column) or not run.try_raise(unit, graveyard):
		return false
	allies[column] = unit
	return true


func _valid_column(column: int) -> bool:
	return column >= 0 and column < COLUMN_COUNT


func _attack_event(side: int, attacker: UnitState, defender: UnitState, column: int) -> BattleEvent:
	var damage := attacker.combat_attack()
	if defender != null and not attacker.is_poop_warrior():
		match attacker.definition.battle_ability(side == BattleEvent.Side.ENEMY):
			UnitDefinition.Ability.ANCHORED_ANTI_BIRD:
				if defender.faction() == UnitDefinition.Faction.BIRD:
					damage *= 2
			UnitDefinition.Ability.ANTI_BUG:
				if defender.faction() == UnitDefinition.Faction.BUG:
					damage += 4
	var event := BattleEvent.new(BattleEvent.Kind.ATTACK, side, attacker, column, damage)
	event.target = defender
	return event


func _shift_event(
	side: int, unit: UnitState, from: int, to: int, swapped: bool = false
) -> BattleEvent:
	var event := BattleEvent.new(BattleEvent.Kind.SHIFT, side, unit, from)
	event.to_column = to
	event.swapped = swapped
	return event


## Resolve left to right so a line of birds can follow into vacated slots.
func _shift_row(row: Array[UnitState], side: int, events: Array[BattleEvent]) -> void:
	var displaced: Array[UnitState] = []
	for column in range(1, COLUMN_COUNT):
		var bird := row[column]
		if bird == null or bird.is_poop_warrior() or not bird.definition.shifts_left():
			continue
		var destination := column - 1
		var target := row[destination]
		if (
			target != null
			and bird.definition.ability == UnitDefinition.Ability.DIE_IF_BLOCKED
			and _is_holding(target)
		):
			destination -= 1
			if destination < 0 or row[destination] != null:
				continue
			target = null
		if target != null:
			if (
				not target.definition.can_be_displaced()
				or target.is_poop_warrior()
				or displaced.has(target)
			):
				continue
			displaced.append(target)
			events.append(_shift_event(side, target, destination, column, true))
		row[destination] = bird
		row[column] = target
		events.append(_shift_event(side, bird, column, destination, target != null))


## Units with SHIFT_TO_STRONGEST or SHIFT_TO_MIGHTIEST step in front of the
## opposing unit with the most HP or attack, swapping with whoever stands there.
## A Bone Ward in the way stays put and the shift is refused.
func _shift_to_targets(
	row: Array[UnitState], foes: Array[UnitState], side: int, events: Array[BattleEvent]
) -> void:
	var movers: Array[UnitState] = []
	for unit in row:
		if unit != null and not unit.is_poop_warrior() and _target_score(unit, side).is_valid():
			movers.append(unit)
	for mover in movers:
		var column := row.find(mover)
		var destination := _best_column(foes, column, _target_score(mover, side))
		if destination == -1 or destination == column:
			continue
		var occupant := row[destination]
		if occupant != null and _is_anchored(occupant, side):
			last_blocked_shifts.append({"unit": mover, "blocker": occupant})
			continue
		row[destination] = mover
		row[column] = occupant
		if occupant != null:
			events.append(_shift_event(side, occupant, destination, column, true))
		events.append(_shift_event(side, mover, column, destination, occupant != null))


## How a unit ranks the foes it shifts towards, or an empty Callable if it doesn't.
func _target_score(unit: UnitState, side: int) -> Callable:
	match unit.definition.battle_ability(side == BattleEvent.Side.ENEMY):
		UnitDefinition.Ability.SHIFT_TO_STRONGEST:
			return func(foe: UnitState) -> int: return foe.combat_hp()
		UnitDefinition.Ability.SHIFT_TO_MIGHTIEST:
			return func(foe: UnitState) -> int: return foe.combat_attack()
	return Callable()


## The column of the unit with the highest `score`, nearest to `from_column` on
## ties, or -1 when the row is empty.
func _best_column(row: Array[UnitState], from_column: int, score: Callable) -> int:
	var best := -1
	var best_score := 0
	for column in COLUMN_COUNT:
		var unit := row[column]
		if unit == null:
			continue
		var value: int = score.call(unit)
		var closer := best != -1 and absi(column - from_column) < absi(best - from_column)
		if best == -1 or value > best_score or (value == best_score and closer):
			best = column
			best_score = value
	return best


func _is_anchored(unit: UnitState, side: int) -> bool:
	var ability := unit.definition.battle_ability(side == BattleEvent.Side.ENEMY)
	return ability == UnitDefinition.Ability.ANCHORED_ANTI_BIRD


func _is_holding(unit: UnitState) -> bool:
	return (
		unit.is_poop_warrior()
		or (not unit.definition.shifts_left() and not unit.definition.can_be_displaced())
	)
