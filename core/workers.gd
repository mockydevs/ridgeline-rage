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
