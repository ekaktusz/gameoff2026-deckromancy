class_name EncounterDefinition
extends Resource

@export var title: String
@export var enemies: Array[UnitDefinition] = []
## Additional enemies drawn from the GameLoop enemy pool, up to the board limit.
@export_range(0, 5) var random_enemy_count: int = 0
## A positive stage places this encounter on a branching map. Stage 0 uses
## the order in the GameLoop encounter list for simple linear scenes.
@export var map_stage: int = 0
@export_range(-1, 1) var map_lane: int = 0
@export var is_boss: bool = false
@export var grants_rip_slot := false
## Lanes on the next stage that can be reached after clearing this encounter.
## Keep this as an Array[int] so the links survive the Web export.
@export var next_lanes: Array[int] = []
## Optional gradient map for enemies created in this encounter.
@export var portrait_gradient: GradientTexture1D
