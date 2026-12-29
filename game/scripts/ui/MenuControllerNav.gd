class_name MenuControllerNav
extends Node
## Централизованный контроллер фокуса и повтора левого стика для навигации с геймпада в меню.

const STICK_DEADZONE: float = 0.52
const STICK_INITIAL_DELAY: float = 0.38
const STICK_REPEAT_INTERVAL: float = 0.15

const NON_MENU_SCENES: Array[String] = [
	"RaceScene",
	"VNScene",
]

var _scope_stack: Array[Dictionary] = []
var _stick_dir: String = ""
var _stick_hold_timer: float = 0.0
var _stick_repeat_timer: float = 0.0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS


func register_scope(scope: Node, preferred: Control = null) -> void:
	if scope == null or not is_instance_valid(scope):
		return
	_prune_dead_scopes()
	var prev_focus: Control = _get_focus_owner()
	# Не дублируем один и тот же scope подряд
	for i: int in range(_scope_stack.size() - 1, -1, -1):
		if _scope_stack[i].get("node") == scope:
			_scope_stack.remove_at(i)
	_scope_stack.append({
		"node": scope,
		"preferred": preferred,
		"prev_focus": prev_focus,
	})
	call_deferred("_focus_top_scope")


func unregister_scope(scope: Node) -> void:
	var restored_focus: Control = null
	for i: int in range(_scope_stack.size() - 1, -1, -1):
		var entry: Dictionary = _scope_stack[i]
		var node: Variant = entry.get("node")
		if node == scope:
			var pf: Variant = entry.get("prev_focus")
			if pf is Control and is_instance_valid(pf):
				restored_focus = pf as Control
			_scope_stack.remove_at(i)
	_prune_dead_scopes()
	if not _scope_stack.is_empty():
		call_deferred("_focus_top_scope")
	elif is_menu_navigation_active():
		if restored_focus != null and is_instance_valid(restored_focus) and restored_focus.is_visible_in_tree() and _is_control_enabled(restored_focus):
			restored_focus.call_deferred("grab_focus")
		else:
			var cur := get_tree().current_scene if get_tree() != null else null
			if cur != null:
				focus_default_deferred(cur)
	else:
		clear_focus()


func clear_scopes() -> void:
	_scope_stack.clear()
	_reset_stick_repeat()


func clear_focus() -> void:
	var owner := _get_focus_owner()
	if owner != null and is_instance_valid(owner):
		owner.release_focus()


func on_scene_changed(scene_path: String) -> void:
	clear_scopes()
	if scene_path.ends_with("/RaceScene.tscn") or scene_path.ends_with("/VNScene.tscn"):
		clear_focus()
		return
	var cur := get_tree().current_scene if get_tree() != null else null
	if cur != null:
		focus_default_deferred(cur)


func focus_default_deferred(root: Node, preferred: Control = null) -> void:
	if root == null or not is_instance_valid(root):
		return
	var root_id := root.get_instance_id()
	var pref_id := preferred.get_instance_id() if (preferred != null and is_instance_valid(preferred)) else 0
	call_deferred("_apply_focus_default", root_id, pref_id)


func _apply_focus_default(root_id: int, pref_id: int) -> void:
	var root := instance_from_id(root_id) as Node
	if root == null or not is_instance_valid(root):
		return
	if pref_id != 0:
		var preferred := instance_from_id(pref_id) as Control
		if preferred != null and is_instance_valid(preferred) and preferred.is_visible_in_tree() and _is_control_enabled(preferred):
			preferred.grab_focus()
			return
	var first := find_first_focusable(root, true)
	if first != null:
		first.grab_focus()


func _focus_top_scope() -> void:
	_prune_dead_scopes()
	if _scope_stack.is_empty():
		return
	var top: Dictionary = _scope_stack[-1]
	var scope_node := top.get("node") as Node
	if scope_node == null or not is_instance_valid(scope_node):
		return
	var pref := top.get("preferred") as Control
	if pref != null and is_instance_valid(pref) and pref.is_visible_in_tree() and _is_control_enabled(pref):
		pref.grab_focus()
		return
	var first := find_first_focusable(scope_node, true)
	if first != null:
		first.grab_focus()


func get_active_scope_count() -> int:
	_prune_dead_scopes()
	return _scope_stack.size()


func is_menu_navigation_active() -> bool:
	_prune_dead_scopes()
	for i: int in range(_scope_stack.size() - 1, -1, -1):
		var n := _scope_stack[i].get("node") as Node
		if n != null and is_instance_valid(n):
			if n is CanvasItem:
				if (n as CanvasItem).visible:
					return true
			else:
				return true
	var tree := get_tree()
	if tree == null or tree.current_scene == null:
		return false
	var sc_name := tree.current_scene.name
	var sc_path := tree.current_scene.scene_file_path
	for blocked: String in NON_MENU_SCENES:
		if sc_name == blocked or sc_path.ends_with("/%s.tscn" % blocked):
			return false
	return true


func _input(event: InputEvent) -> void:
	if not is_menu_navigation_active():
		return
	if not _is_joy_nav_event(event):
		return
	var active_root := _get_active_focus_root()
	if active_root == null:
		return
	var owner := _get_focus_owner()
	var needs_grab := false
	if owner == null or not is_instance_valid(owner) or not owner.is_visible_in_tree():
		needs_grab = true
	elif not _scope_stack.is_empty() and not _is_descendant_or_self(owner, active_root):
		needs_grab = true
	if needs_grab:
		var target := find_first_focusable(active_root, true)
		if target != null:
			target.grab_focus()
			var vp := get_viewport()
			if vp != null:
				vp.set_input_as_handled()


