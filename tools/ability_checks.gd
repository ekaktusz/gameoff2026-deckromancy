extends RefCounted
## Boss and ability checks for tools/check_gameplay.gd, kept apart to stay under
## the lint file-length limit. Failures go through the caller's `_expect`.

const BONE_WARD := preload("res://Gameplay/Units/bone_ward.tres")
const DOOMED_JACKDAW := preload("res://Gameplay/Units/doomed_jackdaw.tres")
const GRAVE_HOUND := preload("res://Gameplay/Units/grave_hound.tres")
const ROOK_CAPTAIN := preload("res://Gameplay/Units/rook_captain.tres")

var _expect: Callable


static func pointer(
	viewport: Viewport, from: Vector2, to: Vector2, double_click: bool, touch: bool, canceled: bool
) -> void:
	var device := InputEvent.DEVICE_ID_EMULATION if touch else 0
	var press := InputEventMouseButton.new()
	press.device = device
	press.button_index = MOUSE_BUTTON_LEFT
	press.button_mask = MOUSE_BUTTON_MASK_LEFT
	press.pressed = true
	press.double_click = double_click
	press.position = from
	viewport.push_input(press, true)
	if from != to:
		var move := InputEventMouseMotion.new()
		move.device = device
		move.button_mask = MOUSE_BUTTON_MASK_LEFT
		move.position = to
		viewport.push_input(move, true)
	var release := InputEventMouseButton.new()
	release.device = device
	release.button_index = MOUSE_BUTTON_LEFT
	release.position = to
	release.canceled = canceled
	viewport.push_input(release, true)


static func check_draft_reset(yard: Node, run: DeckRun, offer: Array, expect: Callable) -> void:
	var reset := yard.get_node("Reset") as Button
	var slots = yard.get_node("ArmySlots")
	var definitions := offer.map(func(unit: UnitState) -> UnitDefinition: return unit.definition)
	expect.call(reset.visible and reset.disabled, "Show Reset when drafting, initially disabled")
	pointer(
		yard.get_viewport(),
		yard.card_global_position(offer[0]),
		slots.slot_position(0),
		false,
		false,
		false
	)
	expect.call(
		not reset.disabled and run.rp == DeckRun.STARTING_RP - 1, "Enable Reset after raising"
	)
	reset.pressed.emit()
	expect.call(run.army.is_empty() and run.starting_slots.is_empty(), "Clear the starting army")
	expect.call(run.rp == DeckRun.STARTING_RP, "Refund the starting RiP")
	expect.call(
		offer.map(func(unit: UnitState) -> UnitDefinition: return unit.definition) == definitions,
		"Restore the same cards in their original order"
	)
	expect.call(
		offer.all(func(unit: UnitState) -> bool: return unit.marks == 0), "Undo revival MARKs"
	)


func _init(expect: Callable) -> void:
	_expect = expect


func run() -> void:
	_check_target_shifts()
	_check_engagement_shifts()
	_check_soak_damage()
	_check_team_hp()
	_check_extra_strikes()
	_check_faction_bonuses()
	_check_faction_damage()


func _check_engagement_shifts() -> void:
	var run := DeckRun.new()
	var first := UnitState.new(_test_unit(1, 10))
	var second := UnitState.new(_test_unit(2, 10))
	run.army.assign([first, second])
	var encounter := EncounterDefinition.new()
	encounter.enemies.assign([BONE_WARD, _test_unit(1, 10)])
	var battle := _formation(run, encounter, [null, null, null, first, second])
	var ward := battle.enemies[1]
	var other := battle.enemies[2]
	_expect.call(battle.plan_attacks().is_empty(), "Do not attack across empty lanes")
	var shifts := battle.shift_enemies_into_range()
	_expect.call(shifts.size() == 2, "Move both enemies into range")
	_expect.call(battle.enemies == [null, null, null, ward, other], "Keep the enemy row order")
	_expect.call(battle.allies[3] == first and battle.allies[4] == second, "Keep ally positions")
	var attacks := _attacks_from(battle.plan_attacks(), BattleEvent.Side.ALLY)
	_expect.call(
		(
			attacks.size() == 2
			and attacks.all(func(hit: BattleEvent) -> bool: return hit.column == hit.to_column)
		),
		"Attack straight ahead after the shift"
	)
	_expect.call(battle.shift_enemies_into_range().is_empty(), "Keep a formation already in range")


