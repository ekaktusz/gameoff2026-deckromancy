class_name UnitDefinition
extends Resource

enum Faction { NONE, BUG, BIRD, MAMMAL }
enum Ability {
	NONE,
	GRAVEYARD,
	ARMY_MARKS,
	OWN_MARKS,
	ALLIES_TO_RIGHT,
	DIE_IF_BLOCKED,
	MAMMAL_PACK,
	ANTI_BUG,
	SHIFT_BIRD_HP,
	ANCHORED_ANTI_BIRD,
	SHIFT_TO_STRONGEST,
	SHIFT_TO_MIGHTIEST,
	SOAK_DAMAGE,
	TEAM_HP,
	EXTRA_STRIKES,
}

const FACTION_NAMES := {
	Faction.BUG: "Bug",
	Faction.BIRD: "Bird",
	Faction.MAMMAL: "Mammal",
}
const ABILITY_DESCRIPTIONS := {
	Ability.GRAVEYARD: "Base +1 attack per graveyard card",
	Ability.ARMY_MARKS: "+1/+1 per MARK on its allies",
	Ability.OWN_MARKS: "+3/+3 per MARK on this card",
	Ability.ALLIES_TO_RIGHT: "Shifts left. +1/+1 per ally to its right",
	Ability.DIE_IF_BLOCKED: "Shifts left, hops a still ally, dies if blocked",
	Ability.MAMMAL_PACK: "+1/+2 per other mammal on its side",
	Ability.ANTI_BUG: "+4 attack against bugs",
	Ability.SHIFT_BIRD_HP: "Shifts left. Adds +2 HP to other birds.",
	Ability.ANCHORED_ANTI_BIRD: "Stays put. Double damage vs. birds.",
	Ability.SHIFT_TO_STRONGEST: "Shifts in front of the foe with the most HP",
	Ability.SHIFT_TO_MIGHTIEST: "Shifts in front of the foe with most attack",
	Ability.SOAK_DAMAGE: "When alive, soaks up all incoming damage",
	Ability.TEAM_HP: "Gives its allies +3 HP each round",
	Ability.EXTRA_STRIKES: "Strikes once more for each MARK on it",
}

@export var title: String
@export_range(1, 99, 1, "or_greater") var attack: int = 1
@export_range(1, 99, 1, "or_greater") var hp: int = 1
@export var faction: Faction = Faction.NONE
@export var ability: Ability = Ability.NONE
@export_group("Art")
@export var portrait: Texture2D
## Drawn over the base portrait once the unit carries a MARK. Uses the same canvas size.
@export var mark_overlay: Texture2D
## Fallback portrait for units without a separate MARK layer.
@export var marked_portrait: Texture2D
## Multiplied into the portrait, e.g. to tell apart bosses that share art.
@export var portrait_tint: Color = Color.WHITE


func battle_ability(is_enemy: bool) -> Ability:
	return Ability.NONE if is_enemy and ability == Ability.GRAVEYARD else ability


func bonus_hp_per_attack() -> int:
	match ability:
		Ability.GRAVEYARD:
			return 0
		Ability.MAMMAL_PACK:
			return 2
		_:
			return 1


func shifts_left() -> bool:
	return ability in [Ability.SHIFT_BIRD_HP, Ability.ALLIES_TO_RIGHT, Ability.DIE_IF_BLOCKED]


func can_be_displaced() -> bool:
	return faction in [Faction.BUG, Faction.MAMMAL] and ability != Ability.ANCHORED_ANTI_BIRD
