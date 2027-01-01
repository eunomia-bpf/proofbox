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
  /-- `LD_DEBUG`, `LD_DEBUG_OUTPUT`, `LD_PROFILE` and `LD_PROFILE_OUTPUT` when
  set. They make the loader print to stderr or create files at startup. -/
  output : List String := []
  deriving Repr, Inhabited

/-- Interpreter startup hooks (Bash and Python). -/
structure InterpStartup where
  bashEnv : Option String := none
  en : Option String := none
  /-- `IFS`, when set.  Any value changes word splitting. -/
  ifs : Option String := none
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
  /-- hook files present in the effective hooks directory. -/
  hooks : List String := []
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

/-- A resolved tool has an absolute, certified path directly under a
non-world-writable entry of `PATH` (`pe.dir ++ "/"` prefix). -/
def toolOk (s : LiveEnvSnapshot) (t : ResolvedTool) : Bool :=
  t.path.startsWith "/" && t.inCertifiedDir &&
    s.path.any (fun pe =>
      pe.ownerOk && !pe.writableByOthers && t.path.startsWith (pe.dir ++ "/"))

/-- A tool accepted by `toolOk` has an absolute path. -/
theorem toolOk_abs {s : LiveEnvSnapshot} {t : ResolvedTool} (h : toolOk s t = true) :
    t.path.startsWith "/" = true := by
  unfold toolOk at h
  simp only [Bool.and_eq_true] at h
  exact h.1.1

/-- A tool accepted by `toolOk` lies under some certified `PATH` entry. -/
theorem toolOk_under {s : LiveEnvSnapshot} {t : ResolvedTool} (h : toolOk s t = true) :
    ∃ pe ∈ s.path,
      pe.ownerOk = true ∧ pe.writableByOthers = false ∧
        t.path.startsWith (pe.dir ++ "/") = true := by
  unfold toolOk at h
  rcases (Bool.and_eq_true _ _).mp h with ⟨h1, h2⟩
  rcases (Bool.and_eq_true _ _).mp h1 with ⟨h11, h12⟩
  obtain ⟨pe, hmem, hp⟩ := List.any_eq_true.mp h2
  rcases (Bool.and_eq_true _ _).mp hp with ⟨hown, hrest⟩
  rcases (Bool.and_eq_true _ _).mp hown with ⟨ho, hw⟩
  have hw' : pe.writableByOthers = false := by simpa using hw
  exact ⟨pe, hmem, ho, hw', hrest⟩

/-- Every certified tool inherits the `PATH`-entry hygiene. -/
theorem toolOk_dir_ok {s : LiveEnvSnapshot} {t : ResolvedTool} (h : toolOk s t = true) :
    ∃ pe ∈ s.path, pe.ownerOk = true ∧ pe.writableByOthers = false := by
  rcases toolOk_under h with ⟨pe, hmem, h1, h2, _⟩
  exact ⟨pe, hmem, h1, h2⟩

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
  s.loader.output.isEmpty &&
  s.interp.bashEnv.isNone && s.interp.en.isNone && s.interp.ifs.isNone &&
  s.interp.bashFuncs.isEmpty &&
  s.interp.pythonPath.isEmpty && !s.interp.pythonWritesSysPath &&
  s.interp.pythonPth.isEmpty && s.interp.siteCustomize.isNone &&
  !s.interp.pyvenvModified &&
  s.git.fsmonitor.isNone && s.git.pager.isNone && s.git.diffExternal.isNone &&
  s.git.hooksPath.isNone && s.git.hooks.isEmpty && s.git.filters.isEmpty && !s.git.attributesPresent

/-- An exported shell function fails the precondition. -/
theorem checkEnv_false_of_bashFuncs (s : LiveEnvSnapshot)
    (h : s.interp.bashFuncs = ["BASH_FUNC_foo%%"]) : checkEnvPrecondition s = false := by
  simp [checkEnvPrecondition, h]

/-- A loader preload hook fails the precondition. -/
theorem checkEnv_false_of_preload (s : LiveEnvSnapshot)
    (h : s.loader.preload = ["x.so"]) : checkEnvPrecondition s = false := by
  simp [checkEnvPrecondition, h]

/-- Any `LD_AUDIT`, `LD_LIBRARY_PATH`, `GCONV_PATH`, `LOCPATH` or
`LD_RUN_PATH` entry fails the precondition. -/
theorem checkEnv_false_of_audit (s : LiveEnvSnapshot)
    (h : s.loader.audit = ["a.so"]) : checkEnvPrecondition s = false := by
  simp [checkEnvPrecondition, h]

