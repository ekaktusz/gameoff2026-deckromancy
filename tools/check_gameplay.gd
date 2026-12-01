extends SceneTree
## Run after importing: godot --headless --script tools/check_gameplay.gd

const DEFAULT_GRADIENT := preload("res://assets/units/unit_gradient.tres")
const BATTLE_TEXTURE := preload("res://assets/backgrounds/battle_bg.png")
const BONE_WARD := preload("res://Gameplay/Units/bone_ward.tres")
const DOOMED_JACKDAW := preload("res://Gameplay/Units/doomed_jackdaw.tres")
const GRAVE_HOUND := preload("res://Gameplay/Units/grave_hound.tres")
const ROOK_CAPTAIN := preload("res://Gameplay/Units/rook_captain.tres")
const BUTTON_TEXTURE := preload("res://assets/ui/button.png")
const ABILITY_CHECKS := preload("res://tools/ability_checks.gd")

var _failed := false


func _initialize() -> void:
	_check_gameplay.call_deferred()


func _check_gameplay() -> void:
	var menu := load("res://UI/Menus/MainMenu/main_menu.tscn").instantiate() as Control
	root.add_child(menu)
	_check_button_art(menu)
	var start := menu.get_node("VBoxContainer/StartButton") as Button
	var exit := menu.get_node("VBoxContainer/ExitButton") as Button
	_expect(start.custom_minimum_size == Vector2(408, 100), "Match the Options button size")
	_expect(exit.custom_minimum_size == start.custom_minimum_size, "Match Start and Exit sizes")
	_expect(not menu.get_node("VBoxContainer/ResultMargin").visible, "Hide result on launch")
	menu.free()
	_check_portraits()
	_check_abilities()
	ABILITY_CHECKS.new(_expect).run()
	_check_screen_shake()
	_check_deaths()
	_check_graveyard_persistence()
	var game_scene := load("res://game_loop.tscn") as PackedScene
	await _check_map_backgrounds(game_scene)
	var game = game_scene.instantiate()
	var route: Array[EncounterDefinition] = game.encounters
	_check_encounter_lineups(route, game.enemy_pool)
	var darius := route.back() as EncounterDefinition
	_expect(darius.title == "Darius" and darius.is_boss, "Darius must be the final boss")
	_expect(DeckRun.route_successors(route[-2], route) == [darius], "Citadel must lead to Darius")

	var enemy := UnitDefinition.new()
	enemy.ability = UnitDefinition.Ability.GRAVEYARD
	enemy.faction = UnitDefinition.Faction.BUG
	var encounter := EncounterDefinition.new()
	encounter.title = "Regression fight"
	encounter.is_boss = true
	encounter.enemies.assign([enemy, enemy])
	encounter.portrait_gradient = GradientTexture1D.new()
	encounter.portrait_gradient.gradient = Gradient.new()
	encounter.portrait_gradient.gradient.set_color(0, Color.DARK_GREEN)
	encounter.portrait_gradient.gradient.set_color(1, Color.GOLD)
	var next_encounter := EncounterDefinition.new()
	next_encounter.title = "Next regression fight"
	next_encounter.enemies.append(enemy)
	next_encounter.portrait_gradient = GradientTexture1D.new()
	next_encounter.portrait_gradient.gradient = Gradient.new()
	next_encounter.portrait_gradient.gradient.set_color(0, Color.AQUAMARINE)
	next_encounter.portrait_gradient.gradient.set_color(1, Color.BLACK)
	game.encounters.assign([encounter, next_encounter])
	var rook := ROOK_CAPTAIN as UnitDefinition
	var hound := GRAVE_HOUND as UnitDefinition
	var guard := load("res://Gameplay/Units/silt_guard.tres") as UnitDefinition
	var spare := BONE_WARD
	game.enemy_pool.assign([hound, rook, guard, spare])
	root.add_child(game)
	root.get_node("MusicPlayer/AudioStreamPlayer").stop()
	await process_frame
	await _dismiss_story(game)
	await _dismiss_story(game)
	var yard = game.get_node("World/GraveyardScene")
	var run: DeckRun = game.get("_run")
	var first_offer: UnitState = game.get("_starting_graveyard")[0]
	_pointer(yard.card_global_position(first_offer), yard.get_node("ArmySlots").slot_position(0))
	_expect(run.army.is_empty(), "Show the graveyard instructions before the first revival")
	await _dismiss_story(game)
	_check_button_art(game)
	ABILITY_CHECKS.check_draft_reset(yard, run, game.get("_starting_graveyard"), _expect)
	var offer: Dictionary[UnitDefinition, UnitState] = {}
	for unit: UnitState in game.get("_starting_graveyard"):
		offer[unit.definition] = unit
	var starters: Array[UnitState] = [offer[hound], offer[rook]]
	var continue_button := yard.get_node("Continue") as Button
	var yard_rip := yard.get_node("RiP") as Label
	_expect(yard_rip.is_visible_in_tree() and yard_rip.text == "RiP  3/3", "Show the starting RiP")
	var first_card: Vector2 = yard.card_global_position(starters[0])
	_pointer(first_card, first_card)
	_expect(run.army.is_empty(), "Clicking a starting card must not raise it")
	_expect(continue_button.disabled, "An empty army cannot enter the city")
	var army_slots = yard.get_node("ArmySlots")
	var starter_point: Vector2 = yard.card_global_position(starters[1])
	var starter_slot: Vector2 = army_slots.slot_position(1)
	_pointer(starter_point, starter_slot, false, true, true)
	_expect(run.army.is_empty(), "A cancelled touch drag cannot raise a card")
	_pointer(starter_point, starter_slot, false, true)
	_pointer(yard.card_global_position(starters[0]), army_slots.slot_position(1))
	_expect(run.army.size() == 1, "An occupied starting slot must reject a drop")
	_expect(not continue_button.disabled, "One starter is enough to enter the city")
	_pointer(yard.card_global_position(starters[0]), army_slots.slot_position(0))
	_pointer(army_slots.slot_position(1), army_slots.slot_position(3))
	_expect(run.starting_slots[starters[1]] == 3, "A raised card can move to an empty slot")
	_pointer(army_slots.slot_position(3), army_slots.slot_position(0))
	_expect(run.starting_slots[starters[0]] == 3, "Raised cards can swap starting slots")
	_pointer(army_slots.slot_position(0), army_slots.slot_position(3))
	_pointer(army_slots.slot_position(3), army_slots.slot_position(1))
	_expect(run.rp == 1, "Rearranging starting slots must not spend RiP")
	_expect(not continue_button.disabled, "Two starters can enter the city with RiP left")
	_pointer(yard.card_global_position(offer[guard]), army_slots.slot_position(2))
	_expect(not continue_button.disabled, "Three starters can enter the city")
	_pointer(yard.card_global_position(offer[spare]), army_slots.slot_position(4))
	_expect(run.army.size() == 3 and not run.army.has(offer[spare]), "Pick only three starters")
	_expect(run.rp == 0, "Each starting card costs one RiP")
	_expect(yard_rip.text == "RiP  0/3", "Update cemetery RiP after drafting")
	# Give the combat fixture enough RiP to exercise three more revivals.
	run.add_rp(1)
	continue_button.pressed.emit()
	var map := game.get_node("Screen/MapScene") as Control
	_check_button_art(map)
	_expect(map.get_node("ArmyCards").get_child_count() == 3, "Map must show the army's cards")
	_expect(not map.get_node("Retry").visible, "There should be no extra start button")
	var button := map.get_node("Graph").get_child(1) as Button
	_expect(button.tooltip_text == "2× Bug", "Map preview must show enemy types and counts")
	var preview := button.call("_make_custom_tooltip", button.tooltip_text) as Label
	_expect(preview.horizontal_alignment == HORIZONTAL_ALIGNMENT_CENTER, "Center enemy types")
	preview.free()
	button.pressed.emit()
	_expect(not game.get_node("MapBackground").visible, "Map background must hide in battle")
	_expect(not game.get_node("StoryBox").visible, "Enter the first fight without a story box")
	var battle_view: Node = game.get_node("World/BattleGround")
	_expect(battle_view.can_process(), "Battle tips must not pause combat")
	await _check_battle_tips(battle_view)
	_check_button_art(battle_view)
	var fast_fight := game.find_child("FastFight") as Button
	fast_fight.button_pressed = true
	_expect(is_equal_approx(battle_view.call("_t", 0.9), 0.3), "Fast Fight triples animation speed")
	fast_fight.button_pressed = false
	_expect(is_equal_approx(battle_view.call("_t", 0.9), 0.9), "Restore normal animation speed")
	var battle: BattleState = battle_view.get("_battle")
	var action := battle_view.get_node("HUD/Action") as Button
	var yard_title := battle_view.get_node("Graveyard/Title") as Label
	var battle_yard_status := battle_view.get_node("Graveyard/Status") as Label
	_expect(yard_title.is_visible_in_tree(), "Show the graveyard heading before the first round")
	_expect(
		(
			battle_yard_status.is_visible_in_tree()
			and battle_yard_status.text.contains("No creatures to raise")
		),
		"Show the empty graveyard status before the first round"
	)
	var battle_art := battle_view.get_node("Background") as Sprite2D
	_expect(
		battle_art.texture == BATTLE_TEXTURE, "First fight uses the dedicated battle background"
	)
	_expect(battle_art.get_node("Dimming").visible, "Keep the battle background dimmed")
	var recruit := battle.enemies[1]
	var cards: Dictionary = battle_view.get("_cards")
	var enemy_ability := cards[battle.enemies[2]].get_node("Ability") as Label
	_expect(enemy_ability.text.is_empty(), "Enemy cards must hide their graveyard ability")
	_expect(
		_card_gradient(cards[recruit]) == encounter.portrait_gradient,
		"New enemies must use the encounter gradient"
	)
	_expect(
		_card_gradient(cards[starters[0]]) == DEFAULT_GRADIENT,
		"Starting cards must keep the default gradient"
	)
	var popups: Array[String] = []
	battle_view.get_node("Fx").child_entered_tree.connect(
		func(label: Label) -> void: popups.append(label.text)
	)
	var rip_sparks := [0]
	battle_view.child_entered_tree.connect(
		func(node: Node) -> void: rip_sparks[0] += int(node is RipSparks)
	)
	Engine.time_scale = 8.0
	await _wait_for_action(action)
	_expect(battle.allies[1] == starters[1], "The first battle honors the chosen starting slots")
	var ally_slots = battle_view.get_node("AllySlots")
	var source: Vector2 = ally_slots.slot_position(2)
	var destination: Vector2 = ally_slots.slot_position(4)
	_pointer(source, source)
	_pointer(destination, destination)
	_expect(battle.allies[4] == null, "Clicking slots cannot swap cards")
	_pointer(source, destination)
	await _wait_for_action(action)
	_expect(battle.allies[4] != null, "Dragging to an open slot moves the card")
	battle.graveyard.append(UnitState.new(UnitDefinition.new()))
	action.pressed.emit()
	await _wait_for_action(action)
	_expect(battle.round_number == 1 and battle.last_shift_count == 2, "Round one must shift")
	_expect(not popups.has("+1/+1"), "A swap alone no longer boosts Grave Hound")
	_expect(popups.count("+1/+0") == 1, "Silt Guard's graveyard bonus raises attack only")
	_expect(popups.count("+2/+2") == 1, "Rook Captain shows +2/+2 with two allies to its right")
	_expect(rip_sparks[0] == 1, "Only the enemy death should send RiP sparks")
	_expect(not popups.has("+1 RiP"), "RiP gains show sparks instead of floating text")
	_expect(battle.run.rp == 2 and not popups.has("-1 RiP"), "Empty hits must leave RiP unchanged")
	var fallen := starters[0]
	fallen.hp = 1
	action.pressed.emit()
	await _wait_for_action(action)
	_expect(battle.round_number == 2 and battle.last_shift_count == 1, "Shift the lone enemy")
	_expect(popups.count("GERAPPAAA") == 1, "Announce the forced shift")
	_expect(popups.count("+2/+0") == 1, "The second graveyard bonus must show its full amount")
	_expect(battle.enemies_defeated() and battle.run.rp == 3, "Last enemy death must award RiP")
	_expect(battle.graveyard.has(fallen) and fallen.marks == 1, "Fallen ally must enter the yard")
	await _check_battle_yard(battle_view, battle, action, fallen, starters[1])
	await _check_next_battle(game, battle_view, recruit)
	current_scene = game
	game._on_battle_finished(false, next_encounter)
	await scene_changed
	_check_result_banner("lose")
	if not _failed:
		print("Verified story scenes, map backgrounds, MARK layers, abilities, and round playback")
	await create_timer(0.5, true, false, true).timeout
	quit(int(_failed))


