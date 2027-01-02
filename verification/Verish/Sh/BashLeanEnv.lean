import BashLean.OS.Env
import BashLean.OS.Precondition

/-!
# BashLean OS environment bridge

Verish's own startup model in `Verish.OS.EnvModel` is a separate,
decidable watchlist over a snapshot of its own shape. The generic
environment model lives in the pinned `bashlean` dependency: an ordered
`environ` list with first-wins lookup, `hookDirty` for the `libc`/`ld.so`
and Bash startup hooks, `Ready`/`Captures`/`checkEnvPrecondition` over a
world, and the first-hit characterization of `PATH` lookup.

This module re-exports those theorems behind Verish names, exactly as
`Verish.Sh.BashLeanSyntax` does for the syntax projections, so Verish
statements about startup checks can cite the shared formalization instead
of restating it. The dependency is built from its own pinned revision and
audited by its own trust-base gate; the wrappers below add no new axioms,
no environment stripping and no per-command table. A passing Verish
startup check is stated through the upstream `checkEnvPrecondition` on a
capturing snapshot, which `snapshot_sound` lifts to semantic `Ready` and
`evalWorldOS_no_hijack` turns into the absence of hijack events.
-/
namespace Verish.Sh.BashLeanEnv

open BashLean.OS

/-- Setting a variable then reading it back returns the new value,
first occurrence wins. -/
theorem envLookup_set_same (env : Env) (name val : String) :
    Env.lookup (Env.set env name val) name = some val :=
  Env.lookup_set_same env name val

/-- A clean hook names only trusted paths, in every field of a list. -/
theorem hookDirty_false_paths {p : Policy} {name val : String}
    (hook : name ∈ hookVars) (set : val ≠ "") (clean : hookDirty p name val = false) :
    expands val = false ∧
      ∀ path ∈ hookPaths name val, underRoot p.trustedRoots path = true :=
  BashLean.OS.hookDirty_false_paths hook set clean

/-- A dirty variable in the environment appears in `dirtyVars`. -/
theorem mem_dirtyVars (p : Policy) : ∀ (env : Env) (kv : String × String),
    kv ∈ env → hookDirty p kv.1 kv.2 = true → kv.1 ∈ dirtyVars p env :=
  BashLean.OS.mem_dirtyVars p

/-- The environment has no dirty variable exactly when every entry is clean. -/
theorem dirtyVars_nil_iff (p : Policy) : ∀ (env : Env),
    dirtyVars p env = [] ↔ ∀ kv ∈ env, hookDirty p kv.1 kv.2 = false :=
  BashLean.OS.dirtyVars_nil_iff p

/-- A trusted path extends some root by whole components, none of them `..`. -/
theorem underRoot_sound {roots : List String} {val : String}
    (h : underRoot roots val = true) :
    isAbsolute val = true ∧ ".." ∉ rootSegs val ∧
      ∃ r ∈ roots, isAbsolute r = true ∧ ∃ rest, rootSegs val = rootSegs r ++ rest :=
  BashLean.OS.underRoot_sound h

/-- A slash bypasses `PATH` even when the direct lookup fails. -/
theorem pathLookup_of_slash {w : World} {env : Env} {cmd : String}
    (slash : cmd.contains '/' = true) :
    w.pathLookup env cmd = (w.executable cmd).toOption.map (cmd, ·) :=
  World.pathLookup_of_slash slash

/-- The successful `PATH` component is preceded only by failed probes. -/
theorem pathLookup_eq_some_iff {w : World} {env : Env} {cmd path : String}
    {id : ImageIdentity} (bare : cmd.contains '/' = false) :
    w.pathLookup env cmd = some (path, id) ↔
      ∃ before dir after, pathDirs env = before ++ dir :: after ∧
        candidate dir cmd = path ∧ w.executable (candidate dir cmd) = .ok id ∧
        ∀ d ∈ before, w.hasExec d cmd = false :=
  World.pathLookup_eq_some_iff bare

/-- `PATH` lookup fails exactly when every directory fails to provide the command. -/
theorem pathLookup_eq_none_iff {w : World} {env : Env} {cmd : String}
    (bare : cmd.contains '/' = false) :
    w.pathLookup env cmd = none ↔ ∀ d ∈ pathDirs env, w.hasExec d cmd = false :=
  World.pathLookup_eq_none_iff bare

/-- A successful lookup names a loaded image. -/
theorem executable_of_pathLookup {w : World} {env : Env} {cmd path : String}
    {id : ImageIdentity} (hit : w.pathLookup env cmd = some (path, id)) :
    w.executable path = .ok id :=
  World.executable_of_pathLookup hit

/-- The `PATH` directories of the startup search environment are the
world's startup `PATH` directories, including the built-in default. -/
theorem pathDirs_startupSearchEnv (w : World) :
    pathDirs w.startupSearchEnv = w.startupPathDirs :=
  World.pathDirs_startupSearchEnv w

