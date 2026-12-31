import CompCert.Cfrontend.Csyntax
import SafeCompCert.CsemDirect.WP.Tactics
import SafeCompCert.NameIdent
import SafeCompCert.CsemDirect.AnyClient.Wrappers
import Cfilter.Generated.FilterSrc
import Cfilter.Generated.FilterProg

/-!
WP specifications for the two helpers in `tools/c-filter/c_filter.c`:
`filter_match(byte, want)` returns 1 exactly when `byte = want`, and
`filter_keep(len, byte, want)` returns 0 for an empty line, else the match.
-/
namespace Cfilter.FilterProof

open CompCert SafeCompCert SafeCompCert.CsemTCB SafeCompCert.CsemDirect
open SafeCompCert.CsemDirect.WP
open Cfilter.Generated.FilterSrc

set_option maxRecDepth 200000

abbrev p : CsyntaxProgram := Cfilter.Generated.Filter.p

theorem wf : VerifierWF.Wf Cfilter.Generated.FilterSrc.firstUnused p := by decide +kernel
theorem check_p : LocalStore.checkProgram p = true := by decide +kernel

theorem p_defs : p.progDefs = defs := by
  unfold p Cfilter.Generated.Filter.p Cfilter.Generated.FilterSrc.types
  rfl
theorem p_pub : p.progPublic = pub := by
  unfold p Cfilter.Generated.Filter.p Cfilter.Generated.FilterSrc.types
  rfl

theorem find_match : Genv.findSymbol (globalenvC p).genvGenv
    (NameIdent.ofString "filter_match") = some 57 := by
  unfold globalenvC CProgram.toProgram
  simp only [p_defs, p_pub, Genv.findSymbol, Genv.globalenv]
  decide +kernel

theorem find_keep : Genv.findSymbol (globalenvC p).genvGenv
    (NameIdent.ofString "filter_keep") = some 58 := by
  unfold globalenvC CProgram.toProgram
  simp only [p_defs, p_pub, Genv.findSymbol, Genv.globalenv]
  decide +kernel

theorem findFunct_match : Genv.findFunctPtr (globalenvC p).genvGenv 57 =
    some (CFundef.Internal fn_filter_match) := by
  unfold globalenvC CProgram.toProgram Genv.findFunctPtr Genv.findDef
  simp only [p_defs, p_pub, Genv.globalenv]
  simp [Genv.addGlobals, Genv.addGlobal, Genv.emptyGenv, defs, PTree.get_set_same, PTree.get_set_ne]

theorem findFunct_keep : Genv.findFunctPtr (globalenvC p).genvGenv 58 =
    some (CFundef.Internal fn_filter_keep) := by
  unfold globalenvC CProgram.toProgram Genv.findFunctPtr Genv.findDef
  simp only [p_defs, p_pub, Genv.globalenv]
  simp [Genv.addGlobals, Genv.addGlobal, Genv.emptyGenv, defs, PTree.get_set_same, PTree.get_set_ne]

theorem hfd_match : ∀ b fd', Genv.findSymbol (globalenvC p).genvGenv
    (NameIdent.ofString "filter_match") = some b →
    Genv.findFunctPtr (globalenvC p).genvGenv b = some fd' →
    fd' = CFundef.Internal fn_filter_match := by
  intro b fd' hb hf
  rw [find_match] at hb; cases hb
  rw [findFunct_match] at hf; cases hf; rfl

theorem hfd_keep : ∀ b fd', Genv.findSymbol (globalenvC p).genvGenv
    (NameIdent.ofString "filter_keep") = some b →
    Genv.findFunctPtr (globalenvC p).genvGenv b = some fd' →
    fd' = CFundef.Internal fn_filter_keep := by
  intro b fd' hb hf
  rw [find_keep] at hb; cases hb
  rw [findFunct_keep] at hf; cases hf; rfl

theorem inInt_zero : InInt (0 : Int) := by constructor <;> omega

theorem eq_repr_eq {x y : Int} (hx : InInt x) (hy : InInt y) :
    Wrd.eq (Wrd.repr 32 x) (Wrd.repr 32 y) = decide (x = y) := eq_repr32 hx hy

theorem cast_id_u (m : Mem) (v : Wrd 32) :
    semCast (Val.Vint v) T2 T7 m = some (Val.Vint v) := by
  unfold semCast classifyCast
  simp only [T2, T7, CType.removeAttributes, CType.changeAttributes, noattr, Archi.ptr64]
  have h1 : ((Intsize.I32 == Intsize.IBool) = true) = false := by decide
  simp [h1, castIntInt]

theorem cast_id_s (m : Mem) (v : Wrd 32) :
    semCast (Val.Vint v) T7 T7 m = some (Val.Vint v) := by
  unfold semCast classifyCast
  simp only [T2, T7, CType.removeAttributes, CType.changeAttributes, noattr, Archi.ptr64]
  have h1 : ((Intsize.I32 == Intsize.IBool) = true) = false := by decide
  simp [h1, castIntInt]

