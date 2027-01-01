-- SPDX-License-Identifier: Apache-2.0
import Cfilter.FilterProof

/- Run separately on every verification so a C-only change is always checked. -/
open Cfilter

variable {n : Nat}

def operand (params : Vector String n) : Operand n → String
  | .arg i => params[i]
  | .literal k => s!"{k}u"

def render (params : Vector String n) : Body n → String
  | .ret k => s!"  return {k}u;\n"
  | .guardEq a b k rest =>
    s!"  if ({operand params a} == {operand params b})\n    return {k}u;\n" ++ render params rest

def helper (name : String) (params : Vector String n) (body : Body n) : String :=
  let args := String.intercalate ", " (params.toList.map ("u32 " ++ ·))
  s!"u32 {name}({args})\n" ++ "{\n" ++ render params body ++ "}\n\n"

def helpers :=
  "/* Filter helpers: byte-class predicates for line-prefix filtering. */\n" ++
  "#include <stdint.h>\n\ntypedef uint32_t u32;\n\n" ++
  "/* Return 1 when the line starts with the wanted byte, else 0. */\n" ++
  helper "filter_match" #v["byte", "want"] matchBody ++
  "/* Return 1 when the line is nonempty and starts with want, else 0. */\n" ++
  helper "filter_keep" #v["len", "byte", "want"] keepBody

#guard (include_str "../c_filter.c").startsWith (helpers ++ "#ifndef C_FILTER_TEST\n")
