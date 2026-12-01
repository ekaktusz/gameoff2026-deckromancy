class_name MapView
extends VBoxContainer

signal fight_requested(encounter: EncounterDefinition)
signal retry_requested


class EncounterButton:
	extends Button

	func _make_custom_tooltip(text: String) -> Object:
		var preview := Label.new()
		preview.theme_type_variation = &"TooltipLabel"
		preview.text = text
		preview.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		preview.add_theme_constant_override("line_spacing", -5)
		return preview


const CARD_SCENE := preload("res://Scenes/Card/card_2d.tscn")
const BUTTON_SHADOW_SHADER := preload("res://Scenes/Map/button_shadow.gdshader")
const ACTIVE_PATH := Color(0.84, 0.66, 0.41)
const FUTURE_PATH := Color(0.27, 0.24, 0.21)
const LANE_HEIGHT := 88.0
const VINE_HEIGHT := 18.0
const BOSS_BUTTON_WIDTH := 124.0
const SHADOW_PULSE_HALF_PERIOD := 0.75
const SKIPPED_LOCATION_TINT := Color(0.57, 0.57, 0.57, 1)

@export var darius_button_material: ShaderMaterial
@export var visited_path_texture: Texture2D

var _route: Array[EncounterDefinition] = []
var _available: Array[EncounterDefinition] = []
var _cleared: Array[EncounterDefinition] = []
var _nodes: Dictionary = {}
var _stage_count: int = 0
var _shadow_material := ShaderMaterial.new()

@onready var _title: Label = $Title
@onready var _graph: Control = $Graph
@onready var _graveyard: Button = $Graph/Graveyard
@onready var _army: Label = $Army
@onready var _army_cards: HBoxContainer = $ArmyCards
@onready var _retry: Button = $Retry


func _ready() -> void:
	_shadow_material.shader = BUTTON_SHADOW_SHADER
	_shadow_material.set_shader_parameter("shadow_tint", Color(Card2D.MARK_COLOR, 0.12))
	_graph.draw.connect(_draw_paths)
	_graph.resized.connect(_layout_route)


func display(
	run: DeckRun,
	route: Array[EncounterDefinition],
	available: Array[EncounterDefinition],
	enemy_pool: Array[UnitDefinition],
) -> void:
	_route = route
	_available = available
	_cleared = run.cleared_encounters
	_retry.visible = run.defeated or available.is_empty()
	if run.defeated:
		_title.text = "Your army fell"
	elif available.is_empty():
		_title.text = "The city is yours"

	var last_cleared := route.find(_cleared.back()) if not _cleared.is_empty() else -1
	var last_cleared_stage := _stage(route[last_cleared], last_cleared) if last_cleared >= 0 else 0
	for index in route.size():
		var encounter := route[index]
		var stage := _stage(encounter, index)
		_stage_count = maxi(_stage_count, stage)
		var button := EncounterButton.new()
		button.accessibility_name = encounter.title
		button.disabled = not available.has(encounter)
		var cleared := _cleared.has(encounter)
		if button.disabled and stage <= last_cleared_stage and not cleared:
			button.modulate = SKIPPED_LOCATION_TINT
		_graph.add_child(button)
		var is_darius := encounter.is_boss and encounter.title == "Darius"
		if is_darius:
			button.material = darius_button_material
		elif encounter.is_boss:
			var normal := button.get_theme_stylebox("normal")
			var highlight := button.get_theme_stylebox("hover") as StyleBoxTexture
			button.add_theme_stylebox_override("normal", highlight)
			button.add_theme_stylebox_override("hover", normal)
			var disabled := button.get_theme_stylebox("disabled").duplicate() as StyleBoxTexture
			disabled.modulate_color *= highlight.modulate_color
			button.add_theme_stylebox_override("disabled", disabled)
		var lineup := run.enemy_lineup(encounter, enemy_pool)
		button.tooltip_text = "Cleared" if cleared else _enemy_types(lineup, encounter.is_boss)
		if encounter.is_boss:
			var title := Label.new()
			title.name = "Title"
			title.text = encounter.title
			title.mouse_filter = Control.MOUSE_FILTER_IGNORE
			title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			title.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
			title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			title.clip_text = true
			title.add_theme_constant_override("line_spacing", -9)
			title.add_theme_font_size_override("font_size", 18)
			var color := button.get_theme_color(
				"font_disabled_color" if button.disabled else "font_color"
			)
			if is_darius:
				color = Color(0.78, 0.75, 0.72) if button.disabled else Color(1.0, 0.96, 0.9)
			if cleared:
				color = Color(0.71, 0.89, 0.67) if is_darius else Color(0.12, 0.26, 0.13)
			title.add_theme_color_override("font_color", color)
			button.add_child(title)
			title.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
			title.offset_left = 15
			title.offset_right = -15
		button.pressed.connect(fight_requested.emit.bind(encounter))
		if not button.disabled:
			var shadow := Node2D.new()
			shadow.show_behind_parent = true
			shadow.material = _shadow_material
			shadow.position = button.size / 2.0
			button.add_child(shadow)
			shadow.draw.connect(_draw_button_shadow.bind(button, shadow))
			button.resized.connect(
				func() -> void:
					shadow.position = button.size / 2.0
					shadow.queue_redraw()
			)
			var pulse := shadow.create_tween().set_loops()
			pulse.set_trans(Tween.TRANS_SINE).set_ease(Tween.EASE_IN_OUT)
			pulse.tween_property(shadow, "scale", Vector2.ONE * 1.35, SHADOW_PULSE_HALF_PERIOD)
			pulse.tween_property(shadow, "scale", Vector2.ONE, SHADOW_PULSE_HALF_PERIOD)
			var phase := float(available.find(encounter)) / available.size()
			pulse.custom_step(phase * 2.0 * SHADOW_PULSE_HALF_PERIOD)
		_nodes[encounter] = button
	_layout_route()

	_army.text = (
		"Army (%d/%d)  ·  %d/%d RiP" % [run.army.size(), DeckRun.MAX_UNITS, run.rp, run.max_rp]
	)
	# ponytail: Reuse the battle cards as read-only army previews.
	for unit in run.army:
		var slot := Control.new()
		slot.custom_minimum_size = Card2D.SIZE + Vector2(0, 44)
		slot.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_army_cards.add_child(slot)
		var card := CARD_SCENE.instantiate() as Card2D
		card.position = slot.custom_minimum_size / 2.0
		slot.add_child(card)
		card.display(unit, Card2D.Look.ALLY)