func _check_battle_tips(battle_view: Node) -> void:
	var tips := battle_view.get_node("HUD/BattleTips")
	var panel := tips.get_node("Panel") as PanelContainer
	var copy := panel.get_node("Content/Copy") as RichTextLabel
	var counter := panel.get_node("Content/Navigation/Counter") as Label
	var previous := panel.get_node("Content/Navigation/Previous") as Button
	var next := panel.get_node("Content/Navigation/Next") as Button
	var toggle := tips.get_node("Toggle") as Button
	await process_frame
	for navigation in [previous, next]:
		_expect(
			navigation.icon != null and navigation.icon.get_size() == Vector2(16, 16),
			"Bundle both navigation icons with the game"
		)
	_expect(panel.visible and toggle.text == "Hide Tips", "Show tips on the first battle")
	_expect(previous.disabled and copy.get_parsed_text().contains("Attack"), "Start at tip one")
	for page in range(1, 10):
		_expect(counter.text == "%d/9" % page, "Show tip page %d" % page)
		_expect(copy.size.y >= copy.get_content_height(), "Fit tip %d in its panel" % page)
		if page < 9:
			_pointer(next.get_global_rect().get_center(), next.get_global_rect().get_center())
			await process_frame
	_expect(next.disabled and copy.get_parsed_text().begins_with("Thanks"), "Reach the last tip")
	previous.pressed.emit()
	_expect(counter.text == "8/9", "Navigate backwards")
	var toggle_point := toggle.get_global_rect().get_center()
	_pointer(toggle_point, toggle_point)
	_expect(not panel.visible and toggle.text == "Show Tips", "Collapse tips to the toggle")
	_pointer(toggle_point, toggle_point)
	_expect(panel.visible and counter.text == "8/9", "Reopen tips on the same page")
	toggle.pressed.emit()