func _check_target_shifts() -> void:
	var gatekeeper := load("res://Gameplay/Units/gatekeeper.tres") as UnitDefinition
	var inner := load("res://Gameplay/Units/inner_gatekeeper.tres") as UnitDefinition
	var hound := GRAVE_HOUND as UnitDefinition
	var rook := ROOK_CAPTAIN as UnitDefinition
	_expect.call(
		gatekeeper.ability == UnitDefinition.Ability.SHIFT_TO_STRONGEST,
		"Gatekeeper shifts to the strongest foe"
	)
	_expect.call(
		inner.ability == UnitDefinition.Ability.SHIFT_TO_MIGHTIEST,
		"Inner Gatekeeper shifts to the mightiest foe"
	)

	# Gatekeeper steps into the empty slot in front of the ally with the most HP.
	var run := DeckRun.new()
	var weak := UnitState.new(_test_unit(9, 5))
	var strong := UnitState.new(_test_unit(1, 30))
	run.army.assign([weak, strong])
	var encounter := EncounterDefinition.new()
	encounter.enemies.append(gatekeeper)
	var battle := _formation(run, encounter, [weak, null, null, null, strong])
	var keeper := battle.enemies[2]
	var shifts := battle.begin_round()
	_expect.call(battle.enemies[4] == keeper, "Gatekeeper shifts in front of the most HP")
	_expect.call(
		shifts.size() == 1 and shifts[0].unit == keeper and not shifts[0].swapped,
		"An empty target slot needs no swap"
	)

	# A Bone Ward in the way stays put, and the refused shift is reported.
	run = DeckRun.new()
	strong = UnitState.new(_test_unit(1, 30))
	run.army.assign([strong])
	encounter = EncounterDefinition.new()
	encounter.enemies.assign([BONE_WARD, gatekeeper])
	battle = _formation(run, encounter, [null, strong, null, null, null])
	var ward := battle.enemies[1]
	keeper = battle.enemies[2]
	shifts = battle.begin_round()
	_expect.call(
		battle.enemies[1] == ward and battle.enemies[2] == keeper and shifts.is_empty(),
		"Bone Ward stays in its slot when a boss tries to swap with it"
	)
	_expect.call(
		(
			battle.last_blocked_shifts.size() == 1
			and battle.last_blocked_shifts[0]["unit"] == keeper
			and battle.last_blocked_shifts[0]["blocker"] == ward
		),
		"The refused shift names the boss and the Bone Ward"
	)

	# Inner Gatekeeper swaps with the hound in front of the ally with the most attack;
	# the rook re-counts the allies to its right.
	run = DeckRun.new()
	var mighty := UnitState.new(_test_unit(12, 5))
	var sturdy := UnitState.new(_test_unit(1, 30))
	run.army.assign([sturdy, mighty])
	encounter = EncounterDefinition.new()
	encounter.enemies.assign([rook, inner, hound])
	battle = _formation(run, encounter, [null, sturdy, null, mighty, null])
	var enemy_rook := battle.enemies[1]
	var boss := battle.enemies[2]
	var enemy_hound := battle.enemies[3]
	shifts = battle.begin_round()
	_expect.call(
		battle.enemies[3] == boss and battle.enemies[2] == enemy_hound,
		"Inner Gatekeeper swaps into the slot in front of the most attack"
	)
	var hound_move: BattleEvent = null
	for event in shifts:
		if event.unit == enemy_hound:
			hound_move = event
	_expect.call(hound_move != null and hound_move.swapped, "The displaced card moves as a swap")
	for event in battle.plan_bonuses():
		event.unit.set_battle_bonus(event.amount)
	_expect.call(enemy_hound.battle_bonus == 0, "A swap does not boost a lone mammal")
	var rook_column := battle.enemies.find(enemy_rook)
	var right_of_rook := 0
	for column in range(rook_column + 1, BattleState.COLUMN_COUNT):
		right_of_rook += int(battle.enemies[column] != null)
	_expect.call(
		enemy_rook.battle_bonus == right_of_rook, "Rook Captain counts allies after the swap"
	)


