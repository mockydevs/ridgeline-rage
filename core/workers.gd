class_name Workers
extends RefCounted
## Waiting for work given to WorkerThreadPool.


## Waits for a task from the main thread. A task that makes or reads meshes asks the rendering
## server, which answers other threads only when the main thread lets it: a plain
## wait_for_task_completion would leave the two waiting for each other for ever.
static func finish(task: int) -> void:
	while not WorkerThreadPool.is_task_completed(task):
		RenderingServer.force_sync()
		OS.delay_msec(1)
	WorkerThreadPool.wait_for_task_completion(task)


## Work that has been given away. Ask for its result once it is needed.
class Job extends RefCounted:
	var _task: int = -1
	var _value: Variant

	func is_done() -> bool:
		return _task < 0 or WorkerThreadPool.is_task_completed(_task)

	## What the work returned; waits for it if it is still going on.
	func result() -> Variant:
		if _task >= 0:
			Workers.finish(_task)
			_task = -1
		return _value


## Starts work on another core. It must not touch nodes that are in the tree. Always ask for its result,
## also when nobody wants it any more: what it reads must not go before it has ended.
static func begin(work: Callable) -> Job:
	var job := Job.new()
	job._task = WorkerThreadPool.add_task(func() -> void: job._value = work.call(), true)
	return job


## Does all of these side by side and returns their results in the same order.
static func together(work: Array[Callable]) -> Array:
	var jobs: Array[Job] = []
	for one: Callable in work:
		jobs.append(begin(one))
	return jobs.map(func(job: Job) -> Variant: return job.result())


## The same for sums only, which ask the rendering server nothing. Shared out only when this is on another core
## already: on the main thread they may ask a node for something, the height of the ground for one, and nodes in
## the tree answer nobody else. These sums are long, and take only some of the cores (low_priority_thread_ratio):
## whatever a scene waits for, a model being loaded for one, would else queue behind all of them. With soon they
## go first, on all cores.
static func reckoned(work: Array[Callable], soon: bool = false) -> Array:
	if OS.get_thread_caller_id() == OS.get_main_thread_id():
		return work.map(func(one: Callable) -> Variant: return one.call())
	var results: Array = []
	results.resize(work.size())
	var tasks: PackedInt64Array = []
	for n: int in work.size():
		tasks.append(WorkerThreadPool.add_task(func() -> void: results[n] = work[n].call(), soon))
	for task: int in tasks:
		WorkerThreadPool.wait_for_task_completion(task)
	return results
