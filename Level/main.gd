extends Node2D

var tiles = preload("res://Tiles/tiles.tscn")
const popup = preload("res://Juice/points_popup.tscn")
const glow = preload("res://Juice/cell_glow.tscn")
const burst_scene = preload("res://Particles/face_burst.tscn")

@onready var gamebar: TextureProgressBar = $Gamebar
@onready var tile_match_sound: AudioStreamPlayer = $Tile_match_sound
@onready var joker_sound: AudioStreamPlayer = $Joker_sound
@onready var angel_sound: AudioStreamPlayer = $Angel_sound
@onready var result_label: Label = $Result_label
@onready var result_band: ColorRect = $Result_band
@onready var restart_button: Button = $Restart_button
@onready var win_sound: AudioStreamPlayer = $Win_sound
@onready var music: AudioStreamPlayer = $Music
@onready var lose_sound: AudioStreamPlayer = $Lose_sound

@export var fall_time := 0.6
@export var row_delay := 0.12

var grid := []
var already_pushed := false
var saved_grid := []
var steps := 0
var grab_position := Vector2.ZERO
var busy := false
var glows = []
var joker_count := 0
var shift_mode := false
var angels_placed := 0
var game_over := false

const spawn_y := 35
const board_y := 60
const points := [
	[20, 140, 240, 350],
	[15, 135, 225, 345],
	[25, 150, 255, 430],
	[10, 115, 5, 500],
	]
const joker_penalty := [-10, -50, -100, -200]
const joker_to_shift := 9

func _ready() -> void:
	make_empty_grid()
	make_glows()
	refill_tiles()
	await get_tree().create_timer(fall_time + 1).timeout
	unlock_tiles()
	gamebar.won.connect(on_game_won)
	gamebar.lost.connect(on_game_lost)

# Builds an empty 6x6 list that tracks which tile is in each cell
func make_empty_grid() -> void:
	for column in range(6):
		grid.append([])
		for row in range(6):
			grid[-1].append(null)

# While you drag a tile along its row or column, the tiles it passes -
# shift over one cell to fill the gap, and the grid updates to match
func on_tile_dragged(tile, gap) -> void:
	var direction = get_direction(tile, gap)
	var row = round((grab_position.x - 50) / 20)
	var column = round((grab_position.y - board_y) / 20)
	var depth = 0
	if tile.moving_horizontal:
		depth = int(round(abs(tile.position.x - grab_position.x) / 20))
	else:
		depth = int(round(abs(tile.position.y - grab_position.y) / 20))
	var limit = 5
	if direction.x == -1:
		limit = row
	if direction.x == 1:
		limit = 5 - row
	if direction.y == -1:
		limit = column
	if direction.y == 1:
		limit = 5 - column
	depth = min(depth, limit)
	var lane = []
	for i in range(limit +1):
		lane.append(saved_grid[column + direction.y * i][row + direction.x * i])
	for i in range(limit +1):
		var who = lane[i]
		if i == depth:
			who = lane[0]
		elif i < depth:
			who = lane[i +1]
		grid[column + direction.y * i][row + direction.x * i] = who
		if who != tile:
			if who.active_tween:
				who.active_tween.kill()
			var tween = who.create_tween()
			tween.tween_property(who, "position", Vector2(50 + 20 * (row + direction.x * i), board_y + 20 * (column + direction.y * i)), tile.snap_time)
			who.active_tween = tween

# Calculates which way the drag is going and returns a direction
func get_direction(tile, gap) -> Vector2:
	if tile.moving_horizontal:
		if gap.x > 0:
			return Vector2(1, 0)
		else:
			return Vector2(-1, 0)
	else:
		if gap.y > 0:
			return Vector2(0, 1)
		else:
			return Vector2(0, -1)

# Checks if the cell is inside the board
func is_inside_board(target_row, target_column) -> bool:
	return target_row >= 0 and target_row <= 5 and target_column >= 0 and target_column <= 5

# Slides the neighbor into the dragged tile's home cell
func slide_neighbor(neighbor, tile) -> void:
	var tween = neighbor.create_tween()
	tween.tween_property(neighbor, "position", tile.start_position, tile.snap_time)