func _check_soak_damage() -> void:
	var lord := load("res://Gameplay/Units/citadel_lord.tres") as UnitDefinition
	_expect.call(lord.ability == UnitDefinition.Ability.SOAK_DAMAGE, "Citadel Lord soaks damage")
	var front := _test_unit(3, 50)

	# Every ally hits the Lord while it lives; the guard beside it still retaliates.
	var run := DeckRun.new()
	var facing := UnitState.new(_test_unit(5, 20))
	var open := UnitState.new(_test_unit(5, 20))
	run.army.assign([facing, open])
	var encounter := EncounterDefinition.new()
	encounter.enemies.assign([front, lord])
	var battle := _formation(run, encounter, [null, facing, null, null, open])
	var guard := battle.enemies[1]
	var citadel := battle.enemies[2]
	var events := battle.plan_attacks()
	var hits := _attacks_from(events, BattleEvent.Side.ALLY)
	_expect.call(
		hits.size() == 2 and hits.all(func(hit: BattleEvent) -> bool: return hit.target == citadel),
		"All ally attacks land on the Citadel Lord"
	)
	_expect.call(
		hits.all(func(hit: BattleEvent) -> bool: return hit.to_column == 2),
		"Attackers lunge at the Citadel Lord's slot"
	)
	var retaliation := _attacks_from(events, BattleEvent.Side.ENEMY).filter(
		func(hit: BattleEvent) -> bool: return hit.unit == guard
	)
	_expect.call(
		retaliation.size() == 1 and retaliation[0].target == facing,
		"The guard beside the Lord still retaliates"
	)
	battle.enemies[2] = null
	hits = _attacks_from(battle.plan_attacks(), BattleEvent.Side.ALLY)
	_expect.call(
		hits.size() == 1 and hits[0].unit == facing, "An empty lane generates no attack event"
	)

	# Once the soaker falls mid-round, later attacks hit their own lanes again.
	var soaker := _test_unit(1, 6)
	soaker.ability = UnitDefinition.Ability.SOAK_DAMAGE
	run = DeckRun.new()
	var first := UnitState.new(_test_unit(5, 20))
	var second := UnitState.new(_test_unit(5, 20))
	var third := UnitState.new(_test_unit(5, 20))
	run.army.assign([first, second, third])
	encounter = EncounterDefinition.new()
	encounter.enemies.assign([front, soaker, front])
	battle = _formation(run, encounter, [first, second, null, third, null])
	var shield := battle.enemies[2]
	var back := battle.enemies[3]
	events = battle.plan_attacks()
	var deaths := events.filter(
		func(event: BattleEvent) -> bool:
			return event.kind == BattleEvent.Kind.DEATH and event.unit == shield
	)
	_expect.call(deaths.size() == 1, "Two hits add up to one soaker death")
	var last_hit: BattleEvent = _attacks_from(events, BattleEvent.Side.ALLY).back()
	_expect.call(
		last_hit.unit == third and last_hit.target == back,
		"After the soaker dies, attacks hit their own lane again"
	)


func _check_team_hp() -> void:
	var darius := load("res://Gameplay/Units/darius.tres") as UnitDefinition
	_expect.call(darius.attack == 80 and darius.hp == 80, "Darius starts at 80/80")
	_expect.call(darius.ability == UnitDefinition.Ability.TEAM_HP, "Darius strengthens his team")
	var run := DeckRun.new()
	run.army.append(UnitState.new(_test_unit(1, 10)))
	var encounter := EncounterDefinition.new()
	encounter.enemies.assign([BONE_WARD, darius, GRAVE_HOUND])
	var battle := BattleState.new(run, encounter)
	var ward := battle.enemies[1]
	var boss := battle.enemies[2]
	var hound := battle.enemies[3]
	_expect.call(ward.combat_hp() == BONE_WARD.hp, "No HP gift before the first round")
	for round_index in [1, 2]:
		for event in battle.plan_team_hp():
			battle.apply_heal(event)
		_expect.call(
			(
				ward.combat_hp() == BONE_WARD.hp + 3 * round_index
				and hound.combat_hp() == GRAVE_HOUND.hp + 3 * round_index
			),
			"Darius gives his teammates +3 HP every round (round %d)" % round_index
		)
	_expect.call(boss.combat_hp() == darius.hp, "Darius does not heal himself")
	_expect.call(run.army[0].combat_hp() == 10, "Darius does not heal the other side")
	battle.enemies[2] = null
	_expect.call(battle.plan_team_hp().is_empty(), "A dead Darius gives no more HP")


func _check_extra_strikes() -> void:
	var jackdaw := DOOMED_JACKDAW as UnitDefinition
	_expect.call(
		jackdaw.ability == UnitDefinition.Ability.EXTRA_STRIKES,
		"Doomed Jackdaw strikes once more per MARK"
	)
	var encounter := EncounterDefinition.new()
	encounter.enemies.append(_test_unit(1, 100))
	for marks in [0, 2]:
		var run := DeckRun.new()
		var bird := UnitState.new(jackdaw)
		bird.marks = marks
		run.army.append(bird)
		var battle := _formation(run, encounter, [null, null, bird, null, null])
		var strikes := _attacks_from(battle.plan_attacks(), BattleEvent.Side.ALLY)
		_expect.call(strikes.size() == 1 + marks, "%d MARKs give %d strikes" % [marks, 1 + marks])
		var retaliations := _attacks_from(battle.plan_attacks(), BattleEvent.Side.ENEMY)
		_expect.call(retaliations.size() == 1, "The defender still retaliates once")

	# Extra strikes stop once the target is sure to fall, and it dies once.
	encounter.enemies.assign([_test_unit(1, jackdaw.attack + 1)])
	var run := DeckRun.new()
	var bird := UnitState.new(jackdaw)
	bird.marks = 3
	run.army.append(bird)
	var battle := _formation(run, encounter, [null, null, bird, null, null])
	var events := battle.plan_attacks()
	_expect.call(
		_attacks_from(events, BattleEvent.Side.ALLY).size() == 2,
		"No extra strikes after the target is sure to fall"
	)
	var deaths := events.filter(
		func(event: BattleEvent) -> bool: return event.kind == BattleEvent.Kind.DEATH
	)
	_expect.call(deaths.size() == 1, "The struck enemy dies once")


