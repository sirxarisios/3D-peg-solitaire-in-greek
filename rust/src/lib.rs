use godot::prelude::*;

struct SoloExtension;

#[gdextension]
unsafe impl ExtensionLibrary for SoloExtension {}

#[derive(GodotClass)]
#[class(base=RefCounted)]
struct SoloSolver {
    base: Base<RefCounted>,
}

#[godot_api]
impl IRefCounted for SoloSolver {
    fn init(base: Base<RefCounted>) -> Self {
        Self { base }
    }
}

#[godot_api]
impl SoloSolver {
    /// Returns [status, from_x, from_z, dest_x, dest_z, ...].
    /// status: 1 = solved, 0 = no solution, -1 = timeout.
    #[func]
    fn solve(&self, mask: i64, pegs: i64, threads: i64, timeout_ms: i64) -> PackedInt64Array {
        let (moves, _start) = build_moves();
        let thread_count = threads.clamp(1, 64) as usize;
        let timeout = Duration::from_millis(timeout_ms.max(1) as u64);
        let (result, _nodes, timed_out) = solve_parallel(
            &moves,
            mask as u64,
            pegs as u32,
            thread_count,
            timeout,
        );
        let mut out = PackedInt64Array::new();
        match result {
            Some(solution) => {
                out.push(1);
                for m in solution {
                    out.push(m.from.0 as i64);
                    out.push(m.from.1 as i64);
                    out.push(m.dest.0 as i64);
                    out.push(m.dest.1 as i64);
                }
            }
            None if timed_out => out.push(-1),
            None => out.push(0),
        }
        out
    }
}

use std::collections::HashSet;
use std::hash::{BuildHasherDefault, Hasher};
use std::sync::atomic::{AtomicBool, AtomicUsize, Ordering};
use std::sync::Mutex;
use std::time::{Duration, Instant};

// Fast hasher for u64 masks (FxHash-style). The default SipHash is
// needlessly slow for integer keys.
#[derive(Default)]
struct FastHasher(u64);

impl Hasher for FastHasher {
    fn write(&mut self, bytes: &[u8]) {
        for &b in bytes {
            self.0 = (self.0.rotate_left(5) ^ b as u64).wrapping_mul(0x51_7c_c1_b7_27_22_0a_95);
        }
    }
    fn write_u64(&mut self, n: u64) {
        self.0 = (self.0.rotate_left(5) ^ n).wrapping_mul(0x51_7c_c1_b7_27_22_0a_95);
    }
    fn finish(&self) -> u64 {
        self.0
    }
}

type FastSet = HashSet<u64, BuildHasherDefault<FastHasher>>;

#[derive(Clone, Copy)]
struct Move {
    from: (i32, i32),
    dest: (i32, i32),
    need: u64,
    dest_bit: u64,
    xor: u64,
    order: usize,
}

fn build_moves() -> (Vec<Move>, u64) {
    let mut cells: Vec<(i32, i32)> = Vec::new();
    let mut index = [[usize::MAX; 7]; 7];
    for z in -3i32..=3 {
        for x in -3i32..=3 {
            if x.abs() > 1 && z.abs() > 1 {
                continue;
            }
            index[(z + 3) as usize][(x + 3) as usize] = cells.len();
            cells.push((x, z));
        }
    }
    let idx = |x: i32, z: i32| -> Option<usize> {
        if !(-3..=3).contains(&x) || !(-3..=3).contains(&z) {
            return None;
        }
        let i = index[(z + 3) as usize][(x + 3) as usize];
        if i == usize::MAX { None } else { Some(i) }
    };

    let mut moves: Vec<Move> = Vec::new();
    for &(x, z) in &cells {
        for (dx, dz) in [(1, 0), (-1, 0), (0, 1), (0, -1)] {
            if let (Some(a), Some(b), Some(c)) = (idx(x, z), idx(x + dx, z + dz), idx(x + 2 * dx, z + 2 * dz)) {
                moves.push(Move {
                    from: (x, z),
                    dest: (x + 2 * dx, z + 2 * dz),
                    need: (1u64 << a) | (1u64 << b),
                    dest_bit: 1u64 << c,
                    xor: (1u64 << a) | (1u64 << b) | (1u64 << c),
                    order: moves.len(),
                });
            }
        }
    }
    // Same ordering as the GDScript solver: destinations near the centre
    // first, sources far from the centre first, stable by generation order.
    moves.sort_by(|m1, m2| {
        let d1 = m1.dest.0.abs() + m1.dest.1.abs();
        let d2 = m2.dest.0.abs() + m2.dest.1.abs();
        if d1 != d2 {
            return d1.cmp(&d2);
        }
        let s1 = m1.from.0.abs() + m1.from.1.abs();
        let s2 = m2.from.0.abs() + m2.from.1.abs();
        if s1 != s2 {
            return s2.cmp(&s1);
        }
        m1.order.cmp(&m2.order)
    });

    let centre = idx(0, 0).unwrap();
    let start = ((1u64 << 33) - 1) ^ (1u64 << centre);
    (moves, start)
}

