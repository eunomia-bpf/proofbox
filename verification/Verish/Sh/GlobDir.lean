import Verish.Sh.Compose

/-!
# Unquoted globs as directory reads

The frontend lowers an unquoted glob file operand of a read-only tool
to its directory prefix: the fixed text before the first `*` or `?`,
cut at the last slash.  Every match sits in that directory, so the
directory read covers every file the expansion could name, and the
checker's existing per-tool operand rules decide the rest.  No glob
word reaches the checker: the desugared command is an ordinary
simple command with a literal directory operand, evaluated by the
existing `evalSh_simple` rule.  This module pins that desugared form:
a glob read flows to stdout, and a glob under a secret directory is
rejected by a policy that denies secret output.
-/

namespace Verish.Sh

/-- A glob read is a read of the directory prefix: `wc -l src/*.rs`
desugars to `wc -l src`, and the existing `cat`/`wc` rule reads the
directory. -/
theorem cmdEvents_glob_dir_wc :
    cmdEvents ["work"] "wc" ["-l", "src"] =
      some [OsEvent.read (joinPath ["work"] "src")] := by
  simp [cmdEvents, cmdEventsList, toolOptionsOk, cmdSpecOk, optionsOk, filesOf]

/-- A glob file operand flows to stdout like any other read: the
desugared `grep -h pat docs` reads `work/docs` and the read flows
to stdout. -/
theorem evalSh_glob_dir_grep :
    evalSh [] ["work"] (.simple (.lit "grep") [.lit "-h", .lit "pat", .lit "docs"]
        [] [] none) = some
      [OsEvent.read (joinPath ["work"] "docs"),
       OsEvent.flow (joinPath ["work"] "docs") stdoutPath] := by
  have hc : cmdEvents ["work"] "grep" ["-h", "pat", "docs"] =
      some [OsEvent.read (joinPath ["work"] "docs")] := by
    simp [cmdEvents, cmdEventsList, toolOptionsOk, cmdSpecOk, optionsOk,
      grepFiles, operandsSkipping]
  have hse : simpleEvents ["work"] "grep" ["-h", "pat", "docs"] [] =
      some [OsEvent.read (joinPath ["work"] "docs"),
        OsEvent.flow (joinPath ["work"] "docs") stdoutPath] := by
    simp [simpleEvents, hc]
  exact evalSh_simple (by simp) rfl hse (by simp)

/-- The read of the desugared directory is in the summary of the
glob command, so the policy check decides on the directory itself. -/
theorem analyzeSh_glob_dir_read {cwd : NormPath} :
    EventMem (analyzeSh [] cwd (.simple (.lit "grep")
        [.lit "-h", .lit "pat", .lit "docs"] [] [] none))
      (.read (joinPath cwd "docs")) := by
  have h : evalSh [] cwd (.simple (.lit "grep")
        [.lit "-h", .lit "pat", .lit "docs"] [] [] none) =
      some [OsEvent.read (joinPath cwd "docs"),
        OsEvent.flow (joinPath cwd "docs") stdoutPath] := by
    have hc : cmdEvents cwd "grep" ["-h", "pat", "docs"] =
        some [OsEvent.read (joinPath cwd "docs")] := by
      simp [cmdEvents, cmdEventsList, toolOptionsOk, cmdSpecOk, optionsOk,
        grepFiles, operandsSkipping]
    have hse : simpleEvents cwd "grep" ["-h", "pat", "docs"] [] =
        some [OsEvent.read (joinPath cwd "docs"),
          OsEvent.flow (joinPath cwd "docs") stdoutPath] := by
      simp [simpleEvents, hc]
    exact evalSh_simple (by simp) rfl hse (by simp)
  exact analyzeSh_eventMem h (by simp)

/-- A glob under a secret directory is rejected by a policy that
denies secret output: the directory read flows to stdout, and the
flow is recorded in the summary of the desugared command. -/
theorem glob_dir_secret_rejected (P : Policy)
    (deny : P.allowSecretToStdout = false)
    (hsec : P.secretReads.Mem (joinPath ["work"] "docs")) :
    checkPolicy (analyzeSh [] ["work"] (.simple (.lit "grep")
        [.lit "-h", .lit "pat", .lit "docs"] [] [] none)) P = false := by
  have hmem : EventMem (analyzeSh [] ["work"] (.simple (.lit "grep")
        [.lit "-h", .lit "pat", .lit "docs"] [] [] none))
      (.flow (joinPath ["work"] "docs") stdoutPath) := by
    have h : evalSh [] ["work"] (.simple (.lit "grep")
          [.lit "-h", .lit "pat", .lit "docs"] [] [] none) =
        some [OsEvent.read (joinPath ["work"] "docs"),
          OsEvent.flow (joinPath ["work"] "docs") stdoutPath] := evalSh_glob_dir_grep
    exact analyzeSh_eventMem h (by simp)
  cases hcp : checkPolicy (analyzeSh [] ["work"] (.simple (.lit "grep")
      [.lit "-h", .lit "pat", .lit "docs"] [] [] none)) P with
  | false => rfl
  | true =>
    have allow := analyzeSh_secret_stdout [] ["work"] (.simple (.lit "grep")
        [.lit "-h", .lit "pat", .lit "docs"] [] [] none) P
        (joinPath ["work"] "docs") stdoutPath hcp hmem hsec
    exact Bool.noConfusion (deny.symm.trans allow)

private def globGrep : ShAst := .simple (.lit "grep")
  [.lit "-h", .lit "pat", .lit "docs"] [] [] none

private def onlySrc : Policy := { reads := .single ["work", "src"] }

#guard PathSet.mem ["work", "docs"] (analyzeSh [] ["work"] globGrep).reads
#guard (analyzeSh [] ["work"] globGrep).taintFlows ==
  [(["work", "docs"], stdoutPath)]
#guard !checkPolicy (analyzeSh [] ["work"] globGrep) onlySrc
#guard !checkPolicy (analyzeSh [] ["work"] (.simple (.lit "wc")
    [.lit "-l", .lit "docs"] [] [] none)) onlySrc

end Verish.Sh
