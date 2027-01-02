import Verish.Sh.Analyzer

/-!
# Shell `select` loops

A `select NAME in WORDS; do BODY; done` desugars in the frontend to a
`forIn` over the listed words, followed by one extra run bound to the
empty literal: a reply that names no word leaves the name empty, and
the body still runs once.  The checker needs no new node: `forIn`
binds the name to each item in turn and joins the body traces, so
every body effect is visible under every binding, including the
empty one.  This module pins that desugared form: the evaluation is
the join of the per-binding body traces, and a secret read in the
body is visible under a denying policy.
-/

namespace Verish.Sh

variable {env : List (String × String)} {cwd : NormPath}
variable {v : String} {items : List Word} {body : ShAst}
variable {c1 c2 c3 : NormPath} {t1 t2 t3 : List OsEvent}

/-- A `select` over one word desugars to a `forIn` whose items are
that word and the empty literal.  The body evaluates once per
binding, in order, and the traces join. -/
theorem evalSh_select_one
    (ok : cdOk (.forIn v [.lit "a", .lit ""] body) = true)
    (ha : evalShCwd ((v, "a") :: env.filter (fun kv => kv.1 != v)) cwd body
      = some (c1, t1))
    (he : evalShCwd ((v, "") :: env.filter (fun kv => kv.1 != v)) c1 body
      = some (c2, t2)) :
    evalSh env cwd (.forIn v [.lit "a", .lit ""] body)
      = some (t1 ++ t2) := by
  unfold evalSh
  rw [ok]
  show (evalShCwd env cwd (.forIn v [.lit "a", .lit ""] body)).map (fun p => p.2) = _
  unfold evalShCwd
  show (evalShCwd.go env v body [.lit "a", .lit ""] cwd []).map (fun p => p.2) = _
  unfold evalShCwd.go
  simp only [evalWord]
  rw [ha]
  show (evalShCwd.go env v body [.lit ""] c1 ([] ++ t1)).map (fun p => p.2)
      = some (t1 ++ t2)
  unfold evalShCwd.go
  simp only [evalWord]
  rw [he]
  simp only [List.nil_append]
  unfold evalShCwd.go
  rfl

/-- The same for two listed words: the body evaluates under `a`,
under `b`, and then under the empty binding, and the traces join. -/
theorem evalSh_select_two
    (ok : cdOk (.forIn v [.lit "a", .lit "b", .lit ""] body) = true)
    (ha : evalShCwd ((v, "a") :: env.filter (fun kv => kv.1 != v)) cwd body
      = some (c1, t1))
    (hb : evalShCwd ((v, "b") :: env.filter (fun kv => kv.1 != v)) c1 body
      = some (c2, t2))
    (he : evalShCwd ((v, "") :: env.filter (fun kv => kv.1 != v)) c2 body
      = some (c3, t3)) :
    evalSh env cwd (.forIn v [.lit "a", .lit "b", .lit ""] body)
      = some (t1 ++ t2 ++ t3) := by
  unfold evalSh
  rw [ok]
  show (evalShCwd env cwd (.forIn v [.lit "a", .lit "b", .lit ""] body)).map
      (fun p => p.2) = _
  unfold evalShCwd
  show (evalShCwd.go env v body [.lit "a", .lit "b", .lit ""] cwd []).map
      (fun p => p.2) = _
  unfold evalShCwd.go
  simp only [evalWord]
  rw [ha]
  show (evalShCwd.go env v body [.lit "b", .lit ""] c1 ([] ++ t1)).map
      (fun p => p.2) = some (t1 ++ t2 ++ t3)
  unfold evalShCwd.go
  simp only [evalWord]
  rw [hb]
  show (evalShCwd.go env v body [.lit ""] c2 (([] ++ t1) ++ t2)).map
      (fun p => p.2) = some (t1 ++ t2 ++ t3)
  unfold evalShCwd.go
  simp only [evalWord]
  rw [he]
  simp only [List.nil_append]
  unfold evalShCwd.go
  simp only [List.append_assoc]
  rfl

