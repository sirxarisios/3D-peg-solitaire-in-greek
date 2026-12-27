extends Node3D

const BoardScene := preload("res://models/solo_board.glb")
const PegScene := preload("res://models/solo_peg.glb")
const PotatoBoardScene := preload("res://models/solo_board_potato.glb")
const PotatoPegScene := preload("res://models/solo_peg_potato.glb")
const BOARD_TOP := 0.62
const DIRECTIONS: Array[Vector2i] = [
	Vector2i(1, 0), Vector2i(-1, 0), Vector2i(0, 1), Vector2i(0, -1),
]

var pegs := {} 
var selected := Vector2i(999, 999)  
var markers: Array[Node3D] = []
var busy := false
var game_over := false

var status_label: Label
var pegs_node: Node3D
var markers_node: Node3D
var player_name := ""
var menu_panel: PanelContainer
var name_edit: LineEdit
var scores_label: Label
var restart_button: Button
var hint_label: Label
var menu_button: Button
var hint_button: Button
var board_node: Node3D
var potato_mode := false
var potato_toggle: CheckButton
var solver_from: Array[Vector2i] = []
var solver_dest: Array[Vector2i] = []
var solver_need := PackedInt64Array()
var solver_dest_bit := PackedInt64Array()
var solver_xor := PackedInt64Array()
var solver_dead := {}
var solver_solution: Array = []
var solver_index := {}
var hint_cache := {}
var solver_thread: Thread
var solver_running := false
var solver_generation := 0
var solver_deadline_msec := 0
var solver_timed_out := false
var solver_cancel_requested := false
var solver_nodes := 0
const SCORES_PATH := "user://solo_scores.json"
var best_scores := {} 
var camera: Camera3D
var cam_yaw := 0.0
var cam_pitch := 47.0
var cam_distance := 13.2
const CAM_TARGET := Vector3(0, 0.4, 0)
var _press_pos := Vector2.ZERO
var _left_held := false
var _orbiting := false
var _touches := {} 
var _pinch_distance := 0.0
var _touch_orbiting := false
 	





func _ready() -> void:
	_load_scores()
	pegs_node = Node3D.new()
	pegs_node.name = "Pegs"
	add_child(pegs_node)
	markers_node = Node3D.new()
	markers_node.name = "Markers"
	add_child(markers_node)
	_spawn_board()
	_build_ui()
	_apply_graphics_mode(false)
	camera = $Camera3D
	cam_distance = _default_cam_distance()
	_update_camera()
	reset_game()

func _build_ui() -> void:
	var layer := CanvasLayer.new()
	add_child(layer)
	status_label = Label.new()
	status_label.position = Vector2(24, 18)
	status_label.add_theme_font_size_override("font_size", 30)
	status_label.add_theme_color_override("font_color", Color(0.15, 0.1, 0.05))
	layer.add_child(status_label)
	#koumpi menu
	menu_button = Button.new()
	menu_button.text = "🏠"
	menu_button.tooltip_text = "Μενού / σκορ"
	menu_button.add_theme_font_size_override("font_size", 36)
	menu_button.set_anchors_preset(Control.PRESET_BOTTOM_LEFT)
	menu_button.offset_left = 20
	menu_button.offset_top = -104
	menu_button.offset_right = 104
	menu_button.offset_bottom = -20
	menu_button.pressed.connect(_show_menu)
	layer.add_child(menu_button)
	#koumnpi restart
	restart_button = Button.new()
	restart_button.text = "⟲"
	restart_button.tooltip_text = "Από την αρχή"
	restart_button.add_theme_font_size_override("font_size", 36)
	restart_button.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	restart_button.offset_left = -84
	restart_button.offset_top = -104
	restart_button.offset_right = -20
	restart_button.offset_bottom = -20
	restart_button.pressed.connect(reset_game)
	layer.add_child(restart_button)
	hint_button = Button.new()
	hint_button.text = "💡"
	hint_button.tooltip_text = "Hint: επόμενη σωστή κίνηση"
	hint_button.add_theme_font_size_override("font_size", 36)
	hint_button.set_anchors_preset(Control.PRESET_CENTER_BOTTOM)
	hint_button.offset_left = -42
	hint_button.offset_top = -104
	hint_button.offset_right = 42
	hint_button.offset_bottom = -20
	hint_button.pressed.connect(_on_hint_pressed)
	layer.add_child(hint_button)
	hint_label = Label.new()
	hint_label.text = "Σύρε για περιστροφή κάμερας  •  Ροδέλα για zoom  •  R για επαναφορά"
	hint_label.position = Vector2(24, 112)
	hint_label.add_theme_font_size_override("font_size", 18)
	hint_label.add_theme_color_override("font_color", Color(0.3, 0.25, 0.2))
	layer.add_child(hint_label)
	_build_menu(layer)
	status_label.visible = false
	restart_button.visible = false
	hint_label.visible = false
	menu_button.visible = false
	hint_button.visible = false	