func _check_button_art(screen: Node) -> void:
	for button: Button in screen.find_children("*", "Button", true, false):
		var normal := button.get_theme_stylebox("normal") as StyleBoxTexture
		for state in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
			var style := button.get_theme_stylebox(state) as StyleBoxTexture
			_expect(
				style != null and style.texture == normal.texture,
				"%s keeps the button art orientation in %s state" % [button.name, state]
			)
		_expect(normal.texture.get_size() == BUTTON_TEXTURE.get_size(), "Keep the button art size")
		if button.has_theme_stylebox_override("normal"):
			continue
		var hover := button.get_theme_stylebox("hover") as StyleBoxTexture
		_expect(
			(
				normal.modulate_color == Color.WHITE
				and hover.modulate_color.b < hover.modulate_color.r
			),
			"Show gray art normally and warm art on hover"
		)


func _check_next_battle(game: Node, view: Node, recruit: UnitState) -> void:
	var yard = view.get_node("Graveyard")
	_expect(not yard.get_node("Background/Plants").is_visible_in_tree(), "Hide plants in battle")
	var yard_cards: Dictionary = yard.get("_cards")
	_expect(_card_gradient(yard_cards[recruit]) == recruit.portrait_gradient, "Enemy keeps its art")
	var slots = view.get_node("AllySlots")
	var action := view.get_node("HUD/Action") as Button
	_pointer(yard.card_global_position(recruit), slots.slot_position(3))
	await _wait_for_action(action)
	action.pressed.emit()
	await _dismiss_story(game)
	var previews := game.get_node("Screen/MapScene/ArmyCards")
	var preview := previews.get_child(previews.get_child_count() - 1).get_child(0)
	_expect(_card_gradient(preview) == recruit.portrait_gradient, "Map shows the recruited palette")
	_check_stat_color(preview, Color.GOLD)
	game.get_node("Screen/MapScene/Graph").get_child(2).pressed.emit()
	_expect(not game.get_node("StoryBox").visible, "No story tutorial in later fights")
	var next_view := game.get_node("World/BattleGround") as Node2D
	var tips := next_view.get_node("HUD/BattleTips")
	_expect(not tips.get_node("Panel").visible, "Remember collapsed tips across battles")
	_expect(
		tips.get_node("Panel/Content/Navigation/Counter").text == "8/9", "Remember the tip page"
	)
	var battle: BattleState = next_view.get("_battle")
	var cards: Dictionary = next_view.get("_cards")
	_expect(
		_card_gradient(cards[recruit]) == recruit.portrait_gradient, "Recruit keeps its gradient"
	)
	_expect(
		_card_gradient(cards[battle.enemies[2]]) == battle.encounter.portrait_gradient,
		"New enemies use the next encounter's gradient"
	)
	_check_stat_color(cards[recruit], Color.GOLD)
	_check_stat_color(cards[battle.enemies[2]], Color.AQUAMARINE)
	var background := next_view.get_node("Background") as Sprite2D
	_expect(
		background.texture == BATTLE_TEXTURE, "Later fights use the dedicated battle background"
	)
	var viewport := next_view.get_viewport_rect()
	var art_rect := background.transform * background.get_rect()
	_expect(viewport.encloses(art_rect), "Show the entire battle background")
	_expect(art_rect.get_center().is_equal_approx(viewport.get_center()), "Center the battle art")
	var next_action := next_view.get_node("HUD/Action") as Button
	await _wait_for_action(next_action)
	var carried := battle.graveyard.front() as UnitState
	var recruit_column := battle.allies.find(recruit)
	var next_slots = next_view.get_node("AllySlots")
	var recruit_slot: Vector2 = next_slots.slot_position(recruit_column)
	var marks_before := recruit.marks
	battle.run.add_rp(1)
	_pointer(recruit_slot, recruit_slot)
	var sacrifice := next_view.get_node("HUD/Sacrifice") as Button
	_expect(sacrifice.visible and not sacrifice.disabled, "Enable sacrifice before the first round")
	sacrifice.pressed.emit()
	await _wait_for_action(next_action)
	_expect(
		battle.graveyard.has(recruit) and recruit.marks == marks_before + 1,
		"Sacrificing before the first round adds the unit and a MARK"
	)
	var next_yard = next_view.get_node("Graveyard")
	var graveyard_cards: Dictionary = next_yard.get("_cards")
	_expect(graveyard_cards[carried].call("_shown_marks") == carried.marks, "Hide the preview MARK")
	_pointer(next_yard.card_global_position(carried), recruit_slot)
	var raised_cards: Dictionary = next_view.get("_cards")
	_expect(
		raised_cards[carried].call("_shown_marks") == carried.marks - 1,
		"Keep the revived MARK hidden while the sparks travel"
	)
	await _wait_for_action(next_action)
	_expect(
		raised_cards[carried].call("_shown_marks") == carried.marks, "Reveal the MARK on arrival"
	)
	_expect(
		(
			battle.round_number == 0
			and battle.allies[recruit_column] == carried
			and battle.run.rp == 0
		),
		"Raise a carried graveyard card for one RiP before the first round"
	)