func _process(delta: float) -> void:
	if DisplayServer.get_name() == "headless":
		return
	if not is_menu_navigation_active():
		_reset_stick_repeat()
		return
	var dir := _read_left_stick_cardinal()
	if dir == "":
		_reset_stick_repeat()
		return
	if dir != _stick_dir:
		_stick_dir = dir
		_stick_hold_timer = 0.0
		_stick_repeat_timer = 0.0
		return
	_stick_hold_timer += delta
	if _stick_hold_timer >= STICK_INITIAL_DELAY:
		_stick_repeat_timer -= delta
		if _stick_repeat_timer <= 0.0:
			_stick_repeat_timer = STICK_REPEAT_INTERVAL
			_emit_ui_action(dir)


func _read_left_stick_cardinal() -> String:
	var pads := Input.get_connected_joypads()
	if pads.is_empty():
		return ""
	var best_x := 0.0
	var best_y := 0.0
	for jid: int in pads:
		var ax := Input.get_joy_axis(jid, JOY_AXIS_LEFT_X)
		var ay := Input.get_joy_axis(jid, JOY_AXIS_LEFT_Y)
		if absf(ax) > absf(best_x):
			best_x = ax
		if absf(ay) > absf(best_y):
			best_y = ay
	if absf(best_x) < STICK_DEADZONE and absf(best_y) < STICK_DEADZONE:
		return ""
	if absf(best_x) >= absf(best_y):
		return "ui_right" if best_x > 0.0 else "ui_left"
	return "ui_down" if best_y > 0.0 else "ui_up"


func _emit_ui_action(action_name: String) -> void:
	var ev := InputEventAction.new()
	ev.action = action_name
	ev.pressed = true
	Input.parse_input_event(ev)


func _reset_stick_repeat() -> void:
	_stick_dir = ""
	_stick_hold_timer = 0.0
	_stick_repeat_timer = 0.0


func _is_joy_nav_event(event: InputEvent) -> bool:
	if event is InputEventJoypadButton:
		var jb := event as InputEventJoypadButton
		if not jb.pressed:
			return false
		return jb.button_index in [
			JOY_BUTTON_DPAD_UP,
			JOY_BUTTON_DPAD_DOWN,
			JOY_BUTTON_DPAD_LEFT,
			JOY_BUTTON_DPAD_RIGHT,
			JOY_BUTTON_A,
		]
	if event is InputEventJoypadMotion:
		var jm := event as InputEventJoypadMotion
		if jm.axis == JOY_AXIS_LEFT_X or jm.axis == JOY_AXIS_LEFT_Y:
			return absf(jm.axis_value) >= 0.55
	return false


func _get_active_focus_root() -> Node:
	_prune_dead_scopes()
	for i: int in range(_scope_stack.size() - 1, -1, -1):
		var n := _scope_stack[i].get("node") as Node
		if n != null and is_instance_valid(n):
			if n is CanvasItem and not (n as CanvasItem).visible:
				continue
			return n
	return get_tree().current_scene if get_tree() != null else null


func _prune_dead_scopes() -> void:
	for i: int in range(_scope_stack.size() - 1, -1, -1):
		var n: Variant = _scope_stack[i].get("node")
		if n == null or not is_instance_valid(n):
			_scope_stack.remove_at(i)


func _get_focus_owner() -> Control:
	var vp := get_viewport()
	if vp == null:
		return null
	return vp.gui_get_focus_owner()


static func _is_descendant_or_self(node: Node, ancestor: Node) -> bool:
	var cur := node
	while cur != null:
		if cur == ancestor:
			return true
		cur = cur.get_parent()
	return false


static func _is_control_enabled(ctrl: Control) -> bool:
	if ctrl == null or not is_instance_valid(ctrl):
		return false
	if ctrl.focus_mode != Control.FOCUS_ALL:
		return false
	if ctrl is BaseButton and (ctrl as BaseButton).disabled:
		return false
	if ctrl is LineEdit and not (ctrl as LineEdit).editable:
		return false
	return true


static func find_first_focusable(root: Node, prefer_primary: bool = true) -> Control:
	if root == null or not is_instance_valid(root):
		return null
	var primary_btn: Control = null
	var first_btn: Control = null
	var first_other: Control = null
	var stack: Array[Node] = [root]
	while not stack.is_empty():
		var cur: Node = stack.pop_front()
		if cur is CanvasItem and not (cur as CanvasItem).visible:
			continue
		if cur is Control:
			var ctrl := cur as Control
			if _is_control_enabled(ctrl):
				if ctrl is LineEdit or ctrl is TextEdit:
					if first_other == null:
						first_other = ctrl
				elif ctrl is BaseButton:
					if first_btn == null:
						first_btn = ctrl
					if prefer_primary and ctrl.theme_type_variation == &"ButtonPrimary" and primary_btn == null:
						primary_btn = ctrl
						break
				else:
					if first_other == null:
						first_other = ctrl
		for ch: Node in cur.get_children():
			stack.append(ch)
	if prefer_primary and primary_btn != null:
		return primary_btn
	if first_btn != null:
		return first_btn
	return first_other