/-- An event of the body under the listed binding is present in the
summary of the desugared `select`. -/
theorem analyzeSh_select_item_eventMem
    (ok : cdOk (.forIn v [.lit "a", .lit ""] body) = true)
    (ha : evalShCwd ((v, "a") :: env.filter (fun kv => kv.1 != v)) cwd body
      = some (c1, t1))
    (he : evalShCwd ((v, "") :: env.filter (fun kv => kv.1 != v)) c1 body
      = some (c2, t2))
    {ev : OsEvent} (hm : ev ∈ t1) :
    EventMem (analyzeSh env cwd (.forIn v [.lit "a", .lit ""] body)) ev :=
  analyzeSh_eventMem (evalSh_select_one ok ha he)
    (List.mem_append_left _ hm)

/-- An event of the body under the empty binding is present in the
summary too: a reply that names no word still runs the body. -/
theorem analyzeSh_select_empty_eventMem
    (ok : cdOk (.forIn v [.lit "a", .lit ""] body) = true)
    (ha : evalShCwd ((v, "a") :: env.filter (fun kv => kv.1 != v)) cwd body
      = some (c1, t1))
    (he : evalShCwd ((v, "") :: env.filter (fun kv => kv.1 != v)) c1 body
      = some (c2, t2))
    {ev : OsEvent} (hm : ev ∈ t2) :
    EventMem (analyzeSh env cwd (.forIn v [.lit "a", .lit ""] body)) ev :=
  analyzeSh_eventMem (evalSh_select_one ok ha he)
    (List.mem_append_right t1 hm)

/-- A secret read in the body is rejected by a policy that denies
secret output, under either binding. -/
theorem select_secret_body_rejected (P : Policy) {a : NormPath}
    (ok : cdOk (.forIn v [.lit "a", .lit ""] body) = true)
    (ha : evalShCwd ((v, "a") :: env.filter (fun kv => kv.1 != v)) cwd body
      = some (c1, t1))
    (he : evalShCwd ((v, "") :: env.filter (fun kv => kv.1 != v)) c1 body
      = some (c2, t2))
    (hm : .flow a stdoutPath ∈ t2)
    (hs : P.secretReads.Mem a) (deny : P.allowSecretToStdout = false) :
    checkPolicy (analyzeSh env cwd (.forIn v [.lit "a", .lit ""] body)) P
      = false := by
  cases hcp : checkPolicy (analyzeSh env cwd (.forIn v [.lit "a", .lit ""] body)) P with
  | false => rfl
  | true =>
    have allow := analyzeSh_secret_stdout env cwd (.forIn v [.lit "a", .lit ""] body) P a stdoutPath
      hcp (analyzeSh_select_empty_eventMem ok ha he hm) hs
    exact Bool.noConfusion (deny.symm.trans allow)

-- The literal form checked by the CLI: `select f in data; do cat $f;
-- done` desugars to a `forIn` over `data` and the empty literal.
-- The `data` run reads `work/data` and flows it to stdout; the
-- empty run binds `f` to `""`, which `cat` resolves to the working
-- directory itself, so both bindings contribute a flow.
private def selectCat : ShAst := .forIn "f" [.lit "data", .lit ""]
  (.simple (.lit "cat") [.var "f"] [] [] none)

private def onlyData : Policy := { reads := .single ["work", "data"] }

#guard PathSet.mem ["work", "data"] (analyzeSh [] ["work"] selectCat).reads
#guard (analyzeSh [] ["work"] selectCat).taintFlows ==
  [(["work", "data"], stdoutPath), (["work"], stdoutPath)]
#guard !checkPolicy (analyzeSh [] ["work"] (.forIn "f" [.lit "private", .lit ""]
    (.simple (.lit "cat") [.var "f"] [] [] none))) onlyData
#guard !cdOk (.forIn "f" [.lit "a", .lit "" ]
    (.simple (.lit "cd") [.lit "sub"] [] [] none))

end Verish.Sh
