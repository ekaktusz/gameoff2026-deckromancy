extends Control

signal settings_menu_requested
signal restart_requested

@onready var _fast_fight: Button = $PauseMenuContainer/VBoxContainer/FastFight


func _ready() -> void:
	_fast_fight.set_pressed_no_signal(GameEvents.fast_fight)
	_on_fast_fight_toggled(GameEvents.fast_fight)


func _on_fast_fight_toggled(enabled: bool) -> void:
	GameEvents.fast_fight = enabled
	_fast_fight.text = "Fast Fight: %s" % ("On" if enabled else "Off")


func _on_settings_button_pressed() -> void:
	await SoundManager.play_click_sound().finished
	settings_menu_requested.emit()


func _on_quit_button_pressed() -> void:
	await SoundManager.play_click_sound().finished
	get_tree().quit()


func _on_restart_button_pressed() -> void:
	await SoundManager.play_click_sound().finished
	restart_requested.emit()


func _on_back_button_pressed() -> void:
	await SoundManager.play_click_sound().finished
	GameEvents.menu_back_pressed.emit()
