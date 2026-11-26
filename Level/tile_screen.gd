extends Control

@onready var panic: Label = $Panic

var home = Vector2(43, 20)

func _on_button_pressed() -> void:
	get_tree().change_scene_to_file("res://Level/main.tscn")

func _process(_delta: float) -> void:
	panic.position = home + Vector2(randf_range(-1, 0.7), randf_range(-1, 0.7))
