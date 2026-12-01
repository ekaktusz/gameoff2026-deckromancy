extends Control

const GAME_LOOP := preload("res://game_loop.tscn")

@export var win_banner: Texture2D
@export var lose_banner: Texture2D


func _ready() -> void:
	var result := GameEvents.run_result
	if result == GameEvents.RunResult.NONE:
		return
	GameEvents.run_result = GameEvents.RunResult.NONE
	var won := result == GameEvents.RunResult.WIN
	var banner: TextureRect = $VBoxContainer/ResultMargin/Result
	banner.texture = win_banner if won else lose_banner
	banner.accessibility_name = "Win" if won else "Lose"
	$VBoxContainer/ResultMargin.show()


func _on_exit_button_pressed() -> void:
	await SoundManager.play_click_sound().finished
	get_tree().quit()


func _on_start_button_pressed() -> void:
	$VBoxContainer/StartButton.disabled = true
	await SoundManager.play_click_sound().finished
	get_tree().change_scene_to_packed(GAME_LOOP)