# After a swap, fixes the grid and the tile's home
func update_grid(tile, neighbor, row, column, target_row, target_column, original_position) -> void:
	grid[column][row] = neighbor
	grid[target_column][target_row] = tile
	tile.start_position = original_position

# When a tile is grabbed, ignore it if the board is busy, otherwise -
# remember its start position and save a copy of the grid for undo
func on_tile_grabbed(tile) -> void:
	if busy:
		return
	already_pushed = false
	steps = 0
	grab_position = tile.position
	saved_grid = []
	for row_list in grid:
		saved_grid.append(row_list.duplicate())
	var grab_row = round((tile.position.x - 50) / 20)
	var grab_column = round((tile.position.y - board_y) / 20)
	for column in range(6):
		for row in range(6):
			if row == grab_row or column == grab_column:
				var tween = create_tween()
				tween.tween_property(glows[column * 6 + row], "modulate:a", 0.39, 0.12)

# On release, if the move made a match, score and clear it and handle -
# cascades, otherwise undo the move
func on_tile_released(_tile) -> void:
	for cell in glows:
		var tween = create_tween()
		tween.tween_property(cell, "modulate:a", 0.0, 0.12)
	var found = find_matched_tiles()
	var moved = find_moved_tiles()
	var player_matched = false
	for tile in found:
		if tile in moved:
			player_matched = true
	if player_matched:
		var cascade = find_matched_tiles()
		busy = true
		for column in grid:
			for tile in column:
				if tile != null:
					tile.locked = true
		while cascade.size() > 0:
			var cascade_groups = merge_groups(find_match_groups())
			for group in cascade_groups:
				var middle = Vector2.ZERO
				for tile in group:
					middle += tile.position
				middle /= group.size()
				var pop = popup.instantiate()
				add_child(pop)
				pop.position = middle
				pop.position -= pop.size / 2
				if group[0].face_id == 5:
					pop.show_text("SAVED")
				else:
					pop.show_points(get_points(group[0].face_id, group.size()))
				gamebar.add_points(get_points(group[0].face_id, group.size()))
				var burst = burst_scene.instantiate()
				add_child(burst)
				burst.position = middle
				burst.burst(group[0].face_id)
				if group[0].face_id == 4:
					joker_sound.play()
					if gamebar.crossed:
						joker_count += group.size()
					if joker_count >= joker_to_shift and not shift_mode:
						start_shift()
						joker_count = 0
				elif group[0].face_id == 5:
					angel_sound.play()
					shift_mode = false
					gamebar.set_shift_mode(false)
					reset_board()
				else:
					tile_match_sound.play()
			clear_matches(cascade)
			drop_tiles()
			refill_tiles()
			await get_tree().create_timer(fall_time + 0.3).timeout
			cascade = find_matched_tiles()
		busy = false
		unlock_tiles()
	else:
		grid = []
		for row_list in saved_grid:
			grid.append(row_list.duplicate())
		reset_tiles()

# Builds the 6x6 board, hooks every tiles drag signal
func spawn_tiles() -> void:
	for column in range(6):
		grid.append([])
		for row in range(6):
			var faces = tiles.instantiate()
			add_child(faces)
			faces.tile_dragged.connect(on_tile_dragged)
			faces.tile_grabbed.connect(on_tile_grabbed)
			faces.tile_released.connect(on_tile_released)
			grid[-1].append(faces)
			while true:
				if row >= 2 and grid[-1][row-1].face_id == faces.face_id and grid[-1][row-2].face_id == faces.face_id:
					faces.set_face(randi_range(0, 4))
					continue
				if column >= 2 and grid[column-1][row].face_id == faces.face_id and grid[column-2][row].face_id == faces.face_id:
					faces.set_face(randi_range(0, 4))
					continue
				break
			faces.position = Vector2(50 + 20 * row, board_y + 20 * column)

# Checks whether a match pf three starts at this cell, going right or down
func is_match_at(row, column) -> bool:
	if is_inside_board(row+2, column):
		if (grid[column][row].face_id == grid[column][row+1].face_id and 
		grid[column][row].face_id == grid[column][row+2].face_id):
			return true
	if is_inside_board(row, column+2):
		if (grid[column][row].face_id == grid[column+1][row].face_id and 
		grid[column][row].face_id == grid[column+2][row].face_id):
			return true
	return false


