# The nodes of this addon are global classes (class_name MsdfText, class_name MsdfLinks), so they are in the Create Node dialog
# as soon as the folder is in the project. Enabling the plugin gives them their icons and lets them run in the editor.
@tool
extends EditorPlugin

func _enter_tree() -> void:
	pass

func _exit_tree() -> void:
	pass