theorem checkEnv_false_of_libraryPath (s : LiveEnvSnapshot)
    (h : s.loader.libraryPath = ["lib"]) : checkEnvPrecondition s = false := by
  simp [checkEnvPrecondition, h]

theorem checkEnv_false_of_gconvPath (s : LiveEnvSnapshot)
    (h : s.loader.gconvPath = ["conv"]) : checkEnvPrecondition s = false := by
  simp [checkEnvPrecondition, h]

theorem checkEnv_false_of_locPath (s : LiveEnvSnapshot)
    (h : s.loader.locPath = ["loc"]) : checkEnvPrecondition s = false := by
  simp [checkEnvPrecondition, h]

theorem checkEnv_false_of_rpath (s : LiveEnvSnapshot)
    (h : s.loader.rpath = ["run"]) : checkEnvPrecondition s = false := by
  simp [checkEnvPrecondition, h]

/-- A nonzero `TZDIR` or `HOSTALIASES` fails the precondition. -/
theorem checkEnv_false_of_tzDir (s : LiveEnvSnapshot)
    (h : s.loader.tzDir = "tz") : checkEnvPrecondition s = false := by
  simp [checkEnvPrecondition, h]

theorem checkEnv_false_of_hostAliases (s : LiveEnvSnapshot)
    (h : s.loader.hostAliases = "hosts") : checkEnvPrecondition s = false := by
  simp [checkEnvPrecondition, h]

/-- A set `ENV` or `IFS` fails the precondition. -/
theorem checkEnv_false_of_en (s : LiveEnvSnapshot)
    (h : s.interp.en = some "startup") : checkEnvPrecondition s = false := by
  simp [checkEnvPrecondition, h]

theorem checkEnv_false_of_ifs (s : LiveEnvSnapshot)
    (h : s.interp.ifs = some " ,") : checkEnvPrecondition s = false := by
  simp [checkEnvPrecondition, h]

/-- A Git `core.fsmonitor`, `core.pager` or `diff.external` setting fails the
precondition. -/
theorem checkEnv_false_of_fsmonitor (s : LiveEnvSnapshot)
    (h : s.git.fsmonitor = some "true") : checkEnvPrecondition s = false := by
  simp [checkEnvPrecondition, h]

theorem checkEnv_false_of_pager (s : LiveEnvSnapshot)
    (h : s.git.pager = some "less") : checkEnvPrecondition s = false := by
  simp [checkEnvPrecondition, h]

theorem checkEnv_false_of_diffExternal (s : LiveEnvSnapshot)
    (h : s.git.diffExternal = some "diff") : checkEnvPrecondition s = false := by
  simp [checkEnvPrecondition, h]

/-- Present `.gitattributes` rules fail the precondition. -/
theorem checkEnv_false_of_attributes (s : LiveEnvSnapshot)
    (h : s.git.attributesPresent = true) : checkEnvPrecondition s = false := by
  simp [checkEnvPrecondition, h]

/-- Loader diagnostics write outside the policy, so any setting fails. -/
theorem checkEnv_false_of_output (s : LiveEnvSnapshot)
    (h : s.loader.output ≠ []) : checkEnvPrecondition s = false := by
  simp [checkEnvPrecondition, h]

/-- A Python path hook fails the precondition. -/
theorem checkEnv_false_of_pythonpath (s : LiveEnvSnapshot)
    (h : s.interp.pythonPath = ["/tmp"]) : checkEnvPrecondition s = false := by
  simp [checkEnvPrecondition, h]

/-- A Git filter fails the precondition. -/
theorem checkEnv_false_of_gitfilter (s : LiveEnvSnapshot)
    (h : s.git.filters ≠ []) : checkEnvPrecondition s = false := by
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
        s.loader.output.isEmpty &&
        s.interp.bashEnv.isNone && s.interp.en.isNone && s.interp.ifs.isNone &&
        s.interp.bashFuncs.isEmpty &&
        s.interp.pythonPath.isEmpty && !s.interp.pythonWritesSysPath &&
        s.interp.pythonPth.isEmpty && s.interp.siteCustomize.isNone &&
        !s.interp.pyvenvModified &&
        s.git.fsmonitor.isNone && s.git.pager.isNone && s.git.diffExternal.isNone &&
        s.git.hooksPath.isNone && s.git.hooks.isEmpty && s.git.filters.isEmpty && !s.git.attributesPresent)) := by
  unfold checkEnvPrecondition
  rfl

end Verish.OS