/-- A passing decidable precondition on a capturing snapshot witnesses
semantic readiness of the world. -/
theorem snapshot_sound (p : Policy) (s : LiveEnvSnapshot) (w : World)
    (hcap : Captures s w) (hcheck : checkEnvPrecondition s p = true) :
    Ready p w :=
  BashLean.OS.snapshot_sound p s w hcap hcheck

/-- A successful bare-name startup lookup splits the search path at its
first hit, and every writable entry through that hit is trusted. -/
theorem startup_lookup_trusted {s : LiveEnvSnapshot} {w : World} {p : Policy}
    {cmd path : String} {id : ImageIdentity} (capture : Captures s w)
    (check : checkEnvPrecondition s p = true) (bare : cmd.contains '/' = false)
    (hit : w.pathLookup w.startupSearchEnv cmd = some (path, id)) :
    ∃ before dir after, w.startupPathDirs = before ++ dir :: after ∧
      candidate dir cmd = path ∧ w.executable path = .ok id ∧
      (∀ d ∈ before, w.hasExec d cmd = false) ∧
      ∀ d ∈ before ++ [dir], w.writable d = true → trustedDir p d = true :=
  BashLean.OS.startup_lookup_trusted capture check bare hit

/-- No dirty variables means no startup-hook events. -/
theorem hookEvents_nil (p : Policy) : ∀ (env : Env),
    dirtyVars p env = [] → hookEvents p env = [] :=
  BashLean.OS.hookEvents_nil p

/-- All trusted directories means no executable-hijack events. -/
theorem pathEvents_nil (p : Policy) : ∀ (dirs : List String),
    dirs.all (fun d => trustedDir p d) = true → pathEvents p dirs = [] :=
  BashLean.OS.pathEvents_nil p

/-- With a passing precondition, the snapshot's startup sequence emits no
hijack event. -/
theorem evalOS_no_hijack (p : Policy) (s : LiveEnvSnapshot)
    (hcheck : checkEnvPrecondition s p = true) :
    ∀ e ∈ evalOS p s, isHijack e = false :=
  BashLean.OS.evalOS_no_hijack p s hcheck

/-- A captured snapshot passing the precondition implies the world's
startup sequence emits no hijack event. -/
theorem evalWorldOS_no_hijack (p : Policy) (s : LiveEnvSnapshot) (w : World)
    (hcap : Captures s w) (hcheck : checkEnvPrecondition s p = true) :
    ∀ e ∈ evalWorldOS p w, isHijack e = false :=
  BashLean.OS.evalWorldOS_no_hijack p s w hcap hcheck

/-! ### Witnesses: clean accepted, dirty rejected -/

/-- The clean upstream snapshot passes the precondition. -/
theorem clean_accepted : checkEnvPrecondition snapClean policyUsr = true :=
  BashLean.OS.clean_accepted

/-- The clean upstream snapshot emits no startup events. -/
theorem clean_evalOS : evalOS policyUsr snapClean = [] :=
  BashLean.OS.clean_evalOS

/-- A dirty `LD_PRELOAD` hook makes its snapshot fail the precondition. -/
theorem ldPreload_rejected : checkEnvPrecondition snapLD policyUsr = false :=
  BashLean.OS.ldPreload_rejected

/-- A dirty `LD_PRELOAD` hook emits its hijack event. -/
theorem ldPreload_hijack :
    Event.hookEvent "LD_PRELOAD" ∈ evalOS policyUsr snapLD :=
  BashLean.OS.ldPreload_hijack

/-- A dirty `BASH_ENV` hook makes its snapshot fail the precondition. -/
theorem bashEnv_rejected : checkEnvPrecondition snapBashEnv policyUsr = false :=
  BashLean.OS.bashEnv_rejected

/-- A dirty `BASH_ENV` hook emits its hijack event. -/
theorem bashEnv_hijack :
    Event.hookEvent "BASH_ENV" ∈ evalOS policyUsr snapBashEnv :=
  BashLean.OS.bashEnv_hijack

/-- Spellings sharing the text of a trusted root but naming, searching or
executing outside it are all untrusted. -/
theorem prefix_spellings_untrusted :
    (["/usr-evil/a.so", "/usr/../tmp/a.so", "/usr/lib/a.so:/tmp/b.so",
        "/usr/lib/a.so /tmp/b.so"].all fun v =>
      !hookTrusted policyUsr "LD_PRELOAD" v) = true ∧
    (["/usr/lib:", "/usr/lib;/tmp"].all fun v =>
      !hookTrusted policyUsr "LD_LIBRARY_PATH" v) = true ∧
    (["/usr/$(id)", "/usr/`id`", "/usr/$X"].all fun v =>
      !hookTrusted policyUsr "BASH_ENV" v) = true ∧
    (["/usr-evil/bin", "/usr/../tmp", "usr", ""].all fun d =>
      !trustedDir policyUsr d) = true :=
  BashLean.OS.prefix_spellings_untrusted

