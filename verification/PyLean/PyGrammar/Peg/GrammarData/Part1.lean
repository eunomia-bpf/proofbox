/-
SPDX-License-Identifier: Apache-2.0
Copyright 2026 David Andrews
From python-formalization (https://github.com/Broyojo/python-formalization), revision
638ff911e00af6fd70c1f431f7b7a0428bac840c.
Excerpts of CPython quoted in comments are Copyright (c) 2001 Python Software Foundation
and remain under the PSF License Version 2.
Modified: split into smaller files; declarations are unchanged.
-/
import PyLean.PyGrammar.Peg.Syntax

/-! Rules of `Grammar/python.gram` as data (generated). -/

set_option maxRecDepth 8000

namespace PyLean.PyGrammar.Peg

def r0 : Rule := { name := "file", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.opt (.rule 4)), (.call (.tok 0))], action := (some (.call .make_module [(.var 0)])), nvars := 2, guardInvalid := false, extra := false }] }

def r1 : Rule := { name := "interactive", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 7))], action := (some (.mk .Interactive [(.var 0)])), nvars := 1, guardInvalid := false, extra := false }] }

def r2 : Rule := { name := "eval", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 108)), (.call (.rule 278)), (.call (.tok 0))], action := (some (.mk .Expression [(.var 0)])), nvars := 3, guardInvalid := false, extra := false }] }

def r3 : Rule := { name := "func_type", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 7)), (.opt (.rule 206)), (.call (.tok 8)), (.call (.tok 51)), (.call (.rule 109)), (.call (.rule 278)), (.call (.tok 0))], action := (some (.mk .FunctionType [(.var 1), (.var 4)])), nvars := 7, guardInvalid := false, extra := false }] }

def r4 : Rule := { name := "statements", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 279))], action := (some (.call .seq_flatten [(.var 0)])), nvars := 1, guardInvalid := false, extra := false }] }

def r5 : Rule := { name := "statement", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 10))], action := (some (.call .register_stmts [(.call .singleton_seq [(.var 0)])])), nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 8))], action := (some (.var 0)), nvars := 1, guardInvalid := false, extra := false }] }

def r6 : Rule := { name := "single_compound_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 10))], action := (some (.call .register_stmts [(.call .singleton_seq [(.var 0)])])), nvars := 1, guardInvalid := false, extra := false }] }

def r7 : Rule := { name := "statement_newline", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 6)), (.call (.tok 4))], action := (some (.var 0)), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.rule 8))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 4))], action := (some (.call .singleton_seq [(.check (.mk .Pass [.extra0, .extra1, .extra2, .extra3]))])), nvars := 1, guardInvalid := false, extra := true },
  { items := [(.call (.tok 0))], action := (some (.call .interactive_exit [])), nvars := 1, guardInvalid := false, extra := false }] }

def r8 : Rule := { name := "simple_stmts", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 9)), (.look false (.tok 13)), (.call (.tok 4))], action := (some (.call .singleton_seq [(.var 0)])), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.rule 281)), (.opt (.tok 13)), (.call (.tok 4))], action := (some (.var 0)), nvars := 3, guardInvalid := false, extra := false }] }

def r9 : Rule := { name := "simple_stmt", kind := .normal, memo := true, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 11))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.look true (.softKw [116, 121, 112, 101])), (.call (.rule 101))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.look true (.rule 282)), (.call (.rule 24))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 112))], action := (some (.mk .Expr [(.var 0), .extra0, .extra1, .extra2, .extra3])), nvars := 1, guardInvalid := false, extra := true },
  { items := [(.look true (.tok 522)), (.call (.rule 14))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.look true (.tok 632)), (.call (.rule 15))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.look true (.tok 527)), (.call (.rule 16))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.look true (.tok 634)), (.call (.rule 21))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.look true (.tok 588)), (.call (.rule 22))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.look true (.tok 638)), (.call (.rule 23))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.look true (.tok 528)), (.call (.rule 17))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.look true (.tok 529)), (.call (.rule 18))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.look true (.tok 530)), (.call (.rule 19))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.look true (.tok 531)), (.call (.rule 20))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r10 : Rule := { name := "compound_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.look true (.rule 283)), (.call (.rule 37))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.look true (.tok 700)), (.call (.rule 54))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.look true (.rule 284)), (.call (.rule 35))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.look true (.rule 285)), (.call (.rule 59))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.look true (.rule 286)), (.call (.rule 58))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.look true (.tok 674)), (.call (.rule 61))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.look true (.tok 707)), (.call (.rule 57))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 65))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r11 : Rule := { name := "assignment", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call .name), (.call (.tok 11)), (.call (.rule 109)), (.opt (.rule 287))], action := (some (.checkVersion (.int 6) (.str "Variable annotation syntax is") (.mk .AnnAssign [(.check (.call .set_expr_context [(.var 0), (.ctor .Store)])), (.var 2), (.var 3), (.int 1), .extra0, .extra1, .extra2, .extra3]))), nvars := 4, guardInvalid := false, extra := true },
  { items := [(.call (.rule 288)), (.call (.tok 11)), (.call (.rule 109)), (.opt (.rule 287))], action := (some (.checkVersion (.int 6) (.str "Variable annotations syntax is") (.mk .AnnAssign [(.var 0), (.var 2), (.var 3), (.int 0), .extra0, .extra1, .extra2, .extra3]))), nvars := 4, guardInvalid := false, extra := true },
  { items := [(.call (.rule 289)), (.call (.rule 12)), (.look false (.tok 22)), (.opt (.tok 57))], action := (some (.mk .Assign [(.var 0), (.var 1), (.call .NEW_TYPE_COMMENT [(.var 2)]), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.rule 199)), (.call (.rule 13)), .cut, (.call (.rule 12))], action := (some (.mk .AugAssign [(.var 0), (.kind (.var 1)), (.var 3), .extra0, .extra1, .extra2, .extra3])), nvars := 4, guardInvalid := false, extra := true },
  { items := [(.call (.rule 216))], action := none, nvars := 1, guardInvalid := true, extra := false }] }

def r12 : Rule := { name := "annotated_rhs", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 111))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 112))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r13 : Rule := { name := "augassign", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 36))], action := (some (.call .augoperator [(.ctor .Add)])), nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 37))], action := (some (.call .augoperator [(.ctor .Sub)])), nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 38))], action := (some (.call .augoperator [(.ctor .Mult)])), nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 50))], action := (some (.checkVersion (.int 5) (.str "The '@' operator is") (.call .augoperator [(.ctor .MatMult)]))), nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 39))], action := (some (.call .augoperator [(.ctor .Div)])), nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 40))], action := (some (.call .augoperator [(.ctor .Mod)])), nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 41))], action := (some (.call .augoperator [(.ctor .BitAnd)])), nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 42))], action := (some (.call .augoperator [(.ctor .BitOr)])), nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 43))], action := (some (.call .augoperator [(.ctor .BitXor)])), nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 44))], action := (some (.call .augoperator [(.ctor .LShift)])), nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 45))], action := (some (.call .augoperator [(.ctor .RShift)])), nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 46))], action := (some (.call .augoperator [(.ctor .Pow)])), nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 48))], action := (some (.call .augoperator [(.ctor .FloorDiv)])), nvars := 1, guardInvalid := false, extra := false }] }

