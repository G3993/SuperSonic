# Real-Time Audio Discipline

**Code in this folder runs on the audio render thread. Treat it like a different language.**

The audio render callback is invoked by Core Audio under hard real-time constraints.
At 48 kHz with 256-sample buffers, the callback has ~5.3 ms of wall-clock time to
produce one buffer. Miss that deadline and the user hears a click. Allocate, lock,
or call into the Swift runtime and you risk missing it.

## What's allowed in this folder

- `UnsafeMutablePointer<Float>` arithmetic
- Stack-allocated values
- Reads/writes to pre-allocated buffers
- Atomic operations (`OSAtomic*`, `Atomic<T>`)
- Plain math (`+`, `-`, `*`, `/`, `sqrt`, `sin`, etc.)
- Lock-free ring buffer reads
- Calls into Accelerate / vDSP

## What's forbidden

- `Array.append`, `Array.reserveCapacity`, any allocating collection op
- `String` formatting, `print`, `os_log` from the render thread
- Locks: `os_unfair_lock`, `DispatchQueue.sync`, `pthread_mutex`, `NSLock`
- Closures that capture reference types (they retain → atomic increment → contention)
- Protocol dispatch through existential types
- `as?` casts that may allocate
- Allocating a `Data`, `Dictionary`, `Set`, or any heap type
- File I/O of any kind
- Any Swift Combine publisher emission

## How metering crosses out

Audio thread writes per-zone RMS/peak into a flat atomic struct (`MeterStore`).
UI reads that struct on a `CADisplayLink` 60 Hz tick — no callback into the audio
thread, no locks. This is the ONE allowed audio→world data path.

## How commands cross in

UI writes commands (set gain, mute, change crossover) into a single-producer /
single-consumer lock-free ring buffer (`CommandQueue`). The audio thread drains
the queue at the top of each render call and applies any pending commands before
producing samples. This is the ONE allowed world→audio data path.

## PR checklist

Before merging anything in this folder:

- [ ] No `Array.append`, no `String(format:)`, no `print`
- [ ] No locks, no `DispatchQueue.sync`
- [ ] No closures that capture class instances
- [ ] Instruments → Audio template shows zero `swift_retain`/`malloc`/`objc_msgSend` on the render thread
- [ ] All buffers pre-allocated at engine setup
