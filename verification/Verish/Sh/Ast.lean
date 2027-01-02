import Verish.Py.Ast

/-!
# Shell IR AST (matches the shared JSON IR contract)
-/
namespace Verish.Sh

/-- A shell word: literal, variable, concatenation, or opaque. -/
inductive Word : Type where
  | lit : String → Word
  | var : String → Word
  | concat : List Word → Word
  /-- `${name:-word}`, `${name-word}`, `${name:+word}` or
  `${name+word}`. `useDefault` is true for `-`, false for `+`;
  `colon` is the `:` form, which also treats an empty value as unset. -/
  | default : String → Bool → Bool → Word → Word
  /-- `${name#pat}`, `${name##pat}`, `${name%pat}` or
  `${name%%pat}` with a literal pattern. `prefix` is true for `#`,
  `longest` distinguishes the doubled form; a literal matches at
  one length only, so both forms agree on the value. -/
  | trim : String → Bool → Bool → String → Word
  /-- `${name/pat/repl}`, `${name//pat/repl}`, `${name/pat}` or
  `${name//pat}` with a literal pattern. `all` is true for the
  doubled form, which replaces every occurrence; otherwise only
  the first occurrence is replaced. The replacement is a general
  word evaluated from the environment. -/
  | subst : String → Bool → String → Word → Word
  /-- `${#name}`: the length of the value. -/
  | length : String → Word
  | opaqueWord : String → Word
  deriving Repr, Inhabited

inductive RedirKind : Type where
  | inRedir : RedirKind
  | outRedir : RedirKind
  | append : RedirKind
  /-- `2>FILE` (stderr to a file). -/
  | errOut : RedirKind
  /-- `2>>FILE` (stderr appended to a file). -/
  | errAppend : RedirKind
  /-- `2>&1` (stderr merged into stdout). -/
  | errMerge : RedirKind
  deriving Repr, Inhabited, DecidableEq

structure Redir where
  kind : RedirKind
  target : Word
  deriving Repr, Inhabited

inductive ShAst : Type where
  | simple : Word → List Word → List Redir → List (String × Word) → Option Verish.Py.PyAst → ShAst
  | pipe : ShAst → ShAst → ShAst
  | neg : ShAst → ShAst
  | seq : ShAst → ShAst → ShAst
  | and : ShAst → ShAst → ShAst
  | or : ShAst → ShAst → ShAst
  | forIn : String → List Word → ShAst → ShAst
  | ifElse : ShAst → ShAst → ShAst → ShAst
  | whileDo : ShAst → ShAst → ShAst
  | subshell : ShAst → ShAst
  | opaque : String → ShAst
  deriving Repr, Inhabited

end Verish.Sh
