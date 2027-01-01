/-
SPDX-License-Identifier: Apache-2.0
Copyright 2026 David Andrews
From python-formalization (https://github.com/Broyojo/python-formalization), revision
638ff911e00af6fd70c1f431f7b7a0428bac840c.
Excerpts of CPython quoted in comments are Copyright (c) 2001 Python Software Foundation
and remain under the PSF License Version 2.
Modified: split into smaller files; declarations are unchanged.
-/
import PyLean.PyGrammar.Peg.ActionsBase

namespace PyLean.PyGrammar.Peg

open Lexer

/-- `alias->name` is `barry_as_FLUFL`. -/
def isBarryAlias (al : Ast) : Bool :=
  match fieldOf al "name" with
  | .ident s => s == "barry_as_FLUFL".toList.map Char.toNat
  | _ => false

/-- `module == "__future__"` -/
def isFutureModule (m : Ast) : Bool :=
  match fieldOf m "id" with
  | .ident s => s == "__future__".toList.map Char.toNat
  | _ => false

/-- `module == "lazy"` -/
def isLazyModule (m : Ast) : Bool :=
  match fieldOf m "id" with
  | .ident s => s == [108, 97, 122, 121]
  | _ => false

/-- `x != NULL` -/
def hasValue : Ast → Bool
  | .null => false
  | _ => true

/-- `_PyPegen_checked_from_import`, `Parser/action_helpers.c:2081-2114`. Fails with `.null`: the
`lazy from __future__` error (`:2089-2093`) and a failed warning (`:2108-2110`). -/
def checkedFromImport (dots moduleName names lazy : Ast) (l c el ec : Int) : PM Ast := do
  let level := countDots dots
  if level == 0 && isFutureModule moduleName then
    if hasValue lazy then
      raiseRange "SyntaxError" lazy lazy "lazy from __future__ import is not allowed"
      return .null
    if (seqOf names).any isBarryAlias then
      modify fun p => { p with flagBarry := true, tok := { p.tok with barryAsBdfl := true } }
  else if level > 0 && !hasValue lazy && isLazyModule moduleName then
    if (← warnRelativeImportOfLazy dots moduleName) < 0 then return .null
  return mkAst .ImportFrom
    [fieldOf moduleName "id", names, .int level, .int (if hasValue lazy then 1 else 0),
     .int l, .int c, .int el, .int ec]

/-- `KeywordOrStarred.is_keyword` -/
def isKeywordRec (k : Ast) : Bool :=
  match recField k 1 with
  | .int 0 => false
  | _ => true

/-- `_seq_number_of_starred_exprs`, `Parser/action_helpers.c:794-804`: the loop counting the
elements whose `is_keyword` is 0. -/
def numStarred (seq : Ast) : Nat :=
  (seqOf seq).foldl (fun n k => if !isKeywordRec k then n + 1 else n) 0

theorem numStarred_foldl_filter (xs : List Ast) (n : Nat) :
    xs.foldl (fun n k => if !isKeywordRec k then n + 1 else n) n =
      n + (xs.filter (fun k => !isKeywordRec k)).length := by
  induction xs generalizing n with
  | nil => simp
  | cons x xs ih =>
    rw [List.foldl_cons, ih, List.filter_cons]
    cases isKeywordRec x <;> simp <;> omega

/-- `_seq_number_of_starred_exprs` is the number of starred records. -/
theorem numStarred_eq (a : Ast) :
    numStarred a = ((seqOf a).filter (fun k => !isKeywordRec k)).length := by
  simp only [numStarred, numStarred_foldl_filter, Nat.zero_add]

/-- `len - _seq_number_of_starred_exprs` is the number of keyword records. -/
theorem length_sub_numStarred (a : Ast) :
    (seqOf a).length - numStarred a = ((seqOf a).filter isKeywordRec).length := by
  have h : ∀ xs : List Ast, xs.length = (xs.filter (fun k => !isKeywordRec k)).length +
      (xs.filter isKeywordRec).length := by
    intro xs
    induction xs with
    | nil => rfl
    | cons x xs ih => cases hx : isKeywordRec x <;> simp [List.filter_cons, hx] <;> omega
  rw [numStarred_eq, h (seqOf a)]
  omega

/-- `_PyPegen_seq_extract_starred_exprs`, `Parser/action_helpers.c:808-827`: `new_len ==
0` gives `NULL`, else the elements of the starred records in order. -/
def seqExtractStarred (kwargs : Ast) : Ast :=
  let newLen := numStarred kwargs
  if newLen == 0 then .null
  else .seq (((seqOf kwargs).filter (fun k => !isKeywordRec k)).map (recField · 0))

/-- `_PyPegen_seq_delete_starred_exprs`, `Parser/action_helpers.c:831-851`: `new_len = len -
starred`, 0 gives `NULL`, else the elements of the keyword records in order. -/
def seqDeleteStarred (kwargs : Ast) : Ast :=
  let newLen := (seqOf kwargs).length - numStarred kwargs
  if newLen == 0 then .null else .seq (((seqOf kwargs).filter isKeywordRec).map (recField · 0))

/-- `_get_flattened_seq_size`, `Parser/action_helpers.c:74-82`: the sum of the inner lengths, a
`NULL` inner sequence counting 0 (`asdl_seq_LEN(NULL)`). -/
def flattenedSeqSize (seqs : Ast) : Nat :=
  (seqOf seqs).foldl (fun size inner => size + (seqOf inner).length) 0

/-- `_PyPegen_empty_arguments`, `Parser/action_helpers.c:698-723`: five new empty sequences
(posonlyargs, posargs, posdefaults, kwonlyargs, kwdefaults; their allocation failures are out of
scope) and `_PyAST_arguments(posonlyargs, posargs, NULL, kwonlyargs, kwdefaults, NULL,
posdefaults)`. -/
def emptyArguments : Ast :=
  let posonlyargs := Ast.seq []
  let posargs := Ast.seq []
  let posdefaults := Ast.seq []
  let kwonlyargs := Ast.seq []
  let kwdefaults := Ast.seq []
  mkAst .arguments_ [posonlyargs, posargs, .null, kwonlyargs, kwdefaults, .null, posdefaults]

/-- The two bodies agree on five `NULL`s (`Peg/SeqHelperProps.lean`'s `EmptyArguments` states it
through `callHelper`); proofs written against `makeArguments` use this to rewrite. -/
theorem emptyArguments_eq : emptyArguments = makeArguments .null .null .null .null .null := rfl

/-- `_PyPegen_function_def_decorators`, `Parser/action_helpers.c:739-763`: an
`AsyncFunctionDef` is rebuilt as one, anything else as a `FunctionDef`, every field read back
and `decorators` in `decorator_list`, at the input's location. -/
def functionDefDecorators (decorators fd : Ast) : Ast :=
  match fd with
  | .node .AsyncFunctionDef [n, ar, b, _, r, tc, tp] l =>
    .node .AsyncFunctionDef [n, ar, b, decorators, r, tc, tp] l
  | .node _ [n, ar, b, _, r, tc, tp] l => .node .FunctionDef [n, ar, b, decorators, r, tc, tp] l
  | x => x

/-- `_PyPegen_class_def_decorators`, `Parser/action_helpers.c:767-777`. -/
def classDefDecorators (decorators cd : Ast) : Ast :=
  match cd with
  | .node _ [n, ba, kw, b, _, tp] l => .node .ClassDef [n, ba, kw, b, decorators, tp] l
  | x => x

/-- `_PyPegen_ensure_imaginary`, `Parser/action_helpers.c`. -/
def ensureImaginary (e : Ast) : PM Ast := do
  if !(isConstant e && isComplexConst e) then
    let l := locOf e
    raiseErrorKnownLocation "SyntaxError" l.lineno l.colOffset l.endLineno l.endColOffset
      "imaginary number required in complex literal"
    return .null
  return e

/-- `_PyPegen_ensure_real`, `Parser/action_helpers.c`. -/
def ensureReal (e : Ast) : PM Ast := do
  if !isConstant e || isComplexConst e then
    let l := locOf e
    raiseErrorKnownLocation "SyntaxError" l.lineno l.colOffset l.endLineno l.endColOffset
      "real number required in complex literal"
    return .null
  return e

/-- `_PyPegen_check_barry_as_flufl`, `Parser/action_helpers.c`. -/
def checkBarry (t : Ast) : PM Ast := do
  let p ← get
  let s := match t with
    | .tok t => t.bytes
    | _ => []
  if p.flagBarry && s != [60, 62] then
    raiseError0 "SyntaxError" "with Barry as BDFL, use '<>' instead of '!='"
    return .int (-1)
  if !p.flagBarry then return .int (if s == [33, 61] then 0 else 1)
  return .int 0

/-- The conversion name does not start where the `!` ends. -/
def notAdjacent (a0 a1 : Ast) : Bool :=
  (locOf a0).lineno != (locOf a1).lineno || (locOf a0).endColOffset != (locOf a1).colOffset

/-- `_PyPegen_check_fstring_conversion`, `Parser/action_helpers.c:1005-1027`: the adjacency check
first, then the conversion name (one of `s`, `r`, `a`), whose `%R` is `repr` of the identifier
(`'a\u200d'` for a name with a zero-width joiner); success is `result_token_with_metadata`
(`:993-1003`) of the name and the `!` token's metadata. -/
def checkFstringConversion (a0 a1 : Ast) : PM Ast := do
  let lt := locOf a0
  let lc := locOf a1
  let pfx := tokPrefix (← get)
  if notAdjacent a0 a1 then
    let pc := chStr pfx
    raiseRange "SyntaxError" a0 a1
      s!"{pc}-string: conversion type must come right after the exclamation mark"
    return .null
  let id := match fieldOf a1 "id" with
    | .ident s => s
    | _ => []
  let first := id.headD 0
  if id.length > 1 || !(first == ch! 's' || first == ch! 'r' || first == ch! 'a') then
    raiseErrorKnownLocation "SyntaxError" lc.lineno lc.colOffset lc.endLineno lc.endColOffset
      s!"{chStr pfx}-string: invalid conversion character {cpsStr (Unparse.strRepr id)}: expected 's', 'r', or 'a'"
    return .null
  let m := match a0 with
    | .tok t => (t.metadata.map Ast.str).getD .null
    | _ => .null
  return rec_ .PResultTokenWithMetadata [a1, m]

/-- The message of `_PyPegen_arguments_parsing_error`. -/
def argumentErrorMessage (kwargUnpacking : Bool) : String :=
  if kwargUnpacking then "positional argument follows keyword argument unpacking"
  else "positional argument follows keyword argument"

/-- `_PyPegen_arguments_parsing_error`, `Parser/action_helpers.c`. -/
def argumentsParsingError (e : Ast) : PM Ast := do
  let kw := (seqOf (fieldOf e "keywords")).any fun k =>
    match fieldOf k "arg" with
    | .null => true
    | _ => false
  raiseError0 "SyntaxError" (argumentErrorMessage kw)
  return .null

/-- `_PyPegen_nonparen_genexp_in_call`, `Parser/action_helpers.c`. -/
def nonparenGenexp (a0 a1 : Ast) : PM Ast := do
  let cargs := seqOf (fieldOf a0 "args")
  if cargs.length ≤ 1 then return .null
  let last := (seqOf a1).getLastD .null
  raiseRange "SyntaxError" (cargs.getLastD .null) (lastComprehensionItem last)
    "Generator expression must be parenthesized"
  return .null

/-- `_PyPegen_register_stmts`, `Parser/action_helpers.c`. -/
def registerStmts (a0 : Ast) : PM Ast := do
  let p ← get
  if !p.callInvalidRules then return a0
  match (seqOf a0).getLast? with
  | none => return a0
  | some last =>
    let l := locOf last
    if p.lastStmt.1 > l.lineno then return a0
    modify fun p => { p with lastStmt := (l.lineno, l.colOffset) }
    return a0

/-- Call a helper of `Parser/action_helpers.c`, or a macro of `Parser/pegen.h`. -/
def callHelper (h : Helper) (args : List Ast) : PM Ast := do
  let a0 := args.getD 0 .null
  let a1 := args.getD 1 .null
  let a2 := args.getD 2 .null
  let int (i : Nat) : Int := match args.getD i .null with
    | .int v => v
    | _ => 0
  -- Line numbers in the comments below are `Parser/action_helpers.c`.
  match h with
  | .dummy_name => return rec_ .PDummy []  -- :13-16
  | .singleton_seq => return .seq [a0]  -- :20-29
  | .seq_insert_in_front => return .seq (a0 :: seqOf a1)  -- :33-50, NULL gives [a0]
  | .seq_append_to_end => return .seq (seqOf a0 ++ [a1])  -- :54-71, NULL gives [a1]
  | .seq_flatten => return .seq ((seqOf a0).flatMap seqOf)  -- :86-106
  | .seq_first_item => return (seqOf a0).headD .null  -- :116-119
  | .seq_last_item => return (seqOf a0).getLastD .null  -- :109-113: seq[len - 1]
  | .join_names_with_dot =>
    -- `_PyPegen_join_names_with_dot`, `Parser/action_helpers.c:123-139`: `"%U.%U"` of the two
    -- ids, a `Load` `Name` from the first name's start to the second's end.
    let id (e : Ast) := match fieldOf e "id" with
      | .ident s => s
      | _ => []
    let la := locOf a0
    let lb := locOf a1
    return mkAt .Name [.ident (id a0 ++ [46] ++ id a1), rec_ .Load []]
      ⟨la.lineno, la.colOffset, lb.endLineno, lb.endColOffset⟩
  | .seq_count_dots => return .int (countDots a0)  -- :143-161
  | .alias_for_star =>
    return mkAst .alias_ ([.ident [42], .null] ++ args)
  | .map_names_to_ids => return .seq ((seqOf a0).map (fieldOf · "id"))  -- :180-194
  | .cmpop_expr_pair => return rec_ .PCmpopExprPair [a0, a1]  -- :198-208
  | .get_cmpops => return .seq ((seqOf a0).map (recField · 0))  -- :211-225
  | .get_exprs => return .seq ((seqOf a0).map (recField · 1))  -- :228-242
  | .set_expr_context => return setExprContext a1 100000 a0
  | .key_value_pair => return rec_ .PKeyValuePair [a0, a1]  -- :352-361
  | .get_keys => return .seq ((seqOf a0).map (recField · 0))  -- :365-377
  | .get_values => return .seq ((seqOf a0).map (recField · 1))  -- :381-393
  | .key_pattern_pair => return rec_ .PKeyPatternPair [a0, a1]  -- :397-406
  | .get_pattern_keys => return .seq ((seqOf a0).map (recField · 0))  -- :410-422
  | .get_patterns => return .seq ((seqOf a0).map (recField · 1))  -- :426-438
  | .name_default_pair => return rec_ .PNameDefaultPair [addTypeComment a0 a2, a1]  -- :442-454
  | .slash_with_default => return rec_ .PSlashWithDefault [a0, a1]  -- :458-467
  | .star_etc => return rec_ .PStarEtc [a0, a1, a2]  -- :471-481
  | .join_sequences => return joinSeq a0 a1  -- :484-502
  | .make_arguments =>
    return makeArguments a0 a1 a2 (args.getD 3 .null) (args.getD 4 .null)
  | .empty_arguments => return emptyArguments
  | .augoperator => return rec_ .PAugOperator [a0]  -- :727-735
  | .function_def_decorators => return functionDefDecorators a0 a1
  | .class_def_decorators => return classDefDecorators a0 a1
  | .keyword_or_starred => return rec_ .PKeywordOrStarred [a0, a1]  -- :781-790
  | .seq_extract_starred_exprs => return seqExtractStarred a0  -- :808-827
  | .seq_delete_starred_exprs => return seqDeleteStarred a0  -- :831-851
  | .ensure_imaginary => ensureImaginary a0
  | .ensure_real => ensureReal a0
  | .make_module =>  -- :874-897, the TypeIgnore list or NULL (read back as [])
    let ti := (← get).typeIgnores.map fun (line, tag) =>
      mkAst .TypeIgnore [.int line, .str (utf8Decode tag)]
    return mkAst .Module [a0, .seq ti]
  | .add_type_comment_to_arg => return addTypeComment a0 a1  -- :914-930
  | .NEW_TYPE_COMMENT => return typeCommentOf a0  -- :900-911
  | .check_barry_as_flufl => checkBarry a0
  | .check_legacy_stmt => return .int (if isLegacyStmt a0 then 1 else 0)
  | .raise_error_for_missing_comma => raiseErrorForMissingComma a0 a1
  | .tokens_are_adjacent =>
    match a0, a1 with
    | .tok x, .tok y =>
      return .int (if x.endLineno == y.lineno && x.endColOffset == y.colOffset then 1 else 0)
    | _, _ => return .int 0
  | .check_fstring_conversion => checkFstringConversion a0 a1
  | .setup_full_format_spec => setupFullFormatSpec a0 a1 (int 2) (int 3) (int 4) (int 5)
  | .get_expr_name =>
    match exprName a0 with
    | some s => return .str (s.toList.map Char.toNat)
    | none =>
      setErr (exprNameErr a0)
      return .null
  | .get_last_comprehension_item => return lastComprehensionItem a0
  | .collect_call_seqs => return collectCallSeqs a0 a1 (int 2) (int 3) (int 4) (int 5)
  | .arguments_parsing_error => argumentsParsingError a0
  | .nonparen_genexp_in_call => nonparenGenexp a0 a1
  | .template_str =>
    match ← getResizedExprs a0 a1 a2 true with
    | none => return .null
    | some xs =>
      let la := locOf a0
      let lb := locOf a2
      return mkAt .TemplateStr [.seq xs] ⟨la.lineno, la.colOffset, lb.endLineno, lb.endColOffset⟩
  | .joined_str =>
    match ← getResizedExprs a0 a1 a2 false with
    | none => return .null
    | some xs =>
      let la := locOf a0
      let lb := locOf a2
      return mkAt .JoinedStr [.seq xs] ⟨la.lineno, la.colOffset, lb.endLineno, lb.endColOffset⟩
  | .decoded_constant_from_token =>
    match a0 with
    | .tok t =>
      let p ← get
      let raw := p.tok.insideFString && p.tok.mode.raw
      match ← decodeString raw t.bytes (some t) with
      | none => return .null
      | some s => return mkAt .Constant [.const (.str s), .null] (tokLoc t)
    | _ => return .null
  | .constant_from_token =>
    match a0 with
    | .tok t => return mkAt .Constant [.const (.str (utf8Decode t.bytes)), .null] (tokLoc t)
    | _ => return .null
  | .constant_from_string =>
    match a0 with
    | .tok t =>
      match ← parseString t with
      | .fail =>
        let _ ← raiseDecodeError
        return .null
      | v =>
        let c : PyConst := match v with
          | .str s => .str s
          | .bytes s => .bytes s
          | .fail => .none
        let kind : Ast := if t.bytes.head? == some 117 then .str [117] else .null
        return mkAt .Constant [.const c, kind] (tokLoc t)
    | _ => return .null
  | .interpolation =>
    return interpolation a0 a1 a2 (args.getD 3 .null) (args.getD 4 .null)
      (int 5) (int 6) (int 7) (int 8)
  | .formatted_value =>
    return formattedValue a0 a1 a2 (args.getD 3 .null) (args.getD 4 .null)
      (int 5) (int 6) (int 7) (int 8)
  | .concatenate_strings => concatenateStrings a0 (int 1) (int 2) (int 3) (int 4)
  | .concatenate_tstrings =>
    return mkAt .TemplateStr [.seq (buildConcatenatedStr a0)] ⟨int 1, int 2, int 3, int 4⟩
  | .checked_from_import =>
    checkedFromImport a0 a1 (args.getD 2 .null) (args.getD 3 .null) (int 4) (int 5) (int 6) (int 7)
  | .register_stmts => registerStmts a0
  | .interactive_exit => return .null
  | .PyErr_Occurred => return .int (if (← get).errOccurred then 1 else 0)
  | .asdl_seq_LEN => return .int ((seqOf a0).length : Int)
  | .asdl_seq_GET => return (seqOf a0).getD (int 1).toNat .null
  | .PyBytes_AS_STRING =>
    return a0
  | .RAISE_SYNTAX_ERROR =>
    raiseError "SyntaxError" false (msgOf args)
    return .null
  | .RAISE_INDENTATION_ERROR =>
    raiseError "IndentationError" false (msgOf args)
    return .null
  | .RAISE_SYNTAX_ERROR_ON_NEXT_TOKEN =>
    raiseError "SyntaxError" true (msgOf args)
    return .null
  | .RAISE_SYNTAX_ERROR_KNOWN_LOCATION =>
    raiseRange "SyntaxError" a0 a0 (msgOf (args.drop 1))
    return .null
  | .RAISE_SYNTAX_ERROR_KNOWN_RANGE =>
    raiseRange "SyntaxError" a0 a1 (msgOf (args.drop 2))
    return .null
  | .RAISE_SYNTAX_ERROR_STARTING_FROM =>
    let l := locOf a0
    raiseErrorKnownLocation "SyntaxError" l.lineno l.colOffset (-5) (-5) (msgOf (args.drop 1))
    return .null
  | .RAISE_SYNTAX_ERROR_INVALID_TARGET =>
    match invalidTarget (int 0).toNat 100000 a1 with
    | .null => return .null
    | t =>
      let what := (exprName t).getD ""
      let msg := if int 0 == 0 || int 0 == 2 then s!"cannot assign to {what}"
        else s!"cannot delete {what}"
      raiseRange "SyntaxError" t t msg
      return .null
  | .RAISE_ERROR_KNOWN_LOCATION =>
    raiseErrorKnownLocation "SyntaxError" (int 1) (int 2) (int 3) (int 4)
      (msgOf (args.drop 5))
    return .null

/-- C truth value: non-`NULL`, nonzero. -/
def truth : Ast → Bool
  | .null => false
  | .int 0 => false
  | _ => true

/-- The location values `EXTRA` expands to. -/
structure Extra where
  startLine : Int := 0
  startCol : Int := 0
  endLine : Int := 0
  endCol : Int := 0
  deriving Inhabited

/-- `x->lineno` etc., on a node or a token, and members of parser records. -/
def attrOf (a : Ast) (name : String) : Ast :=
  let l := locOf a
  if name == "lineno" then .int l.lineno
  else if name == "col_offset" then .int l.colOffset
  else if name == "end_lineno" then .int l.endLineno
  else if name == "end_col_offset" then .int l.endColOffset
  else if name == "level" then
    match a with
    | .tok t => .int t.level
    | _ => .null
  else if name == "bytes" then
    match a with
    | .tok t => .str (utf8Decode t.bytes)
    | _ => .null
  else if name == "key" then recField a 0
  else if name == "value" then recField a 1
  else .null

/-- Evaluate a C action. -/
def evalA (env : Array Ast) (ex : Extra) : AE → PM Ast
  | .var i => return env.getD i .null
  | .null => return .null
  | .extra0 => return .int ex.startLine
  | .extra1 => return .int ex.startCol
  | .extra2 => return .int ex.endLine
  | .extra3 => return .int ex.endCol
  | .lastTok => do
    let p ← get
    return .tok (p.tokenAt (p.mark - 1))
  | .tokState => return .null
  | .pyNone => return .const .none
  | .pyTrue => return .const .true_
  | .pyFalse => return .const .false_
  | .pyEllipsis => return .const .ellipsis
  | .int n => return .int n
  | .str s => return .str (s.toList.map Char.toNat)
  | .ctor c => return .node c [] none
  | .mk c args => do return mkAst c (← evalList env ex args)
  | .call h args => do callHelper h (← evalList env ex args)
  | .check e => do
    let v ← evalA env ex e
    match v with
    | .null => modify fun p => { p with errorIndicator := true }
    | _ => pure ()
    return v
  | .checkNull e => do
    let v ← evalA env ex e
    match v with
    | .null =>
      if (← get).errOccurred then modify fun p => { p with errorIndicator := true }
    | _ => pure ()
    return v
  | .checkVersion v msg node => do
    let n ← evalA env ex node
    match n with
    | .null =>
      modify fun p => { p with errorIndicator := true }
      return .null
    | _ =>
      let ver ← evalA env ex v
      let m ← evalA env ex msg
      let version := match ver with
        | .int i => i
        | _ => 0
      if ((← get).featureVersion : Int) < version then
        modify fun p => { p with errorIndicator := true }
        let text := match m with
          | .str s => cpsStr s
          | _ => ""
        raiseError0 "SyntaxError" s!"{text} only supported in Python 3.{version} and greater"
        return .null
      return n
  | .ite c a b => do
    if truth (← evalA env ex c) then evalA env ex a else evalA env ex b
  | .and_ a b => do
    if truth (← evalA env ex a) then
      return .int (if truth (← evalA env ex b) then 1 else 0)
    return .int 0
  | .or_ a b => do
    if truth (← evalA env ex a) then return .int 1
    return .int (if truth (← evalA env ex b) then 1 else 0)
  | .eq a b => do
    let x ← evalA env ex a
    let y ← evalA env ex b
    return .int (if x == y then 1 else 0)
  | .not_ a => do return .int (if truth (← evalA env ex a) then 0 else 1)
  | .sub a b => do
    match ← evalA env ex a, ← evalA env ex b with
    | .int x, .int y => return .int (x - y)
    | _, _ => return .null
  | .add a b => do
    match ← evalA env ex a, ← evalA env ex b with
    | .int x, .int y => return .int (x + y)
    | _, _ => return .null
  | .field e name => do return fieldOf (← evalA env ex e) name
  | .kind e => do
    match ← evalA env ex e with
    | .node .PAugOperator [k] _ => return k
    | .node c _ _ => return .node c [] none
    | _ => return .null
  | .attr e name => do return attrOf (← evalA env ex e) name
where
  evalList (env : Array Ast) (ex : Extra) : List AE → PM (List Ast)
    | [] => return []
    | a :: as => do
      let v ← evalA env ex a
      return v :: (← evalList env ex as)

end PyLean.PyGrammar.Peg
