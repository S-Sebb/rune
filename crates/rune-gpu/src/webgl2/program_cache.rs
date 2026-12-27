//! Content-addressed WebGL2 `WebGlProgram` cache and staggered macrotask warm-up planner.
//!
//! Kept target-neutral (zero `web_sys` types) so program deduplication, single-stage-per-turn
//! warm-up, Windfoil -> Classic fallback, and mid-warm-up abort cleanup all run in native
//! `cargo test -p rune-gpu` alongside `wasm32` WebGL2 builds.

use std::collections::HashMap;

/// Content-addressed key for deduplicating compiled WebGL2 `WebGlProgram`s across render
/// pipelines that share identical GLSL ES 3.00 vertex + fragment shader sources (for example
/// Windfoil uber across `Rgba8UnormSrgb`, `Rgba8Unorm`, `Blend::PlusLighter`, and `FillPass`'s
/// `R8Unorm`, or pre-warmed programs reused by `Renderer::try_new`).
#[derive(Clone, Copy, Debug, PartialEq, Eq, Hash)]
pub struct GlProgramKey {
    pub vs_hash: [u8; 32],
    pub fs_hash: [u8; 32],
}

impl GlProgramKey {
    #[must_use]
    pub fn from_sources(vs_src: &str, fs_src: &str) -> Self {
        Self {
            vs_hash: *rune_core::blake3::hash(vs_src.as_bytes()).as_bytes(),
            fs_hash: *rune_core::blake3::hash(fs_src.as_bytes()).as_bytes(),
        }
    }
}

/// Per-`GlContext` cache mapping `(vs_hash, fs_hash)` to shared compiled/linked GL program handles.
#[derive(Debug)]
pub struct GlProgramCache<P> {
    entries: HashMap<GlProgramKey, P>,
}

impl<P> Default for GlProgramCache<P> {
    fn default() -> Self {
        Self {
            entries: HashMap::new(),
        }
    }
}

impl<P> GlProgramCache<P> {
    #[must_use]
    pub fn new() -> Self {
        Self::default()
    }

    #[inline]
    #[must_use]
    pub fn get(&self, key: &GlProgramKey) -> Option<&P> {
        self.entries.get(key)
    }

    #[inline]
    #[must_use]
    pub fn contains(&self, key: &GlProgramKey) -> bool {
        self.entries.contains_key(key)
    }

    #[inline]
    pub fn insert(&mut self, key: GlProgramKey, value: P) -> Option<P> {
        self.entries.insert(key, value)
    }

    #[inline]
    pub fn remove_if(&mut self, key: &GlProgramKey, pred: impl FnOnce(&P) -> bool) -> Option<P> {
        if self.entries.get(key).is_some_and(pred) {
            self.entries.remove(key)
        } else {
            None
        }
    }

    #[inline]
    pub fn drain(&mut self) -> std::collections::hash_map::Drain<'_, GlProgramKey, P> {
        self.entries.drain()
    }

    #[inline]
    #[must_use]
    pub fn len(&self) -> usize {
        self.entries.len()
    }

    #[inline]
    #[must_use]
    pub fn is_empty(&self) -> bool {
        self.entries.is_empty()
    }
}

/// One browser-macrotask step in staggered WebGL2 shader warm-up (when `KHR_parallel_shader_compile`
/// is absent, such as Linux Firefox / Zen Browser).
///
/// All `CompileVs`, `CompileFs`, and `Link` calls are submitted first (1 stage per macrotask turn)
/// so the browser paints and processes input between every stage and Firefox's GPU process / Mesa
/// driver threads can compile shaders in the background, followed by a brief `Settle` pause and
/// per-program `Finalize` (`LINK_STATUS`) checks (1 program per macrotask turn).
#[derive(Clone, Copy, Debug, PartialEq, Eq)]
pub enum StaggeredWarmOp {
    CompileVs(usize),
    CompileFs(usize),
    Link(usize),
    Settle,
    Finalize(usize),
}

