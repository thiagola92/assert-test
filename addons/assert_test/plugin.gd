@tool
extends EditorPlugin


const AssertDebugger: GDScript = preload(
	"res://addons/assert_test/editor/assert_debugger/assert_debugger.gd"
)

const AssertFilesystem: GDScript = preload(
	"res://addons/assert_test/editor/assert_filesystem/assert_filesystem.gd"
)

var _filesystem_menu: AssertFilesystem

var _debugger_server: AssertDebugger


func _enter_tree():
	_debugger_server = AssertDebugger.new()
	_filesystem_menu = AssertFilesystem.new()
	
	add_debugger_plugin(_debugger_server)
	add_context_menu_plugin(
		EditorContextMenuPlugin.CONTEXT_SLOT_FILESYSTEM,
		_filesystem_menu
	)


func _exit_tree():
	if is_instance_valid(_debugger_server):
		remove_debugger_plugin(_debugger_server)
		_debugger_server = null
	
	if is_instance_valid(_filesystem_menu):
		remove_context_menu_plugin(_filesystem_menu)
		_filesystem_menu = null
