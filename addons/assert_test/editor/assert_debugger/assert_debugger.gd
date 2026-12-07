@tool
extends EditorDebuggerPlugin


var _pids: Array[int] = []


func _has_capture(capture: String):
	return capture == "assert_test"


func _capture(message, data, session_id):
	if message == "assert_test:append_pid" and data.size() > 0:
		_pids.append(data[0])
	elif message == "assert_test:remove_pid" and data.size() > 0:
		_pids.erase(data[0])
	else:
		return false
	
	return true

# This is only called when turning ON the plugin,
# so changing code here will not have effect until you restart the plugin.
func _setup_session(session_id: int) -> void:
	var session = get_session(session_id)
	session.stopped.connect(_on_session_stopped)


func _on_session_stopped() -> void:
	for pid in _pids:
		OS.kill(pid)