func _card_gradient(card: Node) -> GradientTexture1D:
	var portrait := card.get_node("Portrait") as Sprite2D
	return (portrait.material as ShaderMaterial).get_shader_parameter("gradient_map")


func _check_stat_color(card: Node, expected: Color) -> void:
	card.dimmed = true
	_expect(card.modulate == Color.WHITE, "Dimming must not tint the whole card")
	for name in ["Attack", "HP"]:
		var label := card.get_node(name) as Label
		_expect(label.get_theme_color("font_color") == expected, "%s uses the card palette" % name)
		_expect(label.modulate == Color.WHITE, "%s stays bright on a dimmed card" % name)
	card.dimmed = false


func _check_map_backgrounds(scene: PackedScene) -> void:
	var music := root.get_node("MusicPlayer/AudioStreamPlayer") as AudioStreamPlayer
	var normal_music := music.volume_linear
	var game = scene.instantiate()
	root.add_child(game)
	music.stop()
	var ui := game.get_node("UI")
	var pause_menu := ui.get_node("PauseMenu")
	ui.open_menu(pause_menu)
	await process_frame
	for button: Button in pause_menu.find_children("*", "Button", true, false):
		_expect(button.size.x >= 400.0 and button.size.y >= 100.0, "Enlarge the Options buttons")
	var settings := ui.get_node("SettingsMenu")
	ui.open_menu(settings)
	await process_frame
	var voice_slider := settings.find_child("VoiceSlider") as HSlider
	var voice_bus := AudioServer.get_bus_index("Voice")
	_expect(AudioServer.get_bus_send(voice_bus) == &"Master", "Route Voice through Master")
	_expect(
		(
			is_equal_approx(voice_slider.value, 0.5)
			and is_equal_approx(AudioServer.get_bus_volume_db(voice_bus), linear_to_db(0.5))
		),
		"Start narration at half volume"
	)
	var music_bus := AudioServer.get_bus_index("Music")
	var music_volume := AudioServer.get_bus_volume_db(music_bus)
	voice_slider.value = 0.0
	_expect(AudioServer.is_bus_mute(voice_bus), "Mute narration independently")
	voice_slider.value = 0.4
	_expect(not AudioServer.is_bus_mute(voice_bus), "Restore narration from mute")
	_expect(
		(
			is_equal_approx(AudioServer.get_bus_volume_db(voice_bus), linear_to_db(0.4))
			and AudioServer.get_bus_volume_db(music_bus) == music_volume
		),
		"Adjust narration without changing music"
	)
	voice_slider.value = 0.5
	for slider: HSlider in settings.find_children("*", "HSlider", true, false):
		_expect(slider.size.x >= 400.0 and slider.size.y >= 36.0, "Enlarge the volume sliders")
	var back := settings.find_child("BackButton") as Button
	_expect(back.size == Vector2(408, 100), "Match the Options Back button size")
	ui.go_back()
	ui.go_back()
	await process_frame
	var background := game.get_node("MapBackground") as TextureRect
	var city_start := load("res://assets/backgrounds/city_00.png") as Texture2D
	_expect(background.visible and background.texture == city_start, "Intro must show city 00")
	var map_dimming := background.get_node("Dimming") as ColorRect
	_expect(not map_dimming.visible, "Show the intro at full brightness")
	var intro := _story_text(game)
	_expect(intro.begins_with("This City"), "Show intro after Start")
	var voice := game.get_node("StoryBox/Voice") as AudioStreamPlayer
	_expect(voice.bus == &"Voice", "Play narration on the Voice bus")
	_check_story_voice(voice, "01_intro.ogg")
	_expect(is_equal_approx(music.volume_linear, normal_music * 0.25), "Duck music to 25%")
	var copy := game.get_node("StoryBox/Margin/Panel/Content/Copy") as RichTextLabel
	_expect(copy.size.y >= copy.get_content_height(), "Fit the full intro into the story box")
	var panel := game.get_node("StoryBox/Margin/Panel") as Control
	_expect(panel.position == Vector2(40, 32), "Story box belongs at the top left")
	var mark_color := Color(0.65, 1.0, 0.36).to_html(false)
	_expect(copy.text.contains("[color=#%s]City[/color]" % mark_color), "Use the MARK green")
	var centre := root.get_visible_rect().get_center()
	_pointer(centre, centre, false, true)
	_expect(panel.visible, "A single tap cannot dismiss story")
	_pointer(centre, centre, false, true)
	_expect(not panel.visible and voice.playing, "A double tap starts the narration fade")
	await game.get_node("StoryBox").dismissed
	_expect(_story_text(game).begins_with("I got some"), "Show the cemetery story next")
	_check_story_voice(voice, "02_cemetery.ogg")
	_expect(
		not _story_text(game).contains("RESURRECTION POINTS"), "Remove the old resurrection line"
	)
	_expect(not background.visible, "City background must be hidden in the starting graveyard")
	var yard_art := game.get_node("World/GraveyardScene/Background") as Sprite2D
	var yard_dimming := yard_art.get_node("Dimming") as ColorRect
	_expect(not yard_dimming.visible, "Show both cemetery layers at full brightness")
	var plants := yard_art.get_node("Plants") as Sprite2D
	var graveyard := load("res://assets/backgrounds/temeto.png") as Texture2D
	var plant_art := load("res://assets/backgrounds/temeto_00_noveny.png") as Texture2D
	_expect(yard_art.is_visible_in_tree() and yard_art.texture == graveyard, "Show graveyard art")
	_expect(plants.is_visible_in_tree() and plants.texture == plant_art, "Show the plant layer")
	_expect(plants.get_rect() == yard_art.get_rect(), "Plant art aligns with the graveyard")
	_expect(
		(yard_art.global_transform * yard_art.get_rect()).encloses(yard_art.get_viewport_rect()),
		"Graveyard art fills the view"
	)
	_expect(not game.get_node("World/GraveyardScene/Continue").visible, "Story comes before draft")
	await _dismiss_story(game)
	_expect(not voice.playing, "Stop the cemetery voice after fading")
	_expect(
		(
			_story_text(game)
			== (
				"Revive creatures from the Graveyard by dragging them to your side. "
				+ "One creature will cost you 1 RiP point."
			)
		),
		"Show the new revival tutorial in the cemetery"
	)
	_expect(copy.text.contains("[color=#%s]Graveyard[/color]" % mark_color), "Highlight Graveyard")
	await _dismiss_story(game)
	_expect(is_equal_approx(music.volume_linear, normal_music), "Restore music after the story")
	_expect(yard_dimming.visible, "Restore the shared dimming for both cemetery layers")
	_expect(
		game.get_node("World/GraveyardScene/Continue").visible, "Dismiss story to start drafting"
	)
	var offered_definitions: Array[UnitDefinition] = []
	for unit: UnitState in game.get("_starting_graveyard"):
		_expect(game.enemy_pool.has(unit.definition), "Starters come from the base unit pool")
		_expect(not offered_definitions.has(unit.definition), "Starters must be distinct")
		offered_definitions.append(unit.definition)
	_expect(offered_definitions.size() == 4, "Offer four starters per run")
	game._show_map()
	_expect(background.visible and background.texture == city_start, "Map must begin with city 00")
	_expect(map_dimming.visible, "Restore the normal map background")
	await process_frame
	var map := game.get_node("Screen/MapScene")
	var vine := map.get("visited_path_texture") as AtlasTexture
	_expect(
		vine != null and vine.region.size.x > vine.region.size.y,
		"Use a horizontal crop from an existing overlay for visited paths"
	)
	var graph := map.get_node("Graph") as Control
	var graveyard_stop := graph.get_node("Graveyard") as Button
	var first_fight := graph.get_child(1) as Button
	var regular_size := first_fight.size
	_expect(
		graveyard_stop.disabled and graveyard_stop.position.x < first_fight.position.x,
		"Show the completed graveyard step before the first fight"
	)
	var orientations: Array[Texture2D] = []
	for index in game.encounters.size():
		var button := graph.get_child(index + 1) as Button
		_expect(button.disabled == (index != 0), "Unlock only the first fight")
		_expect(button.scale == Vector2.ONE, "Keep map buttons still")
		var style := button.get_theme_stylebox("normal") as StyleBoxTexture
		if not orientations.has(style.texture):
			orientations.append(style.texture)
		var encounter: EncounterDefinition = game.encounters[index]
		_expect(button.accessibility_name == encounter.title, "Keep the encounter accessible name")
		if encounter.is_boss:
			var title := button.get_node("Title") as Label
			_expect(title.text == encounter.title, "Keep the full boss title visible")
			_expect(title.get_line_count() <= 2, "Fit %s into two lines" % title.text)
			_expect(
				is_equal_approx(button.size.y, button.size.x * 0.9), "Flatten boss buttons slightly"
			)
			if encounter.title == "Darius":
				var material := button.material as ShaderMaterial
				var palette := material.get_shader_parameter("gradient_map") as GradientTexture1D
				var midtone := palette.gradient.sample(0.6)
				_expect(midtone.r > midtone.g * 3.0, "Color Darius with a burgundy gradient")
			else:
				var normal := button.get_theme_stylebox("normal") as StyleBoxTexture
				var hover := button.get_theme_stylebox("hover") as StyleBoxTexture
				_expect(
					(
						normal.modulate_color.b < normal.modulate_color.r
						and hover.modulate_color == Color.WHITE
					),
					"Show warm miniboss buttons normally and gray on hover"
				)
		else:
			_expect(
				button.text.is_empty() and not button.has_node("Title"),
				"Leave normal buttons blank"
			)
			_expect(button.size.is_equal_approx(regular_size), "Keep regular map buttons uniform")
	_expect(orientations.size() == 3, "Use three button art orientations on the map")
	var stage := 0
	var run: DeckRun = game.get("_run")
	_expect(run.max_rp == 3, "Start with three RiP slots")
	var boss_openings := ["I knew I was on", "I kept pushing", "I knew I was getting"]
	var boss_voices := [
		"04_after_first_miniboss.ogg",
		"05_after_second_miniboss.ogg",
		"06_after_third_miniboss.ogg",
	]
	for encounter: EncounterDefinition in game.encounters.slice(0, -1):
		stage += int(encounter.is_boss)
		game._on_battle_finished(true, encounter)
		_expect(run.max_rp == 3 + mini(stage, 3), "Gain a slot after each gatekeeper win")
		_expect(run.rp == DeckRun.STARTING_RP, "New RiP slots start empty")
		if encounter == game.encounters[1]:
			await process_frame
			var updated_graph := game.get_node("Screen/MapScene/Graph") as Control
			var passed := updated_graph.get_child(2) as Button
			var skipped := updated_graph.get_child(3) as Button
			var future := updated_graph.get_child(updated_graph.get_child_count() - 1) as Button
			_expect(skipped.disabled and skipped.modulate != Color.WHITE, "Darken the skipped fork")
			_expect(passed.modulate == Color.WHITE, "Keep visited places at normal brightness")
			_expect(future.modulate == Color.WHITE, "Keep future places at normal brightness")
		var texture := load("res://assets/backgrounds/city_%02d.png" % stage) as Texture2D
		_expect(background.texture == texture, "Wrong map background after %s" % encounter.title)
		_expect(game.get_node("StoryBox").visible == encounter.is_boss, "Story follows each boss")
		if encounter.is_boss:
			_check_story_voice(voice, boss_voices[stage - 1])
			_expect(not map_dimming.visible, "Show boss stories at full brightness")
			_expect(_story_text(game).begins_with(boss_openings[stage - 1]), "Match boss story")
			_expect(
				not game.has_node("Screen/MapScene"), "Show victory art before returning to map"
			)
			await _dismiss_story(game)
			_expect(not voice.playing, "Stop boss narration after fading")
	_expect(stage == 3, "All three gatekeepers unlock city 03")
	var army := game.get_node("Screen/MapScene/Army") as Label
	_expect(army.text.contains("3/6 RiP"), "Show the upgraded RiP capacity on the map")
	run.add_rp(100)
	_expect(run.rp == 6, "Allow RiP gains up to the upgraded capacity")
	game.get_node("Screen/MapScene").retry_requested.emit()
	var previous_run: DeckRun = game.get("_run")
	previous_run.rp = 0
	ui.open_menu(pause_menu)
	var restart := pause_menu.find_child("RestartButton") as Button
	restart.pressed.emit()
	await ui.restart_requested
	var restarted_run: DeckRun = game.get("_run")
	_expect(
		not paused and restarted_run != previous_run and restarted_run.rp == DeckRun.STARTING_RP,
		"Options restarts the run and unpauses the game"
	)
	_expect(restarted_run.max_rp == 3, "Restart with the original RiP capacity")
	_expect(_story_text(game).begins_with("I got some"), "Restart from the cemetery")
	await _dismiss_story(game)
	await _dismiss_story(game)
	game._show_map()
	_expect(background.texture == city_start, "A new run must restore city 00")
	restarted_run.cleared_encounters.assign(run.cleared_encounters)
	current_scene = game
	game._on_battle_finished(true, game.encounters.back())
	var city_end := load("res://assets/backgrounds/city_04.png") as Texture2D
	_expect(background.texture == city_end, "Darius must unlock city 04")
	_check_story_voice(voice, "07_after_final_boss.ogg")
	_expect(_story_text(game).begins_with("I was exhausted"), "Show the final boss story")
	_expect(current_scene == game, "Wait for the final story to finish")
	await _dismiss_story(game)
	await scene_changed
	_check_result_banner("win")
	current_scene.queue_free()
	current_scene = null