def r14 : Rule := { name := "return_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 522)), (.opt (.rule 112))], action := (some (.mk .Return [(.var 1), .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true }] }

def r15 : Rule := { name := "raise_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 632)), (.call (.rule 109)), (.call (.tok 650)), (.call (.rule 109))], action := (some (.mk .Raise [(.var 1), (.var 3), .extra0, .extra1, .extra2, .extra3])), nvars := 4, guardInvalid := false, extra := true },
  { items := [(.call (.rule 218))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.tok 632)), (.call (.rule 109))], action := (some (.mk .Raise [(.var 1), .null, .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true },
  { items := [(.call (.tok 632))], action := (some (.mk .Raise [.null, .null, .extra0, .extra1, .extra2, .extra3])), nvars := 1, guardInvalid := false, extra := true }] }

def r16 : Rule := { name := "pass_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 527))], action := (some (.mk .Pass [.extra0, .extra1, .extra2, .extra3])), nvars := 1, guardInvalid := false, extra := true }] }

def r17 : Rule := { name := "break_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 528))], action := (some (.mk .Break [.extra0, .extra1, .extra2, .extra3])), nvars := 1, guardInvalid := false, extra := true }] }

def r18 : Rule := { name := "continue_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 529))], action := (some (.mk .Continue [.extra0, .extra1, .extra2, .extra3])), nvars := 1, guardInvalid := false, extra := true }] }

def r19 : Rule := { name := "global_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 530)), (.call (.rule 291))], action := (some (.mk .Global [(.check (.call .map_names_to_ids [(.var 1)])), .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true }] }

def r20 : Rule := { name := "nonlocal_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 531)), (.call (.rule 291))], action := (some (.mk .Nonlocal [(.check (.call .map_names_to_ids [(.var 1)])), .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true }] }

def r21 : Rule := { name := "del_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 634)), (.call (.rule 203)), (.look true (.rule 292))], action := (some (.mk .Delete [(.var 1), .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true },
  { items := [(.call (.rule 219))], action := none, nvars := 1, guardInvalid := true, extra := false }] }

def r22 : Rule := { name := "yield_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 111))], action := (some (.mk .Expr [(.var 0), .extra0, .extra1, .extra2, .extra3])), nvars := 1, guardInvalid := false, extra := true }] }

def r23 : Rule := { name := "assert_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 220))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.tok 638)), (.call (.rule 109)), (.opt (.rule 293))], action := (some (.mk .Assert [(.var 1), (.var 2), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true }] }

def r24 : Rule := { name := "import_stmt", kind := .normal, memo := true, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 237))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.rule 25))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 26))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r25 : Rule := { name := "import_name", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.opt (.softKw [108, 97, 122, 121])), (.call (.tok 651)), (.call (.rule 30))], action := (some (.mk .Import [(.var 2), (.ite (.var 0) (.int 1) (.int 0)), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true }] }

def r26 : Rule := { name := "import_from", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 240))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.opt (.softKw [108, 97, 122, 121])), (.call (.tok 650)), (.call (.rule 294)), (.call (.rule 32)), (.call (.tok 651)), (.call (.rule 27))], action := (some (.call .checked_from_import [(.var 2), (.var 3), (.var 5), (.var 0), .extra0, .extra1, .extra2, .extra3])), nvars := 6, guardInvalid := false, extra := true },
  { items := [(.opt (.softKw [108, 97, 122, 121])), (.call (.tok 650)), (.call (.rule 295)), (.call (.tok 651)), (.call (.rule 27))], action := (some (.mk .ImportFrom [.null, (.var 4), (.call .seq_count_dots [(.var 2)]), (.ite (.var 0) (.int 1) (.int 0)), .extra0, .extra1, .extra2, .extra3])), nvars := 5, guardInvalid := false, extra := true }] }

def r27 : Rule := { name := "import_from_targets", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 7)), (.call (.rule 28)), (.opt (.tok 12)), (.call (.tok 8))], action := (some (.var 1)), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.rule 28)), (.look false (.tok 12))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 16))], action := (some (.call .singleton_seq [(.check (.call .alias_for_star [.extra0, .extra1, .extra2, .extra3]))])), nvars := 1, guardInvalid := false, extra := true },
  { items := [(.call (.rule 241))], action := none, nvars := 1, guardInvalid := true, extra := false }] }

def r28 : Rule := { name := "import_from_as_names", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 297))], action := (some (.var 0)), nvars := 1, guardInvalid := false, extra := false }] }

def r29 : Rule := { name := "import_from_as_name", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 239))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call .name), (.opt (.rule 298))], action := (some (.mk .alias_ [(.field (.var 0) "id"), (.ite (.var 1) (.field (.var 1) "id") .null), .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true }] }

def r30 : Rule := { name := "dotted_as_names", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 300))], action := (some (.var 0)), nvars := 1, guardInvalid := false, extra := false }] }

def r31 : Rule := { name := "dotted_as_name", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 238))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.rule 32)), (.opt (.rule 298))], action := (some (.mk .alias_ [(.field (.var 0) "id"), (.ite (.var 1) (.field (.var 1) "id") .null), .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true }] }

def r32 : Rule := { name := "dotted_name", kind := .normal, memo := false, leftRec := true, leader := true, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 32)), (.call (.tok 23)), (.call .name)], action := (some (.call .join_names_with_dot [(.var 0), (.var 2)])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call .name)], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r33 : Rule := { name := "block", kind := .normal, memo := true, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 4)), (.call (.tok 5)), (.call (.rule 4)), (.call (.tok 6))], action := (some (.var 2)), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.rule 8))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 221))], action := none, nvars := 1, guardInvalid := true, extra := false }] }

def r34 : Rule := { name := "decorators", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 301))], action := (some (.var 0)), nvars := 1, guardInvalid := false, extra := false }] }

def r35 : Rule := { name := "class_def", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 34)), (.call (.rule 36))], action := (some (.call .class_def_decorators [(.var 0), (.var 1)])), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.rule 36))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r36 : Rule := { name := "class_def_raw", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 262))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.tok 719)), (.call .name), (.opt (.rule 102)), (.opt (.rule 302)), (.call (.tok 11)), (.call (.rule 33))], action := (some (.mk .ClassDef [(.field (.var 1) "id"), (.ite (.var 3) (.field (.var 3) "args") .null), (.ite (.var 3) (.field (.var 3) "keywords") .null), (.var 5), .null, (.var 2), .extra0, .extra1, .extra2, .extra3])), nvars := 6, guardInvalid := false, extra := true }] }

def r37 : Rule := { name := "function_def", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 34)), (.call (.rule 38))], action := (some (.call .function_def_decorators [(.var 0), (.var 1)])), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.rule 38))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r38 : Rule := { name := "function_def_raw", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 261))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.tok 717)), (.call .name), (.opt (.rule 102)), (.call (.tok 7)), (.opt (.rule 39)), (.call (.tok 8)), (.opt (.rule 303)), (.call (.tok 11)), (.opt (.rule 207)), (.call (.rule 33))], action := (some (.mk .FunctionDef [(.field (.var 1) "id"), (.ite (.var 4) (.var 4) (.check (.call .empty_arguments []))), (.var 9), .null, (.var 6), (.call .NEW_TYPE_COMMENT [(.var 8)]), (.var 2), .extra0, .extra1, .extra2, .extra3])), nvars := 10, guardInvalid := false, extra := true },
  { items := [(.call (.tok 716)), (.call (.tok 717)), (.call .name), (.opt (.rule 102)), (.call (.tok 7)), (.opt (.rule 39)), (.call (.tok 8)), (.opt (.rule 303)), (.call (.tok 11)), (.opt (.rule 207)), (.call (.rule 33))], action := (some (.checkVersion (.int 5) (.str "Async functions are") (.mk .AsyncFunctionDef [(.field (.var 2) "id"), (.ite (.var 5) (.var 5) (.check (.call .empty_arguments []))), (.var 10), .null, (.var 7), (.call .NEW_TYPE_COMMENT [(.var 9)]), (.var 3), .extra0, .extra1, .extra2, .extra3]))), nvars := 11, guardInvalid := false, extra := true }] }

