import Verish.Core.EffectCore
import Verish.Sh.Ast

/-!
# Shell word domain

Abstract values for words: a bounded set of concrete candidates, or top
(`none`).  Concrete word evaluation and abstract evaluation are related by
`WordSound`; concatenation is exact until the candidate bound is exceeded, and at
that point the abstract value becomes top.
-/
namespace Verish.Sh

/-- Abstract word value: bounded candidate set or top (`none`). -/
abbrev WordVal := Option (List String)

def wvTop : WordVal := none

/-- Candidate bound for concatenation. -/
def wvBound : Nat := 64

/-- The substring of a value at a byte offset: a negative offset
counts from the end of the value, a negative length counts from
the end as well, and both are clamped so the slice stays inside
the value. -/
def substr (s : String) (offset : Int) (length : Option Int) : String :=
  let n : Int := s.length
  let lo : Int := if offset < 0 then max (n + offset) 0 else min offset n
  let hi : Int := match length with
    | some l => if l < 0 then max (n + l) lo else min (lo + l) n
    | none => n
  ((s.drop lo.toNat).take (hi.toNat - lo.toNat)).toString

/-- Case conversion of a value: `upper` selects upper case, `all`
converts every character rather than only the first. -/
def caseMap (s : String) (upper all : Bool) : String :=
  if all then s.map (fun c => if upper then c.toUpper else c.toLower)
  else match s.data with
    | [] => s
    | c :: rest =>
      let c' := if upper then c.toUpper else c.toLower
      String.mk [c'] ++ String.mk rest

/-- The three-digit octal form of a byte below 256. -/
def ofNat3 (n : Nat) : String :=
  String.mk [Char.ofNat (48 + n / 64), Char.ofNat (48 + (n / 8) % 8), Char.ofNat (48 + n % 8)]

/-- Whether a character forces the `$'…'` quoting form: a control
character (below space, or DEL) in the ASCII range. Bash decides
non-ASCII characters by its own locale tables, so quoting a
value that holds one stays unknown here. -/
def quoteNeedsAnsi (c : Char) : Bool :=
  c.toNat < 32 || c.toNat == 127

/-- One character of a `$'…'` quoting: a backslash for the
escape, a single quote for `\'`, the short names Bash uses for
tab, newline, carriage return, backspace, form feed and
vertical tab, and a three-digit octal escape for every other
control byte. Printable characters pass through unchanged. -/
def ansiEscapeChar (c : Char) : String :=
  if c == '\\' then "\\\\"
  else if c == '\'' then "\\'"
  else if c == '\t' then "\\t"
  else if c == '\n' then "\\n"
  else if c == '\r' then "\\r"
  else if c.toNat == 8 then "\\b"
  else if c.toNat == 12 then "\\f"
  else if c.toNat == 11 then "\\v"
  else if quoteNeedsAnsi c then "\\" ++ ofNat3 c.toNat
  else String.mk [c]

/-- The quoted form of a value, or `none` when Bash's choice
would depend on a non-ASCII character, which its locale tables
decide and this model does not. Single quotes wrap the value,
with an embedded single quote written as `'\''`; a control
character switches to the `$'…'` form with ANSI-C escapes. An
empty value quotes to `''`. -/
def quoteValue (s : String) : Option String :=
  if s.data.any fun c => c.toNat >= 128 then none
  else if s.data.any quoteNeedsAnsi then
    some ("$'" ++ String.join (s.data.map ansiEscapeChar) ++ "'")
  else
    some ("'" ++ String.join (s.data.map (fun c => if c == '\'' then "'\\''" else String.mk [c])) ++ "'")

/-- Concrete evaluation of a word over string-valued variables.  A variable
missing from `env` has no value, since the caller's environment may set it. -/
def evalWord (env : List (String × String)) : Word → Option String
  | .lit s => some s
  | .var v =>
    match env.find? (fun kv => kv.1 == v) with
    | some kv => some kv.2
    | none => none
  | .concat ws =>
    ws.foldl (fun acc w => match acc, evalWord env w with
      | some a, some b => some (a ++ b)
      | _, _ => none) (some "")
  | .default name useDefault colon repl =>
    match env.find? (fun kv => kv.1 == name) with
    | some kv =>
      if colon && kv.2 == "" then
        if useDefault then evalWord env repl else some ""
      else if useDefault then some kv.2 else evalWord env repl
    | none => none
  | .trim name isPrefix _longest pat =>
    match env.find? (fun kv => kv.1 == name) with
    | some kv =>
      if isPrefix && kv.2.startsWith pat then some (kv.2.drop pat.length).toString
      else if !isPrefix && kv.2.endsWith pat then
        some ((kv.2.take (kv.2.length - pat.length)).toString)
      else some kv.2
    | none => none
  | .length name =>
    match env.find? (fun kv => kv.1 == name) with
    | some kv => some (Nat.repr kv.2.length)
    | none => none
  | .sub name offset length =>
    match env.find? (fun kv => kv.1 == name) with
    | some kv => some (substr kv.2 offset length)
    | none => none
  | .case name upper all =>
    match env.find? (fun kv => kv.1 == name) with
    | some kv => some (caseMap kv.2 upper all)
    | none => none
  | .quote name =>
    match env.find? (fun kv => kv.1 == name) with
    | some kv => quoteValue kv.2
    | none => none
  | .indirect name =>
    match env.find? (fun kv => kv.1 == name) with
    | some kv =>
      match env.find? (fun pair => pair.1 == kv.2) with
      | some target => some target.2
      | none => none
    | none => none
  | .opaqueWord _ => none

theorem evalWord_default_set (env : List (String × String)) (name val : String)
    (hne : val ≠ "") (hf : env.find? (fun kv => kv.1 == name) = some (name, val)) :
    evalWord env (.default name true false (.lit "repl")) = some val ∧
    evalWord env (.default name false false (.lit "repl")) = some "repl" ∧
    evalWord env (.default name true true (.lit "repl")) = some val ∧
    evalWord env (.default name false true (.lit "repl")) = some "repl" := by
  simp only [evalWord, hf]
  refine ⟨?_, ?_, ?_, ?_⟩ <;> simp [hne]
theorem evalWord_default_empty (env : List (String × String)) (name : String)
    (hf : env.find? (fun kv => kv.1 == name) = some (name, "")) :
    evalWord env (.default name true true (.lit "repl")) = some "repl" ∧
    evalWord env (.default name false true (.lit "repl")) = some "" ∧
    evalWord env (.default name true false (.lit "repl")) = some "" ∧
    evalWord env (.default name false false (.lit "repl")) = some "repl" := by
  simp only [evalWord, hf]
  refine ⟨?_, ?_, ?_, ?_⟩ <;> simp
theorem evalWord_default_unset (env : List (String × String)) (name : String)
    (hf : env.find? (fun kv => kv.1 == name) = none) :
    evalWord env (.default name true true (.lit "repl")) = none ∧
    evalWord env (.default name false true (.lit "repl")) = none ∧
    evalWord env (.default name true false (.lit "repl")) = none ∧
    evalWord env (.default name false false (.lit "repl")) = none := by
  simp only [evalWord, hf]
  exact ⟨trivial, trivial, trivial, trivial⟩

/-- Variables in scope: variable name -> word value. -/
abbrev Env := List (String × WordVal)

def Env.get (env : Env) (x : String) : WordVal :=
  match env.find? (fun kv => kv.1 == x) with
  | some kv => kv.2
  | none => none

/-- One abstract concatenation step. -/
def concatStep (xs : List String) (ys : List String) : WordVal :=
  if xs.length * ys.length > wvBound then none
  else some ((xs.flatMap fun x => ys.map fun y => x ++ y).take wvBound)

/-- Abstract evaluation of a word over the word domain. -/
def evalWordAbstract (env : Env) : Word → WordVal
  | .lit s => some [s]
  | .var v => Env.get env v
  | .concat ws =>
    ws.foldl (fun acc w => match acc with
      | none => none
      | some xs =>
        match evalWordAbstract env w with
        | none => none
        | some ys => concatStep xs ys) (some [""])
  | .default name useDefault colon repl =>
    match Env.get env name, evalWordAbstract env repl with
    | some xs, some ys => some (if useDefault then xs ++ ys else ys ++ [""])
    | none, _ => none
    | _, none => none
  | .trim name isPrefix _longest pat =>
    (Env.get env name).map fun xs =>
      xs.filterMap fun s =>
        if isPrefix && s.startsWith pat then some ((s.drop pat.length).toString)
        else if !isPrefix && s.endsWith pat then
          some ((s.take (s.length - pat.length)).toString)
        else some s
  | .length name =>
    (Env.get env name).map fun xs => xs.map fun s => Nat.repr s.length
  | .sub name offset length =>
    (Env.get env name).map fun xs => xs.map fun s => substr s offset length
  | .case name upper all =>
    (Env.get env name).map fun xs => xs.map fun s => caseMap s upper all
  | .quote name =>
    match Env.get env name with
    | none => none
    | some xs => xs.mapM quoteValue
  | .indirect name =>
    -- Each candidate value of `name` names a target variable; the
    -- abstract value is the union of every target's candidates,
    -- and top if any target is unknown.
    match Env.get env name with
    | none => none
    | some targets =>
      targets.foldl (fun acc target => match acc, Env.get env target with
        | some xs, some ys => some (xs ++ ys)
        | _, _ => none) (some [])
  | .opaqueWord _ => none

/-- Concrete values of a word all lie in the abstract candidate set. -/
def WordSound (env : List (String × String)) (aenv : Env) (w : Word) : Prop :=
  ∀ xs, evalWordAbstract aenv w = some xs → ∀ s, evalWord env w = some s → s ∈ xs

/-- Relational soundness of an abstract variable environment: every concrete
binding is among the abstract candidates of the same variable. -/
def EnvSound (env : List (String × String)) (aenv : Env) : Prop :=
  ∀ v s, env.find? (fun kv => kv.1 == v) = some (v, s) →
    ∃ xs, Env.get aenv v = some xs ∧ s ∈ xs

theorem flatmap_map_len (preL ys : List String) :
    (preL.flatMap fun x => ys.map fun y => x ++ y).length = preL.length * ys.length := by
  induction preL with
  | nil => simp
  | cons x xs ih =>
    simp [List.flatMap_cons, ih, Nat.add_mul, Nat.one_mul, Nat.add_comm]

def concatConcrete (env : List (String × String)) : List Word → String → Option String
  | [], pre => some pre
  | w :: ws, pre =>
    match evalWord env w with
    | none => none
    | some a => concatConcrete env ws (pre ++ a)

def concatAbstract (aenv : Env) : List Word → List String → WordVal
  | [], preL => some preL
  | w :: ws, preL =>
    match evalWordAbstract aenv w with
    | none => none
    | some ys =>
      match concatStep preL ys with
      | none => none
      | some zs => concatAbstract aenv ws zs

/-- The indirect fold from top stays top. -/
theorem indirect_fold_none (env : Env) (targets : List String) :
    targets.foldl (fun acc target => match acc, Env.get env target with
      | some xs, some ys => some (xs ++ ys)
      | _, _ => none) none = none := by
  induction targets with
  | nil => rfl
  | cons a rest ih => simp only [List.foldl_cons]; exact ih

/-- The indirect fold preserves membership in the running list: a
fold step appends, and an empty or top step cannot produce a
result. -/
theorem indirect_fold_mem_cons (env : Env) (targets : List String)
    (hfold : targets.foldl (fun acc target => match acc, Env.get env target with
        | some xs, some ys => some (xs ++ ys)
        | _, _ => none) (some init) = some xs) (hmem : v ∈ init) : v ∈ xs := by
  induction targets generalizing init xs with
  | nil => simp at hfold; rw [← hfold]; exact hmem
  | cons a rest ih =>
    cases hga : Env.get env a with
    | none =>
      have hstep : List.foldl (fun acc target => match acc, Env.get env target with
          | some xs, some ys => some (xs ++ ys)
          | _, _ => none) (some init) (a :: rest)
          = List.foldl (fun acc target => match acc, Env.get env target with
              | some xs, some ys => some (xs ++ ys)
              | _, _ => none) none rest := by
        simp only [List.foldl_cons, hga]
      rw [hstep, indirect_fold_none] at hfold
      simp at hfold
    | some as =>
      have hstep : List.foldl (fun acc target => match acc, Env.get env target with
          | some xs, some ys => some (xs ++ ys)
          | _, _ => none) (some init) (a :: rest)
          = List.foldl (fun acc target => match acc, Env.get env target with
              | some xs, some ys => some (xs ++ ys)
              | _, _ => none) (some (init ++ as)) rest := by
        simp only [List.foldl_cons, hga]
      rw [hstep] at hfold
      exact ih hfold (List.mem_append_left _ hmem)

/-- Membership in one summand of the indirect fold, with a general
initial accumulator: the fold appends each target's candidates to
the running list, so a value from the target named by a candidate
stays in the result. -/
theorem indirect_fold_mem_aux (env : Env) (targets : List String) (t : String)
    (init : List String)
    (ht : t ∈ targets) (ys : List String) (hys : Env.get env t = some ys)
    (hmem : v ∈ ys)
    (hfold : targets.foldl (fun acc target => match acc, Env.get env target with
        | some xs, some ys => some (xs ++ ys)
        | _, _ => none) (some init) = some xs) : v ∈ xs := by
  induction targets generalizing init xs with
  | nil => simp at ht
  | cons a rest ih =>
    cases hga : Env.get env a with
    | none =>
      have hstep : List.foldl (fun acc target => match acc, Env.get env target with
          | some xs, some ys => some (xs ++ ys)
          | _, _ => none) (some init) (a :: rest)
          = List.foldl (fun acc target => match acc, Env.get env target with
              | some xs, some ys => some (xs ++ ys)
              | _, _ => none) none rest := by
        simp only [List.foldl_cons, hga]
      rw [hstep, indirect_fold_none] at hfold
      simp at hfold
    | some as =>
      have hstep : List.foldl (fun acc target => match acc, Env.get env target with
          | some xs, some ys => some (xs ++ ys)
          | _, _ => none) (some init) (a :: rest)
          = List.foldl (fun acc target => match acc, Env.get env target with
              | some xs, some ys => some (xs ++ ys)
              | _, _ => none) (some (init ++ as)) rest := by
        simp only [List.foldl_cons, hga]
      rw [hstep] at hfold
      simp only [List.mem_cons] at ht
      rcases ht with rfl | hr
      · have hys2 : as = ys := Option.some.inj (hga.symm.trans hys)
        subst hys2
        exact indirect_fold_mem_cons env rest hfold (List.mem_append_right _ hmem)
      · exact ih (init ++ as) hr hfold

theorem indirect_fold_mem (env : Env) (targets : List String) (t : String)
    (ht : t ∈ targets) (ys : List String) (hys : Env.get env t = some ys)
    (hmem : v ∈ ys)
    (hfold : targets.foldl (fun acc target => match acc, Env.get env target with
        | some xs, some ys => some (xs ++ ys)
        | _, _ => none) (some []) = some xs) : v ∈ xs :=
  indirect_fold_mem_aux env targets t [] ht ys hys hmem hfold

theorem foldlReal_none (env : List (String × String)) (ws : List Word) :
    ws.foldl (fun acc w => match acc, evalWord env w with
      | some a, some b => some (a ++ b)
      | _, _ => none) none = none := by
  induction ws with
  | nil => rfl
  | cons w ws ih =>
    rw [List.foldl_cons]
    exact ih

theorem foldlAbs_none (aenv : Env) (ws : List Word) :
    ws.foldl (fun acc w => match acc with
      | none => none
      | some xs =>
        match evalWordAbstract aenv w with
        | none => none
        | some ys => concatStep xs ys) none = none := by
  induction ws with
  | nil => rfl
  | cons w ws ih =>
    rw [List.foldl_cons]
    exact ih

theorem foldl_concatConcrete_eq (env) (ws : List Word) (pre : String) :
    ws.foldl (fun acc w => match acc, evalWord env w with
      | some a, some b => some (a ++ b)
      | _, _ => none) (some pre) = concatConcrete env ws pre := by
  induction ws generalizing pre with
  | nil => rfl
  | cons w ws ih =>
    cases h : evalWord env w with
    | none => simpa [List.foldl_cons, concatConcrete, h] using foldlReal_none env ws
    | some a => simpa [List.foldl_cons, concatConcrete, h] using ih (pre ++ a)

theorem foldl_concatAbstract_eq (aenv : Env) (ws : List Word) (pre : List String) :
    ws.foldl (fun acc w => match acc with
      | none => none
      | some xs =>
        match evalWordAbstract aenv w with
        | none => none
        | some ys => concatStep xs ys) (some pre) = concatAbstract aenv ws pre := by
  induction ws generalizing pre with
  | nil => rfl
  | cons w ws ih =>
    cases h : evalWordAbstract aenv w with
    | none =>
      simpa [List.foldl_cons, concatAbstract, h] using foldlAbs_none aenv ws
    | some ys =>
      cases h2 : concatStep pre ys with
      | none =>
        simpa [List.foldl_cons, concatAbstract, h, h2] using foldlAbs_none aenv ws
      | some zs =>
        simpa [List.foldl_cons, concatAbstract, h, h2] using ih zs

theorem concat_sound (env : List (String × String)) (aenv : Env)
    (ws : List Word) (hs : ∀ w ∈ ws, WordSound env aenv w) :
    ∀ (pre : String) (preL : List String),
      pre ∈ preL → ∀ t xs,
        concatConcrete env ws pre = some t →
        concatAbstract aenv ws preL = some xs → t ∈ xs := by
  induction ws with
  | nil =>
    intro pre preL hpre t xs hc ha
    simp only [concatConcrete] at hc
    cases hc
    simp only [concatAbstract] at ha
    cases ha
    exact hpre
  | cons w ws ih =>
    intro pre preL hpre t xs hc ha
    have hw : WordSound env aenv w := hs w (by simp)
    have hws : ∀ w' ∈ ws, WordSound env aenv w' := fun w' hw' => hs w' (by simp [hw'])
    cases hco : evalWord env w with
    | none => simp [concatConcrete, hco] at hc
    | some a =>
      simp only [concatConcrete, hco] at hc
      cases haa : evalWordAbstract aenv w with
      | none => simp [concatAbstract, haa] at ha
      | some ys =>
        simp only [concatAbstract, haa] at ha
        by_cases hbig : preL.length * ys.length > wvBound
        · simp [concatStep, hbig] at ha
        · have hlen : (preL.flatMap fun x => ys.map fun y => x ++ y).length ≤ wvBound := by
            rw [flatmap_map_len]; exact Nat.le_of_not_lt hbig
          have htake : ((preL.flatMap fun x => ys.map fun y => x ++ y).take wvBound)
              = (preL.flatMap fun x => ys.map fun y => x ++ y) :=
            List.take_of_length_le hlen
          simp only [concatStep, hbig, ite_false, htake] at ha
          have hmem : pre ++ a ∈ (preL.flatMap fun x => ys.map fun y => x ++ y) := by
            rw [List.mem_flatMap]
            refine ⟨pre, hpre, ?_⟩
            rw [List.mem_map]
            exact ⟨a, hw ys haa a hco, rfl⟩
          exact ih hws (pre ++ a) _ hmem t xs hc ha

