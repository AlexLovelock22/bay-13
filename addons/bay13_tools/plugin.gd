@tool
extends EditorPlugin
## Project > Tools > "Mirror terrain: left onto right" (or right onto left): copies one half of the Terrain3D in the open
## scene onto the other, flipped across x = 0, so the map is the same for both teams. Heights, painted textures and colour
## all go across. Ctrl+Z puts it back. Save the scene afterwards to keep it.

const LEFT_TO_RIGHT := "Mirror terrain: left onto right"
const RIGHT_TO_LEFT := "Mirror terrain: right onto left"
const Mirror := preload("res://addons/bay13_tools/terrain_mirror.gd")

func _enter_tree() -> void:
	add_tool_menu_item(LEFT_TO_RIGHT, _mirror.bind(true))
	add_tool_menu_item(RIGHT_TO_LEFT, _mirror.bind(false))

func _exit_tree() -> void:
	remove_tool_menu_item(LEFT_TO_RIGHT)
	remove_tool_menu_item(RIGHT_TO_LEFT)

func _mirror(from_left: bool) -> void:
	var terrain := _find_terrain(EditorInterface.get_edited_scene_root())
	if not terrain:
		push_warning("Mirror terrain: open a scene with a Terrain3D in it first.")
		return
	var data: Object = terrain.get("data")
	var before := Mirror.snapshot(data)
	Mirror.copy_half(terrain, from_left)
	var after := Mirror.snapshot(data)
	var undo := get_undo_redo()
	undo.create_action(LEFT_TO_RIGHT if from_left else RIGHT_TO_LEFT, UndoRedo.MERGE_DISABLE, terrain)
	undo.add_do_method(self, "_restore", terrain, after)
	undo.add_undo_method(self, "_restore", terrain, before)
	undo.commit_action(false) # it's done already

func _find_terrain(node: Node) -> Node3D:
	if not node:
		return null
	if node.is_class("Terrain3D"):
		return node
	for child in node.get_children():
		var found := _find_terrain(child)
		if found:
			return found
	return null

func _restore(terrain: Node3D, maps: Dictionary) -> void:
	Mirror.restore(terrain, maps)
