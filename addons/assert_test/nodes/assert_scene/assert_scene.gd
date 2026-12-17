@icon("./assert_scene.svg")
class_name AssertScene
extends Node
## Used to assert that a scene is working correctly.
##
## Inside the [member scene], use the built-in [method @GDScript.assert] to test
## for errors and call [code]get_tree().quit()[/code] to finish the test.  
## [codeblock]
## func _ready() -> void:
##     function_to_be_tested()
##     get_tree().quit()
##
## func function_to_be_tested() -> void:
##     assert(false, "Test something using assert method")
## [/codeblock]
## This node only start working when calling [method start],
## which will spawn a thread that spawn a process.
## [br][br]
## - The thread will monitor the process lifecycle and collect it stderr.[br]
## - The process will execute the user [member scene].[br]
## [br]
## If at the end of the process lifecycle no error message was generate,
## we assume that no error happened.
##
## @tutorial(Quitting): https://thiagola92.github.io/assert-test-docs/cautions/quitting/
## @tutorial(Memory Leak): https://thiagola92.github.io/assert-test-docs/cautions/memory_leak/
## @tutorial(Performance): https://thiagola92.github.io/assert-test-docs/cautions/performance/


## Emitted when the test finish.
signal finished

## It will be printed together with the test result.
@export var description: String = ""

## Scene to be tested.
@export var scene: PackedScene

## How long to wait for a scene to end.
@export var timeout: int = 3

## Set to [code]true[/code] if this test should be ignored.
@export var ignore: bool = false

## Filter to be used when receiving stderr text.
@export var filter: AssertFilter = null

## Is setted to [code]true[/code] if the process was forcefully terminated.
var halted: bool = false

## Store all text collected from the process stderr.
var errors: String = ""

var _thread: Thread = Thread.new()

var _mutex: Mutex = Mutex.new()

var _pid: int = -1

var _timer: Timer = Timer.new()

var _signal_emitted: bool = false


func _ready() -> void:
	_timer.one_shot = true
	
	add_child(_timer)
	tree_exiting.connect(_kill_process)
	_timer.timeout.connect(_on_timer_timeout)
	
	if not EngineDebugger.has_capture("assert_test"):
		EngineDebugger.register_message_capture("assert_test", _on_message)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_CRASH:
			_kill_process()


func start() -> void:
	_thread.start(_run_scene)
	_timer.start(timeout)


func is_ok() -> bool:
	return errors.is_empty() and not halted


func _kill_process() -> void:
	_mutex.lock()
	
	if _pid != -1:
		# Don't assert() because we don't want to cause a crash inside a lock.
		if OS.kill(_pid) != OK:
			push_error("Couldn't kill the process %s" % _pid)
		
		EngineDebugger.send_message("assert_test:remove_pid", [_pid])
		
		_pid = -1
		halted = true
	
	_mutex.unlock()


func _run_scene() -> void:
	assert(scene, "No scene selected for this test")
	
	var root_path: String = ProjectSettings.globalize_path("res://")
	var exe_path: String = OS.get_executable_path()
	var res_path: String = scene.resource_path
	var args: Array = [
		"--no-header", # Do not print engine details at start up.
		"--headless", # Do not start editor.
		"--quiet", # Ignore stdout (stderr continue to work).
		"--ignore-error-breaks", # Prevent assert() from pausing.
		"--path", # Root of the project.
		root_path,
		"--scene", # Start specific scene.
		res_path,
	]
	
	_monitor_process(OS.execute_with_pipe(exe_path, args, false))


func _monitor_process(pipe: Dictionary) -> void:
	assert(not pipe.is_empty(), "Process cannot be created")
	
	# Send pid to debugger ASAP.
	EngineDebugger.send_message("assert_test:append_pid", [pipe["pid"]])
	
	var stderr: FileAccess = pipe["stderr"]
	_pid = pipe["pid"]
	
	if filter == null:
		filter = AssertFilter.new()
	
	# Continuously read stderr.
	while true:
		_mutex.lock()
		
		# Happens when process timeout.
		if _pid == -1:
			_mutex.unlock()
			break
		
		# Happens when process finish.
		if not OS.is_process_running(_pid):
			EngineDebugger.send_message("assert_test:remove_pid", [_pid])
			
			_pid = -1
			
			_finish_thread.call_deferred()
			_mutex.unlock()
			break
		
		errors += filter.apply(stderr.get_as_text())
		_mutex.unlock()


func _finish_thread() -> void:
	if not _thread.is_started():
		return
	
	_thread.wait_to_finish()
	_mutex.lock()
	
	if not _signal_emitted:
		_signal_emitted = true
		finished.emit.call_deferred()
		
	_mutex.unlock()


func _on_timer_timeout() -> void:
	_kill_process()
	_finish_thread()


func _on_message(message: String, data: Array) -> void:
	pass