/// Builds the ordered per-turn operations for `program_count` staged WebGL2 programs.
/// Returns an empty vector when `program_count == 0` (e.g. every program hit `GlProgramCache`).
#[must_use]
pub fn plan_staggered_ops(program_count: usize) -> Vec<StaggeredWarmOp> {
    if program_count == 0 {
        return Vec::new();
    }
    let mut ops = Vec::with_capacity(program_count * 4 + 1);
    for idx in 0..program_count {
        ops.push(StaggeredWarmOp::CompileVs(idx));
        ops.push(StaggeredWarmOp::CompileFs(idx));
        ops.push(StaggeredWarmOp::Link(idx));
    }
    ops.push(StaggeredWarmOp::Settle);
    for idx in 0..program_count {
        ops.push(StaggeredWarmOp::Finalize(idx));
    }
    ops
}

/// Deduplicates a slice of `(GlProgramKey, T)` warm-up candidates against both `cache` and earlier
/// items in the same batch, preserving first-seen order.
pub fn filter_uncached_batch<P, T>(
    cache: &GlProgramCache<P>,
    items: impl IntoIterator<Item = (GlProgramKey, T)>,
) -> Vec<(GlProgramKey, T)> {
    let mut seen: Vec<GlProgramKey> = Vec::new();
    let mut out = Vec::new();
    for (key, item) in items {
        if cache.contains(&key) || seen.contains(&key) {
            continue;
        }
        seen.push(key);
        out.push((key, item));
    }
    out
}

#[cfg(test)]
mod tests {
    use super::*;

    #[derive(Clone, Copy, Debug, PartialEq, Eq)]
    struct MockProg(u32);

    #[derive(Default)]
    struct MockGlDriver {
        next_id: u32,
        compile_vs_calls: usize,
        compile_fs_calls: usize,
        link_calls: usize,
        finalize_calls: usize,
        live_shaders: Vec<u32>,
        live_programs: Vec<u32>,
        fail_finalize_keys: Vec<GlProgramKey>,
        cache: GlProgramCache<MockProg>,
    }

    struct MockStaged {
        key: GlProgramKey,
        vs: Option<u32>,
        fs: Option<u32>,
        prog: Option<u32>,
        finalized: bool,
    }

    impl MockGlDriver {
        fn alloc(&mut self) -> u32 {
            self.next_id += 1;
            self.next_id
        }

        fn compile_vs(&mut self, staged: &mut MockStaged) {
            self.compile_vs_calls += 1;
            let id = self.alloc();
            self.live_shaders.push(id);
            staged.vs = Some(id);
        }

        fn compile_fs(&mut self, staged: &mut MockStaged) {
            self.compile_fs_calls += 1;
            let id = self.alloc();
            self.live_shaders.push(id);
            staged.fs = Some(id);
        }

        fn link(&mut self, staged: &mut MockStaged) {
            self.link_calls += 1;
            let id = self.alloc();
            self.live_programs.push(id);
            staged.prog = Some(id);
        }

        fn finalize(&mut self, staged: &mut MockStaged) -> Result<MockProg, String> {
            self.finalize_calls += 1;
            if let Some(vs) = staged.vs.take() {
                self.live_shaders.retain(|&s| s != vs);
            }
            if let Some(fs) = staged.fs.take() {
                self.live_shaders.retain(|&s| s != fs);
            }
            let prog = staged.prog.take().expect("linked before finalize");
            if self.fail_finalize_keys.contains(&staged.key) {
                self.live_programs.retain(|&p| p != prog);
                staged.finalized = true;
                return Err("driver rejected shader".into());
            }
            let handle = MockProg(prog);
            self.cache.insert(staged.key, handle);
            staged.finalized = true;
            Ok(handle)
        }

