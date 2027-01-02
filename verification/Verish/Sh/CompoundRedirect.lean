import Verish.Sh.Analyzer

/-!
# Redirects on compound commands

A redirection list after `if`, `for`, `while`, `case`, `{ …; }` or
`( … )` is set up once, in the caller's directory, before the body
runs. The checker records the redirect's own read or write, joins
the body's trace after it, flows an input read into every file the
body writes, and flows every read of the body into every output file
— the same rules a simple command's redirects follow. The body must
leave the directory unchanged, so a `cd` inside a redirected
compound is refused by `cdOk` exactly as inside a loop.
-/
namespace Verish.Sh

variable {env : List (String × String)} {cwd : NormPath} {inner : ShAst}
variable {rs : List Redir} {c' : NormPath} {t : List OsEvent} {r : List (RedirKind × String)}

/-- The trace of a redirected compound command: the redirect events,
followed by the body's trace and the flows across the boundary. -/
def redirectTrace (cwd : NormPath) (r : List (RedirKind × String)) (t : List OsEvent) :
    List OsEvent :=
  redirEvents cwd r ++ t ++ crossFlows (redirEvents cwd r) t ++
    (t.filterMap fun ev => match ev with | .read p => some p | _ => none).flatMap fun src =>
      (redirOutTargets r cwd).map fun dst => OsEvent.flow src dst

/-- A compound command with redirects evaluates to its redirect trace,
when the redirects evaluate and the body leaves the directory. -/
theorem evalSh_redirect
    (ok : cdOk (.redirect inner rs) = true)
    (hr : evalRedirs env rs = some r)
    (h : evalShCwd env cwd inner = some (c', t)) (hcd : (c' == cwd) = true) :
    evalSh env cwd (.redirect inner rs) = some (redirectTrace cwd r t) := by
  unfold redirectTrace
  rw [evalSh]
  simp only [ok, ↓reduceIte]
  show (evalShCwd env cwd (.redirect inner rs)).map (fun p => p.2) = _
  have : evalShCwd env cwd (.redirect inner rs) =
      some (c', redirEvents cwd r ++ t ++ crossFlows (redirEvents cwd r) t ++
        (t.filterMap fun ev => match ev with | .read p => some p | _ => none).flatMap fun src =>
          (redirOutTargets r cwd).map fun dst => OsEvent.flow src dst) := by
    unfold evalShCwd
    rw [hr, h]
    simp only [hcd, ↓reduceIte]
    rfl
  rw [this]
  rfl

/-- Every event of the body is present in the summary. -/
theorem analyzeSh_redirect_body_eventMem
    (ok : cdOk (.redirect inner rs) = true)
    (hr : evalRedirs env rs = some r)
    (h : evalShCwd env cwd inner = some (c', t)) (hcd : (c' == cwd) = true)
    {ev : OsEvent} (hm : ev ∈ t) :
    EventMem (analyzeSh env cwd (.redirect inner rs)) ev :=
  analyzeSh_eventMem (evalSh_redirect ok hr h hcd) (by
    unfold redirectTrace
    simp [hm])

/-- Every redirect event is present in the summary. -/
theorem analyzeSh_redirect_eventMem
    (ok : cdOk (.redirect inner rs) = true)
    (hr : evalRedirs env rs = some r)
    (h : evalShCwd env cwd inner = some (c', t)) (hcd : (c' == cwd) = true)
    {ev : OsEvent} (hm : ev ∈ redirEvents cwd r) :
    EventMem (analyzeSh env cwd (.redirect inner rs)) ev :=
  analyzeSh_eventMem (evalSh_redirect ok hr h hcd) (by
    unfold redirectTrace
    simp [hm])

-- `while read -r line; do echo "$line"; done < file.txt`: the input
-- read is recorded, and the write is the body's own.
private def readLoop : ShAst := .redirect
  (.whileDo
    (.simple (.lit "read") [.lit "-r", .lit "line"] [] [] none)
    (.simple (.lit "echo") [.var "line"] [] [] none))
  [{ kind := .inRedir, target := .lit "file.txt" }]

private def onlyData : Policy := { reads := .single ["work", "data"] }

#guard PathSet.mem ["work", "file.txt"] (analyzeSh [] ["work"] readLoop).reads
#guard checkPolicy (analyzeSh [] ["work"] (.redirect
    (.whileDo (.simple (.lit "grep") [.lit "-q", .lit "needle", .lit "data"] [] [] none)
      (.simple (.lit "echo") [.lit "ok"] [] [] none))
    [{ kind := .inRedir, target := .lit "data" }])) onlyData
#guard !checkPolicy (analyzeSh [] ["work"] (.redirect
    (.whileDo (.simple (.lit "grep") [.lit "-q", .lit "needle", .lit "data"] [] [] none)
      (.simple (.lit "echo") [.lit "ok"] [] [] none))
    [{ kind := .inRedir, target := .lit "private" }])) onlyData
-- An output redirect on a `for` writes the file, and a read inside
-- the body flows into it.
#guard PathSet.mem ["work", "out", "list"] (analyzeSh [] ["work"] (.redirect
    (.forIn "x" [.lit "a", .lit "b"]
      (.simple (.lit "echo") [.var "x"] [] [] none))
    [{ kind := .outRedir, target := .lit "out/list" }])).writes
#guard (["work", "data"], ["work", "out", "list"]) ∈
  (analyzeSh [] ["work"] (.redirect
    (.forIn "x" [.lit "a", .lit "b"]
      (.simple (.lit "cat") [.lit "data"] [] [] none))
    [{ kind := .outRedir, target := .lit "out/list" }])).taintFlows
-- A `cd` inside a redirected compound leaves the directory unknown.
#guard !cdOk (.redirect
    (.whileDo (.simple (.lit "true") [] [] [] none)
      (.simple (.lit "cd") [.lit "sub"] [] [] none))
    [{ kind := .outRedir, target := .lit "out/log" }])

end Verish.Sh