func _build_menu(layer: CanvasLayer) -> void:
	menu_panel = PanelContainer.new()
	menu_panel.set_anchors_preset(Control.PRESET_CENTER)
	menu_panel.offset_left = -320
	menu_panel.offset_top = -350
	menu_panel.offset_right = 320
	menu_panel.offset_bottom = 350
	var style := StyleBoxFlat.new()
	style.bg_color = Color(0.97, 0.94, 0.87)
	style.border_color = Color(0.45, 0.25, 0.12)
	style.set_border_width_all(4)
	style.set_corner_radius_all(18)
	menu_panel.add_theme_stylebox_override("panel", style)
	layer.add_child(menu_panel)

	var margin := MarginContainer.new()
	margin.add_theme_constant_override("margin_left", 32)
	margin.add_theme_constant_override("margin_right", 32)
	margin.add_theme_constant_override("margin_top", 24)
	margin.add_theme_constant_override("margin_bottom", 24)
	menu_panel.add_child(margin)

	var box := VBoxContainer.new()
	box.add_theme_constant_override("separation", 14)
	margin.add_child(box)

	var title := Label.new()
	title.text = "SOLO"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 64)
	title.add_theme_color_override("font_color", Color(0.386, 0.02, 0.45, 1.0))
	box.add_child(title)

	var subtitle := Label.new()
	subtitle.text = "Άφησε όσο λιγότερα πιόνια μπορείς!"
	subtitle.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	subtitle.add_theme_font_size_override("font_size", 20)
	subtitle.add_theme_color_override("font_color", Color(0.2, 0.14, 0.08))
	box.add_child(subtitle)

	var name_label := Label.new()
	name_label.text = "Το όνομά σου:"
	name_label.add_theme_font_size_override("font_size", 22)
	name_label.add_theme_color_override("font_color", Color(0.2, 0.14, 0.08))
	box.add_child(name_label)

	name_edit = LineEdit.new()
	name_edit.placeholder_text = "Γράψε όνομα..."
	name_edit.max_length = 16
	name_edit.virtual_keyboard_enabled = true
	name_edit.custom_minimum_size.y = 64
	name_edit.focus_entered.connect(_on_name_focus)
	name_edit.add_theme_font_size_override("font_size", 26)
	name_edit.text_submitted.connect(func(_text: String) -> void: _start_game())
	box.add_child(name_edit)

	var play := Button.new()
	play.text = "Παίξε"
	play.custom_minimum_size.y = 64
	play.add_theme_font_size_override("font_size", 30)
	play.pressed.connect(_start_game)
	box.add_child(play)
	
	potato_toggle = CheckButton.new()
	potato_toggle.text = "Potato mode — χωρίς σκιές, 30 FPS"
	potato_toggle.custom_minimum_size.y = 56
	potato_toggle.add_theme_font_size_override("font_size", 22)
	potato_toggle.add_theme_color_override("font_color", Color(0.05, 0.25, 0.75))
	potato_toggle.add_theme_color_override("font_hover_color", Color(0.1, 0.4, 0.95))
	potato_toggle.add_theme_color_override("font_pressed_color", Color(0.05, 0.25, 0.75))
	potato_toggle.add_theme_color_override("font_focus_color", Color(0.05, 0.25, 0.75))
	potato_toggle.set_pressed_no_signal(potato_mode)
	potato_toggle.toggled.connect(_on_potato_toggled)
	box.add_child(potato_toggle)

	var scores_title := Label.new()
	scores_title.text = "Καλύτερα σκορ"
	scores_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	scores_title.add_theme_font_size_override("font_size", 24)
	scores_title.add_theme_color_override("font_color", Color(0.2, 0.14, 0.08))
	box.add_child(scores_title)

	scores_label = Label.new()
	scores_label.text = "Δεν υπάρχουν σκορ ακόμα."
	scores_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	scores_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	scores_label.add_theme_font_size_override("font_size", 20)
	scores_label.add_theme_color_override("font_color", Color(0.2, 0.14, 0.08))
	box.add_child(scores_label)
	name_edit.text = player_name
	_refresh_scores_label()
