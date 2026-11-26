extends TextureProgressBar

signal won
signal lost

var joker_bar = preload("res://Level/Gamebar Joker.png")
var normal_bar = preload("res://Level/Gamebar Progress.png")

@onready var gold_line: Sprite2D = $GoldLine
@onready var normal_drain := drain_speed

@export var drain_speed := 2.0
@export var lose_value := 8.0
@export var win_value := 94.0
@export var gold_value := 20.0
@export var points_to_fill : float = 1000.0

var crossed := false

func _process(delta: float) -> void:
	drain(delta)
	check_gold()
	check_end()

func drain(delta: float) -> void:
	value = value - drain_speed * delta

func check_gold() -> void:
	if value > gold_value:
		crossed = true
		gold_line.modulate.a = 0.3

func check_end() -> void:
	if crossed and value <= lose_value:
		lost.emit()
		set_process(false)
	if value >= win_value:
		won.emit()
		set_process(false)

func add_points(points: float) -> void:
	value += points / points_to_fill * 100

func set_shift_mode(on: bool) ->void:
	if on:
		texture_progress = joker_bar
		drain_speed = 6.0
	else:
		texture_progress = normal_bar
		drain_speed = normal_drain
		texture_progress = normal_bar