func _check_result_banner(result: String) -> void:
	var margin := current_scene.get_node("VBoxContainer/ResultMargin") as MarginContainer
	var banner := margin.get_node("Result") as TextureRect
	var logo := current_scene.get_node("VBoxContainer/Logo") as TextureRect
	var atlas := banner.texture as AtlasTexture
	_expect(banner.is_visible_in_tree(), "Show the %s banner in the main menu" % result)
	_expect(atlas.atlas.resource_path == "res://assets/%s.png" % result, "Use %s art" % result)
	_expect(margin.get_index() < logo.get_index(), "Place the result above the logo")
	_expect(banner.size.y == logo.size.y + 30.0, "Make the result 30 px taller than the logo")


func _check_story_voice(voice: AudioStreamPlayer, file: String) -> void:
	_expect(
		voice.playing and voice.stream.resource_path == "res://assets/voice/" + file,
		"Play the correct narration for %s" % file
	)


func _story_text(game: Node) -> String:
	var copy := game.get_node("StoryBox/Margin/Panel/Content/Copy") as RichTextLabel
	return copy.get_parsed_text()


func _dismiss_story(game: Node) -> void:
	var story := game.get_node("StoryBox")
	_expect(story.visible, "Expected a story to dismiss")
	var voice := story.get_node("Voice") as AudioStreamPlayer
	var panel := story.get_node("Margin/Panel") as Control
	var was_playing := voice.playing
	var centre := root.get_visible_rect().get_center()
	_pointer(centre, centre, true)
	if was_playing:
		_expect(voice.playing and not panel.visible, "Hide the story while its voice fades")
		await story.dismissed