func _spawn_board() -> void:
	if is_instance_valid(board_node):
		board_node.queue_free()
	board_node = (PotatoBoardScene if potato_mode else BoardScene).instantiate()
	add_child(board_node)
	move_child(board_node, 0)


func _current_peg_scene() -> PackedScene:
	return PotatoPegScene if potato_mode else PegScene


func _apply_graphics_mode(respawn := true) -> void:
	Engine.max_fps = 30 if potato_mode else 120
	$DirectionalLight3D.shadow_enabled = not potato_mode
	if respawn:
		_spawn_board()
		reset_game()


func _on_potato_toggled(enabled: bool) -> void:
	if busy:
		potato_toggle.set_pressed_no_signal(potato_mode)
		return
	potato_mode = enabled
	_save_scores()
	_apply_graphics_mode()
	
func _on_name_focus() -> void:
	if DisplayServer.has_feature(DisplayServer.FEATURE_VIRTUAL_KEYBOARD):
		DisplayServer.virtual_keyboard_show(name_edit.text, Rect2(), DisplayServer.KEYBOARD_TYPE_DEFAULT, name_edit.max_length)

func _start_game() -> void:
	player_name = name_edit.text.strip_edges()
	if player_name == "":
		player_name = "Παίκτης"
	menu_panel.visible = false
	status_label.visible = true
	restart_button.visible = true
	hint_label.visible = true
	menu_button.visible = true
	hint_button.visible = true
	_save_scores()
	reset_game()
	#menu gia plirofories
func _show_menu() -> void:
	solver_generation += 1
	solver_cancel_requested = true
	menu_panel.visible = true
	status_label.visible = false
	restart_button.visible = false
	hint_label.visible = false
	menu_button.visible = false
	hint_button.visible = false
	_refresh_scores_label()
	
func rating_for(pegs_left: int) -> String:
	match mini(pegs_left, 9):
		1:
			return "σπάνια μεγαλοφυΐα (180–240 βαθμοί)"
		2:
			return "μεγαλοφυΐα (150–180 βαθμοί)"
		3:
			return "ιδιοφυΐα (120–150 βαθμοί)"
		4:
			return "έξυπνος (105–120 βαθμοί)"
		5:
			return "φυσιολογικός (95–105 βαθμοί)"
		6:
			return "βραδύστροφος (80–95 βαθμοί)"
		7:
			return "βλάκας (70–80 βαθμοί)"
		8:
			return "ηλίθιος (50–70 βαθμοί)"
		_:
			return "καθυστερημένος (0–50 βαθμοί)"