func _check_faction_bonuses() -> void:
	var ash_definition := load("res://Gameplay/Units/ash_crow.tres") as UnitDefinition
	var crow := UnitState.new(ash_definition)
	var rook := UnitState.new(ROOK_CAPTAIN)
	var hound := UnitState.new(GRAVE_HOUND)
	var ward := UnitState.new(BONE_WARD)
	var poop := UnitState.new(BONE_WARD)
	for mark in UnitState.POOP_MARKS:
		poop.revive()
	var run := DeckRun.new()
	run.army.assign([crow, rook, hound, ward, poop])
	var encounter := EncounterDefinition.new()
	encounter.enemies.assign([ash_definition, DOOMED_JACKDAW])
	var battle := _formation(run, encounter, [crow, rook, hound, ward, poop])
	var enemy_crow := battle.enemies[1]
	var jackdaw := battle.enemies[2]
	var gifts := battle.plan_team_hp()
	_expect.call(gifts.size() == 2, "Ash Crow gives HP only to other birds on its side")
	for event in gifts:
		battle.apply_heal(event)
	_expect.call(rook.hp == ROOK_CAPTAIN.hp + 2, "The allied bird gains 2 HP")
	_expect.call(jackdaw.hp == DOOMED_JACKDAW.hp + 2, "The enemy bird gains 2 HP")
	_expect.call(crow.hp == ash_definition.hp and enemy_crow.hp == crow.hp, "No self-buff")

	for event in battle.plan_bonuses():
		event.unit.set_battle_bonus(event.amount)
	_expect.call(
		hound.combat_attack() == GRAVE_HOUND.attack + 1 and hound.combat_hp() == GRAVE_HOUND.hp + 2,
		"The Hound gains +1/+2 from the Ward alone"
	)
	battle.apply_death(battle.sacrifice(3))
	for event in battle.plan_bonuses():
		event.unit.set_battle_bonus(event.amount)
	_expect.call(
		hound.combat_attack() == GRAVE_HOUND.attack and hound.combat_hp() == GRAVE_HOUND.hp,
		"The Hound loses the bonus after its mammal ally dies"
	)


func _check_faction_damage() -> void:
	var ram := load("res://Gameplay/Units/gutter_ram.tres") as UnitDefinition
	var target := _test_unit(1, 50)
	var encounter := EncounterDefinition.new()
	encounter.enemies.append(target)
	for attacker: UnitDefinition in [BONE_WARD, ram]:
		var unit := UnitState.new(attacker)
		var run := DeckRun.new()
		run.army.append(unit)
		var battle := _formation(run, encounter, [null, null, unit, null, null])
		for faction in [UnitDefinition.Faction.BIRD, UnitDefinition.Faction.BUG]:
			target.faction = faction
			var expected_damage := attacker.attack
			if attacker == BONE_WARD and faction == UnitDefinition.Faction.BIRD:
				expected_damage *= 2
			if attacker == ram and faction == UnitDefinition.Faction.BUG:
				expected_damage += 4
			var hits := _attacks_from(battle.plan_attacks(), BattleEvent.Side.ALLY)
			_expect.call(
				hits[0].amount == expected_damage, "Match damage to the defender's faction"
			)
		for mark in UnitState.POOP_MARKS:
			unit.revive()
		target.faction = (
			UnitDefinition.Faction.BIRD if attacker == BONE_WARD else UnitDefinition.Faction.BUG
		)
		var hits := _attacks_from(battle.plan_attacks(), BattleEvent.Side.ALLY)
		_expect.call(hits[0].amount == 1, "A Poop Warrior has no faction damage bonus")


func _attacks_from(events: Array[BattleEvent], side: int) -> Array[BattleEvent]:
	var attacks: Array[BattleEvent] = []
	for event in events:
		if event.kind == BattleEvent.Kind.ATTACK and event.side == side:
			attacks.append(event)
	return attacks


## A battle with the given ally formation; the encounter's enemies keep their
## centred placement.
func _formation(run: DeckRun, encounter: EncounterDefinition, formation: Array) -> BattleState:
	var battle := BattleState.new(run, encounter)
	battle.allies.assign(formation)
	return battle


func _test_unit(attack: int, hp: int) -> UnitDefinition:
	var definition := UnitDefinition.new()
	definition.attack = attack
	definition.hp = hp
	return definition
