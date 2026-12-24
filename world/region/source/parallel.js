'use strict';
// Runs jobs on worker threads and waits for them. A job is [file, argument]; the file exports the function.
const { Worker, isMainThread, workerData } = require('worker_threads');
module.exports = { run, shared }; // first: the jobs ask for them while this file is still loading
const LIMIT = 180000; // ms before a job counts as lost

function run(jobs, threads = 5) {
	const state = new Int32Array(new SharedArrayBuffer(12)); // next job, threads finished, threads failed
	const n = Math.min(threads, jobs.length);
	for (let k = 0; k < n; k++) new Worker(__filename, { workerData: { jobs, state } });
	for (let seen = 0; seen < n; seen = Atomics.load(state, 1)) {
		if (Atomics.wait(state, 1, seen, LIMIT) === 'timed-out') throw new Error('a bake worker did not finish');
	}
	if (state[2]) throw new Error('a bake worker failed; its message is in the output');
}

if (!isMainThread && workerData && workerData.jobs) {
	const { jobs, state } = workerData;
	try {
		for (let k; (k = Atomics.add(state, 0, 1)) < jobs.length;) require(jobs[k][0])(jobs[k][1]);
	} catch (error) {
		require('fs').writeSync(2, `${error.stack}\n`);
		Atomics.add(state, 2, 1);
	}
	Atomics.add(state, 1, 1);
	Atomics.notify(state, 1);
}

// A copy other threads can see.
function shared(array) {
	const out = new array.constructor(new SharedArrayBuffer(array.length * array.BYTES_PER_ELEMENT));
	out.set(array);
	return out;
}
