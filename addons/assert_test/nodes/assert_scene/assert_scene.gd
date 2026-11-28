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

const OK_MESSAGE = "[color=green]OK[/color]"

const FAIL_MESSAGE = "[color=red]FAIL[/color]"

const _EMPTY = "<EMPTY>"

const _HALTED_MESSAGE = "--- [u]Scene halted after exceeding time limit[/u]"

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

var _thread: Thread = Thread.new()

var _mutex: Mutex = Mutex.new()

var _pid: int = -1

var _timer: Timer = Timer.new()

var _halted: bool = false

var _errors: String = ""


func _ready() -> void:
	_timer.one_shot = true
	
	add_child(_timer)
	tree_exiting.connect(_kill_process)
	_timer.timeout.connect(_on_timer_timeout)


func _notification(what: int) -> void:
	match what:
		NOTIFICATION_WM_CLOSE_REQUEST, NOTIFICATION_CRASH:
			_kill_process()


func start() -> void:
	_thread.start(_run_scene)
	_timer.start(timeout)


func is_ok() -> bool:
	return _errors.is_empty() and not _halted


func get_report() -> String:
	var result: String
	var desc: String = _EMPTY if description.is_empty() else description
	
	if is_ok():
		return "(%s) [b]%s[/b]" % [OK_MESSAGE, desc]
	
	var lines: Array = _errors.split("\n")
	var report: String = "\n\t".join(lines)
	var halted_msg: String = _HALTED_MESSAGE if _halted else ""
	
	return "(%s) [b]%s[/b] %s\n\t%s" % [FAIL_MESSAGE, desc, halted_msg, report]


func _kill_process() -> void:
	_mutex.lock()
	
	if _pid >= 0:
		# Don't assert() because we don't want to cause a crash inside a lock.
		if OS.kill(_pid) != OK:
			push_error("Couldn't kill the process %s" % _pid)
	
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
	
	var stderr: FileAccess = pipe["stderr"]
	_pid = pipe["pid"]
	
	if filter == null:
		filter = AssertFilter.new()
	
	while OS.is_process_running(_pid):
		# Can show error in the debug if the process is halted while getting text.
		_errors += filter.apply(stderr.get_as_text())
	
	_mutex.lock()
	
	_pid = -1
	
	if not _timer.is_stopped():
		_timer.stop.call_deferred()
		_timer.timeout.emit.call_deferred()
	
	_mutex.unlock()


func _on_timer_timeout() -> void:
	_mutex.lock()
	
	if _pid >= 0:
		# Don't assert() because we don't want to cause a break inside lock.
		if OS.kill(_pid) != OK:
			push_error("Couldn't kill the process %s" % _pid)
		
		_halted = true
		
	
	_mutex.unlock()
	
	if _thread.is_started():
		_thread.wait_to_finish()
	
	finished.emit()
