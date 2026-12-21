# The nodes of this addon are global classes (class_name SoftMask, class_name LiquidGlass), so they are in the Create Node
# dialog as soon as the folder is in the project. Enabling the plugin is what gives them their icons and lets them run in the
# editor. It registers nothing else: there is no autoload and no project setting to add.
@tool
extends EditorPlugin

func _enter_tree() -> void:
	pass

func _exit_tree() -> void:
	pass
