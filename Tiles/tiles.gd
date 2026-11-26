extends Node2D

@export var snap_time := 0.2
@export var push_distance := 7.0

signal tile_dragged(tile, gap)
signal tile_grabbed(tile)
signal tile_released(tile)

# Tiles
var green = preload("res://Tiles/Green.png")
var red = preload("res://Tiles/Red.png")
var blue = preload("res://Tiles/Blue.png")
var light_blue = preload("res://Tiles/Light blue.png")
var joker = preload("res://Tiles/Joker.png")
var angel = preload("res://Tiles/Angel.png")

# List of tiles
var faces = [green, red, blue, light_blue, joker, angel]

var dragging := false
var start_position := Vector2()
var snapping := false
var grab_offset := Vector2()
var moving_horizontal := false
var axis_locked := false
var face_id := 0
var active_tween : Tween
var locked := false

const board_y := 60

# Picks a random tile
func _ready() -> void:
	set_face(randi_range(0, 4))

func _process(_delta: float) -> void:
	_lock_direction()
	_follow_mouse()
	_check_release()

# Picking up a tile and release it
func _on_area_2d_input_event(_viewport: Node, event: InputEvent, _shape_idx: int) -> void:
	
	# Grab the tile and remember its cell as home
	if event.is_action_pressed("left mouse") and not snapping and not locked:
		dragging = true
		axis_locked = false
		
		# Remember where on the tile I grabbed it
		grab_offset = position - get_global_mouse_position()
		
		# Figure out which cell the tile is in
		var row = round((position.x - 50) / 20)
		var column = round((position.y - board_y) / 20)
		start_position = Vector2(50 + 20 * row, board_y + 20 * column)
		tile_grabbed.emit(self)
		
	# Drop the tile and send it home if it was held
	elif event.is_action_released("left mouse"):
		if dragging:
			dragging = false
			tile_released.emit(self)
			_snap_back()

# Tile slides visibly back to its cell, and locks clicks until it arrives
func _snap_back() -> void:
	snapping = true
	var tween_snap := create_tween()
	tween_snap.tween_property(self, "position", start_position, snap_time)
	tween_snap.finished.connect(_on_snap_finished)

# Sets snapping back to false so tiles can be grabbed again
func _on_snap_finished() -> void:
	snapping = false

# Tile follow the mouse  but stays inside the board borders
func _follow_mouse() -> void:
	if dragging == true:
		var clamp_x = clamp(get_global_mouse_position().x + grab_offset.x, 48, 152)
		var clamp_y = clamp(get_global_mouse_position().y + grab_offset.y, 58, 162)
		if moving_horizontal:
			position = Vector2(clamp_x, start_position.y)
		else:
			position = Vector2(start_position.x, clamp_y)

# If the button is released anywhere, drop the tile and snap it home
func _check_release() -> void:
	if dragging == true:
		if not Input.is_action_pressed("left mouse"):
			dragging = false
			tile_released.emit(self)
			_snap_back()

# Decides if drag is sideways or up and down, locks the choice and tells Main
func _lock_direction() -> void:
	if dragging == true:
		var mouse_tile_gap = get_global_mouse_position() - start_position
		if not axis_locked:
			if mouse_tile_gap.length() > 5:
				if abs(mouse_tile_gap.x) > abs(mouse_tile_gap.y):
					moving_horizontal = true
				else:
					moving_horizontal = false
				axis_locked = true
		tile_dragged.emit(self, mouse_tile_gap)

func set_face(id) -> void:
	face_id = id
	$Faces.texture = faces[id]