def r39 : Rule := { name := "params", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 223))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.rule 40))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r40 : Rule := { name := "parameters", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 41)), (.call (.rule 304)), (.call (.rule 305)), (.opt (.rule 43))], action := (some (.checkVersion (.int 8) (.str "Positional-only parameters are") (.call .make_arguments [(.var 0), .null, (.var 1), (.var 2), (.var 3)]))), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.rule 42)), (.call (.rule 305)), (.opt (.rule 43))], action := (some (.checkVersion (.int 8) (.str "Positional-only parameters are") (.call .make_arguments [.null, (.var 0), .null, (.var 1), (.var 2)]))), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.rule 306)), (.call (.rule 305)), (.opt (.rule 43))], action := (some (.call .make_arguments [.null, .null, (.var 0), (.var 1), (.var 2)])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.rule 307)), (.opt (.rule 43))], action := (some (.call .make_arguments [.null, .null, .null, (.var 0), (.var 1)])), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.rule 43))], action := (some (.call .make_arguments [.null, .null, .null, .null, (.var 0)])), nvars := 1, guardInvalid := false, extra := false }] }

def r41 : Rule := { name := "slash_no_default", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 306)), (.call (.tok 17)), (.call (.tok 12))], action := (some (.var 0)), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.rule 306)), (.call (.tok 17)), (.look true (.tok 8))], action := (some (.var 0)), nvars := 2, guardInvalid := false, extra := false }] }

def r42 : Rule := { name := "slash_with_default", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 304)), (.call (.rule 307)), (.call (.tok 17)), (.call (.tok 12))], action := (some (.call .slash_with_default [(.var 0), (.var 1)])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.rule 304)), (.call (.rule 307)), (.call (.tok 17)), (.look true (.tok 8))], action := (some (.call .slash_with_default [(.var 0), (.var 1)])), nvars := 3, guardInvalid := false, extra := false }] }

def r43 : Rule := { name := "star_etc", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 225))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.tok 16)), (.call (.rule 45)), (.call (.rule 308)), (.opt (.rule 44))], action := (some (.call .star_etc [(.var 1), (.var 2), (.var 3)])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.tok 16)), (.call (.rule 46)), (.call (.rule 308)), (.opt (.rule 44))], action := (some (.call .star_etc [(.var 1), (.var 2), (.var 3)])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.tok 16)), (.call (.tok 12)), (.call (.rule 309)), (.opt (.rule 44))], action := (some (.call .star_etc [.null, (.var 2), (.var 3)])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.rule 44))], action := (some (.call .star_etc [.null, .null, (.var 0)])), nvars := 1, guardInvalid := false, extra := false }] }

def r44 : Rule := { name := "kwds", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 226))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.tok 35)), (.call (.rule 45))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r45 : Rule := { name := "param_no_default", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 49)), (.call (.tok 12)), (.opt (.tok 57))], action := (some (.call .add_type_comment_to_arg [(.var 0), (.var 2)])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.rule 49)), (.opt (.tok 57)), (.look true (.tok 8))], action := (some (.call .add_type_comment_to_arg [(.var 0), (.var 1)])), nvars := 2, guardInvalid := false, extra := false }] }

def r46 : Rule := { name := "param_no_default_star_annotation", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 50)), (.call (.tok 12)), (.opt (.tok 57))], action := (some (.call .add_type_comment_to_arg [(.var 0), (.var 2)])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.rule 50)), (.opt (.tok 57)), (.look true (.tok 8))], action := (some (.call .add_type_comment_to_arg [(.var 0), (.var 1)])), nvars := 2, guardInvalid := false, extra := false }] }

def r47 : Rule := { name := "param_with_default", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 49)), (.call (.rule 53)), (.call (.tok 12)), (.opt (.tok 57))], action := (some (.call .name_default_pair [(.var 0), (.var 1), (.var 3)])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.rule 49)), (.call (.rule 53)), (.opt (.tok 57)), (.look true (.tok 8))], action := (some (.call .name_default_pair [(.var 0), (.var 1), (.var 2)])), nvars := 3, guardInvalid := false, extra := false }] }

def r48 : Rule := { name := "param_maybe_default", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 49)), (.opt (.rule 53)), (.call (.tok 12)), (.opt (.tok 57))], action := (some (.call .name_default_pair [(.var 0), (.var 1), (.var 3)])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.rule 49)), (.opt (.rule 53)), (.opt (.tok 57)), (.look true (.tok 8))], action := (some (.call .name_default_pair [(.var 0), (.var 1), (.var 2)])), nvars := 3, guardInvalid := false, extra := false }] }

def r49 : Rule := { name := "param", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call .name), (.opt (.rule 51))], action := (some (.mk .arg_ [(.field (.var 0) "id"), (.var 1), .null, .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true }] }

def r50 : Rule := { name := "param_star_annotation", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call .name), (.call (.rule 52))], action := (some (.mk .arg_ [(.field (.var 0) "id"), (.var 1), .null, .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true }] }

def r51 : Rule := { name := "annotation", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 11)), (.call (.rule 109))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r52 : Rule := { name := "star_annotation", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 11)), (.call (.rule 113))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r53 : Rule := { name := "default", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 22)), (.call (.rule 109))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.rule 224))], action := none, nvars := 1, guardInvalid := true, extra := false }] }

def r54 : Rule := { name := "if_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 256))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.tok 700)), (.call (.rule 119)), (.call (.tok 11)), (.call (.rule 33)), (.call (.rule 55))], action := (some (.mk .If [(.var 1), (.var 3), (.check (.call .singleton_seq [(.var 4)])), .extra0, .extra1, .extra2, .extra3])), nvars := 5, guardInvalid := false, extra := true },
  { items := [(.call (.tok 700)), (.call (.rule 119)), (.call (.tok 11)), (.call (.rule 33)), (.opt (.rule 56))], action := (some (.mk .If [(.var 1), (.var 3), (.var 4), .extra0, .extra1, .extra2, .extra3])), nvars := 5, guardInvalid := false, extra := true }] }

def r55 : Rule := { name := "elif_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 257))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.tok 705)), (.call (.rule 119)), (.call (.tok 11)), (.call (.rule 33)), (.call (.rule 55))], action := (some (.mk .If [(.var 1), (.var 3), (.check (.call .singleton_seq [(.var 4)])), .extra0, .extra1, .extra2, .extra3])), nvars := 5, guardInvalid := false, extra := true },
  { items := [(.call (.tok 705)), (.call (.rule 119)), (.call (.tok 11)), (.call (.rule 33)), (.opt (.rule 56))], action := (some (.mk .If [(.var 1), (.var 3), (.var 4), .extra0, .extra1, .extra2, .extra3])), nvars := 5, guardInvalid := false, extra := true }] }

def r56 : Rule := { name := "else_block", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 258))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.tok 704)), (.call (.forcedTok 11 ":")), (.call (.rule 33))], action := (some (.var 2)), nvars := 3, guardInvalid := false, extra := false }] }