/-- Word soundness by induction on a size bound. -/
theorem evalWord_sound_aux (env : List (String × String)) (aenv : Env)
    (hs : EnvSound env aenv) :
    ∀ (n : Nat) (w : Word), sizeOf w < n → WordSound env aenv w := by
  intro n
  induction n with
  | zero => intro w hw; omega
  | succ m ih =>
    intro w hw
    cases w with
    | lit l =>
      intro xs ha s hc
      simp only [evalWordAbstract] at ha
      cases ha
      simp only [evalWord] at hc
      cases hc
      simp
    | var v =>
      intro xs ha s hc
      simp only [evalWordAbstract] at ha
      simp only [evalWord] at hc
      cases hf : env.find? (fun kv => kv.1 == v) with
      | none =>
        simp [hf] at hc
      | some kv =>
        rw [hf] at hc
        simp at hc
        subst hc
        have hp : kv.1 = v := by
          have := List.find?_some hf
          simpa using this
        have hkv : (v, kv.2) = kv := Prod.ext hp.symm rfl
        have h := hs v kv.2 (by rw [hf]; rw [← hkv])
        rcases h with ⟨xs', hxs', hmem⟩
        rw [ha] at hxs'
        cases hxs'
        exact hmem
    | concat ws =>
      intro xs ha s hc
      simp only [evalWord] at hc
      simp only [evalWordAbstract] at ha
      have hcC : concatConcrete env ws "" = some s :=
        (foldl_concatConcrete_eq env ws "").symm.trans hc
      have haC : concatAbstract aenv ws [""] = some xs :=
        (foldl_concatAbstract_eq aenv ws [""]).symm.trans ha
      refine concat_sound env aenv ws ?_ "" [""] (by simp) s xs hcC haC
      intro w' hmem
      have hlt : sizeOf w' < sizeOf (Word.concat ws) := by
        have h := List.sizeOf_lt_of_mem hmem
        simp only [Word.concat.sizeOf_spec]
        omega
      exact ih w' (by omega)
    | default name useDefault colon repl =>
      intro xs ha s hc
      have hsize : sizeOf repl < m := by
        simp only [Word.default.sizeOf_spec] at hw
        omega
      cases hf : env.find? (fun kv => kv.1 == name) with
      | none =>
        cases hga : Env.get aenv name with
        | none => simp [evalWordAbstract, hga] at ha
        | some _ =>
          cases hrep : evalWordAbstract aenv repl with
          | none => simp [evalWordAbstract, hga, hrep] at ha
          | some ys =>
            simp only [evalWordAbstract, hga, hrep, Option.some.injEq] at ha
            simp only [evalWord] at hc
            rw [hf] at hc
            simp at hc
      | some kv =>
        have hp : kv.1 = name := by
          have := List.find?_some hf
          simpa using this
        have hkv : (name, kv.2) = kv := Prod.ext hp.symm rfl
        have hsound := hs name kv.2 (by rw [hf]; rw [← hkv])
        obtain ⟨xs', hxs', hmem⟩ := hsound
        cases hga : Env.get aenv name with
        | none => simp [evalWordAbstract, hga] at ha
        | some _ =>
          simp only [evalWord] at hc
          rw [hf] at hc
          cases hrep : evalWordAbstract aenv repl with
          | none => simp [evalWordAbstract, hxs', hrep] at ha
          | some ys =>
            simp only [evalWordAbstract, hxs', hrep, Option.some.injEq] at ha
            by_cases hne : kv.2 = ""
            · simp only [hne] at hc
              by_cases hcond : (colon && ("" : String) == "") = true
              · simp only [hcond] at hc
                by_cases huse : useDefault = true
                · simp only [huse] at hc ha
                  rw [← ha]
                  exact List.mem_append_right xs' (ih repl hsize ys hrep s hc)
                · simp only [huse] at hc ha
                  rw [← ha]
                  simp at hc
                  exact List.mem_append_right ys (by simp [hc])
              · simp only [hcond] at hc
                by_cases huse : useDefault = true
                · simp only [huse] at hc ha
                  rw [← ha]
                  have hsk : kv.snd = s := by simp_all
                  rw [hsk] at hmem
                  exact List.mem_append_left ys hmem
                · simp only [huse] at hc ha
                  rw [← ha]
                  have hc' : evalWord env repl = some s := by simpa using hc
                  exact List.mem_append_left _ (ih repl hsize ys hrep s hc')
            · by_cases huse : useDefault = true
              · simp only [huse] at hc ha
                rw [← ha]
                have hsk : kv.snd = s := by simp_all
                rw [hsk] at hmem
                exact List.mem_append_left ys hmem
              · simp only [huse] at hc ha
                rw [← ha]
                have hc' : evalWord env repl = some s := by simp_all
                exact List.mem_append_left _ (ih repl hsize ys hrep s hc')
    | trim name isPrefix _longest pat =>
      intro xs ha s hc
      cases hf : env.find? (fun kv => kv.1 == name) with
      | none => simp [evalWord, hf] at hc
      | some kv =>
        have hp : kv.1 = name := by
          have := List.find?_some hf
          simpa using this
        have hkv : (name, kv.2) = kv := Prod.ext hp.symm rfl
        have hsound := hs name kv.2 (by rw [hf]; rw [← hkv])
        obtain ⟨xs', hxs', hmem⟩ := hsound
        simp only [evalWord, hf] at hc
        simp only [evalWordAbstract, hxs'] at ha
        cases ha
        refine List.mem_filterMap.mpr ⟨kv.2, hmem, ?_⟩
        exact hc
    | length name =>
      intro xs ha s hc
      cases hf : env.find? (fun kv => kv.1 == name) with
      | none => simp [evalWord, hf] at hc
      | some kv =>
        have hp : kv.1 = name := by
          have := List.find?_some hf
          simpa using this
        have hkv : (name, kv.2) = kv := Prod.ext hp.symm rfl
        have hsound := hs name kv.2 (by rw [hf]; rw [← hkv])
        obtain ⟨xs', hxs', hmem⟩ := hsound
        simp only [evalWord, hf] at hc
        simp only [evalWordAbstract, hxs'] at ha
        cases ha
        simp only [List.mem_map]
        exact ⟨kv.2, hmem, by simpa using hc⟩
    | sub name offset length =>
      intro xs ha s hc
      cases hf : env.find? (fun kv => kv.1 == name) with
      | none => simp [evalWord, hf] at hc
      | some kv =>
        have hp : kv.1 = name := by
          have := List.find?_some hf
          simpa using this
        have hkv : (name, kv.2) = kv := Prod.ext hp.symm rfl
        have hsound := hs name kv.2 (by rw [hf]; rw [← hkv])
        obtain ⟨xs', hxs', hmem⟩ := hsound
        simp only [evalWord, hf] at hc
        simp only [evalWordAbstract, hxs'] at ha
        cases ha
        simp only [List.mem_map]
        exact ⟨kv.2, hmem, by simpa using hc⟩
    | case name upper all =>
      intro xs ha s hc
      cases hf : env.find? (fun kv => kv.1 == name) with
      | none => simp [evalWord, hf] at hc
      | some kv =>
        have hp : kv.1 = name := by
          have := List.find?_some hf
          simpa using this
        have hkv : (name, kv.2) = kv := Prod.ext hp.symm rfl
        have hsound := hs name kv.2 (by rw [hf]; rw [← hkv])
        obtain ⟨xs', hxs', hmem⟩ := hsound
        simp only [evalWord, hf] at hc
        simp only [evalWordAbstract, hxs'] at ha
        cases ha
        simp only [List.mem_map]
        exact ⟨kv.2, hmem, by simpa using hc⟩
    | quote name =>
      intro xs ha s hc
      cases hf : env.find? (fun kv => kv.1 == name) with
      | none => simp [evalWord, hf] at hc
      | some kv =>
        have hp : kv.1 = name := by
          have := List.find?_some hf
          simpa using this
        have hkv : (name, kv.2) = kv := Prod.ext hp.symm rfl
        have hsound := hs name kv.2 (by rw [hf]; rw [← hkv])
        obtain ⟨xs', hxs', hmem⟩ := hsound
        simp only [evalWord, hf] at hc
        simp only [evalWordAbstract, hxs'] at ha
        have hqval : quoteValue kv.2 = some s := hc
        -- Prove by induction on the candidate list that every
        -- candidate maps through `quoteValue`, and the concrete
        -- value is among the mapped candidates whenever the
        -- abstract evaluation succeeds. The head case uses the
        -- abstract equality to expose the tail's evaluation.
        have key : ∀ (ys : List String) (xs : List String)
            (hys : ys.mapM quoteValue = some xs),
            kv.2 ∈ ys → s ∈ xs := by
          intro ys xs hys
          induction ys generalizing xs with
          | nil => intro hmem; simp at hmem
          | cons a rest ih =>
            intro hmem
            cases hq : quoteValue a with
            | none => simp [List.mapM_cons, hq] at hys
            | some v =>
              have hcons : (a :: rest).mapM quoteValue
                  = (rest.mapM quoteValue).bind fun ys => some (v :: ys) := by
                simp only [List.mapM_cons, hq]
                cases h : rest.mapM quoteValue <;> rfl
              rw [hcons] at hys
              cases hrest : rest.mapM quoteValue with
              | none => simp [hrest] at hys
              | some ys =>
                rw [hrest] at hys
                simp only [Option.bind_some, Option.some.injEq] at hys
                rcases List.mem_cons.mp hmem with hfirst | hmem'
                · rw [hfirst] at hqval
                  rw [hq] at hqval
                  simp only [Option.some.injEq] at hqval
                  subst hqval
                  rw [← hys]
                  exact List.mem_cons_self
                · have htail : s ∈ ys := ih ys hrest hmem'
                  rw [← hys]
                  exact List.mem_cons_of_mem v htail
        exact key xs' xs ha hmem
    | indirect name =>
      intro xs ha s hc
      cases hf : env.find? (fun kv => kv.1 == name) with
      | none => simp [evalWord, hf] at hc
      | some kv =>
        have hp : kv.1 = name := by
          have := List.find?_some hf
          simpa using this
        have hkv : (name, kv.2) = kv := Prod.ext hp.symm rfl
        have hsound := hs name kv.2 (by rw [hf]; rw [← hkv])
        obtain ⟨xs', hxs', hmem⟩ := hsound
        -- The concrete value comes from the variable `kv.2` names,
        -- so the abstract fold must have collected that target's
        -- candidates, which contain the value by EnvSound.
        cases hgt : env.find? (fun pair => pair.1 == kv.2) with
        | none => simp [evalWord, hf, hgt] at hc
        | some target =>
          have hp2 : target.1 = kv.2 := by
            have := List.find?_some hgt
            simpa using this
          have htarget : (kv.2, target.2) = target := Prod.ext hp2.symm rfl
          have htargetSound := hs kv.2 target.2 (by rw [hgt]; rw [← htarget])
          obtain ⟨ys', hys', hmem2⟩ := htargetSound
          simp only [evalWord, hf, hgt] at hc
          simp only [evalWordAbstract, hxs'] at ha
          rw [Option.some.injEq] at hc
          rw [← hc]
          exact indirect_fold_mem aenv xs' kv.2 hmem ys' hys' hmem2 ha
    | opaqueWord r =>
      intro xs ha s hc
      simp only [evalWord] at hc
      cases hc

end Verish.Sh
