import Verish.Sh.Analyzer

/-!
# Pipeline flows in the shell IR

The evaluator conservatively pairs every left read with every right write.
`cdOk` refuses a pipeline that may run `cd`, so both commands start in the
same directory.
-/
namespace Verish.Sh

variable {t₁ t₂ : List OsEvent} {a b : NormPath}

theorem crossFlows_mem (hr : .read a ∈ t₁) (hw : .write b ∈ t₂) :
    .flow a b ∈ crossFlows t₁ t₂ := by
  simp only [crossFlows, List.mem_flatMap, List.mem_filterMap, List.mem_map]
  exact ⟨a, ⟨.read a, hr, rfl⟩, b, ⟨.write b, hw, rfl⟩, rfl⟩

theorem joinTraces_flow (hr : .read a ∈ t₁) (hw : .write b ∈ t₂) :
    .flow a b ∈ joinTraces t₁ t₂ :=
  List.mem_append_right _ (crossFlows_mem hr hw)

variable {env : List (String × String)} {cwd mid final : NormPath} {l r : ShAst}

theorem evalSh_pipe (ok : cdOk (.pipe l r) = true)
    (hl : evalShCwd env cwd l = some (mid, t₁))
    (hr : evalShCwd env mid r = some (final, t₂)) :
    evalSh env cwd (.pipe l r) = some (joinTraces t₁ t₂) := by
  simp [evalSh, evalShCwd, ok, hl, hr]

theorem analyzeSh_pipe_flow (ok : cdOk (.pipe l r) = true)
    (hl : evalShCwd env cwd l = some (mid, t₁))
    (hr : evalShCwd env mid r = some (final, t₂))
    (hread : .read a ∈ t₁) (hwrite : .write b ∈ t₂) :
    EventMem (analyzeSh env cwd (.pipe l r)) (.flow a b) :=
  analyzeSh_eventMem (evalSh_pipe ok hl hr) (joinTraces_flow hread hwrite)

/-- The CLI uses this summary after decoding a shell program with empty
environment. The current policy checks every flow against the same flag,
including flows to redirected files. -/
theorem pipe_secret_rejected (P : Policy)
    (ok : cdOk (.pipe l r) = true)
    (hl : evalShCwd env cwd l = some (mid, t₁))
    (hr : evalShCwd env mid r = some (final, t₂))
    (hread : .read a ∈ t₁) (hwrite : .write b ∈ t₂)
    (hs : P.secretReads.Mem a) (deny : P.allowSecretToStdout = false) :
    evalShSummary env cwd (.pipe l r) = some (analyzeSh env cwd (.pipe l r)) ∧
    checkPolicy (analyzeSh env cwd (.pipe l r)) P = false := by
  refine ⟨evalShSummary_of_eval (evalSh_pipe ok hl hr), ?_⟩
  cases hc : checkPolicy (analyzeSh env cwd (.pipe l r)) P with
  | false => rfl
  | true =>
    have allow := analyzeSh_secret_stdout _ _ _ P a b hc
      (analyzeSh_pipe_flow ok hl hr hread hwrite) hs
    exact Bool.noConfusion (deny.symm.trans allow)

end Verish.Sh