def r57 : Rule := { name := "while_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 259))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.tok 707)), (.call (.rule 119)), (.call (.tok 11)), (.call (.rule 33)), (.opt (.rule 56))], action := (some (.mk .While [(.var 1), (.var 3), (.var 4), .extra0, .extra1, .extra2, .extra3])), nvars := 5, guardInvalid := false, extra := true }] }

def r58 : Rule := { name := "for_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 260))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.tok 712)), (.call (.rule 193)), (.call (.tok 713)), .cut, (.call (.rule 112)), (.call (.tok 11)), (.opt (.tok 57)), (.call (.rule 33)), (.opt (.rule 56))], action := (some (.mk .For [(.var 1), (.var 4), (.var 7), (.var 8), (.call .NEW_TYPE_COMMENT [(.var 6)]), .extra0, .extra1, .extra2, .extra3])), nvars := 9, guardInvalid := false, extra := true },
  { items := [(.call (.tok 716)), (.call (.tok 712)), (.call (.rule 193)), (.call (.tok 713)), .cut, (.call (.rule 112)), (.call (.tok 11)), (.opt (.tok 57)), (.call (.rule 33)), (.opt (.rule 56))], action := (some (.checkVersion (.int 5) (.str "Async for loops are") (.mk .AsyncFor [(.var 2), (.var 5), (.var 8), (.var 9), (.call .NEW_TYPE_COMMENT [(.var 7)]), .extra0, .extra1, .extra2, .extra3]))), nvars := 10, guardInvalid := false, extra := true },
  { items := [(.call (.rule 235))], action := none, nvars := 1, guardInvalid := true, extra := false }] }

def r59 : Rule := { name := "with_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 243))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.tok 665)), (.call (.tok 7)), (.call (.rule 311)), (.opt (.tok 12)), (.call (.tok 8)), (.call (.tok 11)), (.opt (.tok 57)), (.call (.rule 33))], action := (some (.mk .With [(.var 2), (.var 7), (.call .NEW_TYPE_COMMENT [(.var 6)]), .extra0, .extra1, .extra2, .extra3])), nvars := 8, guardInvalid := false, extra := true },
  { items := [(.call (.tok 665)), (.call (.rule 311)), (.call (.tok 11)), (.opt (.tok 57)), (.call (.rule 33))], action := (some (.mk .With [(.var 1), (.var 4), (.call .NEW_TYPE_COMMENT [(.var 3)]), .extra0, .extra1, .extra2, .extra3])), nvars := 5, guardInvalid := false, extra := true },
  { items := [(.call (.tok 716)), (.call (.tok 665)), (.call (.tok 7)), (.call (.rule 311)), (.opt (.tok 12)), (.call (.tok 8)), (.call (.tok 11)), (.call (.rule 33))], action := (some (.checkVersion (.int 5) (.str "Async with statements are") (.mk .AsyncWith [(.var 3), (.var 7), .null, .extra0, .extra1, .extra2, .extra3]))), nvars := 8, guardInvalid := false, extra := true },
  { items := [(.call (.tok 716)), (.call (.tok 665)), (.call (.rule 311)), (.call (.tok 11)), (.opt (.tok 57)), (.call (.rule 33))], action := (some (.checkVersion (.int 5) (.str "Async with statements are") (.mk .AsyncWith [(.var 2), (.var 5), (.call .NEW_TYPE_COMMENT [(.var 4)]), .extra0, .extra1, .extra2, .extra3]))), nvars := 6, guardInvalid := false, extra := true },
  { items := [(.call (.rule 242))], action := none, nvars := 1, guardInvalid := true, extra := false }] }

def r60 : Rule := { name := "with_item", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 109)), (.call (.tok 698)), (.call (.rule 196)), (.look true (.rule 312))], action := (some (.mk .withitem_ [(.var 0), (.var 2)])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.rule 233))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.rule 109))], action := (some (.mk .withitem_ [(.var 0), .null])), nvars := 1, guardInvalid := false, extra := false }] }

def r61 : Rule := { name := "try_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 244))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.tok 674)), (.call (.forcedTok 11 ":")), (.call (.rule 33)), (.call (.rule 64))], action := (some (.mk .Try [(.var 2), .null, .null, (.var 3), .extra0, .extra1, .extra2, .extra3])), nvars := 4, guardInvalid := false, extra := true },
  { items := [(.call (.tok 674)), (.call (.forcedTok 11 ":")), (.call (.rule 33)), (.call (.rule 313)), (.opt (.rule 56)), (.opt (.rule 64))], action := (some (.mk .Try [(.var 2), (.var 3), (.var 4), (.var 5), .extra0, .extra1, .extra2, .extra3])), nvars := 6, guardInvalid := false, extra := true },
  { items := [(.call (.tok 674)), (.call (.forcedTok 11 ":")), (.call (.rule 33)), (.call (.rule 314)), (.opt (.rule 56)), (.opt (.rule 64))], action := (some (.checkVersion (.int 11) (.str "Exception groups are") (.mk .TryStar [(.var 2), (.var 3), (.var 4), (.var 5), .extra0, .extra1, .extra2, .extra3]))), nvars := 6, guardInvalid := false, extra := true }] }

def r62 : Rule := { name := "except_block", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 248))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.tok 695)), (.call (.rule 109)), (.call (.tok 11)), (.call (.rule 33))], action := (some (.mk .ExceptHandler [(.var 1), .null, (.var 3), .extra0, .extra1, .extra2, .extra3])), nvars := 4, guardInvalid := false, extra := true },
  { items := [(.call (.tok 695)), (.call (.rule 109)), (.call (.tok 698)), (.call .name), (.call (.tok 11)), (.call (.rule 33))], action := (some (.mk .ExceptHandler [(.var 1), (.field (.var 3) "id"), (.var 5), .extra0, .extra1, .extra2, .extra3])), nvars := 6, guardInvalid := false, extra := true },
  { items := [(.call (.tok 695)), (.call (.rule 108)), (.call (.tok 11)), (.call (.rule 33))], action := (some (.checkVersion (.int 14) (.str "except expressions without parentheses are") (.mk .ExceptHandler [(.var 1), .null, (.var 3), .extra0, .extra1, .extra2, .extra3]))), nvars := 4, guardInvalid := false, extra := true },
  { items := [(.call (.tok 695)), (.call (.tok 11)), (.call (.rule 33))], action := (some (.mk .ExceptHandler [.null, .null, (.var 2), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.rule 245))], action := none, nvars := 1, guardInvalid := true, extra := false }] }

def r63 : Rule := { name := "except_star_block", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 249))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.tok 695)), (.call (.tok 16)), (.call (.rule 109)), (.call (.tok 11)), (.call (.rule 33))], action := (some (.mk .ExceptHandler [(.var 2), .null, (.var 4), .extra0, .extra1, .extra2, .extra3])), nvars := 5, guardInvalid := false, extra := true },
  { items := [(.call (.tok 695)), (.call (.tok 16)), (.call (.rule 109)), (.call (.tok 698)), (.call .name), (.call (.tok 11)), (.call (.rule 33))], action := (some (.mk .ExceptHandler [(.var 2), (.field (.var 4) "id"), (.var 6), .extra0, .extra1, .extra2, .extra3])), nvars := 7, guardInvalid := false, extra := true },
  { items := [(.call (.tok 695)), (.call (.tok 16)), (.call (.rule 108)), (.call (.tok 11)), (.call (.rule 33))], action := (some (.checkVersion (.int 14) (.str "except expressions without parentheses are") (.mk .ExceptHandler [(.var 2), .null, (.var 4), .extra0, .extra1, .extra2, .extra3]))), nvars := 5, guardInvalid := false, extra := true },
  { items := [(.call (.rule 246))], action := none, nvars := 1, guardInvalid := true, extra := false }] }

def r64 : Rule := { name := "finally_block", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 247))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.tok 691)), (.call (.forcedTok 11 ":")), (.call (.rule 33))], action := (some (.var 2)), nvars := 3, guardInvalid := false, extra := false }] }

