extends Node

@onready var audio_stream_player: AudioStreamPlayer = $AudioStreamPlayer
@onready var _normal_volume_db := audio_stream_player.volume_db


func start_music() -> void:
	audio_stream_player.play()


func set_story_ducked(ducked: bool) -> void:
	audio_stream_player.volume_db = _normal_volume_db + (linear_to_db(0.25) if ducked else 0.0)