/-- Real lists under a trusted root stay usable. -/
theorem trusted_spellings_accepted :
    hookTrusted policyUsr "LD_PRELOAD" ":/usr/lib/a.so /usr//lib/./b.so" = true ∧
    hookTrusted policyUsr "LD_LIBRARY_PATH" "/usr/lib:/usr/local/lib" = true ∧
    hookTrusted policyUsr "BASH_ENV" "/usr/share/my env.sh" = true ∧
    trustedDir policyUsr "/usr" = true ∧ trustedDir policyUsr "/usr/bin/" = true :=
  BashLean.OS.trusted_spellings_accepted

/-- The clean world is semantically ready. -/
theorem worldClean_ready : Ready policyUsr worldClean :=
  BashLean.OS.worldClean_ready

/-- The clean world emits no startup events. -/
theorem worldClean_evalWorldOS : evalWorldOS policyUsr worldClean = [] :=
  BashLean.OS.worldClean_evalWorldOS

/-- A capturing snapshot of a world with a writable untrusted `PATH`
directory never passes the precondition. -/
theorem worldWritablePath_rejects :
    ∀ s, Captures s worldWritablePath →
      checkEnvPrecondition s policyUsr = false :=
  BashLean.OS.worldWritablePath_rejects

/-- A world with a writable untrusted `PATH` directory is not ready. -/
theorem worldWritablePath_not_ready : ¬ Ready policyUsr worldWritablePath :=
  BashLean.OS.worldWritablePath_not_ready

/-- A dirty `LD_PRELOAD` world is not ready, emits its hook event, and
every capturing snapshot fails the precondition. -/
theorem worldLD_hijack_rejected :
    ¬ Ready policyUsr worldLD ∧
      Event.hookEvent "LD_PRELOAD" ∈ evalWorldOS policyUsr worldLD ∧
      (∀ s, Captures s worldLD →
        checkEnvPrecondition s policyUsr = false) :=
  BashLean.OS.worldLD_hijack_rejected

/-- A dirty `BASH_ENV` world is not ready, emits its hook event, and
every capturing snapshot fails the precondition. -/
theorem worldBashEnv_hijack_rejected :
    ¬ Ready policyUsr worldBashEnv ∧
      Event.hookEvent "BASH_ENV" ∈ evalWorldOS policyUsr worldBashEnv ∧
      (∀ s, Captures s worldBashEnv →
        checkEnvPrecondition s policyUsr = false) :=
  BashLean.OS.worldBashEnv_hijack_rejected

/-- Starting without `PATH` is rejected when the built-in path searches a
writable current directory, whatever roots the policy trusts. -/
theorem absent_path_rejected {w : World} {s : LiveEnvSnapshot} (p : Policy)
    (absent : Env.lookup w.environ "PATH" = none)
    (searched : "." ∈ splitChar ':' w.defaultPath) (writable : w.writable "." = true)
    (hcap : Captures s w) : checkEnvPrecondition s p = false :=
  BashLean.OS.absent_path_rejected p absent searched writable hcap

/-- The upstream built-in path searches the current directory. -/
theorem default_path_searches_cwd : "." ∈ splitChar ':' ({} : World).defaultPath :=
  BashLean.OS.default_path_searches_cwd

/-! ### Verish-side consequences -/

/-- A hook variable with a non-empty value naming only untrusted paths is
dirty. This is the generic hook rule, with no per-variable table. -/
theorem hookDirty_of_untrusted {p : Policy} {name val : String}
    (hook : name ∈ hookVars) (set : val ≠ "") (untrusted : hookTrusted p name val = false) :
    hookDirty p name val = true := by
  simp [hookDirty, hook, set, untrusted]

/-- Any snapshot containing a dirty variable fails the precondition,
whatever its writable directories are. -/
theorem checkEnvPrecondition_false_of_dirty {p : Policy} {s : LiveEnvSnapshot}
    {name val : String} (mem : (name, val) ∈ s.environ)
    (dirty : hookDirty p name val = true) :
    checkEnvPrecondition s p = false := by
  have hmem : name ∈ dirtyVars p s.environ := mem_dirtyVars p s.environ (name, val) mem dirty
  unfold checkEnvPrecondition
  cases h : dirtyVars p s.environ with
  | nil =>
      rw [h] at hmem
      simp at hmem
  | cons _ _ => simp

/-- The clean world emits no hijack event. -/
theorem worldClean_no_hijack :
    ∀ e ∈ evalWorldOS policyUsr worldClean, isHijack e = false := by
  intro e he
  rw [worldClean_evalWorldOS] at he
  simp at he

/-- The dirty `LD_PRELOAD` world emits its hook event. -/
theorem worldLD_hook_event :
    Event.hookEvent "LD_PRELOAD" ∈ evalWorldOS policyUsr worldLD :=
  worldLD_hijack_rejected.2.1

end Verish.Sh.BashLeanEnv