func find_matched_tiles() -> Array:
	var matched = []
	for row in range(6):
		for column in range(6):
			if is_match_right(row, column):
				if not grid [column] [row] in matched:
					matched.append(grid [column] [row])
				if not grid [column] [row+1] in matched:
					matched.append(grid [column] [row+1])
				if not grid [column] [row+2] in matched:
					matched.append(grid [column] [row+2])
			if is_match_down(row, column):
				if not grid [column] [row] in matched:
					matched.append(grid [column] [row])
				if not grid [column+1] [row] in matched:
					matched.append(grid [column+1] [row])
				if not grid [column+2] [row] in matched:
					matched.append(grid [column+2] [row])
	return matched

# Finds every run of three matching tiles, going right or down, and -
# returns them as a separate groups. Overlapping groups get merged later
func find_match_groups() -> Array:
	var groups := []
	for row in range(6):
		for column in range(6):
			if is_match_right(row, column):
				var group := []
				group.append(grid[column][row])
				group.append(grid[column][row+1])
				group.append(grid[column][row+2])
				groups.append(group)
			if is_match_down(row, column):
				var group := []
				group.append(grid[column][row])
				group.append(grid[column+1][row])
				group.append(grid[column+2][row])
				groups.append(group)
	return groups

# Checks if three tiles in a row start at this cell, going right
func is_match_right(row, column) -> bool:
	if is_inside_board(row+2, column):
		if shift_mode and grid[column][row].face_id == 4:
			return false
		if (grid[column][row].face_id == grid[column][row+1].face_id and 
		grid[column][row].face_id == grid[column][row+2].face_id):
			return true
	return false

# Checks if three tiles in a column start at this cell, going down
func is_match_down(row, column) -> bool:
	if is_inside_board(row, column+2):
		if shift_mode and grid[column][row].face_id == 4:
			return false
		if (grid[column][row].face_id == grid[column+1][row].face_id and 
		grid[column][row].face_id == grid[column+2][row].face_id):
			return true
	return false

# Deletes the given tiles and empties their cells in the grid
func clear_matches(found: Array) -> void:
	for tile in found:
		var cell = find_cell(tile)
		grid [cell.y][cell.x] = null
		tile.queue_free()

# After a clear, slides the remaining tiles down to fill the empty cells
func drop_tiles() -> void:
	for row in range(6):
		for column in range(5, -1, -1):
			if grid[column][row] == null:
				for above in range(column-1, -1, -1):
					if not grid[above][row] == null:
						grid[column][row] = grid[above][row]
						grid[above][row] = null
						var tile = grid[column][row]
						var tween = tile.create_tween()
						tween.tween_property(tile, "position", Vector2
						(50 + 20 * row, board_y + 20 * column), tile.snap_time)
						break

# Fills every empty cell with a new tile that falls in from above, -
# avoiding instant matches
func refill_tiles() -> void:
	for column in range(6):
		for row in range(6):
			if grid[column][row] == null:
				var new_tile = tiles.instantiate()
				new_tile.locked = true
				add_child(new_tile)
				if shift_mode:
					var is_angel := angels_placed < 7 and randf() < 0.2
					if is_angel:
						if row >= 2:
							if grid[column][row - 1] != null and grid[column][row - 2] != null:
								if grid[column][row - 1].face_id == 5 and grid[column][row - 2].face_id == 5:
									is_angel = false
						if column >= 2:
							if grid[column - 1][row] != null and grid[column - 2][row] != null:
								if grid[column - 1][row].face_id == 5 and grid[column - 2][row].face_id == 5:
									is_angel = false
					new_tile.set_face(5 if is_angel else 4)
					if is_angel:
						angels_placed += 1
				new_tile.position = Vector2(50 + 20 * row, spawn_y)
				var tween = create_tween()
				tween.tween_interval(column * row_delay)
				tween.tween_property(new_tile, "position", Vector2(50 + 20 * row, board_y + 20 * column), fall_time)
				new_tile.tile_dragged.connect(on_tile_dragged)
				new_tile.tile_grabbed.connect(on_tile_grabbed)
				new_tile.tile_released.connect(on_tile_released)
				if not shift_mode:
					while true:
						if row >= 2 and grid[column][row-1].face_id == new_tile.face_id and grid[column][row-2].face_id == new_tile.face_id:
							new_tile.set_face(randi_range(0, 4))
							continue
						if column >= 2 and grid[column-1][row].face_id == new_tile.face_id and grid[column-2][row].face_id == new_tile.face_id:
							new_tile.set_face(randi_range(0, 4))
							continue
						break
				grid[column][row] = new_tile
	if shift_mode and angels_placed < 3:
		while angels_placed < 3:
			var column = randi_range(0, 5)
			var row = randi_range(0, 5)
			var tile = grid[column][row]
			if tile.face_id == 4:
				tile.set_face(5)
				angels_placed += 1