func _load_scores() -> void:
	if not FileAccess.file_exists(SCORES_PATH):
		return
	var file := FileAccess.open(SCORES_PATH, FileAccess.READ)
	var data = JSON.parse_string(file.get_as_text())
	if data is Dictionary:
		player_name = str(data.get("last_name", ""))
		var best = data.get("best", {})
		if best is Dictionary:
			for name in best:
				best_scores[name] = int(best[name])
			potato_mode = bool(data.get("potato_mode", false))


func _save_scores() -> void:
	var file := FileAccess.open(SCORES_PATH, FileAccess.WRITE)
	file.store_string(JSON.stringify({
		"last_name": player_name,
		"best": best_scores,
		"potato_mode": potato_mode,
	}))


func _record_score(pegs_left: int) -> bool:
	if player_name == "":
		return false
	var is_record := not best_scores.has(player_name) \
		or pegs_left < int(best_scores[player_name])
	if is_record:
		best_scores[player_name] = pegs_left
	_save_scores()
	_refresh_scores_label()
	return is_record


func _refresh_scores_label() -> void:
	if best_scores.is_empty():
		scores_label.text = "Δεν υπάρχουν σκορ ακόμα."
		return
	var names := best_scores.keys()
	names.sort_custom(func(a, b):
		if best_scores[a] == best_scores[b]:
			return a < b
		return best_scores[a] < best_scores[b])
	var lines: Array[String] = []
	for i in mini(names.size(), 10):
		var n := int(best_scores[names[i]])
		var word := "πιόνι" if n == 1 else "πιόνια"
		lines.append("%d. %s — %d %s — %s" % [i + 1, names[i], n, word, rating_for(n)])
	scores_label.text = "\n".join(lines)

func reset_game() -> void:
	if busy:
		return
	solver_generation += 1
	solver_cancel_requested = true
	game_over = false
	status_label.add_theme_color_override("font_color", Color(0.15, 0.1, 0.05))
	for child in pegs_node.get_children():
		child.queue_free()
	pegs.clear()
	_clear_selection()
	for z in range(-3, 4):
		for x in range(-3, 4):
			var cell := Vector2i(x, z)
			if not is_hole(cell):
				continue
			if cell == Vector2i.ZERO:
				pegs[cell] = null
				continue
			var peg := _current_peg_scene().instantiate()
			peg.position = cell_to_world(cell)
			pegs_node.add_child(peg)
			pegs[cell] = peg
	_update_status("Διάλεξε πιόνι")


func is_hole(cell: Vector2i) -> bool:
	return absi(cell.x) <= 3 and absi(cell.y) <= 3 \
		and not (absi(cell.x) > 1 and absi(cell.y) > 1)


func cell_to_world(cell: Vector2i) -> Vector3:
	return Vector3(cell.x, BOARD_TOP, cell.y)


func peg_count() -> int:
	var n := 0
	for cell in pegs:
		if pegs[cell] != null:
			n += 1
	return n


## Οι έγκυρες κινήσεις ενός πιονιού: προορισμοί αλμάτων.
func valid_moves(from: Vector2i) -> Array[Vector2i]:
	var moves: Array[Vector2i] = []
	if pegs.get(from) == null:
		return moves
	for dir in DIRECTIONS:
		var over := from + dir
		var dest := from + dir * 2
		if is_hole(dest) and pegs.get(over) != null and pegs.get(dest) == null:
			moves.append(dest)
	return moves


func any_valid_move() -> bool:
	for cell in pegs:
		if not valid_moves(cell).is_empty():
			return true
	return false

func _default_cam_distance() -> float:
	var vp := get_viewport().get_visible_rect().size
	return 18.5 if vp.x < vp.y else 13.2

