/-
SPDX-License-Identifier: Apache-2.0
Copyright 2026 David Andrews
From python-formalization (https://github.com/Broyojo/python-formalization), revision
638ff911e00af6fd70c1f431f7b7a0428bac840c.
Excerpts of CPython quoted in comments are Copyright (c) 2001 Python Software Foundation
and remain under the PSF License Version 2.
Modified: the JSON exchange encoding (and its Lean.Data.Json import) is removed.
-/
import PyLean.PyGrammar.TokGen

/-!
The AST shared by every part of `PyGrammar`.

`Parser/Python.asdl` is read mechanically into `Ctor` (see `gen/gen_ast.py`). A
node is one generic shape, `Ast.node ctor fields loc`, whose `fields` are in ASDL
order, so all consumers share one type.

Strings are lists of code points rather than `String`, because a Python `str` may
contain lone surrogates and Lean's `Char` cannot. Floats are IEEE-754 binary64
bit patterns held as `Nat`, so equality is exact and proofs never meet `Float`.
-/

namespace PyLean.PyGrammar

/-- A Python object as it can occur in `Constant.value`. -/
inductive PyConst where
  | none | true_ | false_ | ellipsis
  | int (v : Int)
  /-- binary64 bit pattern. -/
  | float (bits : Nat)
  /-- binary64 bit patterns of the real and imaginary parts. -/
  | complex (re im : Nat)
  /-- Code points; may contain surrogates. -/
  | str (cps : List Nat)
  | bytes (bs : List Nat)
  | tuple (xs : List PyConst)
  | frozenset (xs : List PyConst)
  deriving Repr, Inhabited

/-- The four location attributes. An ASDL attribute that is `None` in Python never
arises from the parser; `-1` stands for it in hand-built trees. -/
structure Loc where
  lineno : Int
  colOffset : Int
  endLineno : Int
  endColOffset : Int
  deriving DecidableEq, Repr, Inhabited

/-- A token as the parser stores it (`Token` in `Parser/pegen.h`, without the memo
list, which lives in the parser state). `bytes` is the UTF-8 text of the token. -/
structure Token where
  type : Nat
  bytes : List Nat
  level : Nat
  lineno : Int
  colOffset : Int
  endLineno : Int
  endColOffset : Int
  /-- `Token.metadata`: for f/t-string middle and debug tokens, a Python str. -/
  metadata : Option (List Nat) := none
  deriving DecidableEq, Repr, Inhabited

/-- Generic ASDL tree. Absent optional fields, and C `NULL`, are `.null`. -/
inductive Ast where
  /-- `Ctor(fields…)`, fields in ASDL order. `loc` is `none` exactly when the
  constructor has no location attributes. -/
  | node (c : Ctor) (fields : List Ast) (loc : Option Loc)
  /-- An `asdl_seq`. -/
  | seq (xs : List Ast)
  /-- `NULL` in C, `None` in Python. -/
  | null
  /-- ASDL `identifier`. -/
  | ident (cps : List Nat)
  /-- ASDL `string`. -/
  | str (cps : List Nat)
  /-- ASDL `int`. -/
  | int (v : Int)
  /-- ASDL `constant`. -/
  | const (v : PyConst)
  /-- Parser-internal: a token (never in a finished tree). -/
  | tok (t : Token)
  deriving Repr, Inhabited

namespace PyConst

/-- Structural equality on constants. -/
def beq : PyConst → PyConst → Bool
  | .none, .none | .true_, .true_ | .false_, .false_ | .ellipsis, .ellipsis => true
  | .int a, .int b => a == b
  | .float a, .float b => a == b
  | .complex a b, .complex c d => a == c && b == d
  | .str a, .str b => a == b
  | .bytes a, .bytes b => a == b
  | .tuple a, .tuple b => beqList a b
  | .frozenset a, .frozenset b => beqList a b
  | _, _ => false
where
  beqList : List PyConst → List PyConst → Bool
    | [], [] => true
    | a :: as, b :: bs => beq a b && beqList as bs
    | _, _ => false

instance : BEq PyConst := ⟨beq⟩

end PyConst

namespace Ast

/-- Structural equality, location included. -/
def beq : Ast → Ast → Bool
  | .node c f l, .node c' f' l' => c == c' && beqList f f' && l == l'
  | .seq a, .seq b => beqList a b
  | .null, .null => true
  | .ident a, .ident b => a == b
  | .str a, .str b => a == b
  | .int a, .int b => a == b
  | .const a, .const b => a == b
  | .tok a, .tok b => a == b
  | _, _ => false
where
  beqList : List Ast → List Ast → Bool
    | [], [] => true
    | a :: as, b :: bs => beq a b && beqList as bs
    | _, _ => false

instance : BEq Ast := ⟨beq⟩

/-- Replace every location by `(0,0,0,0)`, keeping which nodes have one: what
`ast.compare(a, b)` looks at with its default `compare_attributes=False`. -/
def stripLoc : Ast → Ast
  | .node c f l => .node c (stripList f) (l.map fun _ => ⟨0, 0, 0, 0⟩)
  | .seq xs => .seq (stripList xs)
  | a => a
where
  stripList : List Ast → List Ast
    | [] => []
    | a :: as => stripLoc a :: stripList as

/-- `ctor` applied to fields, with no location. -/
def mk (c : Ctor) (fields : List Ast := []) : Ast := .node c fields none

/-- Constructor tag, when this is a node. -/
def ctor? : Ast → Option Ctor
  | .node c _ _ => some c
  | _ => none

/-- The field called `name`, by ASDL position. -/
def field? (a : Ast) (name : String) : Option Ast :=
  match a with
  | .node c fs _ =>
    let rec go : List (String × FieldBase × FieldQuant) → List Ast → Option Ast
      | (n, _) :: ns, f :: rest => if n == name then some f else go ns rest
      | _, _ => none
    go c.fields fs
  | _ => none

end Ast

end PyLean.PyGrammar