        fn abort_staged(&mut self, staged: &mut MockStaged) {
            if staged.finalized {
                return;
            }
            if let Some(vs) = staged.vs.take() {
                self.live_shaders.retain(|&s| s != vs);
            }
            if let Some(fs) = staged.fs.take() {
                self.live_shaders.retain(|&s| s != fs);
            }
            if let Some(prog) = staged.prog.take() {
                self.live_programs.retain(|&p| p != prog);
            }
            staged.finalized = true;
        }

        fn create_pipeline_cached(&mut self, vs_src: &str, fs_src: &str) -> MockProg {
            let key = GlProgramKey::from_sources(vs_src, fs_src);
            if let Some(&cached) = self.cache.get(&key) {
                return cached;
            }
            let mut staged = MockStaged { key, vs: None, fs: None, prog: None, finalized: false };
            self.compile_vs(&mut staged);
            self.compile_fs(&mut staged);
            self.link(&mut staged);
            self.finalize(&mut staged).expect("sync compile succeeds")
        }
    }

    #[test]
    fn staggered_warmup_deduplicates_and_subsequent_pipelines_compile_zero_times() {
        let mut gl = MockGlDriver::default();
        let windfoil = ("vs_windfoil", "fs_windfoil");
        let compact = ("vs_compact", "fs_compact");
        let unfaded = ("vs_unfaded", "fs_unfaded");

        // Duplicate Windfoil entry in the same batch must be deduplicated cleanly.
        let batch = filter_uncached_batch(
            &gl.cache,
            [windfoil, compact, windfoil, unfaded]
                .into_iter()
                .map(|(v, f)| (GlProgramKey::from_sources(v, f), (v, f))),
        );
        assert_eq!(batch.len(), 3);

        let ops = plan_staggered_ops(batch.len());
        // 3 programs * (CompileVs + CompileFs + Link) + 1 Settle + 3 Finalize = 13 turns.
        assert_eq!(ops.len(), 13);
        assert_eq!(ops[9], StaggeredWarmOp::Settle);
        // All submissions precede any Finalize call.
        assert!(ops[..9].iter().all(|op| !matches!(op, StaggeredWarmOp::Finalize(_))));
        assert!(ops[10..].iter().all(|op| matches!(op, StaggeredWarmOp::Finalize(_))));

        let mut staged: Vec<MockStaged> = batch
            .iter()
            .map(|&(key, _)| MockStaged { key, vs: None, fs: None, prog: None, finalized: false })
            .collect();
        for op in ops {
            match op {
                StaggeredWarmOp::CompileVs(i) => gl.compile_vs(&mut staged[i]),
                StaggeredWarmOp::CompileFs(i) => gl.compile_fs(&mut staged[i]),
                StaggeredWarmOp::Link(i) => gl.link(&mut staged[i]),
                StaggeredWarmOp::Settle => {}
                StaggeredWarmOp::Finalize(i) => {
                    gl.finalize(&mut staged[i]).expect("warm program succeeds");
                }
            }
        }
        assert_eq!((gl.compile_vs_calls, gl.compile_fs_calls, gl.link_calls, gl.finalize_calls), (3, 3, 3, 3));
        assert!(gl.live_shaders.is_empty(), "shaders must be deleted after finalize");
        assert_eq!(gl.live_programs.len(), 3);

        // Subsequent Renderer::try_new (Rgba8UnormSrgb), FillPass (R8Unorm), extra format
        // (Rgba8Unorm), PlusLighter, and CompactGlyph (format + layer_format) hit cache with
        // ZERO additional compiles or links.
        let p_uber = gl.create_pipeline_cached(windfoil.0, windfoil.1);
        let p_fill = gl.create_pipeline_cached(windfoil.0, windfoil.1);
        let p_layer = gl.create_pipeline_cached(windfoil.0, windfoil.1);
        let p_compact_a = gl.create_pipeline_cached(compact.0, compact.1);
        let p_compact_b = gl.create_pipeline_cached(compact.0, compact.1);
        let p_unfaded = gl.create_pipeline_cached(unfaded.0, unfaded.1);
        assert_eq!(p_uber, p_fill);
        assert_eq!(p_uber, p_layer);
        assert_eq!(p_compact_a, p_compact_b);
        assert_ne!(p_uber, p_compact_a);
        assert_ne!(p_compact_a, p_unfaded);
        assert_eq!((gl.compile_vs_calls, gl.compile_fs_calls, gl.link_calls, gl.finalize_calls), (3, 3, 3, 3));

        // Re-running filter_uncached_batch for the same shaders schedules zero turns.
        let second_batch = filter_uncached_batch(
            &gl.cache,
            [windfoil, compact, unfaded]
                .into_iter()
                .map(|(v, f)| (GlProgramKey::from_sources(v, f), (v, f))),
        );
        assert!(second_batch.is_empty());
        assert!(plan_staggered_ops(second_batch.len()).is_empty());
    }