def r65 : Rule := { name := "match_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.softKw [109, 97, 116, 99, 104])), (.call (.rule 66)), (.call (.tok 11)), (.call (.tok 4)), (.call (.tok 5)), (.call (.rule 315)), (.call (.tok 6))], action := (some (.checkVersion (.int 10) (.str "Pattern matching is") (.mk .Match [(.var 1), (.var 5), .extra0, .extra1, .extra2, .extra3]))), nvars := 7, guardInvalid := false, extra := true },
  { items := [(.call (.rule 250))], action := none, nvars := 1, guardInvalid := true, extra := false }] }

def r66 : Rule := { name := "subject_expr", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 116)), (.call (.tok 12)), (.opt (.rule 114))], action := (some (.mk .Tuple [(.check (.call .seq_insert_in_front [(.var 0), (.var 2)])), (.ctor .Load), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.rule 119))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r67 : Rule := { name := "case_block", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 251))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.softKw [99, 97, 115, 101])), (.call (.rule 69)), (.opt (.rule 68)), (.call (.tok 11)), (.call (.rule 33))], action := (some (.mk .match_case_ [(.var 1), (.var 2), (.var 4)])), nvars := 5, guardInvalid := false, extra := false }] }

def r68 : Rule := { name := "guard", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 700)), (.call (.rule 119))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r69 : Rule := { name := "patterns", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 89))], action := (some (.mk .MatchSequence [(.var 0), .extra0, .extra1, .extra2, .extra3])), nvars := 1, guardInvalid := false, extra := true },
  { items := [(.call (.rule 70))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r70 : Rule := { name := "pattern", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 71))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 72))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r71 : Rule := { name := "as_pattern", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 72)), (.call (.tok 698)), (.call (.rule 82))], action := (some (.mk .MatchAs [(.var 0), (.field (.var 2) "id"), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.rule 252))], action := none, nvars := 1, guardInvalid := true, extra := false }] }

def r72 : Rule := { name := "or_pattern", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 317))], action := (some (.ite (.eq (.call .asdl_seq_LEN [(.var 0)]) (.int 1)) (.call .asdl_seq_GET [(.var 0), (.int 0)]) (.mk .MatchOr [(.var 0), .extra0, .extra1, .extra2, .extra3]))), nvars := 1, guardInvalid := false, extra := true }] }

def r73 : Rule := { name := "closed_pattern", kind := .normal, memo := true, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 74))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 81))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 83))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 84))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 87))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 88))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 93))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 97))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r74 : Rule := { name := "literal_pattern", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 77)), (.look false (.rule 318))], action := (some (.mk .MatchValue [(.var 0), .extra0, .extra1, .extra2, .extra3])), nvars := 1, guardInvalid := false, extra := true },
  { items := [(.call (.rule 76))], action := (some (.mk .MatchValue [(.var 0), .extra0, .extra1, .extra2, .extra3])), nvars := 1, guardInvalid := false, extra := true },
  { items := [(.call (.rule 173))], action := (some (.mk .MatchValue [(.var 0), .extra0, .extra1, .extra2, .extra3])), nvars := 1, guardInvalid := false, extra := true },
  { items := [(.call (.tok 628))], action := (some (.mk .MatchSingleton [.pyNone, .extra0, .extra1, .extra2, .extra3])), nvars := 1, guardInvalid := false, extra := true },
  { items := [(.call (.tok 627))], action := (some (.mk .MatchSingleton [.pyTrue, .extra0, .extra1, .extra2, .extra3])), nvars := 1, guardInvalid := false, extra := true },
  { items := [(.call (.tok 629))], action := (some (.mk .MatchSingleton [.pyFalse, .extra0, .extra1, .extra2, .extra3])), nvars := 1, guardInvalid := false, extra := true }] }

def r75 : Rule := { name := "literal_expr", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 77)), (.look false (.rule 318))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 76))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.look true (.rule 319)), (.call (.rule 173))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 628))], action := (some (.mk .Constant [.pyNone, .null, .extra0, .extra1, .extra2, .extra3])), nvars := 1, guardInvalid := false, extra := true },
  { items := [(.call (.tok 627))], action := (some (.mk .Constant [.pyTrue, .null, .extra0, .extra1, .extra2, .extra3])), nvars := 1, guardInvalid := false, extra := true },
  { items := [(.call (.tok 629))], action := (some (.mk .Constant [.pyFalse, .null, .extra0, .extra1, .extra2, .extra3])), nvars := 1, guardInvalid := false, extra := true }] }

def r76 : Rule := { name := "complex_number", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 78)), (.call (.tok 14)), (.call (.rule 80))], action := (some (.mk .BinOp [(.var 0), (.ctor .Add), (.var 2), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.rule 78)), (.call (.tok 15)), (.call (.rule 80))], action := (some (.mk .BinOp [(.var 0), (.ctor .Sub), (.var 2), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true }] }

def r77 : Rule := { name := "signed_number", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call .number)], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 14)), (.call .number)], action := (some (.mk .UnaryOp [(.ctor .UAdd), (.var 1), .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true },
  { items := [(.call (.tok 15)), (.call .number)], action := (some (.mk .UnaryOp [(.ctor .USub), (.var 1), .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true }] }

def r78 : Rule := { name := "signed_real_number", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 79))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 14)), (.call (.rule 79))], action := (some (.mk .UnaryOp [(.ctor .UAdd), (.var 1), .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true },
  { items := [(.call (.tok 15)), (.call (.rule 79))], action := (some (.mk .UnaryOp [(.ctor .USub), (.var 1), .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true }] }

def r79 : Rule := { name := "real_number", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call .number)], action := (some (.call .ensure_real [(.var 0)])), nvars := 1, guardInvalid := false, extra := false }] }

def r80 : Rule := { name := "imaginary_number", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call .number)], action := (some (.call .ensure_imaginary [(.var 0)])), nvars := 1, guardInvalid := false, extra := false }] }

def r81 : Rule := { name := "capture_pattern", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 82))], action := (some (.mk .MatchAs [.null, (.field (.var 0) "id"), .extra0, .extra1, .extra2, .extra3])), nvars := 1, guardInvalid := false, extra := true }] }

def r82 : Rule := { name := "pattern_capture_target", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.look false (.softKw [95])), (.call .name), (.look false (.rule 320))], action := (some (.call .set_expr_context [(.var 0), (.ctor .Store)])), nvars := 1, guardInvalid := false, extra := false }] }

def r83 : Rule := { name := "wildcard_pattern", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.softKw [95]))], action := (some (.mk .MatchAs [.null, .null, .extra0, .extra1, .extra2, .extra3])), nvars := 1, guardInvalid := false, extra := true }] }

def r84 : Rule := { name := "value_pattern", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 85)), (.look false (.rule 320))], action := (some (.mk .MatchValue [(.var 0), .extra0, .extra1, .extra2, .extra3])), nvars := 1, guardInvalid := false, extra := true }] }

def r85 : Rule := { name := "attr", kind := .normal, memo := false, leftRec := true, leader := true, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 86)), (.call (.tok 23)), (.call .name)], action := (some (.mk .Attribute [(.var 0), (.field (.var 2) "id"), (.ctor .Load), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true }] }

def r86 : Rule := { name := "name_or_attr", kind := .normal, memo := false, leftRec := true, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 85))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call .name)], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r87 : Rule := { name := "group_pattern", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 7)), (.call (.rule 70)), (.call (.tok 8))], action := (some (.var 1)), nvars := 3, guardInvalid := false, extra := false }] }