func _check_encounter_lineups(
	route: Array[EncounterDefinition], pool: Array[UnitDefinition]
) -> void:
	_expect(pool.size() == 9, "The random pool must contain the nine basic units")
	var run := DeckRun.new()
	for encounter in route:
		var preview := run.enemy_lineup(encounter, pool)
		var battle := BattleState.new(run, encounter, pool)
		if encounter.grants_rip_slot:
			_expect(battle.enemies_remaining() == 5, "Gatekeeper and four random escorts")
			_expect(battle.enemies[2].definition == encounter.enemies[0], "Center the boss")
		elif not encounter.is_boss:
			_expect(encounter.enemies.is_empty(), "Regular fights draw their entire lineup")
			_expect(preview.size() == encounter.random_enemy_count, "Random count")
		var actual: Array[UnitDefinition] = []
		var allowed := pool + encounter.enemies
		for enemy in battle.enemies:
			if enemy != null:
				_expect(allowed.has(enemy.definition), "Use only basic and fixed enemies")
				actual.append(enemy.definition)
		_expect(actual == preview, "The lineup seen on the map must match the fight")
	var final_battle := BattleState.new(DeckRun.new(), route.back(), pool)
	var names: Array[String] = []
	for enemy in final_battle.enemies:
		if enemy != null:
			names.append(enemy.title())
	_expect(
		names == ["Gutter Ram", "Inner Gatekeeper", "Darius", "Gatekeeper", "Rook Captain"],
		"Keep Darius centered between his Gatekeepers and supporting units"
	)


func _check_battle_yard(
	view: Node, battle: BattleState, action: Button, fallen: UnitState, ally: UnitState
) -> void:
	var yard = view.get_node("Graveyard")
	var slots = view.get_node("AllySlots")
	var yard_cards: Dictionary = yard.get("_cards")
	_expect(
		_card_gradient(yard_cards[fallen]) == DEFAULT_GRADIENT,
		"Fallen starting cards keep the default gradient"
	)
	var from: Vector2 = yard.card_global_position(fallen)
	var occupied: Vector2 = slots.slot_position(0)
	_pointer(from, from)
	_pointer(from, occupied)
	_expect(battle.run.rp == 3 and battle.graveyard.has(fallen), "Invalid drops must keep the card")
	_expect(yard.card_global_position(fallen) == from, "Invalid drops must restore the card")
	_pointer(from, slots.slot_position(2))
	await _wait_for_action(action)
	_expect(
		battle.allies[2] == fallen and fallen.marks == 2, "Valid drop must raise the fallen ally"
	)
	_pointer(occupied, occupied)
	var sacrifice := view.get_node("HUD/Sacrifice") as Button
	_expect(not sacrifice.disabled, "Clicking a living ally must still select it")
	sacrifice.pressed.emit()
	await _wait_for_action(action)
	_expect(
		battle.graveyard.has(ally) and ally.marks == 2, "Sacrifice must send the ally and add MARK"
	)
	_expect(
		battle.allies[0] == null and battle.run.rp == 2, "Sacrifice must clear the slot without RiP"
	)
	_pointer(yard.card_global_position(ally), occupied)
	await _wait_for_action(action)
	_expect(battle.allies[0] == ally and ally.marks == 3, "Sacrificed allies can be raised again")