theorem cast_id_t2 (m : Mem) (v : Wrd 32) :
    semCast (Val.Vint v) T2 (CType.Tint Intsize.I32 Signedness.Unsigned noattr) m =
      some (Val.Vint v) := by
  unfold semCast classifyCast
  simp only [T2, CType.removeAttributes, CType.changeAttributes, noattr, Archi.ptr64]
  have h1 : ((Intsize.I32 == Intsize.IBool) = true) = false := by decide
  simp [h1, castIntInt]

theorem semCmp_eq_u (m : Mem) (a b : Wrd 32) :
    semCmp Comparison.Ceq (Val.Vint a) T2 (Val.Vint b) T2 m =
      some (Val.ofBool (Wrd.eq a b)) := by
  have hc : classifyCmp T2 T2 = CmpCase.default := rfl
  have hb : classifyBinarith T2 T2 = BinarithCase.i Signedness.Unsigned := rfl
  unfold semCmp semBinarith
  rw [hc]
  simp only [hb, binarithType]
  have h1 : semCast (Val.Vint a) T2 (CType.Tint Intsize.I32 Signedness.Unsigned noattr) m =
      some (Val.Vint a) := cast_id_t2 m a
  have h2 : semCast (Val.Vint b) T2 (CType.Tint Intsize.I32 Signedness.Unsigned noattr) m =
      some (Val.Vint b) := cast_id_t2 m b
  simp only [h1, h2]
  rfl

/-- Spec of `filter_match(byte, want)`. -/
def matchSpec : Spec.{0} where
  X := Int × Int
  Pre := fun _ args x =>
    InInt x.1 ∧ InInt x.2 ∧
      args = [Val.Vint (Wrd.repr 32 x.1), Val.Vint (Wrd.repr 32 x.2)]
  Post := fun x _ _ t v _ =>
    t = E0 ∧ v = Val.Vint (Wrd.repr 32 (if x.1 = x.2 then 1 else 0))

/-- Spec of `filter_keep(len, byte, want)`. -/
def keepSpec : Spec.{0} where
  X := Int × Int × Int
  Pre := fun _ args x =>
    InInt x.1 ∧ InInt x.2.1 ∧ InInt x.2.2 ∧
      args = [Val.Vint (Wrd.repr 32 x.1), Val.Vint (Wrd.repr 32 x.2.1),
              Val.Vint (Wrd.repr 32 x.2.2)]
  Post := fun x _ _ t v _ =>
    t = E0 ∧
      v = Val.Vint (Wrd.repr 32
        (if x.1 = 0 then 0 else if x.2.1 = x.2.2 then 1 else 0))