def r88 : Rule := { name := "sequence_pattern", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 9)), (.opt (.rule 90)), (.call (.tok 10))], action := (some (.mk .MatchSequence [(.var 1), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.tok 7)), (.opt (.rule 89)), (.call (.tok 8))], action := (some (.mk .MatchSequence [(.var 1), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true }] }

def r89 : Rule := { name := "open_sequence_pattern", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 91)), (.call (.tok 12)), (.opt (.rule 90))], action := (some (.call .seq_insert_in_front [(.var 0), (.var 2)])), nvars := 3, guardInvalid := false, extra := false }] }

def r90 : Rule := { name := "maybe_sequence_pattern", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 322)), (.opt (.tok 12))], action := (some (.var 0)), nvars := 2, guardInvalid := false, extra := false }] }

def r91 : Rule := { name := "maybe_star_pattern", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 92))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 70))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r92 : Rule := { name := "star_pattern", kind := .normal, memo := true, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 16)), (.call (.rule 82))], action := (some (.mk .MatchStar [(.field (.var 1) "id"), .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true },
  { items := [(.call (.tok 16)), (.call (.rule 83))], action := (some (.mk .MatchStar [.null, .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true }] }

def r93 : Rule := { name := "mapping_pattern", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 25)), (.call (.tok 26))], action := (some (.mk .MatchMapping [.null, .null, .null, .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true },
  { items := [(.call (.tok 25)), (.call (.rule 96)), (.opt (.tok 12)), (.call (.tok 26))], action := (some (.mk .MatchMapping [.null, .null, (.field (.var 1) "id"), .extra0, .extra1, .extra2, .extra3])), nvars := 4, guardInvalid := false, extra := true },
  { items := [(.call (.tok 25)), (.call (.rule 94)), (.call (.tok 12)), (.call (.rule 96)), (.opt (.tok 12)), (.call (.tok 26))], action := (some (.mk .MatchMapping [(.check (.call .get_pattern_keys [(.var 1)])), (.check (.call .get_patterns [(.var 1)])), (.field (.var 3) "id"), .extra0, .extra1, .extra2, .extra3])), nvars := 6, guardInvalid := false, extra := true },
  { items := [(.call (.tok 25)), (.call (.rule 94)), (.opt (.tok 12)), (.call (.tok 26))], action := (some (.mk .MatchMapping [(.check (.call .get_pattern_keys [(.var 1)])), (.check (.call .get_patterns [(.var 1)])), .null, .extra0, .extra1, .extra2, .extra3])), nvars := 4, guardInvalid := false, extra := true },
  { items := [(.call (.rule 254))], action := none, nvars := 1, guardInvalid := true, extra := false }] }

def r94 : Rule := { name := "items_pattern", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 324))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r95 : Rule := { name := "key_value_pattern", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 325)), (.call (.tok 11)), (.call (.rule 70))], action := (some (.call .key_pattern_pair [(.var 0), (.var 2)])), nvars := 3, guardInvalid := false, extra := false }] }

def r96 : Rule := { name := "double_star_pattern", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 35)), (.call (.rule 82))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r97 : Rule := { name := "class_pattern", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 86)), (.call (.tok 7)), (.call (.tok 8))], action := (some (.mk .MatchClass [(.var 0), .null, .null, .null, .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.rule 86)), (.call (.tok 7)), (.call (.rule 98)), (.opt (.tok 12)), (.call (.tok 8))], action := (some (.mk .MatchClass [(.var 0), (.var 2), .null, .null, .extra0, .extra1, .extra2, .extra3])), nvars := 5, guardInvalid := false, extra := true },
  { items := [(.call (.rule 86)), (.call (.tok 7)), (.call (.rule 99)), (.opt (.tok 12)), (.call (.tok 8))], action := (some (.mk .MatchClass [(.var 0), .null, (.check (.call .map_names_to_ids [(.check (.call .get_pattern_keys [(.var 2)]))])), (.check (.call .get_patterns [(.var 2)])), .extra0, .extra1, .extra2, .extra3])), nvars := 5, guardInvalid := false, extra := true },
  { items := [(.call (.rule 86)), (.call (.tok 7)), (.call (.rule 98)), (.call (.tok 12)), (.call (.rule 99)), (.opt (.tok 12)), (.call (.tok 8))], action := (some (.mk .MatchClass [(.var 0), (.var 2), (.check (.call .map_names_to_ids [(.check (.call .get_pattern_keys [(.var 4)]))])), (.check (.call .get_patterns [(.var 4)])), .extra0, .extra1, .extra2, .extra3])), nvars := 7, guardInvalid := false, extra := true },
  { items := [(.call (.rule 253))], action := none, nvars := 1, guardInvalid := true, extra := false }] }

def r98 : Rule := { name := "positional_patterns", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 327))], action := (some (.var 0)), nvars := 1, guardInvalid := false, extra := false }] }

def r99 : Rule := { name := "keyword_patterns", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 329))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r100 : Rule := { name := "keyword_pattern", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call .name), (.call (.tok 22)), (.call (.rule 70))], action := (some (.call .key_pattern_pair [(.var 0), (.var 2)])), nvars := 3, guardInvalid := false, extra := false }] }

def r101 : Rule := { name := "type_alias", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.softKw [116, 121, 112, 101])), (.call .name), (.opt (.rule 102)), (.call (.tok 22)), (.call (.rule 109))], action := (some (.checkVersion (.int 12) (.str "Type statement is") (.mk .TypeAlias [(.check (.call .set_expr_context [(.var 1), (.ctor .Store)])), (.var 2), (.var 4), .extra0, .extra1, .extra2, .extra3]))), nvars := 5, guardInvalid := false, extra := true }] }

def r102 : Rule := { name := "type_params", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 276))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.tok 9)), (.call (.rule 103)), (.call (.tok 10))], action := (some (.checkVersion (.int 12) (.str "Type parameter lists are") (.var 1))), nvars := 3, guardInvalid := false, extra := false }] }

def r103 : Rule := { name := "type_param_seq", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 331)), (.opt (.tok 12))], action := (some (.var 0)), nvars := 2, guardInvalid := false, extra := false }] }

def r104 : Rule := { name := "type_param", kind := .normal, memo := true, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call .name), (.opt (.rule 105)), (.opt (.rule 106))], action := (some (.mk .TypeVar [(.field (.var 0) "id"), (.var 1), (.var 2), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.rule 212))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.tok 16)), (.call .name), (.opt (.rule 107))], action := (some (.mk .TypeVarTuple [(.field (.var 1) "id"), (.var 2), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.tok 35)), (.call .name), (.opt (.rule 106))], action := (some (.mk .ParamSpec [(.field (.var 1) "id"), (.var 2), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true }] }

def r105 : Rule := { name := "type_param_bound", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 11)), (.call (.rule 109))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r106 : Rule := { name := "type_param_default", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 22)), (.call (.rule 109))], action := (some (.checkVersion (.int 13) (.str "Type parameter defaults are") (.var 1))), nvars := 2, guardInvalid := false, extra := false }] }

def r107 : Rule := { name := "type_param_starred_default", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 22)), (.call (.rule 113))], action := (some (.checkVersion (.int 13) (.str "Type parameter defaults are") (.var 1))), nvars := 2, guardInvalid := false, extra := false }] }

def r108 : Rule := { name := "expressions", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 109)), (.call (.rule 332)), (.opt (.tok 12))], action := (some (.mk .Tuple [(.check (.call .seq_insert_in_front [(.var 0), (.var 1)])), (.ctor .Load), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.rule 109)), (.call (.tok 12))], action := (some (.mk .Tuple [(.check (.call .singleton_seq [(.var 0)])), (.ctor .Load), .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true },
  { items := [(.call (.rule 109))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r109 : Rule := { name := "expression", kind := .normal, memo := true, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 214))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.rule 213))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.rule 211))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.rule 110))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 120))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 149))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r110 : Rule := { name := "if_expression", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 120)), (.call (.tok 700)), (.call (.rule 120)), (.call (.tok 704)), (.call (.rule 109))], action := (some (.mk .IfExp [(.var 2), (.var 0), (.var 4), .extra0, .extra1, .extra2, .extra3])), nvars := 5, guardInvalid := false, extra := true }] }

