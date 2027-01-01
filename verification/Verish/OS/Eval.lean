import Verish.OS.EnvModel
import Verish.Core.PolicyCheck
import Verish.Sh.Semantics

/-!
# Execution over an explicit OS world

`World` is the part of the host state that can inject code into a program before
or while it runs.  `evalOS` prefixes a program's events with the payloads that
world injects.  `Captures` states which snapshot fields faithfully report the
world, and `Ready` says, without reference to any snapshot or check, that every
injected event is permitted by the policy.

Modeled injection points: `LD_PRELOAD`, `/etc/ld.so.preload`, `BASH_ENV`,
`PYTHONPATH` (`sitecustomize.py`) and Git hooks.  A payload is recorded as one
`exec` event; its own behaviour is unconstrained and is not modeled.
-/
namespace Verish.OS

/-- Host state that influences program startup. -/
structure World where
  cwd : NormPath := []
  /-- Process environment. -/
  envp : List (String × String) := []
  /-- Files present on disk that a startup mechanism would load or run. -/
  files : List String := []
  /-- Objects listed in `/etc/ld.so.preload`. -/
  ldSoPreload : List String := []
  /-- Git directory of the repository containing `cwd`. -/
  gitDir : String := ""
  /-- Configured `core.hooksPath`. -/
  gitHooksPath : Option String := none
  deriving Repr, Inhabited

def World.getenv (w : World) (k : String) : Option String :=
  (w.envp.find? (fun kv => kv.1 == k)).map (·.2)

/-- Split on every character satisfying `p`, keeping empty fields. -/
def fields (p : Char → Bool) (s : String) : List String :=
  (s.toList.splitOnP p).map String.ofList

/-- `LD_PRELOAD` entries: separated by colons or spaces. -/
def preloadEntries (v : Option String) : List String :=
  (fields (fun c => c == ':' || c == ' ') (v.getD "")).filter (· != "")

/-- `LD_AUDIT` / `LD_LIBRARY_PATH` / `LD_RUN_PATH` / `GCONV_PATH` /
`LOCPATH` entries: the collector splits these on `:` and keeps empty
fields, exactly as `str::split(':')` does. -/
def colonEntries (v : Option String) : List String :=
  match v with
  | none => []
  | some s => if s = "" then [] else fields (· == ':') s

/-- Names of the loader `output` variables that are set in `envp`. -/
def loaderOutputNames (envp : List (String × String)) : List String :=
  ["LD_DEBUG", "LD_DEBUG_OUTPUT", "LD_PROFILE", "LD_PROFILE_OUTPUT"].filter
    (fun k => envp.any (fun kv => kv.1 == k))

/-- `BASH_FUNC_*` exported-function names in `envp`, in environment order. -/
def bashFuncNames (envp : List (String × String)) : List String :=
  envp.filterMap fun kv => if kv.1.startsWith "BASH_FUNC_" then some kv.1 else none

/-- `PYTHONPATH` entries; an empty entry of a nonempty value is kept. -/
def searchEntries (v : Option String) : List String :=
  match v with
  | none => []
  | some s => if s = "" then [] else fields (· == ':') s

/-- Client-side hook file names. -/
def gitHookNames : List String :=
  ["applypatch-msg", "pre-applypatch", "post-applypatch", "pre-commit",
   "pre-merge-commit", "prepare-commit-msg", "commit-msg", "post-commit",
   "pre-rebase", "post-checkout", "post-merge", "pre-push", "post-rewrite",
   "pre-auto-gc", "post-index-change", "reference-transaction",
   "sendemail-validate", "fsmonitor-watchman"]

/-- Hook files present in the effective hooks directory. -/
def activeGitHooks (w : World) : List String :=
  (gitHookNames.map (fun n => w.gitHooksPath.getD (w.gitDir ++ "/hooks") ++ "/" ++ n)).filter
    (fun f => w.files.contains f)

def loaderPayloads (w : World) : List String :=
  preloadEntries (w.getenv "LD_PRELOAD") ++ w.ldSoPreload

def bashPayloads (w : World) : List String :=
  match w.getenv "BASH_ENV" with
  | some f => if f = "" then [] else [f]
  | none => []

def pythonPayloads (w : World) : List String :=
  ((searchEntries (w.getenv "PYTHONPATH")).map
    (fun d => (if d = "" then "." else d) ++ "/sitecustomize.py")).filter
    (fun f => w.files.contains f)

/-- All code the world can inject. -/
def payloads (w : World) : List String :=
  loaderPayloads w ++ bashPayloads w ++ pythonPayloads w ++ activeGitHooks w

/-- A program submitted for execution. -/
inductive Program where
  | sh (ast : Sh.ShAst)
  | py (ast : Py.PyAst)

/-- Events of the program itself, with shell words read from the world. -/
def bodyEvents (w : World) : Program → Option (List OsEvent)
  | .sh ast => Sh.evalSh w.envp w.cwd ast
  | .py p => Py.runPy w.cwd p

def isExec : OsEvent → Bool
  | .exec _ => true
  | _ => false