# Unlocks all tiles after a fall, so they can be grabbed again. Tiles -
# spawn locked to prevent crashes
func unlock_tiles() -> void:
	if game_over:
		return
	for column in grid:
		for tile in column:
			if tile != null:
				tile.locked = false

func lock_tiles() -> void:
	for column in grid:
		for tile in column:
			if tile != null:
				tile.locked = true

# Finds which cell a given a tile is in and returns its row and column
func find_cell(tile) -> Vector2:
	for column in range(6):
		for row in range(6):
			if grid[column][row] == tile:
				return Vector2(row, column)
	return Vector2(-1, -1)

# After a move with no match, sends every tile back to its home cell
func reset_tiles() -> void:
	for column in range(6):
		for row in range(6):
			var tile = grid[column][row]
			var home = Vector2(50 + 20 * row, board_y + 20 * column)
			var tween = tile.create_tween()
			tween.tween_property(tile, "position", home, tile.snap_time)
			tile.start_position = home

# returns the tiles that changed cells since the grab, to tell if -
# the player's move caused a match
func find_moved_tiles() -> Array:
	var moved = []
	for column in range(6):
		for row in range(6):
			if not grid[column][row] == saved_grid[column][row]:
				moved.append(grid[column][row])
	return moved

func on_game_won() -> void:
	game_over = true
	music.stop()
	win_sound.play()
	result_label.text = "CROWNED"
	result_label.add_theme_color_override("font_color", Color.html("38b764"))
	result_label.visible = true
	result_band.visible = true
	restart_button.visible = true
	lock_tiles()

func on_game_lost() -> void:
	game_over = true
	music.stop()
	lose_sound.play()
	result_label.text = "DETHRONED"
	result_label.add_theme_color_override("font_color", Color.html("b13e53"))
	result_label.visible = true
	result_band.visible = true
	restart_button.visible = true
	lock_tiles()

# Looks up the points for a match by face and size, jokers return -
# a penalty instead
func get_points(face: int, size: int) -> int:
	if face == 5:
		return 0
	if face == 4:
		return joker_penalty[clamp(size, 3, 6) - 3]
	var size_index : int = clamp(size, 3, 6) - 3
	return points[face][size_index]

# Merges overlapping groups of three into single groups, so a match -
# of five scores as five
func merge_groups(groups: Array) -> Array:
	var merged := []
	for group in groups:
		var home := -1
		for i in range(merged.size()):
			for tile in group:
				if tile in merged[i]:
					home = i
					break
		if home == -1:
			merged.append(group.duplicate())
		else:
			for tile in group:
				if tile not in merged[home]:
					merged[home].append(tile)
	return merged

func make_glows() -> void:
	for column in range(6):
		for row in range(6):
			var cell = glow.instantiate()
			add_child(cell)
			cell.position = Vector2(50 + 20 * row, board_y + 20 * column)
			cell.modulate.a = 0.0
			glows.append(cell)

func clear_board() -> void:
	for column in range(6):
		for row in range(6):
			var tile = grid[column][row]
			if tile == null:
				continue
			var tween = create_tween()
			tween.tween_property(tile, "modulate:a", 0.0, 0.5)
			tween.finished.connect(tile.queue_free)
			grid[column][row] = null

func start_shift() -> void:
	shift_mode = true
	angels_placed = 0
	gamebar.set_shift_mode(true)
	clear_board()
	await get_tree().create_timer(0.6).timeout
	refill_tiles()

func reset_board() -> void:
	clear_board()
	await get_tree().create_timer(0.6).timeout
	refill_tiles()

func _on_restart_button_pressed() -> void:
	get_tree().reload_current_scene()