def r111 : Rule := { name := "yield_expr", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 588)), (.call (.tok 650)), (.call (.rule 109))], action := (some (.mk .YieldFrom [(.var 2), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.tok 588)), (.opt (.rule 112))], action := (some (.mk .Yield [(.var 1), .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true }] }

def r112 : Rule := { name := "star_expressions", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 113)), (.call (.rule 333)), (.opt (.tok 12))], action := (some (.mk .Tuple [(.check (.call .seq_insert_in_front [(.var 0), (.var 1)])), (.ctor .Load), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.rule 113)), (.call (.tok 12))], action := (some (.mk .Tuple [(.check (.call .singleton_seq [(.var 0)])), (.ctor .Load), .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true },
  { items := [(.call (.rule 113))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r113 : Rule := { name := "star_expression", kind := .normal, memo := true, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 16)), (.call (.rule 135))], action := (some (.mk .Starred [(.var 1), (.ctor .Load), .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true },
  { items := [(.call (.rule 109))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r114 : Rule := { name := "star_named_expressions", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 335)), (.opt (.tok 12))], action := (some (.var 0)), nvars := 2, guardInvalid := false, extra := false }] }

def r115 : Rule := { name := "star_named_expressions_sequence", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 337)), (.opt (.tok 12))], action := (some (.var 0)), nvars := 2, guardInvalid := false, extra := false }] }

def r116 : Rule := { name := "star_named_expression", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 16)), (.call (.rule 135))], action := (some (.mk .Starred [(.var 1), (.ctor .Load), .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true },
  { items := [(.call (.rule 119))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r117 : Rule := { name := "star_named_expression_sequence", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 267))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.rule 116))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r118 : Rule := { name := "assignment_expression", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call .name), (.call (.tok 53)), .cut, (.call (.rule 109))], action := (some (.checkVersion (.int 8) (.str "Assignment expressions are") (.mk .NamedExpr [(.check (.call .set_expr_context [(.var 0), (.ctor .Store)])), (.var 3), .extra0, .extra1, .extra2, .extra3]))), nvars := 4, guardInvalid := false, extra := true }] }

def r119 : Rule := { name := "named_expression", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 118))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 215))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.rule 109)), (.look false (.tok 53))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r120 : Rule := { name := "disjunction", kind := .normal, memo := true, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 121)), (.call (.rule 338))], action := (some (.mk .BoolOp [(.ctor .Or), (.check (.call .seq_insert_in_front [(.var 0), (.var 1)])), .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true },
  { items := [(.call (.rule 121))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r121 : Rule := { name := "conjunction", kind := .normal, memo := true, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 122)), (.call (.rule 339))], action := (some (.mk .BoolOp [(.ctor .And), (.check (.call .seq_insert_in_front [(.var 0), (.var 1)])), .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true },
  { items := [(.call (.rule 122))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r122 : Rule := { name := "inversion", kind := .normal, memo := true, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 721)), (.call (.rule 122))], action := (some (.mk .UnaryOp [(.ctor .Not), (.var 1), .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true },
  { items := [(.call (.rule 123))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r123 : Rule := { name := "comparison", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 135)), (.call (.rule 340))], action := (some (.mk .Compare [(.var 0), (.check (.call .get_cmpops [(.var 1)])), (.check (.call .get_exprs [(.var 1)])), .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true },
  { items := [(.call (.rule 135))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r124 : Rule := { name := "compare_op_bitwise_or_pair", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 125))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 126))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 127))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 277))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.rule 128))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 129))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 130))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 131))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 132))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 133))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 134))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r125 : Rule := { name := "eq_bitwise_or", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 27)), (.call (.rule 135))], action := (some (.call .cmpop_expr_pair [(.ctor .Eq), (.var 1)])), nvars := 2, guardInvalid := false, extra := false }] }

def r126 : Rule := { name := "noteq_bitwise_or", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 341)), (.call (.rule 135))], action := (some (.call .cmpop_expr_pair [(.ctor .NotEq), (.var 1)])), nvars := 2, guardInvalid := false, extra := false }] }

def r127 : Rule := { name := "lte_bitwise_or", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 29)), (.call (.rule 135))], action := (some (.call .cmpop_expr_pair [(.ctor .LtE), (.var 1)])), nvars := 2, guardInvalid := false, extra := false }] }

def r128 : Rule := { name := "lt_bitwise_or", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 20)), (.call (.rule 135))], action := (some (.call .cmpop_expr_pair [(.ctor .Lt), (.var 1)])), nvars := 2, guardInvalid := false, extra := false }] }

def r129 : Rule := { name := "gte_bitwise_or", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 30)), (.call (.rule 135))], action := (some (.call .cmpop_expr_pair [(.ctor .GtE), (.var 1)])), nvars := 2, guardInvalid := false, extra := false }] }

def r130 : Rule := { name := "gt_bitwise_or", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 21)), (.call (.rule 135))], action := (some (.call .cmpop_expr_pair [(.ctor .Gt), (.var 1)])), nvars := 2, guardInvalid := false, extra := false }] }

def r131 : Rule := { name := "notin_bitwise_or", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 721)), (.call (.tok 713)), (.call (.rule 135))], action := (some (.call .cmpop_expr_pair [(.ctor .NotIn), (.var 2)])), nvars := 3, guardInvalid := false, extra := false }] }

def r132 : Rule := { name := "in_bitwise_or", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 713)), (.call (.rule 135))], action := (some (.call .cmpop_expr_pair [(.ctor .In), (.var 1)])), nvars := 2, guardInvalid := false, extra := false }] }

def r133 : Rule := { name := "isnot_bitwise_or", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 597)), (.call (.tok 721)), (.call (.rule 135))], action := (some (.call .cmpop_expr_pair [(.ctor .IsNot), (.var 2)])), nvars := 3, guardInvalid := false, extra := false }] }

def r134 : Rule := { name := "is_bitwise_or", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 597)), (.call (.rule 135))], action := (some (.call .cmpop_expr_pair [(.ctor .Is), (.var 1)])), nvars := 2, guardInvalid := false, extra := false }] }

