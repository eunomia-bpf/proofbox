import BashLean.OS.Env
import BashLean.OS.Precondition

/-!
# BashLean OS environment bridge

The `bashlean` Lake dependency already formalizes the generic
process environment: an ordered `environ` list with first-wins
lookup, startup-hook dirtiness (`LD_*`, `BASH_ENV`, `ENV`,
`BASH_FUNC_*`), the `Ready` predicate over a world, the decidable
`checkEnvPrecondition` on a captured snapshot, and the `World`
PATH first-hit characterization. This module re-exports those
theorems behind Verish names, following `Verish.Sh.BashLeanSyntax`,
so startup checks can cite the shared formalization instead of
restating it. The theorems below add no new axioms and no new
Lake dependency.

Unlike a blanket empty-environment rule, `hookDirty` accepts a hook
variable whose every named path lies under a trusted root: the
environment is checked at startup, not stripped.
-/
namespace Verish.Sh.BashLeanEnv

open BashLean.OS BashLean.PosixFS

/-- Setting a variable makes the new value the first lookup result,
even when the name was already present. -/
theorem lookup_set_same (env : Env) (name val : String) :
    Env.lookup (Env.set env name val) name = some val :=
  Env.lookup_set_same env name val

/-- A variable is dirty only when it selects a startup hook with a
non-empty value naming a path outside the trusted roots, or when it
is an exported `BASH_FUNC_*` that the policy does not allow. -/
theorem hookDirty_is (p : Policy) (name val : String) :
    hookDirty p name val =
      ((hookVars.contains name && val ≠ "" && !hookTrusted p name val) ||
        (name.startsWith "BASH_FUNC_" && val ≠ "" && !p.allowBashFunc)) :=
  rfl

/-- A clean hook variable names only trusted paths, in every field
of a list, and expands no shell or loader variable. -/
theorem hookDirty_false_paths {p : Policy} {name val : String}
    (hook : name ∈ hookVars) (set : val ≠ "") (clean : hookDirty p name val = false) :
    expands val = false ∧
      ∀ path ∈ hookPaths name val, underRoot p.trustedRoots path = true :=
  BashLean.OS.hookDirty_false_paths hook set clean

/-- A snapshot whose recorded dirty variables are empty is clean
exactly when every recorded entry is clean. -/
theorem dirtyVars_nil_iff (p : Policy) (env : Env) :
    dirtyVars p env = [] ↔ ∀ kv ∈ env, hookDirty p kv.1 kv.2 = false :=
  BashLean.OS.dirtyVars_nil_iff p env

/-- A passing decidable precondition on a faithful snapshot
witnesses semantic readiness of the world: no dirty startup hook
in the world's environment, and every writable `PATH` directory of
the world under a trusted root. -/
theorem snapshot_sound (p : Policy) (s : LiveEnvSnapshot) (w : World)
    (hcap : Captures s w) (hcheck : checkEnvPrecondition s p = true) :
    Ready p w :=
  BashLean.OS.snapshot_sound p s w hcap hcheck

/-- A passing precondition implies the world's startup sequence
emits no hijack event: no hook event and no untrusted executable
event for a writable `PATH` directory. -/
theorem evalWorldOS_no_hijack (p : Policy) (s : LiveEnvSnapshot) (w : World)
    (hcap : Captures s w) (hcheck : checkEnvPrecondition s p = true) :
    ∀ e ∈ evalWorldOS p w, isHijack e = false :=
  BashLean.OS.evalWorldOS_no_hijack p s w hcap hcheck

/-- A successful bare-name PATH lookup splits the search path at
its first hit; with a faithful passing snapshot, each writable
entry through that hit has a trusted spelling. -/
theorem startup_lookup_trusted {s : LiveEnvSnapshot} {w : World} {p : Policy}
    {cmd path : String} {id : ImageIdentity} (capture : Captures s w)
    (check : checkEnvPrecondition s p = true) (bare : cmd.contains '/' = false)
    (hit : w.pathLookup w.startupSearchEnv cmd = some (path, id)) :
    ∃ before dir after, w.startupPathDirs = before ++ dir :: after ∧
      candidate dir cmd = path ∧ w.executable path = .ok id ∧
      (∀ d ∈ before, w.hasExec d cmd = false) ∧
      ∀ d ∈ before ++ [dir], w.writable d = true → trustedDir p d = true :=
  BashLean.OS.startup_lookup_trusted capture check bare hit

/-- A slash in the command name bypasses PATH search entirely: the
lookup is the direct executable check on that path. -/
theorem pathLookup_of_slash {w : World} {env : Env} {cmd : String}
    (slash : cmd.contains '/' = true) :
    w.pathLookup env cmd = (w.executable cmd).toOption.map (cmd, ·) :=
  World.pathLookup_of_slash slash

/-- A successful bare-name lookup is a first hit: the preceding
directories are all failed probes, the hit directory yields the
returned image, and no earlier directory is executable. -/
theorem pathLookup_eq_some_iff {w : World} {env : Env} {cmd path : String}
    {id : ImageIdentity} (bare : cmd.contains '/' = false) :
    w.pathLookup env cmd = some (path, id) ↔
      ∃ before dir after, pathDirs env = before ++ dir :: after ∧
        candidate dir cmd = path ∧ w.executable (candidate dir cmd) = .ok id ∧
        ∀ d ∈ before, w.hasExec d cmd = false :=
  World.pathLookup_eq_some_iff bare