/-- The run may start Git: it touches a `.git` directory or spawns a process. -/
def mayRunGit : OsEvent → Bool
  | .read p => p.getLast? == some ".git"
  | .exec _ => true
  | _ => false

/-- The run may start Bash: a shell program, or a run that spawns a process. -/
def mayRunBash : Program → List OsEvent → Bool
  | .sh _, _ => true
  | .py _, body => body.any isExec

/-- Injected events, as a may-run over-approximation of which hooks fire. A
shell program may start Python, so `PYTHONPATH` applies to both kinds. -/
def hookEvents (w : World) (prog : Program) (body : List OsEvent) : List OsEvent :=
  (loaderPayloads w ++ pythonPayloads w ++
    (if mayRunBash prog body then bashPayloads w else []) ++
    (if body.any mayRunGit then activeGitHooks w else [])).map OsEvent.exec

/-- The trace of a program in a world; `none` when the program has no semantics. -/
def evalOS (w : World) (prog : Program) : Option (List OsEvent) :=
  (bodyEvents w prog).map (fun body => hookEvents w prog body ++ body)

/-- `τ` is an initial segment of the run of `prog` in `w`. -/
def RunPrefix (w : World) (prog : Program) (τ : List OsEvent) : Prop :=
  ∃ full, evalOS w prog = some full ∧ τ <+: full

/-- The trace executed code injected by the world. -/
def Hijack (w : World) (τ : List OsEvent) : Prop :=
  ∃ x ∈ payloads w, OsEvent.exec x ∈ τ

/-- Nothing the world can inject into any program is forbidden by `P`. -/
def Ready (P : Policy) (w : World) : Prop :=
  ∀ prog body, TraceSafe (hookEvents w prog body) P

/-- Snapshot fidelity: every field the collector derives from the process
environment or from the files it lists faithfully reports `w`.  The
remaining fields (`path`, `tools`, `symlinks`, `homeOk`, `noToctou`,
`uniqueTools`, `git.gitDir`, `git.fsmonitor`, `git.pager`,
`git.diffExternal`, `git.filters`, `git.attributesPresent`,
`interp.pythonExe`, `interp.pyvenvModified`, `interp.pythonWritesSysPath`,
`interp.pythonPth`, `interp.siteCustomize`) come from filesystem state
the `World` model does not describe, so they are not stated here. -/
structure Captures (s : LiveEnvSnapshot) (w : World) : Prop where
  preload : s.loader.preload = preloadEntries (w.getenv "LD_PRELOAD")
  audit : s.loader.audit = colonEntries (w.getenv "LD_AUDIT")
  libraryPath : s.loader.libraryPath = colonEntries (w.getenv "LD_LIBRARY_PATH")
  etcPreload : s.loader.etcPreload = w.ldSoPreload
  gconvPath : s.loader.gconvPath = colonEntries (w.getenv "GCONV_PATH")
  locPath : s.loader.locPath = colonEntries (w.getenv "LOCPATH")
  tzDir : s.loader.tzDir = (w.getenv "TZDIR").getD ""
  hostAliases : s.loader.hostAliases = (w.getenv "HOSTALIASES").getD ""
  rpath : s.loader.rpath = colonEntries (w.getenv "LD_RUN_PATH")
  output : s.loader.output = loaderOutputNames w.envp
  bashEnv : s.interp.bashEnv = w.getenv "BASH_ENV"
  en : s.interp.en = w.getenv "ENV"
  ifs : s.interp.ifs = w.getenv "IFS"
  bashFuncs : s.interp.bashFuncs = bashFuncNames w.envp
  pythonPath : s.interp.pythonPath = searchEntries (w.getenv "PYTHONPATH")
  gitHooksPath : s.git.hooksPath = w.gitHooksPath
  gitHooks : s.git.hooks = activeGitHooks w

/-- Overwrite the environment-derived fields of `base` with what `w`
contains, leaving filesystem-derived fields untouched. -/
def capture (base : LiveEnvSnapshot) (w : World) : LiveEnvSnapshot :=
  { base with
    loader := { base.loader with
      preload := preloadEntries (w.getenv "LD_PRELOAD")
      audit := colonEntries (w.getenv "LD_AUDIT")
      libraryPath := colonEntries (w.getenv "LD_LIBRARY_PATH")
      etcPreload := w.ldSoPreload
      gconvPath := colonEntries (w.getenv "GCONV_PATH")
      locPath := colonEntries (w.getenv "LOCPATH")
      tzDir := (w.getenv "TZDIR").getD ""
      hostAliases := (w.getenv "HOSTALIASES").getD ""
      rpath := colonEntries (w.getenv "LD_RUN_PATH")
      output := loaderOutputNames w.envp }
    interp := { base.interp with
      bashEnv := w.getenv "BASH_ENV", en := w.getenv "ENV"
      ifs := w.getenv "IFS", bashFuncs := bashFuncNames w.envp
      pythonPath := searchEntries (w.getenv "PYTHONPATH") }
    git := { base.git with hooksPath := w.gitHooksPath, hooks := activeGitHooks w } }

theorem capture_captures (base : LiveEnvSnapshot) (w : World) : Captures (capture base w) w :=
  ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl,
   rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩

end Verish.OS