    #[test]
    fn staggered_warmup_windfoil_rejection_falls_back_to_classic_without_poisoning_cache() {
        let mut gl = MockGlDriver::default();
        let wf_key = GlProgramKey::from_sources("vs_windfoil", "fs_windfoil");
        let cl_key = GlProgramKey::from_sources("vs_classic", "fs_classic");
        gl.fail_finalize_keys.push(wf_key);

        let mut wf = MockStaged { key: wf_key, vs: None, fs: None, prog: None, finalized: false };
        gl.compile_vs(&mut wf);
        gl.compile_fs(&mut wf);
        gl.link(&mut wf);
        assert!(gl.finalize(&mut wf).is_err());
        assert!(!gl.cache.contains(&wf_key), "rejected Windfoil must not enter program cache");
        assert!(gl.live_shaders.is_empty() && gl.live_programs.is_empty());

        // Fallback to Classic succeeds and caches cleanly.
        let mut cl = MockStaged { key: cl_key, vs: None, fs: None, prog: None, finalized: false };
        gl.compile_vs(&mut cl);
        gl.compile_fs(&mut cl);
        gl.link(&mut cl);
        let cl_prog = gl.finalize(&mut cl).expect("Classic fallback succeeds");
        assert_eq!(gl.cache.get(&cl_key), Some(&cl_prog));
        assert_eq!(gl.create_pipeline_cached("vs_classic", "fs_classic"), cl_prog);
        assert_eq!(gl.link_calls, 2, "only 1 Windfoil attempt + 1 Classic fallback, 0 double-compile");
    }

    #[test]
    fn staggered_warmup_abort_mid_flight_cleans_up_every_partial_gl_resource() {
        let mut gl = MockGlDriver::default();
        let keys = [
            GlProgramKey::from_sources("vs_0", "fs_0"),
            GlProgramKey::from_sources("vs_1", "fs_1"),
        ];
        let ops = plan_staggered_ops(keys.len());

        // Abort after step 4 (program 0 linked, program 1 only VS compiled): every shader/program
        // must be deleted with zero leaks and zero cache entries.
        let mut staged: Vec<MockStaged> = keys
            .iter()
            .map(|&key| MockStaged { key, vs: None, fs: None, prog: None, finalized: false })
            .collect();
        for &op in &ops[..4] {
            match op {
                StaggeredWarmOp::CompileVs(i) => gl.compile_vs(&mut staged[i]),
                StaggeredWarmOp::CompileFs(i) => gl.compile_fs(&mut staged[i]),
                StaggeredWarmOp::Link(i) => gl.link(&mut staged[i]),
                StaggeredWarmOp::Settle | StaggeredWarmOp::Finalize(_) => {}
            }
        }
        assert!(!gl.live_shaders.is_empty() && !gl.live_programs.is_empty());
        for s in &mut staged {
            gl.abort_staged(s);
        }
        assert!(gl.live_shaders.is_empty(), "aborted shaders leaked: {:?}", gl.live_shaders);
        assert!(gl.live_programs.is_empty(), "aborted programs leaked: {:?}", gl.live_programs);
        assert!(gl.cache.is_empty());
    }
}
