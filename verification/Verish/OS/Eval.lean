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
  /-- `LD_AUDIT`, `LD_LIBRARY_PATH`, `GCONV_PATH`, `LOCPATH` and
  `LD_RUN_PATH` entries, as `list` splits them on `:` and keeps every field. -/
  audit : List String := []
  libraryPath : List String := []
  gconvPath : List String := []
  locPath : List String := []
  rpath : List String := []
  /-- `TZDIR` and `HOSTALIASES` values, as reported raw. -/
  tzDir : String := ""
  hostAliases : String := ""
  /-- Loader diagnostic variables that are set (`LD_DEBUG`,
  `LD_DEBUG_OUTPUT`, `LD_PROFILE`, `LD_PROFILE_OUTPUT`), in that order. -/
  output : List String := []
  /-- `ENV`, `IFS` and exported `BASH_FUNC_*` names, as reported raw. -/
  en : Option String := none
  ifs : Option String := none
  bashFuncs : List String := []
  /-- Git startup hooks from the repository config: `core.fsmonitor`,
  `core.pager`, `diff.external` and filter program keys. -/
  fsmonitor : Option String := none
  pager : Option String := none
  diffExternal : Option String := none
  filters : List String := []
  attributesPresent : Bool := false
  deriving Repr, Inhabited

def World.getenv (w : World) (k : String) : Option String :=
  (w.envp.find? (fun kv => kv.1 == k)).map (·.2)

/-- Split on every character satisfying `p`, keeping empty fields. -/
def fields (p : Char → Bool) (s : String) : List String :=
  (s.toList.splitOnP p).map String.ofList

/-- `LD_PRELOAD` entries: separated by colons or ASCII whitespace (the
loader's `isspace` set), empty fields dropped.  Rust reports the same split
in `loader()` (`is_ascii_whitespace`). -/
def preloadEntries (v : Option String) : List String :=
  (fields (fun c => c == ':' || c == ' ' || c == '\t' || c == '\n' ||
    c == '\x0c' || c == '\r') (v.getD "")).filter (· != "")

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

/-- `:`-split fields of a variable, as the Rust `list` helper reports them:
unset or empty is `[]`, otherwise every field is kept. -/
def colonFields (v : Option String) : List String :=
  match v with
  | none => []
  | some s => if s = "" then [] else fields (· == ':') s

/-- Snapshot fidelity for the modeled injection points.  The `World` fields
that `capture` overwrites are the ones the Rust audit reads from the same
sources: the process environment, `/etc/ld.so.preload` and the repository
Git config. -/
structure Captures (s : LiveEnvSnapshot) (w : World) : Prop where
  preload : s.loader.preload = preloadEntries (w.getenv "LD_PRELOAD")
  etcPreload : s.loader.etcPreload = w.ldSoPreload
  audit : s.loader.audit = colonFields (w.getenv "LD_AUDIT")
  libraryPath : s.loader.libraryPath = colonFields (w.getenv "LD_LIBRARY_PATH")
  gconvPath : s.loader.gconvPath = colonFields (w.getenv "GCONV_PATH")
  locPath : s.loader.locPath = colonFields (w.getenv "LOCPATH")
  rpath : s.loader.rpath = colonFields (w.getenv "LD_RUN_PATH")
  tzDir : s.loader.tzDir = w.tzDir
  hostAliases : s.loader.hostAliases = w.hostAliases
  output : s.loader.output = w.output
  bashEnv : s.interp.bashEnv = w.getenv "BASH_ENV"
  en : s.interp.en = w.en
  ifs : s.interp.ifs = w.ifs
  bashFuncs : s.interp.bashFuncs = w.bashFuncs
  pythonPath : s.interp.pythonPath = searchEntries (w.getenv "PYTHONPATH")
  gitHooksPath : s.git.hooksPath = w.gitHooksPath
  gitHooks : s.git.hooks = activeGitHooks w
  fsmonitor : s.git.fsmonitor = w.fsmonitor
  pager : s.git.pager = w.pager
  diffExternal : s.git.diffExternal = w.diffExternal
  filters : s.git.filters = w.filters
  attributesPresent : s.git.attributesPresent = w.attributesPresent

/-- Overwrite the modeled fields of `base` with what `w` contains. -/
def capture (base : LiveEnvSnapshot) (w : World) : LiveEnvSnapshot :=
  { base with
    loader := { base.loader with
      preload := preloadEntries (w.getenv "LD_PRELOAD"), etcPreload := w.ldSoPreload,
      audit := colonFields (w.getenv "LD_AUDIT"),
      libraryPath := colonFields (w.getenv "LD_LIBRARY_PATH"),
      gconvPath := colonFields (w.getenv "GCONV_PATH"),
      locPath := colonFields (w.getenv "LOCPATH"),
      rpath := colonFields (w.getenv "LD_RUN_PATH"),
      tzDir := w.tzDir, hostAliases := w.hostAliases, output := w.output }
    interp := { base.interp with
      bashEnv := w.getenv "BASH_ENV", en := w.en, ifs := w.ifs, bashFuncs := w.bashFuncs,
      pythonPath := searchEntries (w.getenv "PYTHONPATH") }
    git := { base.git with
      hooksPath := w.gitHooksPath, hooks := activeGitHooks w,
      fsmonitor := w.fsmonitor, pager := w.pager, diffExternal := w.diffExternal,
      filters := w.filters, attributesPresent := w.attributesPresent } }

theorem capture_captures (base : LiveEnvSnapshot) (w : World) : Captures (capture base w) w :=
  ⟨rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl, rfl,
   rfl, rfl, rfl, rfl, rfl, rfl, rfl⟩

end Verish.OS
