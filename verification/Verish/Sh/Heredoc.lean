import Verish.Sh.Analyzer
import Verish.Sh.RedirectAssign

/-!
# Heredoc stdin

A heredoc (`<<DELIM` / `<<-DELIM`) feeds literal text on stdin. It
reads no file and writes no file, so the checker records no event for
the redirect itself: a heredoc-fed `cat` has the empty trace, and a
heredoc alongside a file operand keeps only the operand's read. A
secret cannot enter through a heredoc body, because the body is data
in the program, not a path the policy could admit or deny; the
command's own file reads remain policy-checked exactly as without the
heredoc.
-/
namespace Verish.Sh

/-- A heredoc redirect contributes no event of its own, and a command
read flows to stdout exactly as it would with no redirect. -/
theorem simpleEvents_heredoc {cwd : NormPath} {cmd : String} {args : List String}
    {cevs : List OsEvent}
    (hc : cmdEvents cwd cmd args = some cevs) :
    simpleEvents cwd cmd args [(.heredoc, "EOF")] =
      some (cevs ++ (readsOf cevs).flatMap fun src => [.flow src stdoutPath]) := by
  simp only [simpleEvents, hc, readsOf]
  rfl

/-- A heredoc next to a file operand keeps the operand's read and
adds nothing. -/
theorem simpleEvents_heredoc_with_read {cwd : NormPath} {cmd : String}
    {args : List String} {cevs : List OsEvent} {p : NormPath}
    (hcd : cmd ≠ "cd")
    (hc : cmdEvents cwd cmd args = some cevs) (h : .read p ∈ cevs) :
    EventMem (analyzeSh [] cwd (.simple (.lit cmd) (args.map .lit)
      [⟨.heredoc, .lit "EOF"⟩] [] none)) (.read p) :=
  analyzeSh_eventMem
    (evalSh_simple_literal hcd (simpleEvents_heredoc hc))
    (List.mem_append_left _ h)

-- A heredoc-fed `cat` reads nothing: the body is data, not a path.
#guard (evalSh [] ["work"] (.simple (.lit "cat") [] [⟨.heredoc, .lit "EOF"⟩] [] none)) = some []
#guard (evalSh [] ["work"] (.simple (.lit "cat") [.lit "data"] [⟨.heredoc, .lit "EOF"⟩] [] none)) = some [OsEvent.read ["work", "data"], OsEvent.flow ["work", "data"] stdoutPath]

-- A secret read alongside a heredoc is still rejected by a policy
-- that only allows `data`, and a heredoc alone is admitted.
private def onlyData : Policy := { reads := .single ["work", "data"] }
#guard checkPolicy (analyzeSh [] ["work"] (.simple (.lit "cat") [] [⟨.heredoc, .lit "EOF"⟩] [] none)) onlyData
#guard !checkPolicy (analyzeSh [] ["work"] (.simple (.lit "cat") [.lit "private"] [⟨.heredoc, .lit "EOF"⟩] [] none)) onlyData

end Verish.Sh
