extends Node

@warning_ignore("unused_signal")
signal menu_back_pressed

enum RunResult { NONE, WIN, LOSE }

const BUTTON_VARIATIONS: Array[StringName] = [&"Button", &"MirroredButton", &"RotatedButton"]

var fast_fight := false
var run_result := RunResult.NONE


func _ready() -> void:
	# Load imported theme assets at runtime, after Godot's first import.
	var theme := ThemeDB.get_default_theme()
	theme.merge_with(load("res://UI/button_theme.tres") as Theme)
	_add_button_variations(theme)
	get_tree().node_added.connect(_vary_button_art)
	var font := FontVariation.new()
	font.base_font = load("res://assets/fonts/HoldMoney-Regular.ttf") as Font
	# Hold Money is narrow and thin; widen and thicken it so small text stays readable.
	font.variation_embolden = 0.5
	font.spacing_glyph = 1
	font.spacing_space = 2
	theme.default_font = font


func _add_button_variations(theme: Theme) -> void:
	var normal := theme.get_stylebox(&"normal", &"Button") as StyleBoxTexture
	for variant in [BUTTON_VARIATIONS[1], BUTTON_VARIATIONS[2]]:
		var image := normal.texture.get_image()
		image.flip_x()
		if variant == &"RotatedButton":
			image.flip_y()
		var texture := ImageTexture.create_from_image(image)
		theme.set_type_variation(variant, &"Button")
		for state in [&"normal", &"hover", &"pressed", &"hover_pressed", &"disabled"]:
			var style := theme.get_stylebox(state, &"Button").duplicate() as StyleBoxTexture
			style.texture = texture
			theme.set_stylebox(state, variant, style)


func _vary_button_art(node: Node) -> void:
	var button := node as Button
	if button == null or button.flat or not button.theme_type_variation.is_empty():
		return
	var key := (
		button.accessibility_name if not button.accessibility_name.is_empty() else str(button.name)
	)
	button.theme_type_variation = BUTTON_VARIATIONS[key.hash() % BUTTON_VARIATIONS.size()]
