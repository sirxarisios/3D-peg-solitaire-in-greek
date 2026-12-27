# Rust solver GDExtension

Tested with Godot 4.8, godot-rust 0.5.6 (`api-4-7` + `experimental-threads`).
The `experimental-threads` feature is required because GDScript calls
`SoloSolver.solve()` from a worker thread; without it godot-rust panics.

## Install into the game project

Copy into the project root, keeping the structure:

- `solo_solver.gdextension`
- `rust/Cargo.toml`
- `rust/src/lib.rs`
- `rust/.gdignore`

Build the release library:

```bash
cd ~/Documents/3D-peg-solitaire-in-greek/rust
cargo build --release
```

The `.gdextension` file points both debug and release Linux/Windows
entries at `rust/target/release/`, so editor F5 uses the optimized build.

Add to `.gitignore`:

```gitignore
rust/target/
```

Commit `solo_solver.gdextension`, `rust/Cargo.toml`, `rust/Cargo.lock`,
`rust/src/lib.rs` and `rust/.gdignore`. Do not commit `rust/target/`.

## GDScript side

`Main.gd` keeps the GDScript solver as fallback. In `_solve_worker()`,
before the GDScript DFS, it checks `ClassDB.class_exists("SoloSolver")`
and calls:

```gdscript
var solver = ClassDB.instantiate("SoloSolver")
var threads := clampi(OS.get_processor_count(), 1, 8)
var packed: PackedInt64Array = solver.solve(mask, peg_count_now, threads, 15000)
```

Return format: `[status, from_x, from_z, dest_x, dest_z, ...]`
where status is `1` solved, `0` no solution, `-1` timeout.

## Platforms

- Linux x86_64: build as above.
- Windows x86_64: build on Windows or cross-compile; the `.dll` must sit
  at `rust/target/release/solo_solver.dll` for exports.
- Android: needs an `aarch64-linux-android` build with the Android NDK
  and a matching entry in `solo_solver.gdextension`. Until then Android
  uses the GDScript fallback.
- Web: godot-rust Wasm support is experimental; Web uses the GDScript
  fallback for now.
