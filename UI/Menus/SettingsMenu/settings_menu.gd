extends Control

@onready var master_bus_id = AudioServer.get_bus_index("Master")
@onready var music_bus_id = AudioServer.get_bus_index("Music")
@onready var sfx_bus_id = AudioServer.get_bus_index("SFX")
@onready var voice_bus_id := AudioServer.get_bus_index("Voice")
@onready var voice_slider: HSlider = $PanelContainer/MarginContainer/VBoxContainer/VoiceSlider


func _ready() -> void:
	var volume := db_to_linear(AudioServer.get_bus_volume_db(voice_bus_id))
	voice_slider.set_value_no_signal(0.0 if AudioServer.is_bus_mute(voice_bus_id) else volume)


func _on_master_slider_value_changed(value: float) -> void:
	AudioServer.set_bus_volume_db(master_bus_id, linear_to_db(value))
	AudioServer.set_bus_mute(master_bus_id, value < 0.01)


func _on_music_slider_value_changed(value: float) -> void:
	AudioServer.set_bus_volume_db(music_bus_id, linear_to_db(value))
	AudioServer.set_bus_mute(music_bus_id, value < 0.01)


func _on_sfx_slider_value_changed(value: float) -> void:
	AudioServer.set_bus_volume_db(sfx_bus_id, linear_to_db(value))
	AudioServer.set_bus_mute(sfx_bus_id, value < 0.01)


func _on_voice_slider_value_changed(value: float) -> void:
	AudioServer.set_bus_volume_db(voice_bus_id, linear_to_db(maxf(value, 0.001)))
	AudioServer.set_bus_mute(voice_bus_id, is_zero_approx(value))


func _on_back_button_pressed() -> void:
	await SoundManager.play_click_sound().finished
	GameEvents.menu_back_pressed.emit()