func _pointer(
	from: Vector2,
	to: Vector2,
	double_click: bool = false,
	touch: bool = false,
	canceled: bool = false
) -> void:
	ABILITY_CHECKS.pointer(root, from, to, double_click, touch, canceled)


func _wait_for_action(action: Button) -> void:
	var timeout := create_timer(10.0)
	while action.disabled and timeout.time_left > 0:
		await process_frame
	_expect(not action.disabled, "Battle action must unlock after playback")


func _check_portraits() -> void:
	var scene := load("res://Scenes/Card/card_2d.tscn") as PackedScene
	var card = scene.instantiate()
	root.add_child(card)
	_check_stat_color(card, DEFAULT_GRADIENT.gradient.get_color(1))
	var title := card.get_node("Name") as Label
	var font := load("res://assets/fonts/HoldMoney-Regular.ttf") as Font
	var title_font := title.get_theme_font("font") as FontVariation
	_expect(
		font != null and title_font != null and title_font.base_font == font,
		"Cards must use Hold Money"
	)
	_check_card_labels(card)
	var portrait := card.get_node("Portrait") as Sprite2D
	_check_card_frames(card, portrait)
	var plant := portrait.get_node("PlantOverlay") as Sprite2D
	var material := portrait.material as ShaderMaterial
	var gradient := DEFAULT_GRADIENT as GradientTexture1D
	_expect(gradient != null and gradient.gradient != null, "Portrait gradient must be editable")
	_expect(
		material != null and material.get_shader_parameter("gradient_map") == gradient,
		"The shared portrait must use the unit gradient"
	)
	_expect(plant.material == null and not plant.use_parent_material, "Plant keeps its colors")
	var poop_portrait := load("res://assets/units/poop_warrior.png") as Texture2D
	var units := [
		"silt_guard",
		"shell_mender",
		"carapace_hexer",
		"ash_crow",
		"rook_captain",
		"doomed_jackdaw",
		"bone_ward",
		"grave_hound",
		"gutter_ram",
		"gatekeeper",
		"inner_gatekeeper",
		"citadel_lord",
		"darius",
	]
	for name in units:
		var definition := load("res://Gameplay/Units/%s.tres" % name) as UnitDefinition
		var unit := UnitState.new(definition)
		card.display(unit, card.look, true)
		var original_fit := portrait.transform
		_expect(not plant.visible, "%s must show no plant before a MARK" % name)
		unit.revive()
		card.display(unit, card.look)
		_expect(portrait.transform == original_fit, "%s stays aligned when marked" % name)
		_expect(
			plant.visible and plant.texture == definition.mark_overlay, "%s needs a layer" % name
		)
		_expect(portrait.texture == definition.portrait, "%s must retain its base portrait" % name)
		_expect(
			plant.texture != null and plant.texture.get_size() == portrait.texture.get_size(),
			"%s plant needs the same canvas size" % name
		)
		unit.marks = UnitState.POOP_MARKS - 1
		card.display(unit, card.look, true)
		_expect(portrait.texture == poop_portrait and not plant.visible, "%s Poop preview" % name)
		unit.revive()
		card.display(unit, card.look)
		_expect(portrait.texture == poop_portrait and not plant.visible, "%s Poop art" % name)
	var legacy := UnitDefinition.new()
	legacy.portrait = load("res://assets/units/legacy/frog.png") as Texture2D
	legacy.marked_portrait = load("res://assets/units/legacy/frog_marked.png") as Texture2D
	var marked := UnitState.new(legacy)
	marked.revive()
	card.display(marked, card.look)
	_expect(not plant.visible and portrait.texture == legacy.marked_portrait, "Legacy MARK art")
	marked.marks = UnitState.POOP_MARKS - 1
	marked.revive()
	card.display(marked, card.look)
	_expect(portrait.texture == poop_portrait, "Poop Warrior replaces legacy MARK art too")
	card.free()


func _check_card_labels(card: Node2D) -> void:
	var ability := card.get_node("Ability") as Label
	var faction := card.get_node("Faction") as Label
	var ability_height := ability.size.y
	for description: String in UnitDefinition.ABILITY_DESCRIPTIONS.values():
		ability.text = description
		_expect(ability.get_minimum_size().y <= ability_height, "Text must fit: %s" % description)
	var title := card.get_node("Name") as Label
	for file in DirAccess.get_files_at("res://Gameplay/Units"):
		if not file.ends_with(".tres"):
			continue
		var unit := load("res://Gameplay/Units/" + file) as UnitDefinition
		card.fit_name(unit.title)
		var font_size := title.get_theme_font_size("font_size")
		var width := (
			title
			. get_theme_font("font")
			. get_string_size(unit.title, HORIZONTAL_ALIGNMENT_LEFT, -1, font_size)
			. x
		)
		_expect(width <= title.size.x, "Name must fit: %s" % unit.title)
	_expect(faction.position.y >= ability.position.y + ability_height, "Faction goes below ability")
	_expect(is_zero_approx(faction.get_rect().get_center().x), "Faction must be centered")
	var attack := card.get_node("Attack") as Label
	var hp := card.get_node("HP") as Label
	_expect(attack.get_rect().get_center() == Vector2(-89, 133), "Attack aligns with its plaque")
	_expect(hp.get_rect().get_center() == Vector2(89, 133), "HP aligns with its plaque")


func _check_card_frames(card: Node2D, portrait: Sprite2D) -> void:
	var backing := card.get_node("Backing") as Sprite2D
	var frame := card.get_node("Frame") as Sprite2D
	var material := backing.material as ShaderMaterial
	var gradient := load("res://assets/cards/card_gradient.tres") as GradientTexture1D
	_expect(
		(
			material != null
			and frame.material == material
			and material.get_shader_parameter("gradient_map") == gradient
		),
		"Backing and frame share the card gradient"
	)
	_expect(
		backing.get_index() < portrait.get_index() and portrait.get_index() < frame.get_index(),
		"Layers must draw backing, portrait, then frame"
	)
	_expect(backing.texture != null and backing.scale == frame.scale, "Card layers must align")
	var unit := UnitState.new(UnitDefinition.new())
	var frames := ["", "", " broken", " broken 2", " broken 3", " broken 3"]
	var card_look: int = card.get("look")
	for marks in frames.size():
		unit.marks = marks
		card.display(unit, card_look)
		var path := "res://assets/cards/card bg own transparent middle%s.png" % frames[marks]
		_expect(frame.texture != null and frame.texture == load(path), "Frame at %d MARKs" % marks)
	unit.marks = 3
	card.display(unit, card_look, true)
	var broken_3 := load("res://assets/cards/card bg own transparent middle broken 3.png")
	_expect(frame.texture == broken_3, "Revival preview must show the upcoming MARK frame")
	card._set_hovered(true, true)
	_expect(frame.self_modulate == Color.WHITE, "Hover must preserve frame colors")
	card._set_hovered(false, true)