func _update_camera() -> void:
	var yaw := deg_to_rad(cam_yaw)
	var pitch := deg_to_rad(cam_pitch)
	var offset := Vector3(
		sin(yaw) * cos(pitch),
		sin(pitch),
		cos(yaw) * cos(pitch)) * cam_distance
	camera.position = CAM_TARGET + offset
	camera.look_at(CAM_TARGET, Vector3.UP)


func _orbit(relative: Vector2) -> void:
	cam_yaw -= relative.x * 0.4
	cam_pitch = clampf(cam_pitch + relative.y * 0.3, 15.0, 80.0)
	_update_camera()


func _zoom(factor: float) -> void:
	cam_distance = clampf(cam_distance * factor, 7.0, 22.0)
	_update_camera()


func _reset_camera() -> void:
	cam_yaw = 0.0
	cam_pitch = 47.0
	cam_distance = 13.2
	_update_camera()

## Χειρισμός αφής: ένα δάχτυλο = πάτημα/περιστροφή, δύο = pinch zoom.
func _handle_touch(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
			if _touches.size() == 1:
				_press_pos = event.position
				_touch_orbiting = false
			elif _touches.size() == 2:
				# Δεύτερο δάχτυλο: ξεκινάει pinch, ακυρώνεται το πάτημα.
				_touch_orbiting = true
				var points := _touches.values()
				_pinch_distance = points[0].distance_to(points[1])
		else:
			var was_tap := _touches.size() == 1 and not _touch_orbiting
			_touches.erase(event.index)
			if _touches.is_empty():
				_pinch_distance = 0.0
				if was_tap and not busy:
					var cell := _cell_at_screen(event.position)
					if cell.x != 999:
						_on_cell_clicked(cell)
	elif event is InputEventScreenDrag:
		_touches[event.index] = event.position
		if _touches.size() == 2:
			var points := _touches.values()
			var new_distance: float = points[0].distance_to(points[1])
			if _pinch_distance > 0.0 and new_distance > 0.0:
				_zoom(_pinch_distance / new_distance)
			_pinch_distance = new_distance
		elif _touches.size() == 1:
			if _touch_orbiting:
				_orbit(event.relative)
			elif event.position.distance_to(_press_pos) > 10.0:
				_touch_orbiting = true
				_orbit(event.relative)

func _unhandled_input(event: InputEvent) -> void:
	if menu_panel.visible:
		return
	if event is InputEventScreenTouch or event is InputEventScreenDrag:
		_handle_touch(event)
		return
	if event is InputEventKey and event.pressed and not event.echo:
		match event.keycode:
			KEY_R:
				_reset_camera()
			KEY_Q:
				cam_yaw += 15.0
				_update_camera()
			KEY_E:
				cam_yaw -= 15.0
				_update_camera()
		return
	if event is InputEventMouseButton:
		match event.button_index:
			MOUSE_BUTTON_WHEEL_UP:
				if event.pressed:
					_zoom(0.9)
			MOUSE_BUTTON_WHEEL_DOWN:
				if event.pressed:
					_zoom(1.1)
			MOUSE_BUTTON_RIGHT, MOUSE_BUTTON_MIDDLE:
				_orbiting = event.pressed
			MOUSE_BUTTON_LEFT:
				if event.pressed:
					_left_held = true
					_orbiting = false
					_press_pos = event.position
				else:
					# Κλικ χωρίς σύρσιμο = επιλογή πιονιού.
					if _left_held and not _orbiting and not busy:
						var cell := _cell_at_screen(event.position)
						if cell.x != 999:
							_on_cell_clicked(cell)
					_left_held = false
					_orbiting = false
	elif event is InputEventMouseMotion:
		if _orbiting:
			_orbit(event.relative)
		elif _left_held and event.position.distance_to(_press_pos) > 10.0:
			# Σύρσιμο με αριστερό κουμπί = περιστροφή, όχι κλικ.
			_orbiting = true
			_orbit(event.relative)

func _cell_at_screen(screen_pos: Vector2) -> Vector2i:
	var cam := get_viewport().get_camera_3d()
	if cam == null:
		return Vector2i(999, 999)
	var origin := cam.project_ray_origin(screen_pos)
	var direction := cam.project_ray_normal(screen_pos)

	if selected.x != 999:
		for dest in valid_moves(selected):
			var a := Vector3(dest.x, BOARD_TOP, dest.y)
			var b := Vector3(dest.x, BOARD_TOP + 0.06, dest.y)
			if _ray_segment_closest(origin, direction, a, b).y < 0.42:
				return dest
	var best_cell := Vector2i(999, 999)
	var best_t := INF
	for cell in pegs:
		var top := BOARD_TOP + (0.95 if pegs[cell] != null else 0.06)
		var a := Vector3(cell.x, BOARD_TOP, cell.y)
		var b := Vector3(cell.x, top, cell.y)
		var hit := _ray_segment_closest(origin, direction, a, b)
		if hit.y < 0.36 and hit.x < best_t:
			best_t = hit.x
			best_cell = cell
	return best_cell


func _ray_segment_closest(origin: Vector3, direction: Vector3, a: Vector3, b: Vector3) -> Vector2:
	var u := b - a
	var w0 := origin - a
	var a_dot := direction.dot(direction)
	var b_dot := direction.dot(u)
	var c_dot := u.dot(u)
	var d_dot := direction.dot(w0)
	var e_dot := u.dot(w0)
	var denom := a_dot * c_dot - b_dot * b_dot
	var t := 0.0
	var s := 0.0
	if denom > 0.000001:
		t = (b_dot * e_dot - c_dot * d_dot) / denom
		s = (a_dot * e_dot - b_dot * d_dot) / denom
	s = clampf(s, 0.0, 1.0)
	t = maxf((a + u * s - origin).dot(direction), 0.0)
	var closest_ray := origin + direction * t
	var closest_seg := a + u * s
	return Vector2(t, closest_ray.distance_to(closest_seg))


func _on_cell_clicked(cell: Vector2i) -> void:
	if game_over:
		return
	if selected.x != 999 and cell in valid_moves(selected):
		make_move(selected, cell)
		return
	# Κλικ σε πιόνι -> επιλογή
	if pegs.get(cell) != null:
		if valid_moves(cell).is_empty():
			_clear_selection()
			_update_status("Αυτό το πιόνι δεν έχει κίνηση")
		else:
			_select(cell)
		return
	_clear_selection()
	_update_status("Διάλεξε πιόνι")


func _select(cell: Vector2i) -> void:
	_clear_selection()
	selected = cell
	var peg: Node3D = pegs[cell]
	peg.position.y = BOARD_TOP + 0.18
	peg.scale = Vector3.ONE * 1.15
	for dest in valid_moves(cell):
		markers.append(_make_marker(dest))
	_update_status("Διάλεξε πού θα πηδήξει")


func _clear_selection() -> void:
	if selected.x != 999 and pegs.get(selected) != null:
		var peg: Node3D = pegs[selected]
		peg.position.y = BOARD_TOP
		peg.scale = Vector3.ONE
	selected = Vector2i(999, 999)
	for marker in markers:
		marker.queue_free()
	markers.clear()


func _make_marker(cell: Vector2i) -> Node3D:
	var mesh := CylinderMesh.new()
	mesh.top_radius = 0.34
	mesh.bottom_radius = 0.34
	mesh.height = 0.06
	var material := StandardMaterial3D.new()
	material.albedo_color = Color(0.2, 0.85, 0.3, 0.75)
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	mesh.material = material
	var marker := MeshInstance3D.new()
	marker.mesh = mesh
	marker.position = cell_to_world(cell) + Vector3(0, 0.05, 0)
	markers_node.add_child(marker)
	return marker


## Εκτελεί το άλμα from -> dest, τρώγοντας το ενδιάμεσο πιόνι.
func make_move(from: Vector2i, dest: Vector2i, animate := true) -> bool:
	if dest not in valid_moves(from):
		return false
	var over := (from + dest) / 2
	var peg: Node3D = pegs[from]
	var eaten: Node3D = pegs[over]
	_clear_selection()
	pegs[from] = null
	pegs[over] = null
	pegs[dest] = peg
	if animate:
		busy = true
		var target := cell_to_world(dest)
		var tween := create_tween()
		tween.set_parallel(true)
		tween.tween_property(peg, "position:x", target.x, 0.35)
		tween.tween_property(peg, "position:z", target.z, 0.35)
		tween.tween_property(peg, "position:y", BOARD_TOP + 0.85, 0.18)
		tween.chain().tween_property(peg, "position:y", BOARD_TOP, 0.17)
		tween.set_parallel(true)
		tween.tween_property(eaten, "scale", Vector3.ZERO, 0.3)
		tween.chain().tween_callback(eaten.queue_free)
		tween.tween_callback(_after_move)
	else:
		peg.position = cell_to_world(dest)
		peg.scale = Vector3.ONE
		eaten.queue_free()
		_after_move()
	return true


func _after_move() -> void:
	busy = false
	var n := peg_count()
	if n == 1 or not any_valid_move():
		game_over = true
		_clear_selection()
		status_label.add_theme_color_override("font_color", Color(0.85, 0.05, 0.05))
		var is_record := _record_score(n)
		var message := "Τέλος παιχνιδιού! Είσαι %s" % rating_for(n)
		if is_record:
			message += " — νέο ρεκόρ!"
		_update_status(message)
	else:
		_update_status("Διάλεξε πιόνι")

func _update_status(message: String) -> void:
	if player_name == "":
		status_label.text = "Πιόνια: %d\n%s" % [peg_count(), message]
	else:
		status_label.text = "%s — Πιόνια: %d\n%s" % [player_name, peg_count(), message]
func _build_solver() -> void:
	if not solver_need.is_empty():
		return
	var cells: Array[Vector2i] = []
	for z in range(-3, 4):
		for x in range(-3, 4):
			if absi(x) > 1 and absi(z) > 1:
				continue
			solver_index[Vector2i(x, z)] = cells.size()
			cells.append(Vector2i(x, z))
	var raw: Array = []
	for cell in cells:
		for dir in DIRECTIONS:
			var over: Vector2i = cell + dir
			var dest: Vector2i = cell + dir * 2
			if solver_index.has(over) and solver_index.has(dest):
				var a: int = solver_index[cell]
				var b: int = solver_index[over]
				var c: int = solver_index[dest]
				raw.append([cell, dest, (1 << a) | (1 << b), 1 << c, (1 << a) | (1 << b) | (1 << c), raw.size()])
	raw.sort_custom(func(m1, m2):
		var d1: int = absi(m1[1].x) + absi(m1[1].y)
		var d2: int = absi(m2[1].x) + absi(m2[1].y)
		if d1 != d2:
			return d1 < d2
		var s1: int = absi(m1[0].x) + absi(m1[0].y)
		var s2: int = absi(m2[0].x) + absi(m2[0].y)
		if s1 != s2:
			return s1 > s2
		return m1[5] < m2[5])
	for move in raw:
		solver_from.append(move[0])
		solver_dest.append(move[1])
		solver_need.append(move[2])
		solver_dest_bit.append(move[3])
		solver_xor.append(move[4])

func _current_mask() -> int:
	_build_solver()
	var mask := 0
	for cell in pegs:
		if pegs[cell] != null:
			mask |= 1 << int(solver_index[cell])
	return mask

func _on_hint_pressed() -> void:
	if busy or game_over or solver_running or menu_panel.visible:
		return
	var mask := _current_mask()
	if hint_cache.has(mask):
		_show_hint(hint_cache[mask])
		return
	solver_running = true
	solver_timed_out = false
	solver_cancel_requested = false
	solver_nodes = 0
	solver_deadline_msec = Time.get_ticks_msec() + 15000
	hint_button.disabled = true
	_clear_selection()
	_update_status("Ψάχνω λύση...")
	solver_thread = Thread.new()
	solver_thread.start(_solve_worker.bind(mask, peg_count(), solver_generation))

func _solve_worker(mask: int, peg_count_now: int, generation: int) -> void:
	solver_solution.clear()
	var result: Array = []
	
	if ClassDB.class_exists("SoloSolver"):
		var solver = ClassDB.instantiate("SoloSolver")
		var threads := clampi(OS.get_processor_count(), 1, 8)
		var packed: PackedInt64Array = solver.solve(mask, peg_count_now, threads, 15000)
		if packed[0] == 1:
			for i in range(1, packed.size(), 4):
				result.append([Vector2i(packed[i], packed[i + 1]), Vector2i(packed[i + 2], packed[i + 3])])
			var current := mask
			for move in result:
				hint_cache[current] = move
				for j in solver_from.size():
					if solver_from[j] == move[0] and solver_dest[j] == move[1]:
						current ^= solver_xor[j]
						break
		elif packed[0] == -1:
			solver_timed_out = true
		call_deferred("_on_hint_solved", result, generation, mask, solver_timed_out)
		return
	
	if _solver_dfs(mask, peg_count_now):
		solver_solution.reverse()
		result = solver_solution.duplicate()
		var current := mask
		for move in result:
			hint_cache[current] = move
			for i in solver_from.size():
				if solver_from[i] == move[0] and solver_dest[i] == move[1]:
					current ^= solver_xor[i]
					break
	call_deferred("_on_hint_solved", result, generation, mask, solver_timed_out)

func _on_hint_solved(result: Array, generation: int, mask: int, timed_out: bool) -> void:
	if solver_thread != null:
		solver_thread.wait_to_finish()
	solver_running = false
	hint_button.disabled = false
	if generation != solver_generation or _current_mask() != mask:
		return
		
	if result.is_empty():
		_clear_selection()
		if timed_out:
			_update_status("Δεν βρήκα λύση σε 15 δευτερόλεπτα. Η θέση είναι πολύ δύσκολη ή άλυτη")
		else:
			_update_status("Δεν υπάρχει λύση από εδώ")
		return
		
	_show_hint(result[0])

func _show_hint(move: Array) -> void:
	var from: Vector2i = move[0]
	var dest: Vector2i = move[1]
	_select(from)
	var destinations := valid_moves(from)
	var marker_index := destinations.find(dest)
	if marker_index >= 0 and marker_index < markers.size():
		var marker := markers[marker_index] as MeshInstance3D
		var mesh := marker.mesh as CylinderMesh
		var material := mesh.material as StandardMaterial3D
		material.albedo_color = Color(1.0, 0.45, 0.05, 0.95)
		marker.scale = Vector3.ONE * 1.25
	_update_status("Hint: πήδα το σηκωμένο πιόνι στο πορτοκαλί σημάδι")

func _solver_dfs(mask: int, peg_count_now: int) -> bool:
	if peg_count_now == 1:
		return true
	if solver_cancel_requested or solver_timed_out:
		return false
	if solver_dead.has(mask):
		return false
	solver_nodes += 1
	if solver_nodes % 4096 == 0 and Time.get_ticks_msec() >= solver_deadline_msec:
		solver_timed_out = true
		return false
	for i in solver_need.size():
		if mask & solver_need[i] == solver_need[i] and mask & solver_dest_bit[i] == 0:
			if _solver_dfs(mask ^ solver_xor[i], peg_count_now - 1):
				solver_solution.append([solver_from[i], solver_dest[i]])
				return true
	if not solver_cancel_requested and not solver_timed_out:
		solver_dead[mask] = true
	return false