struct Search<'a> {
    moves: &'a [Move],
    dead: FastSet,
    solution: Vec<Move>,
    nodes: u64,
    deadline: Instant,
    stop: &'a AtomicBool,
    timed_out: bool,
}

impl Search<'_> {
    fn dfs(&mut self, mask: u64, pegs: u32) -> bool {
        if pegs == 1 {
            return true;
        }
        if self.timed_out || self.stop.load(Ordering::Relaxed) {
            return false;
        }
        if self.dead.contains(&mask) {
            return false;
        }
        self.nodes += 1;
        if self.nodes % 4096 == 0 && Instant::now() >= self.deadline {
            self.timed_out = true;
            return false;
        }
        for i in 0..self.moves.len() {
            let m = self.moves[i];
            if mask & m.need == m.need && mask & m.dest_bit == 0 {
                if self.dfs(mask ^ m.xor, pegs - 1) {
                    self.solution.push(m);
                    return true;
                }
                if self.timed_out || self.stop.load(Ordering::Relaxed) {
                    return false;
                }
            }
        }
        if !self.timed_out && !self.stop.load(Ordering::Relaxed) {
            self.dead.insert(mask);
        }
        false
    }
}

#[derive(Clone)]
struct Task {
    mask: u64,
    pegs: u32,
    path: Vec<Move>,
}

// Expand the first few moves so every thread gets independent subtrees.
fn make_tasks(moves: &[Move], start: u64, pegs: u32, min_tasks: usize) -> Vec<Task> {
    let mut tasks = vec![Task { mask: start, pegs, path: Vec::new() }];
    while tasks.len() < min_tasks {
        let mut next: Vec<Task> = Vec::new();
        let mut expanded = false;
        for task in tasks {
            let mut children = 0;
            for m in moves {
                if task.mask & m.need == m.need && task.mask & m.dest_bit == 0 {
                    let mut path = task.path.clone();
                    path.push(*m);
                    next.push(Task { mask: task.mask ^ m.xor, pegs: task.pegs - 1, path });
                    children += 1;
                }
            }
            if children == 0 {
                next.push(task);
            } else {
                expanded = true;
            }
        }
        tasks = next;
        if !expanded {
            break;
        }
    }
    tasks
}

fn solve_parallel(moves: &[Move], start: u64, pegs: u32, threads: usize, timeout: Duration) -> (Option<Vec<Move>>, u64, bool) {
    let tasks = make_tasks(moves, start, pegs, threads * 32);
    let deadline = Instant::now() + timeout;
    let stop = AtomicBool::new(false);
    let next_task = AtomicUsize::new(0);
    let total_nodes = AtomicUsize::new(0);
    let any_timeout = AtomicBool::new(false);
    let answer: Mutex<Option<Vec<Move>>> = Mutex::new(None);

    std::thread::scope(|scope| {
        for _ in 0..threads {
            scope.spawn(|| {
                let mut search = Search {
                    moves,
                    dead: FastSet::default(),
                    solution: Vec::new(),
                    nodes: 0,
                    deadline,
                    stop: &stop,
                    timed_out: false,
                };
                search.dead.reserve(1 << 20);
                loop {
                    if stop.load(Ordering::Relaxed) {
                        break;
                    }
                    let i = next_task.fetch_add(1, Ordering::Relaxed);
                    if i >= tasks.len() {
                        break;
                    }
                    let task = &tasks[i];
                    search.solution.clear();
                    if search.dfs(task.mask, task.pegs) {
                        search.solution.reverse();
                        let mut full = task.path.clone();
                        full.extend(search.solution.iter().copied());
                        *answer.lock().unwrap() = Some(full);
                        stop.store(true, Ordering::Relaxed);
                        break;
                    }
                    if search.timed_out {
                        any_timeout.store(true, Ordering::Relaxed);
                        break;
                    }
                }
                total_nodes.fetch_add(search.nodes as usize, Ordering::Relaxed);
            });
        }
    });

    let result = answer.into_inner().unwrap();
    (result, total_nodes.load(Ordering::Relaxed) as u64, any_timeout.load(Ordering::Relaxed))
}
