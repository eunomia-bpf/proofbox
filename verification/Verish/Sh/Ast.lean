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
  /-- `${name:=word}` or `${name=word}`. `colon` is true for the
  `:` form, which also treats an empty value as unset. The
  assignment itself is unmodeled: only the expanded value is
  decided, and an unbound name stays undecided. -/
  | assign : String → Bool → Word → Word
  /-- `${name:?word}` or `${name?word}`. `colon` is true for the
  `:` form, which also treats an empty value as unset. A usable
  value expands to itself; an unusable one stays undecided, and
  the message word is never evaluated. -/
  | error : String → Bool → Word → Word
  /-- `${name#pat}`, `${name##pat}`, `${name%pat}` or
  `${name%%pat}` with a literal pattern. `prefix` is true for `#`,
  `longest` distinguishes the doubled form; a literal matches at
  one length only, so both forms agree on the value. -/
  | trim : String → Bool → Bool → String → Word
  /-- `${#name}`: the length of the value. -/
  | length : String → Word
  /-- `${name:offset[:length]}` with integer-literal bounds, in
  bytes. A negative offset counts from the end of the value, and
  a negative length counts from the end as well. -/
  | sub : String → Int → Option Int → Word
  /-- `${name^^}`, `${name^}`, `${name,,}` or `${name,}`. `upper`
  is true for the `^` forms; `all` distinguishes the doubled
  form, which converts every character rather than only the
  first. -/
  | case : String → Bool → Bool → Word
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
  /-- `<<<WORD` (herestring: the word plus a newline on stdin). -/
  | herestring : RedirKind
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
