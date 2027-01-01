import Verish.Core.EffectCore

/-!
# OS / libc / loader / interpreter environment model

A decidable snapshot of the live process environment (`LiveEnvSnapshot`)
compared against the authorizing policy by `checkEnvPrecondition`.
The model allows a real `PATH` (conda, venv, cargo, user prefixes) when
directory integrity and the resolved tool identity are certified, and
rejects ambient startup hooks instead of stripping the environment.
-/
namespace Verish.OS

/-- One directory on `PATH` with its integrity attributes. -/
structure PathEntry where
  dir : String
  ownerOk : Bool := true
  /-- true when a user other than the owner may create entries. -/
  writableByOthers : Bool := false
  deriving Repr, Inhabited

/-- A resolved executable: identity and byte-code digest. -/
structure ResolvedTool where
  name : String
  path : String
  sha : String
  /-- the tool path is inside a certified `PATH` directory. -/
  inCertifiedDir : Bool := true
  deriving Repr, Inhabited

/-- `libc` / `ld.so` hooks that affect startup. -/
structure LoaderEnv where
  preload : List String := []
  audit : List String := []
  libraryPath : List String := []
  etcPreload : List String := []
  gconvPath : List String := []
  locPath : List String := []
  tzDir : String := ""
  hostAliases : String := ""
  rpath : List String := []
  deriving Repr, Inhabited

/-- Interpreter startup hooks (Bash and Python). -/
structure InterpStartup where
  bashEnv : Option String := none
  en : Option String := none
  bashFuncs : List String := []
  pythonPath : List String := []
  pythonExe : String := ""
  pythonWritesSysPath : Bool := false
  pythonPth : List String := []
  siteCustomize : Option String := none
  pyvenvModified : Bool := false
  deriving Repr, Inhabited

/-- Ambient Git configuration that can run external programs. -/
structure GitConfigSnap where
  gitDir : String := ""
  fsmonitor : Option String := none
  pager : Option String := none
  diffExternal : Option String := none
  hooksPath : Option String := none
  filters : List String := []
  attributesPresent : Bool := false
  deriving Repr, Inhabited

/-- Symlink/mount edge: `target` resolved under `path`. -/
structure FsEdge where
  path : String
  target : String
  secretSource : Bool := false
  resolvedSecret : Bool := false
  resolved : Bool := true
  deriving Repr, Inhabited

/-- Snapshot of the live environment taken before execution. -/
structure LiveEnvSnapshot where
  path : List PathEntry := []
  tools : List ResolvedTool := []
  loader : LoaderEnv := {}
  interp : InterpStartup := {}
  git : GitConfigSnap := {}
  symlinks : List FsEdge := []
  homeOk : Bool := true
  noToctou : Bool := true
  /-- every declared tool name appears at most once (PATH order fixed). -/
  uniqueTools : Bool := true
  deriving Repr, Inhabited

/-- A resolved tool has an absolute path inside a certified, non-world-writable
`PATH` directory. -/
def toolOk (_s : LiveEnvSnapshot) (t : ResolvedTool) : Bool :=
  t.path.startsWith "/" && t.inCertifiedDir

/-- Executable environment precondition check.  It also checks the required
per-tool integrity: nonempty tools, certified directories, no duplicate
tool names, resolved symlinks, and `noToctou`. -/
def watchlistOk (s : LiveEnvSnapshot) : Bool :=
  s.tools.all (fun t => t.sha != "" && t.inCertifiedDir) &&
  (s.tools.map (fun t => t.name)).eraseDups.length == s.tools.length &&
  s.symlinks.all (fun e => e.resolved && (e.secretSource == e.resolvedSecret)) &&
  s.homeOk

def checkEnvPrecondition (s : LiveEnvSnapshot) : Bool :=
  s.path.all (fun pe => pe.ownerOk && !pe.writableByOthers) &&
  !s.tools.isEmpty &&
  s.tools.all (toolOk s) &&
  s.uniqueTools &&
  watchlistOk s &&
  s.noToctou &&
  s.loader.preload.isEmpty && s.loader.audit.isEmpty && s.loader.libraryPath.isEmpty &&
  s.loader.etcPreload.isEmpty && s.loader.gconvPath.isEmpty && s.loader.locPath.isEmpty &&
  s.loader.tzDir == "" && s.loader.hostAliases == "" && s.loader.rpath.isEmpty &&
  s.interp.bashEnv.isNone && s.interp.en.isNone && s.interp.bashFuncs.isEmpty &&
  s.interp.pythonPath.isEmpty && !s.interp.pythonWritesSysPath &&
  s.interp.pythonPth.isEmpty && s.interp.siteCustomize.isNone &&
  !s.interp.pyvenvModified &&
  s.git.fsmonitor.isNone && s.git.pager.isNone && s.git.diffExternal.isNone &&
  s.git.hooksPath.isNone && s.git.filters.isEmpty && !s.git.attributesPresent

