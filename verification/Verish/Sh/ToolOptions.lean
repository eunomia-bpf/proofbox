import Verish.Sh.Analyzer

/-!
# Unrecognised tool options

The effects in `cmdEventsList` are derived from operands.  An option can also
name a file, so a command whose options are not all recognised has no run.
-/
namespace Verish.Sh

/-- A command with an unrecognised option has no events to report. -/
theorem cmdEvents_options (cwd : NormPath) {cmd : String} {args : List String}
    (h : toolOptionsOk cmd args = false) : cmdEvents cwd cmd args = none := by
  simp [cmdEvents, h]

/-- The decoded shell command is then opaque, whatever its redirections,
assignments and embedded program. -/
theorem evalSh_options (env : List (String × String)) (cwd : NormPath)
    {cmd : String} {args : List String} (rs : List Redir) (envs : List (String × Word))
    (emb : Option Py.PyAst) (hcd : cmd ≠ "cd") (h : toolOptionsOk cmd args = false) :
    evalSh env cwd (.simple (.lit cmd) (args.map .lit) rs envs emb) = none := by
  have hargs (e : List (String × String)) :
      (args.map Word.lit).mapM (evalWord e) = some args := by
    clear h
    induction args with
    | nil => rfl
    | cons a as ih => simp [evalWord, ih]
  have hs (r : List (RedirKind × String)) : simpleEvents cwd cmd args r = none := by
    simp [simpleEvents, cmdEvents_options cwd h]
  simp only [evalSh, evalShCwd, Option.map_eq_none_iff]
  split
  · rfl
  · rw [hargs]
    simp only [evalWord, beq_iff_eq]
    split
    · obtain rfl := Option.some.inj ‹some cmd = some _›
      obtain rfl := Option.some.inj ‹some args = some _›
      rw [ite_eq_right hcd, hs]
      split <;> rfl
    · rfl

/-- No policy accepts it. -/
theorem analyzeSh_options_rejected (env : List (String × String)) (cwd : NormPath)
    {cmd : String} {args : List String} (rs : List Redir) (envs : List (String × Word))
    (emb : Option Py.PyAst) (P : Policy) (hcd : cmd ≠ "cd")
    (h : toolOptionsOk cmd args = false) :
    checkPolicy (analyzeSh env cwd (.simple (.lit cmd) (args.map .lit) rs envs emb)) P = false :=
  analyzeSh_stuck_rejected _ _ _ _ (evalSh_options env cwd rs envs emb hcd h)

-- Options that name a file, and operands the events would misread.  For
-- `find`, the values of predicates are consumed, so `-name -exec` is a
-- pattern, while a bare `-exec` runs a command the model does not describe.
#guard [("find", [".", "-exec", "rm", "{}", ";"]), ("find", [".", "-execdir", "rm", "{}", ";"]),
    ("find", [".", "-ok", "rm", "{}", "+"]), ("find", [".", "-fprintf", "out", "%p"]),
    ("find", [".", "-fls", "out"]), ("find", [".", "-fprint0", "out"]),
    ("find", [".", "-name"]),
    ("sort", ["-oout", "data"]), ("sort", ["-ro", "out", "data"]),
    ("sort", ["--output=out", "data"]), ("sort", ["-o", "-5", "data"]),
    ("sort", ["-t", "-o", "-o", "out", "data"]), ("sort", ["--files0-from=list"]),
    ("sort", ["-T", "dir", "data"]),     ("sort", ["data", "-o"]), ("sed", ["-i", "s/a/b/", "data"]),
    ("sed", ["--in-place", "s/a/b/", "data"]), ("sed", ["-i.bak", "s/a/b/", "data"]),
    ("sed", ["-f", "script", "data"]), ("sed", ["-fscript", "data"]),
    ("sed", ["-e"]), ("sed", ["--", "-n"]), ("sed", ["-ne", "34p", "data"]),
    ("wc", ["--files0-from=list"]), ("grep", ["-f", "list", "data"]),
    ("grep", ["-flist", "data"]), ("grep", ["-r", "a"]), ("grep", ["-", "data"]),
    ("grep", ["-ea", "data"]), ("uniq", ["-", "out"]), ("uniq", ["-cf", "1", "data", "out"]),
    ("head", ["--", "-data"]), ("rg", ["a"]), ("rg", ["--pre=sh", "a", "data"])].all
  fun (cmd, args) => !toolOptionsOk cmd args

#guard [("find", [".", "-name", "-exec"]), ("find", [".", "-type", "f", "-print"]),
    ("find", [".", "-name", "*.log", "-delete"]), ("find", ["--", "-exec"]),
    ("find", ["src", "-maxdepth", "2", "-type", "f", "-name", "*.rs"]),
    ("find", [".", "-iname", "*.txt", "-size", "+1k", "-mtime", "-7", "-print"]),
    ("find", [".", "-ls"]), ("find", [".", "-prune"]),
    ("find", [".", "-name", "x", "-delete"]),
    ("sort", ["-rn", "data"]), ("sort", ["-t,", "-k2,2nr", "data", "-o", "out"]),
    ("sort", ["-t", "-", "-k", "2", "data"]), ("wc", ["-lc", "data"]),
    ("grep", ["-nE", "-A", "1", "a", "data"]), ("grep", ["-e", "a", "-m1", "data"]),
    ("grep", ["-rh", "a", "dir"]), ("grep", ["--", "a", "data"]), ("uniq", ["-c"]),
    ("uniq", ["-f", "1", "data", "out"]), ("head", ["-n", "-5", "data"]), ("head", ["-20"]),
    ("tail", ["-n", "+2", "--", "data", "-"]), ("sed", ["-n", "1,20p", "data"]),
    ("sed", ["-n", "-e", "34p", "data"]), ("sed", ["-e", "s/a/b/", "data"]), ("sed", ["-e", "p", "-n", "data"]),
    ("cut", ["-d:", "-f1", "data"]),
    ("cut", ["-d", " ", "-f2-", "data"]), ("ls", ["-la"]), ("cat", ["-n", "-", "data"])].all
  fun (cmd, args) => toolOptionsOk cmd args

-- The frontend scan and the checker's predicate scan agree on what a
-- predicate consumes, so a bare `-exec` reached as a value is a pattern,
-- while a bare `-exec` or `-fprintf` action is refused. Unknown flags
-- and extra roots are the frontend's refusals: the checker reads them
-- as roots, which over-approximates the read.
#guard [("find", [".", "-exec", "rm", "{}"]), ("find", [".", "-execdir", "rm", "{}"]),
    ("find", [".", "-ok", "rm", "{}"]), ("find", [".", "-fprintf", "out", "%p"]),
    ("find", [".", "-fls", "out"]), ("find", [".", "-fprint0", "out"]),
    ("find", [".", "-name"]), ("find", [".", "-type"])].all
  fun (cmd, args) => !toolOptionsOk cmd args

end Verish.Sh