/-- A failed bare-name lookup means no `PATH` directory is
executable for the command. -/
theorem pathLookup_eq_none_iff {w : World} {env : Env} {cmd : String}
    (bare : cmd.contains '/' = false) :
    w.pathLookup env cmd = none ↔ ∀ d ∈ pathDirs env, w.hasExec d cmd = false :=
  World.pathLookup_eq_none_iff bare

/-- A successful lookup loads exactly the image the executable
check returns for the returned path. -/
theorem executable_of_pathLookup {w : World} {env : Env} {cmd path : String}
    {id : ImageIdentity} (hit : w.pathLookup env cmd = some (path, id)) :
    w.executable path = .ok id :=
  World.executable_of_pathLookup hit

/-! ### Paired witnesses

One trusted-root policy, three snapshots, and one writable-`PATH`
world. The clean snapshot is accepted and emits no event; a dirty
`LD_PRELOAD` hook and a writable untrusted `PATH` directory are
each rejected and each emit a hijack event. -/

/-- Trusted-root policy used by the witnesses: only `/usr`. -/
def usrPolicy : Policy := { trustedRoots := ["/usr"] }

/-- Clean snapshot: no hooks and only a trusted directory. -/
def cleanSnap : LiveEnvSnapshot :=
  { environ := [], writableDirs := ["/usr/local/bin"] }

theorem cleanSnap_accepted :
    checkEnvPrecondition cleanSnap usrPolicy = true := by
  show checkEnvPrecondition cleanSnap { trustedRoots := ["/usr"] } = true
  decide

theorem cleanSnap_no_events :
    evalOS usrPolicy cleanSnap = [] := by
  show evalOS { trustedRoots := ["/usr"] } cleanSnap = []
  decide

/-- Dirty `LD_PRELOAD` snapshot: a hook naming a path outside the
trusted roots. -/
def preloadSnap : LiveEnvSnapshot :=
  { environ := [("PATH", "/usr/bin"), ("LD_PRELOAD", "/tmp/evil.so")],
    writableDirs := [] }

theorem preload_dirty :
    hookDirty usrPolicy "LD_PRELOAD" "/tmp/evil.so" = true := by
  have untrusted : hookTrusted usrPolicy "LD_PRELOAD" "/tmp/evil.so" = false := by
    decide
  simp [hookDirty, hookVars, untrusted]

theorem preload_rejected :
    checkEnvPrecondition preloadSnap usrPolicy = false := by
  have hpath : hookDirty usrPolicy "PATH" "/usr/bin" = false := by
    unfold hookDirty
    simp [hookVars, usrPolicy]
  simp [checkEnvPrecondition, preloadSnap, dirtyVars, hpath, preload_dirty]

theorem preload_hijack :
    Event.hookEvent "LD_PRELOAD" ∈ evalOS usrPolicy preloadSnap := by
  simp [evalOS, hookEvents, preloadSnap]
  have hpath : hookDirty usrPolicy "PATH" "/usr/bin" = false := by
    unfold hookDirty
    simp [hookVars, usrPolicy]
  simp [hpath, preload_dirty]

/-- The dependency's world whose only `PATH` directory, `/tmp`, is
writable by the shell's process: a first-hit probe there can load
anything placed in it. -/
def writablePathWorld : World := BashLean.OS.worldWritablePath

theorem writablePathWorld_dirs :
    writablePathWorld.writablePathDirs = ["/tmp"] :=
  BashLean.OS.worldWritablePath_dirs

/-- A snapshot faithfully capturing that world is rejected: its
only writable `PATH` directory is outside the trusted roots. -/
def writablePathSnap : LiveEnvSnapshot :=
  { environ := writablePathWorld.environ, writableDirs := ["/tmp"] }

theorem writablePathSnap_captures :
    Captures writablePathSnap writablePathWorld := by
  refine ⟨rfl, ?_⟩
  rw [writablePathWorld_dirs]
  intro d
  simp [writablePathSnap]

theorem writablePath_rejected :
    checkEnvPrecondition writablePathSnap usrPolicy = false := by
  have hpath : hookDirty usrPolicy "PATH" "/tmp" = false := by
    unfold hookDirty
    simp [hookVars, usrPolicy]
  simp [checkEnvPrecondition, writablePathSnap,
    show trustedDir usrPolicy "/tmp" = false by decide]

theorem writablePath_hijack :
    Event.execEvent "/tmp" ∈ evalWorldOS usrPolicy writablePathWorld := by
  have hpath : hookDirty usrPolicy "PATH" "/tmp" = false := by
    unfold hookDirty
    simp [hookVars, usrPolicy]
  have htr : trustedDir usrPolicy "/tmp" = false := by decide
  simp only [evalWorldOS, writablePathWorld_dirs]
  simp [pathEvents, writablePathWorld, htr]

#guard Env.lookup (Env.set [("PATH", "/bin")] "PATH" "/usr/bin") "PATH" = some "/usr/bin"
#guard hookDirty usrPolicy "LD_PRELOAD" "/usr/lib/a.so" = false
#guard hookDirty usrPolicy "LD_PRELOAD" "/tmp/evil.so" = true

end Verish.Sh.BashLeanEnv
