Implement `Builder` in `rebuild/builder.py`: an incremental build that runs only what is needed.

`Builder(rules, read, state)`: `rules` maps a target name to a `Rule(version, run)` (already defined); `read(name)` returns the `bytes` of a source, or raises `KeyError`; `state` is a dict that the builder reads and changes, always JSON-serializable, which the caller saves between processes. A new `Builder` over the saved state behaves like the old one.

`run(need)` computes the output (`bytes`) of a target. It calls `need(name) -> bytes` for every input, another target or a source (a name without a rule), and may decide by the content of one input which other to ask for. Inputs are known only from these calls.

`build(targets) -> dict` brings the targets and everything they need up to date and returns the status of every target it had to look at (not of sources): `"built"`, `"cached"`, `"failed"` or `"skipped"`.
- A target is `cached` when it was built successfully before with the same `version` and every input that run asked for still has the same content; an input target is brought up to date first. Check the inputs in the order the run asked for them and stop at the first difference: the inputs after it may not be needed any more, and must not be read, built or reported because of this check. If a rebuilt input has the same output as before, its users stay cached.
- In one `build` call every target runs at most once and every source is read at most once.
- A target whose `run` raises an `Exception` is `failed`. A target that cannot be finished because an input it asked for is failed or skipped is `skipped`, even when its `run` catches what `need` raises. Other targets are still built. After `failed` or `skipped` the target is never `cached` until it was built successfully again.
- For a source that does not exist `need` raises the `KeyError` of `read`, and the target that asks for it is `failed`; if the target was built before with that source, it runs again and may do without it. Every recorded input that has disappeared or cannot be built counts as changed.
- A target that needs itself, directly or through others, also through inputs that changed since the last build: `build` raises `CycleError` (already defined), whose message contains the chain, like `a -> b -> a`.
- `output(name) -> bytes` returns the last successful output of a target, also in a new process; `KeyError` if there is none. A failed or skipped target has no output.
- `errors` is a dict with the exception of every `failed` target of the last `build` call.