func _check_abilities() -> void:
	var run := DeckRun.new()
	for name in ["silt_guard", "shell_mender", "carapace_hexer", "gutter_ram", "ash_crow"]:
		var definition := load("res://Gameplay/Units/%s.tres" % name) as UnitDefinition
		run.army.append(UnitState.new(definition))
	run.army[1].marks = 1
	run.army[2].marks = 2
	var encounter := EncounterDefinition.new()
	encounter.enemies.append(UnitDefinition.new())
	var battle := BattleState.new(run, encounter)
	battle.enemies[2].marks = 3
	battle.graveyard.append(UnitState.new(UnitDefinition.new()))

	var crow := run.army[4]
	var ram := run.army[3]
	var shifts := battle.begin_round()
	_expect(
		shifts.size() == 2 and battle.allies[3] == crow, "Only the crow should initiate a shift"
	)
	_expect(battle.allies[4] == ram, "A bird can swap with the ram")
	for event in battle.plan_bonuses():
		event.unit.set_battle_bonus(event.amount)
	_expect(run.army[0].battle_bonus == 1, "Silt Guard counts graveyard cards")
	_expect(run.army[1].battle_bonus == 2, "Shell Mender counts only its allies' MARKs")
	_expect(run.army[2].battle_bonus == 6, "Carapace Hexer gains three per own MARK")

	var silt_guard := run.army[0]
	silt_guard.take_damage(2)
	var remaining_hp := silt_guard.hp
	for round_index in range(2, 4):
		shifts = battle.begin_round()
		_expect(silt_guard.battle_bonus == 0, "Previous graveyard bonuses expire each round")
		_expect(silt_guard.combat_hp() == remaining_hp, "Base HP damage persists")
		for event in battle.plan_bonuses():
			event.unit.set_battle_bonus(event.amount)
		_expect(silt_guard.combat_hp() == remaining_hp, "Graveyard bonus must not add HP")
		_expect(
			silt_guard.combat_attack() == silt_guard.attack + 1, "Graveyard bonus attack refreshes"
		)
		_expect(battle.allies[4 - round_index] == crow, "Ash Crow shifts left again each round")
		_expect(ram.battle_bonus == 0, "Gutter Ram no longer grows while staying put")


func _check_graveyard_persistence() -> void:
	var run := DeckRun.new()
	run.army.append(UnitState.new(UnitDefinition.new()))
	var encounter := EncounterDefinition.new()
	encounter.enemies.append(UnitDefinition.new())
	var first := BattleState.new(run, encounter)
	var enemy := first.enemies[2]
	first.apply_death(BattleEvent.new(BattleEvent.Kind.DEATH, BattleEvent.Side.ENEMY, enemy, 2))
	var second := BattleState.new(run, encounter)
	_expect(second.graveyard == [enemy], "The graveyard carries over to the next battle")
	var newest: UnitState
	for index in DeckRun.MAX_GRAVEYARD:
		newest = UnitState.new(UnitDefinition.new())
		run.bury(newest)
	_expect(run.graveyard.size() == 9, "The graveyard holds at most 9 units")
	_expect(not run.graveyard.has(enemy), "The oldest unit drops out of a full graveyard")
	_expect(run.graveyard.back() == newest, "The newest unit stays in the graveyard")


func _check_screen_shake() -> void:
	var battle_view: GDScript = load("res://Scenes/BattleGround/battle_view.gd")
	var expected := {0: 0, 9: 0, 10: 1, 19: 1, 20: 2, 39: 3, 40: 4, 50: 5, 99: 5}
	for damage: int in expected:
		_expect(
			battle_view.shake_tenths(damage) == expected[damage],
			"%d damage must shake at %d/10" % [damage, expected[damage]]
		)


func _check_deaths() -> void:
	var stationary := BONE_WARD
	var ram := load("res://Gameplay/Units/gutter_ram.tres") as UnitDefinition
	# The Jackdaw no longer has DIE_IF_BLOCKED; a copy with it keeps the rule covered.
	var doomed := (DOOMED_JACKDAW as UnitDefinition).duplicate()
	doomed.ability = UnitDefinition.Ability.DIE_IF_BLOCKED
	var encounter := EncounterDefinition.new()
	for blocker in [stationary, ram]:
		encounter.enemies.assign([blocker, doomed])
		var jump_run := DeckRun.new()
		jump_run.army.append(UnitState.new(stationary))
		var jump_battle := BattleState.new(jump_run, encounter)
		var jump_shifts := jump_battle.begin_round()
		var landing := 0 if blocker == stationary else 1
		_expect(jump_battle.enemies[landing].definition == doomed, "Jump over Ward, swap with Ram")
		_expect(jump_battle.plan_shift_deaths(jump_shifts).is_empty(), "A move saves the Jackdaw")

	for marks in [0, 1]:
		var doomed_column := 3
		if marks == 0:
			encounter.enemies.assign([stationary, stationary, doomed])
		else:
			encounter.enemies.assign([stationary, doomed, stationary, stationary, stationary])
			doomed_column = 1
		var run := DeckRun.new()
		run.add_rp(-1)
		var poop := UnitState.new(doomed)
		for mark in UnitState.POOP_MARKS:
			poop.revive()
		run.army.append(poop)
		var battle := BattleState.new(run, encounter)
		battle.enemies[doomed_column].marks = marks
		var shifts := battle.begin_round()
		var deaths := battle.plan_shift_deaths(shifts)
		_expect(shifts.is_empty(), "Bone Ward and Poop Warrior must hold their slots")
		_expect(poop.combat_attack() == 1 and poop.combat_hp() == 1, "Poop Warrior must be 1/1")
		_expect(deaths.size() == 1, "Only the blocked enemy should die")
		for event in deaths:
			var gained := battle.apply_death(event)
			_expect(gained == int(marks == 0), "Only an unmarked enemy death should award RiP")
			_expect(battle.apply_death(event) == 0, "A death should pay out at most once")


func _expect(condition: bool, message: String) -> void:
	if not condition:
		_failed = true
		push_error(message)