theorem match_body (S : ExtSpec) (hS : LocalStore.ExtHides S)
    (hge : LocalStore.GenvOk (globalenvC p)) :
    ∀ m args x, matchSpec.Pre m args x → Flat (globalenvC p)
      (CFundef.Internal fn_filter_match) m args → ∀ n,
      Wp (c := { S := S, p := p, hS := hS, hge := hge, E := fun _ => True,
                 E_mono := fun _ hn => hn })
        (matchSpec.Post x args m) n E0
        (.Callstate (CFundef.Internal fn_filter_match) args .Kstop m) := by
  intro m args x hargs hflat n
  dsimp [matchSpec] at hargs
  rcases hargs with ⟨hx1, hx2, hargs⟩
  dsimp [matchSpec] at x hx1 hx2
  subst hargs
  apply wp_entry_loc (f := fn_filter_match)
  · show entryCheck (globalenvC p).genvCenv fn_filter_match = true; decide
  · show frameCheck (globalenvC p).genvCenv fn_filter_match = true; decide
  · rfl
  · exact hflat.1
  · intro e m₂ hL
    unfold fn_filter_match
    csp_steps
    csp_simple
    apply wp_val_if (boolVal_ofBool _ _ _ _)
    · intro hbeq
      have heq : x.1 = x.2 := by
        have h := eq_repr32 (x := x.1) (y := x.2) hx1 hx2
        rw [h] at hbeq
        exact of_decide_eq_true hbeq
      csp_steps
      csp_ret
      intro m' h1 h2
      dsimp [matchSpec]
      simp [heq]
    · intro hbne
      have hne : x.1 ≠ x.2 := by
        have h := eq_repr32 (x := x.1) (y := x.2) hx1 hx2
        rw [h] at hbne
        intro h'
        rw [h'] at hbne
        simp at hbne
      csp_steps
      csp_ret
      intro m' h1 h2
      dsimp [matchSpec]
      simp [hne]

theorem keep_body (S : ExtSpec) (hS : LocalStore.ExtHides S)
    (hge : LocalStore.GenvOk (globalenvC p)) :
    ∀ m args x, keepSpec.Pre m args x → Flat (globalenvC p)
      (CFundef.Internal fn_filter_keep) m args → ∀ n,
      Wp (c := { S := S, p := p, hS := hS, hge := hge, E := fun _ => True,
                 E_mono := fun _ hn => hn })
        (keepSpec.Post x args m) n E0
        (.Callstate (CFundef.Internal fn_filter_keep) args .Kstop m) := by
  intro m args x hargs hflat n
  dsimp [keepSpec] at hargs
  rcases hargs with ⟨hx1, hx2, hx3, hargs⟩
  dsimp [keepSpec] at x hx1 hx2 hx3
  subst hargs
  apply wp_entry_loc (f := fn_filter_keep)
  · show entryCheck (globalenvC p).genvCenv fn_filter_keep = true; decide
  · show frameCheck (globalenvC p).genvCenv fn_filter_keep = true; decide
  · rfl
  · exact hflat.1
  · intro e m₂ hL
    unfold fn_filter_keep
    csp_steps
    csp_simple
    apply wp_val_if (boolVal_ofBool _ _ _ _)
    · intro hlen0
      have hz : x.1 = 0 := by
        have h := eq_repr32 (x := x.1) (y := 0) hx1 inInt_zero
        rw [h] at hlen0
        exact of_decide_eq_true hlen0
      csp_steps
      csp_ret
      intro m' h1 h2
      dsimp [keepSpec]
      simp [hz]
    · intro hlen1
      have hnz : x.1 ≠ 0 := by
        have h := eq_repr32 (x := x.1) (y := 0) hx1 inInt_zero
        rw [h] at hlen1
        intro h'
        rw [h'] at hlen1
        simp at hlen1
      csp_steps
      csp_simple
      apply wp_val_if (boolVal_ofBool _ _ _ _)
      · intro hbeq
        have heq : x.2.1 = x.2.2 := by
          have h := eq_repr32 (x := x.2.1) (y := x.2.2) hx2 hx3
          rw [h] at hbeq
          exact of_decide_eq_true hbeq
        csp_steps
        csp_ret
        intro m' h1 h2
        dsimp [keepSpec]
        simp [hnz, heq]
      · intro hbne
        have hne : x.2.1 ≠ x.2.2 := by
          have h := eq_repr32 (x := x.2.1) (y := x.2.2) hx2 hx3
          rw [h] at hbne
          intro h'
          rw [h'] at hbne
          simp at hbne
        csp_steps
        csp_ret
        intro m' h1 h2
        dsimp [keepSpec]
        simp [hnz, hne]

theorem match_specOK (S : ExtSpec) (hS : LocalStore.ExtHides S) :
    Transport.SpecOK S p (CFundef.Internal fn_filter_match)
      (matchSpec.full (globalenvC p) (CFundef.Internal fn_filter_match)) :=
  specOK_of_wp (c := { S := S, p := p, hS := hS,
                       hge := LocalStore.genvOk_of_check check_p,
                       E := fun _ => True, E_mono := fun _ hn => hn })
    (fun _ => trivial) (match_body S hS (LocalStore.genvOk_of_check check_p))

theorem match_spec (S : ExtSpec) (hS : LocalStore.ExtHides S) :
    CSem_fun_spec_holds S p "filter_match" matchSpec.Pre matchSpec.Post :=
  AnyClient.fun_spec_holds_of_specOK wf check_p hS hfd_match (match_specOK S hS)

theorem match_safe (S : ExtSpec) (hS : LocalStore.ExtHides S) :
    CSem_fun_safe S p "filter_match" matchSpec.Pre :=
  AnyClient.fun_safe_of_specOK wf check_p hS hfd_match (match_specOK S hS)

theorem keep_specOK (S : ExtSpec) (hS : LocalStore.ExtHides S) :
    Transport.SpecOK S p (CFundef.Internal fn_filter_keep)
      (keepSpec.full (globalenvC p) (CFundef.Internal fn_filter_keep)) :=
  specOK_of_wp (c := { S := S, p := p, hS := hS,
                       hge := LocalStore.genvOk_of_check check_p,
                       E := fun _ => True, E_mono := fun _ hn => hn })
    (fun _ => trivial) (keep_body S hS (LocalStore.genvOk_of_check check_p))

theorem keep_spec (S : ExtSpec) (hS : LocalStore.ExtHides S) :
    CSem_fun_spec_holds S p "filter_keep" keepSpec.Pre keepSpec.Post :=
  AnyClient.fun_spec_holds_of_specOK wf check_p hS hfd_keep (keep_specOK S hS)

theorem keep_safe (S : ExtSpec) (hS : LocalStore.ExtHides S) :
    CSem_fun_safe S p "filter_keep" keepSpec.Pre :=
  AnyClient.fun_safe_of_specOK wf check_p hS hfd_keep (keep_specOK S hS)

theorem match_pre_nonvacuous : ∃ (args : List Val) (x : Int × Int), matchSpec.Pre Mem.empty args x :=
  ⟨[Val.Vint (Wrd.repr 32 3), Val.Vint (Wrd.repr 32 3)], (3, 3),
    ⟨by decide, by decide, rfl⟩⟩

theorem keep_pre_nonvacuous : ∃ (args : List Val) (x : Int × Int × Int),
    keepSpec.Pre Mem.empty args x :=
  ⟨[Val.Vint (Wrd.repr 32 3), Val.Vint (Wrd.repr 32 1), Val.Vint (Wrd.repr 32 1)],
    (3, 1, 1), ⟨by decide, by decide, by decide, rfl⟩⟩

end Cfilter.FilterProof
