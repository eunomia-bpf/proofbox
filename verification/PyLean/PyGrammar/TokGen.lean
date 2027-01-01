/-
SPDX-License-Identifier: Apache-2.0
Copyright 2026 David Andrews
From python-formalization (https://github.com/Broyojo/python-formalization), revision
638ff911e00af6fd70c1f431f7b7a0428bac840c.
Excerpts of CPython quoted in comments are Copyright (c) 2001 Python Software Foundation
and remain under the PSF License Version 2.
Modified: split into smaller files; declarations are unchanged.
-/
import PyLean.PyGrammar.AstGen

/-! Token kinds, generated from `Grammar/Tokens`. -/

namespace PyLean.PyGrammar

/-- `Grammar/Tokens`, in file order; `TokKind.num` is the C token number. -/
inductive TokKind where
  | ENDMARKER
  | NAME
  | NUMBER
  | STRING
  | NEWLINE
  | INDENT
  | DEDENT
  | LPAR
  | RPAR
  | LSQB
  | RSQB
  | COLON
  | COMMA
  | SEMI
  | PLUS
  | MINUS
  | STAR
  | SLASH
  | VBAR
  | AMPER
  | LESS
  | GREATER
  | EQUAL
  | DOT
  | PERCENT
  | LBRACE
  | RBRACE
  | EQEQUAL
  | NOTEQUAL
  | LESSEQUAL
  | GREATEREQUAL
  | TILDE
  | CIRCUMFLEX
  | LEFTSHIFT
  | RIGHTSHIFT
  | DOUBLESTAR
  | PLUSEQUAL
  | MINEQUAL
  | STAREQUAL
  | SLASHEQUAL
  | PERCENTEQUAL
  | AMPEREQUAL
  | VBAREQUAL
  | CIRCUMFLEXEQUAL
  | LEFTSHIFTEQUAL
  | RIGHTSHIFTEQUAL
  | DOUBLESTAREQUAL
  | DOUBLESLASH
  | DOUBLESLASHEQUAL
  | AT
  | ATEQUAL
  | RARROW
  | ELLIPSIS
  | COLONEQUAL
  | EXCLAMATION
  | OP
  | TYPE_IGNORE
  | TYPE_COMMENT
  | SOFT_KEYWORD
  | FSTRING_START
  | FSTRING_MIDDLE
  | FSTRING_END
  | TSTRING_START
  | TSTRING_MIDDLE
  | TSTRING_END
  | COMMENT
  | NL
  | ERRORTOKEN
  | ENCODING
  deriving DecidableEq, Repr, Inhabited

/-- The C token number (`Include/internal/pycore_token.h`). -/
def TokKind.num : TokKind → Nat
  | .ENDMARKER => 0
  | .NAME => 1
  | .NUMBER => 2
  | .STRING => 3
  | .NEWLINE => 4
  | .INDENT => 5
  | .DEDENT => 6
  | .LPAR => 7
  | .RPAR => 8
  | .LSQB => 9
  | .RSQB => 10
  | .COLON => 11
  | .COMMA => 12
  | .SEMI => 13
  | .PLUS => 14
  | .MINUS => 15
  | .STAR => 16
  | .SLASH => 17
  | .VBAR => 18
  | .AMPER => 19
  | .LESS => 20
  | .GREATER => 21
  | .EQUAL => 22
  | .DOT => 23
  | .PERCENT => 24
  | .LBRACE => 25
  | .RBRACE => 26
  | .EQEQUAL => 27
  | .NOTEQUAL => 28
  | .LESSEQUAL => 29
  | .GREATEREQUAL => 30
  | .TILDE => 31
  | .CIRCUMFLEX => 32
  | .LEFTSHIFT => 33
  | .RIGHTSHIFT => 34
  | .DOUBLESTAR => 35
  | .PLUSEQUAL => 36
  | .MINEQUAL => 37
  | .STAREQUAL => 38
  | .SLASHEQUAL => 39
  | .PERCENTEQUAL => 40
  | .AMPEREQUAL => 41
  | .VBAREQUAL => 42
  | .CIRCUMFLEXEQUAL => 43
  | .LEFTSHIFTEQUAL => 44
  | .RIGHTSHIFTEQUAL => 45
  | .DOUBLESTAREQUAL => 46
  | .DOUBLESLASH => 47
  | .DOUBLESLASHEQUAL => 48
  | .AT => 49
  | .ATEQUAL => 50
  | .RARROW => 51
  | .ELLIPSIS => 52
  | .COLONEQUAL => 53
  | .EXCLAMATION => 54
  | .OP => 55
  | .TYPE_IGNORE => 56
  | .TYPE_COMMENT => 57
  | .SOFT_KEYWORD => 58
  | .FSTRING_START => 59
  | .FSTRING_MIDDLE => 60
  | .FSTRING_END => 61
  | .TSTRING_START => 62
  | .TSTRING_MIDDLE => 63
  | .TSTRING_END => 64
  | .COMMENT => 65
  | .NL => 66
  | .ERRORTOKEN => 67
  | .ENCODING => 68

/-- Inverse of `TokKind.num`. -/
def TokKind.ofNum? : Nat → Option TokKind
  | 0 => some .ENDMARKER
  | 1 => some .NAME
  | 2 => some .NUMBER
  | 3 => some .STRING
  | 4 => some .NEWLINE
  | 5 => some .INDENT
  | 6 => some .DEDENT
  | 7 => some .LPAR
  | 8 => some .RPAR
  | 9 => some .LSQB
  | 10 => some .RSQB
  | 11 => some .COLON
  | 12 => some .COMMA
  | 13 => some .SEMI
  | 14 => some .PLUS
  | 15 => some .MINUS
  | 16 => some .STAR
  | 17 => some .SLASH
  | 18 => some .VBAR
  | 19 => some .AMPER
  | 20 => some .LESS
  | 21 => some .GREATER
  | 22 => some .EQUAL
  | 23 => some .DOT
  | 24 => some .PERCENT
  | 25 => some .LBRACE
  | 26 => some .RBRACE
  | 27 => some .EQEQUAL
  | 28 => some .NOTEQUAL
  | 29 => some .LESSEQUAL
  | 30 => some .GREATEREQUAL
  | 31 => some .TILDE
  | 32 => some .CIRCUMFLEX
  | 33 => some .LEFTSHIFT
  | 34 => some .RIGHTSHIFT
  | 35 => some .DOUBLESTAR
  | 36 => some .PLUSEQUAL
  | 37 => some .MINEQUAL
  | 38 => some .STAREQUAL
  | 39 => some .SLASHEQUAL
  | 40 => some .PERCENTEQUAL
  | 41 => some .AMPEREQUAL
  | 42 => some .VBAREQUAL
  | 43 => some .CIRCUMFLEXEQUAL
  | 44 => some .LEFTSHIFTEQUAL
  | 45 => some .RIGHTSHIFTEQUAL
  | 46 => some .DOUBLESTAREQUAL
  | 47 => some .DOUBLESLASH
  | 48 => some .DOUBLESLASHEQUAL
  | 49 => some .AT
  | 50 => some .ATEQUAL
  | 51 => some .RARROW
  | 52 => some .ELLIPSIS
  | 53 => some .COLONEQUAL
  | 54 => some .EXCLAMATION
  | 55 => some .OP
  | 56 => some .TYPE_IGNORE
  | 57 => some .TYPE_COMMENT
  | 58 => some .SOFT_KEYWORD
  | 59 => some .FSTRING_START
  | 60 => some .FSTRING_MIDDLE
  | 61 => some .FSTRING_END
  | 62 => some .TSTRING_START
  | 63 => some .TSTRING_MIDDLE
  | 64 => some .TSTRING_END
  | 65 => some .COMMENT
  | 66 => some .NL
  | 67 => some .ERRORTOKEN
  | 68 => some .ENCODING
  | _ => none

/-- Name of the token type, as `token.tok_name` prints it. -/
def TokKind.name : TokKind → String
  | .ENDMARKER => "ENDMARKER"
  | .NAME => "NAME"
  | .NUMBER => "NUMBER"
  | .STRING => "STRING"
  | .NEWLINE => "NEWLINE"
  | .INDENT => "INDENT"
  | .DEDENT => "DEDENT"
  | .LPAR => "LPAR"
  | .RPAR => "RPAR"
  | .LSQB => "LSQB"
  | .RSQB => "RSQB"
  | .COLON => "COLON"
  | .COMMA => "COMMA"
  | .SEMI => "SEMI"
  | .PLUS => "PLUS"
  | .MINUS => "MINUS"
  | .STAR => "STAR"
  | .SLASH => "SLASH"
  | .VBAR => "VBAR"
  | .AMPER => "AMPER"
  | .LESS => "LESS"
  | .GREATER => "GREATER"
  | .EQUAL => "EQUAL"
  | .DOT => "DOT"
  | .PERCENT => "PERCENT"
  | .LBRACE => "LBRACE"
  | .RBRACE => "RBRACE"
  | .EQEQUAL => "EQEQUAL"
  | .NOTEQUAL => "NOTEQUAL"
  | .LESSEQUAL => "LESSEQUAL"
  | .GREATEREQUAL => "GREATEREQUAL"
  | .TILDE => "TILDE"
  | .CIRCUMFLEX => "CIRCUMFLEX"
  | .LEFTSHIFT => "LEFTSHIFT"
  | .RIGHTSHIFT => "RIGHTSHIFT"
  | .DOUBLESTAR => "DOUBLESTAR"
  | .PLUSEQUAL => "PLUSEQUAL"
  | .MINEQUAL => "MINEQUAL"
  | .STAREQUAL => "STAREQUAL"
  | .SLASHEQUAL => "SLASHEQUAL"
  | .PERCENTEQUAL => "PERCENTEQUAL"
  | .AMPEREQUAL => "AMPEREQUAL"
  | .VBAREQUAL => "VBAREQUAL"
  | .CIRCUMFLEXEQUAL => "CIRCUMFLEXEQUAL"
  | .LEFTSHIFTEQUAL => "LEFTSHIFTEQUAL"
  | .RIGHTSHIFTEQUAL => "RIGHTSHIFTEQUAL"
  | .DOUBLESTAREQUAL => "DOUBLESTAREQUAL"
  | .DOUBLESLASH => "DOUBLESLASH"
  | .DOUBLESLASHEQUAL => "DOUBLESLASHEQUAL"
  | .AT => "AT"
  | .ATEQUAL => "ATEQUAL"
  | .RARROW => "RARROW"
  | .ELLIPSIS => "ELLIPSIS"
  | .COLONEQUAL => "COLONEQUAL"
  | .EXCLAMATION => "EXCLAMATION"
  | .OP => "OP"
  | .TYPE_IGNORE => "TYPE_IGNORE"
  | .TYPE_COMMENT => "TYPE_COMMENT"
  | .SOFT_KEYWORD => "SOFT_KEYWORD"
  | .FSTRING_START => "FSTRING_START"
  | .FSTRING_MIDDLE => "FSTRING_MIDDLE"
  | .FSTRING_END => "FSTRING_END"
  | .TSTRING_START => "TSTRING_START"
  | .TSTRING_MIDDLE => "TSTRING_MIDDLE"
  | .TSTRING_END => "TSTRING_END"
  | .COMMENT => "COMMENT"
  | .NL => "NL"
  | .ERRORTOKEN => "ERRORTOKEN"
  | .ENCODING => "ENCODING"

/-- Exact spelling of an operator token (`token.EXACT_TOKEN_TYPES`). -/
def TokKind.exact? : TokKind → Option String
  | .LPAR => some "("
  | .RPAR => some ")"
  | .LSQB => some "["
  | .RSQB => some "]"
  | .COLON => some ":"
  | .COMMA => some ","
  | .SEMI => some ";"
  | .PLUS => some "+"
  | .MINUS => some "-"
  | .STAR => some "*"
  | .SLASH => some "/"
  | .VBAR => some "|"
  | .AMPER => some "&"
  | .LESS => some "<"
  | .GREATER => some ">"
  | .EQUAL => some "="
  | .DOT => some "."
  | .PERCENT => some "%"
  | .LBRACE => some "{"
  | .RBRACE => some "}"
  | .EQEQUAL => some "=="
  | .NOTEQUAL => some "!="
  | .LESSEQUAL => some "<="
  | .GREATEREQUAL => some ">="
  | .TILDE => some "~"
  | .CIRCUMFLEX => some "^"
  | .LEFTSHIFT => some "<<"
  | .RIGHTSHIFT => some ">>"
  | .DOUBLESTAR => some "**"
  | .PLUSEQUAL => some "+="
  | .MINEQUAL => some "-="
  | .STAREQUAL => some "*="
  | .SLASHEQUAL => some "/="
  | .PERCENTEQUAL => some "%="
  | .AMPEREQUAL => some "&="
  | .VBAREQUAL => some "|="
  | .CIRCUMFLEXEQUAL => some "^="
  | .LEFTSHIFTEQUAL => some "<<="
  | .RIGHTSHIFTEQUAL => some ">>="
  | .DOUBLESTAREQUAL => some "**="
  | .DOUBLESLASH => some "//"
  | .DOUBLESLASHEQUAL => some "//="
  | .AT => some "@"
  | .ATEQUAL => some "@="
  | .RARROW => some "->"
  | .ELLIPSIS => some "..."
  | .COLONEQUAL => some ":="
  | .EXCLAMATION => some "!"
  | _ => none

/-- Every token kind, in file order. -/
def TokKind.all : _root_.List TokKind :=
  [TokKind.ENDMARKER, TokKind.NAME, TokKind.NUMBER, TokKind.STRING, TokKind.NEWLINE, TokKind.INDENT, TokKind.DEDENT, TokKind.LPAR, TokKind.RPAR, TokKind.LSQB, TokKind.RSQB, TokKind.COLON, TokKind.COMMA, TokKind.SEMI, TokKind.PLUS, TokKind.MINUS, TokKind.STAR, TokKind.SLASH, TokKind.VBAR, TokKind.AMPER, TokKind.LESS, TokKind.GREATER, TokKind.EQUAL, TokKind.DOT, TokKind.PERCENT, TokKind.LBRACE, TokKind.RBRACE, TokKind.EQEQUAL, TokKind.NOTEQUAL, TokKind.LESSEQUAL, TokKind.GREATEREQUAL, TokKind.TILDE, TokKind.CIRCUMFLEX, TokKind.LEFTSHIFT, TokKind.RIGHTSHIFT, TokKind.DOUBLESTAR, TokKind.PLUSEQUAL, TokKind.MINEQUAL, TokKind.STAREQUAL, TokKind.SLASHEQUAL, TokKind.PERCENTEQUAL, TokKind.AMPEREQUAL, TokKind.VBAREQUAL, TokKind.CIRCUMFLEXEQUAL, TokKind.LEFTSHIFTEQUAL, TokKind.RIGHTSHIFTEQUAL, TokKind.DOUBLESTAREQUAL, TokKind.DOUBLESLASH, TokKind.DOUBLESLASHEQUAL, TokKind.AT, TokKind.ATEQUAL, TokKind.RARROW, TokKind.ELLIPSIS, TokKind.COLONEQUAL, TokKind.EXCLAMATION, TokKind.OP, TokKind.TYPE_IGNORE, TokKind.TYPE_COMMENT, TokKind.SOFT_KEYWORD, TokKind.FSTRING_START, TokKind.FSTRING_MIDDLE, TokKind.FSTRING_END, TokKind.TSTRING_START, TokKind.TSTRING_MIDDLE, TokKind.TSTRING_END, TokKind.COMMENT, TokKind.NL, TokKind.ERRORTOKEN, TokKind.ENCODING]

/-- Number of token types in `Grammar/Tokens`. -/
def TokKind.count : Nat := 69

end PyLean.PyGrammar