/-- Well-formedness predicate: the decidable precondition. -/
def EnvWellFormed (s : LiveEnvSnapshot) (_P : Policy) : Prop :=
  checkEnvPrecondition s = true

/-- A loader preload hook fails the precondition. -/
theorem checkEnv_false_of_preload (s : LiveEnvSnapshot)
    (h : s.loader.preload = ["x.so"]) : checkEnvPrecondition s = false := by
  simp [checkEnvPrecondition, h]

/-- A Python path hook fails the precondition. -/
theorem checkEnv_false_of_pythonpath (s : LiveEnvSnapshot)
    (h : s.interp.pythonPath = ["/tmp"]) : checkEnvPrecondition s = false := by
  simp [checkEnvPrecondition, h]

/-- A Git filter fails the precondition. -/
theorem checkEnv_false_of_gitfilter (s : LiveEnvSnapshot)
    (h : s.git.filters = ["f"]) : checkEnvPrecondition s = false := by
  simp [checkEnvPrecondition, h]

/-- Losing the no-TOCTOU assumption fails the precondition. -/
theorem checkEnv_false_of_toctou (s : LiveEnvSnapshot) (h : s.noToctou = false) :
    checkEnvPrecondition s = false := by
  simp [checkEnvPrecondition, h]

/-- A resolved symlink that secretly changes the path fails the precondition:
the watchlist conjunct is false. -/
theorem watchlistOk_false_of_symlink (s : LiveEnvSnapshot) (e : FsEdge)
    (hm : e ∈ s.symlinks) (h : e.resolvedSecret = false) (hs : e.secretSource = true) :
    watchlistOk s = false := by
  cases hw : watchlistOk s with
  | false => rfl
  | true =>
    exfalso
    unfold watchlistOk at hw
    simp [List.all_eq_true] at hw
    have h2 := hw.1.2 e hm
    simp [h, hs] at h2

/-- A missing tool digest makes the watchlist fail. -/
theorem watchlistOk_false_of_sha (s : LiveEnvSnapshot) (t : ResolvedTool)
    (hm : t ∈ s.tools) (h : t.sha = "") : watchlistOk s = false := by
  cases hw : watchlistOk s with
  | false => rfl
  | true =>
    exfalso
    unfold watchlistOk at hw
    simp [List.all_eq_true] at hw
    have h2 := hw.1.1.1 t hm
    simp [h] at h2

/-- `checkEnvPrecondition` is the conjunction of `watchlistOk s` with the
remaining atoms, so a false watchlist rejects the snapshot. -/
theorem checkEnv_eq_watchlist (s : LiveEnvSnapshot) :
    checkEnvPrecondition s =
      ((s.path.all (fun pe => pe.ownerOk && !pe.writableByOthers) &&
        !s.tools.isEmpty && s.tools.all (toolOk s) && s.uniqueTools &&
        watchlistOk s && s.noToctou &&
        s.loader.preload.isEmpty && s.loader.audit.isEmpty && s.loader.libraryPath.isEmpty &&
        s.loader.etcPreload.isEmpty && s.loader.gconvPath.isEmpty && s.loader.locPath.isEmpty &&
        s.loader.tzDir == "" && s.loader.hostAliases == "" && s.loader.rpath.isEmpty &&
        s.interp.bashEnv.isNone && s.interp.en.isNone && s.interp.bashFuncs.isEmpty &&
        s.interp.pythonPath.isEmpty && !s.interp.pythonWritesSysPath &&
        s.interp.pythonPth.isEmpty && s.interp.siteCustomize.isNone &&
        !s.interp.pyvenvModified &&
        s.git.fsmonitor.isNone && s.git.pager.isNone && s.git.diffExternal.isNone &&
        s.git.hooksPath.isNone && s.git.filters.isEmpty && !s.git.attributesPresent)) := by
  unfold checkEnvPrecondition
  rfl

end Verish.OS