func _enemy_types(lineup: Array[UnitDefinition], is_boss: bool) -> String:
	var counts: Dictionary[String, int] = {}
	var default_type := "Boss" if is_boss else "Enemy"
	for index in mini(lineup.size(), DeckRun.MAX_UNITS):
		var enemy := lineup[index]
		if enemy == null:
			continue
		var type: String = UnitDefinition.FACTION_NAMES.get(enemy.faction, default_type)
		counts[type] = counts.get(type, 0) + 1
	var summary := PackedStringArray()
	for type in counts:
		summary.append("%d× %s" % [counts[type], type])
	return "\n".join(summary)


func _stage(encounter: EncounterDefinition, index: int) -> int:
	return encounter.map_stage if encounter.map_stage > 0 else index + 1


func _layout_route() -> void:
	if _stage_count == 0 or _graph.size.x <= 0:
		return
	var stage_width := _graph.size.x / (_stage_count + 1)
	var base_size := Vector2(minf(stage_width - 6.0, 220.0), 66.0)
	var boss_width := minf(base_size.x, BOSS_BUTTON_WIDTH)
	var boss_size := Vector2(boss_width, boss_width * 0.9)
	var regular_size := Vector2(base_size.x / 2.0, base_size.y)
	_graveyard.size = Vector2(minf(base_size.x, 106.0), boss_size.y)
	_graveyard.position = (Vector2(stage_width, _graph.size.y) - _graveyard.size) / 2.0
	for index in _route.size():
		var encounter := _route[index]
		var button: Button = _nodes[encounter]
		var centre := Vector2(
			(_stage(encounter, index) + 0.5) * stage_width,
			_graph.size.y / 2.0 + encounter.map_lane * LANE_HEIGHT
		)
		button.size = boss_size if encounter.is_boss else regular_size
		button.position = centre - button.size / 2.0
	_graph.queue_redraw()


func _draw_paths() -> void:
	if _route.is_empty():
		return
	var first := _route[0]
	_draw_path(_graveyard, _nodes[first], _cleared.has(first), _available.has(first))
	for encounter in _route:
		var start: Button = _nodes[encounter]
		var cleared_index := _cleared.find(encounter)
		for next in DeckRun.route_successors(encounter, _route):
			var end: Button = _nodes.get(next)
			if end == null:
				continue
			var visited := (
				cleared_index >= 0
				and cleared_index + 1 < _cleared.size()
				and _cleared[cleared_index + 1] == next
			)
			_draw_path(start, end, visited, cleared_index >= 0 and _available.has(next))


func _draw_button_shadow(button: Button, shadow: Node2D) -> void:
	var style := button.get_theme_stylebox("normal")
	for index in 8:
		var offset := Vector2(0, 2) + Vector2.from_angle(TAU * index / 8.0) * 8.0
		shadow.draw_style_box(style, Rect2(offset - button.size / 2.0, button.size))


func _draw_path(start: Button, end: Button, visited: bool, active: bool) -> void:
	var from := start.position + start.size / 2.0
	var to := end.position + end.size / 2.0
	if visited:
		var path := to - from
		_graph.draw_set_transform(from, path.angle())
		_graph.draw_texture_rect(
			visited_path_texture, Rect2(0, -VINE_HEIGHT / 2.0, path.length(), VINE_HEIGHT), false
		)
		_graph.draw_set_transform(Vector2.ZERO)
	else:
		_graph.draw_line(from, to, ACTIVE_PATH if active else FUTURE_PATH, 3.0, true)


func _on_retry_pressed() -> void:
	retry_requested.emit()