def r135 : Rule := { name := "bitwise_or", kind := .normal, memo := false, leftRec := true, leader := true, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 135)), (.call (.tok 18)), (.call (.rule 136))], action := (some (.mk .BinOp [(.var 0), (.ctor .BitOr), (.var 2), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.rule 136))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r136 : Rule := { name := "bitwise_xor", kind := .normal, memo := false, leftRec := true, leader := true, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 136)), (.call (.tok 32)), (.call (.rule 137))], action := (some (.mk .BinOp [(.var 0), (.ctor .BitXor), (.var 2), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.rule 137))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r137 : Rule := { name := "bitwise_and", kind := .normal, memo := false, leftRec := true, leader := true, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 137)), (.call (.tok 19)), (.call (.rule 138))], action := (some (.mk .BinOp [(.var 0), (.ctor .BitAnd), (.var 2), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.rule 138))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r138 : Rule := { name := "shift_expr", kind := .normal, memo := false, leftRec := true, leader := true, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 138)), (.call (.tok 33)), (.call (.rule 139))], action := (some (.mk .BinOp [(.var 0), (.ctor .LShift), (.var 2), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.rule 138)), (.call (.tok 34)), (.call (.rule 139))], action := (some (.mk .BinOp [(.var 0), (.ctor .RShift), (.var 2), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.rule 274))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.rule 139))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r139 : Rule := { name := "sum", kind := .normal, memo := false, leftRec := true, leader := true, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 139)), (.call (.tok 14)), (.call (.rule 140))], action := (some (.mk .BinOp [(.var 0), (.ctor .Add), (.var 2), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.rule 139)), (.call (.tok 15)), (.call (.rule 140))], action := (some (.mk .BinOp [(.var 0), (.ctor .Sub), (.var 2), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.rule 140))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r140 : Rule := { name := "term", kind := .normal, memo := false, leftRec := true, leader := true, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 140)), (.call (.tok 16)), (.call (.rule 141))], action := (some (.mk .BinOp [(.var 0), (.ctor .Mult), (.var 2), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.rule 140)), (.call (.tok 17)), (.call (.rule 141))], action := (some (.mk .BinOp [(.var 0), (.ctor .Div), (.var 2), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.rule 140)), (.call (.tok 47)), (.call (.rule 141))], action := (some (.mk .BinOp [(.var 0), (.ctor .FloorDiv), (.var 2), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.rule 140)), (.call (.tok 24)), (.call (.rule 141))], action := (some (.mk .BinOp [(.var 0), (.ctor .Mod), (.var 2), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.rule 140)), (.call (.tok 49)), (.call (.rule 141))], action := (some (.checkVersion (.int 5) (.str "The '@' operator is") (.mk .BinOp [(.var 0), (.ctor .MatMult), (.var 2), .extra0, .extra1, .extra2, .extra3]))), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.rule 275))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.rule 141))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r141 : Rule := { name := "factor", kind := .normal, memo := true, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 14)), (.call (.rule 141))], action := (some (.mk .UnaryOp [(.ctor .UAdd), (.var 1), .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true },
  { items := [(.call (.tok 15)), (.call (.rule 141))], action := (some (.mk .UnaryOp [(.ctor .USub), (.var 1), .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true },
  { items := [(.call (.tok 31)), (.call (.rule 141))], action := (some (.mk .UnaryOp [(.ctor .Invert), (.var 1), .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true },
  { items := [(.call (.rule 142))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r142 : Rule := { name := "power", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 143)), (.call (.tok 35)), (.call (.rule 141))], action := (some (.mk .BinOp [(.var 0), (.ctor .Pow), (.var 2), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.rule 143))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r143 : Rule := { name := "await_primary", kind := .normal, memo := true, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 598)), (.call (.rule 144))], action := (some (.checkVersion (.int 5) (.str "Await expressions are") (.mk .Await [(.var 1), .extra0, .extra1, .extra2, .extra3]))), nvars := 2, guardInvalid := false, extra := true },
  { items := [(.call (.rule 144))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r144 : Rule := { name := "primary", kind := .normal, memo := false, leftRec := true, leader := true, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 144)), (.call (.tok 23)), (.call .name)], action := (some (.mk .Attribute [(.var 0), (.field (.var 2) "id"), (.ctor .Load), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.rule 144)), (.call (.rule 185))], action := (some (.mk .Call [(.var 0), (.check (.call .singleton_seq [(.var 1)])), .null, .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true },
  { items := [(.call (.rule 144)), (.call (.tok 7)), (.opt (.rule 187)), (.call (.tok 8))], action := (some (.mk .Call [(.var 0), (.ite (.var 2) (.field (.var 2) "args") .null), (.ite (.var 2) (.field (.var 2) "keywords") .null), .extra0, .extra1, .extra2, .extra3])), nvars := 4, guardInvalid := false, extra := true },
  { items := [(.call (.rule 144)), (.call (.tok 9)), (.call (.rule 145)), (.call (.tok 10))], action := (some (.mk .Subscript [(.var 0), (.var 2), (.ctor .Load), .extra0, .extra1, .extra2, .extra3])), nvars := 4, guardInvalid := false, extra := true },
  { items := [(.call (.rule 147))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r145 : Rule := { name := "slices", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 146)), (.look false (.tok 12))], action := (some (.var 0)), nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 343)), (.opt (.tok 12))], action := (some (.mk .Tuple [(.var 0), (.ctor .Load), .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true }] }

def r146 : Rule := { name := "slice", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.opt (.rule 109)), (.call (.tok 11)), (.opt (.rule 109)), (.opt (.rule 344))], action := (some (.mk .Slice [(.var 0), (.var 2), (.var 3), .extra0, .extra1, .extra2, .extra3])), nvars := 4, guardInvalid := false, extra := true },
  { items := [(.call (.rule 119))], action := (some (.var 0)), nvars := 1, guardInvalid := false, extra := false }] }

def r147 : Rule := { name := "atom", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call .name)], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 627))], action := (some (.mk .Constant [.pyTrue, .null, .extra0, .extra1, .extra2, .extra3])), nvars := 1, guardInvalid := false, extra := true },
  { items := [(.call (.tok 629))], action := (some (.mk .Constant [.pyFalse, .null, .extra0, .extra1, .extra2, .extra3])), nvars := 1, guardInvalid := false, extra := true },
  { items := [(.call (.tok 628))], action := (some (.mk .Constant [.pyNone, .null, .extra0, .extra1, .extra2, .extra3])), nvars := 1, guardInvalid := false, extra := true },
  { items := [(.look true (.rule 319)), (.call (.rule 173))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call .number)], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.look true (.tok 7)), (.call (.rule 345))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.look true (.tok 9)), (.call (.rule 346))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.look true (.tok 25)), (.call (.rule 347))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 52))], action := (some (.mk .Constant [.pyEllipsis, .null, .extra0, .extra1, .extra2, .extra3])), nvars := 1, guardInvalid := false, extra := true }] }

def r148 : Rule := { name := "group", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 7)), (.call (.rule 348)), (.call (.tok 8))], action := (some (.var 1)), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.rule 236))], action := none, nvars := 1, guardInvalid := true, extra := false }] }

def r149 : Rule := { name := "lambdef", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 622)), (.opt (.rule 150)), (.call (.tok 11)), (.call (.rule 109))], action := (some (.mk .Lambda [(.ite (.var 1) (.var 1) (.check (.call .empty_arguments []))), (.var 3), .extra0, .extra1, .extra2, .extra3])), nvars := 4, guardInvalid := false, extra := true }] }

def r150 : Rule := { name := "lambda_params", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 228))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.rule 151))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r151 : Rule := { name := "lambda_parameters", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 152)), (.call (.rule 349)), (.call (.rule 350)), (.opt (.rule 154))], action := (some (.checkVersion (.int 8) (.str "Positional-only parameters are") (.call .make_arguments [(.var 0), .null, (.var 1), (.var 2), (.var 3)]))), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.rule 153)), (.call (.rule 350)), (.opt (.rule 154))], action := (some (.checkVersion (.int 8) (.str "Positional-only parameters are") (.call .make_arguments [.null, (.var 0), .null, (.var 1), (.var 2)]))), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.rule 351)), (.call (.rule 350)), (.opt (.rule 154))], action := (some (.call .make_arguments [.null, .null, (.var 0), (.var 1), (.var 2)])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.rule 352)), (.opt (.rule 154))], action := (some (.call .make_arguments [.null, .null, .null, (.var 0), (.var 1)])), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.rule 154))], action := (some (.call .make_arguments [.null, .null, .null, .null, (.var 0)])), nvars := 1, guardInvalid := false, extra := false }] }

end PyLean.PyGrammar.Peg
