/-!
# Python IR AST (v1 contract subset)
-/
namespace Verish.Py

inductive PyExpr : Type where
  | litStr : String → PyExpr
  | litOther : PyExpr
  | var : String → PyExpr
  | joinPath : List PyExpr → PyExpr
  | binop : PyExpr → PyExpr → PyExpr
  | open : PyExpr → String → PyExpr
  | pathRead : PyExpr → PyExpr
  | pathWrite : PyExpr → PyExpr → PyExpr
  | pathDelete : PyExpr → PyExpr
  | envRead : PyExpr → PyExpr
  | netCall : PyExpr → Nat → PyExpr → PyExpr
  | subproc : List PyExpr → Bool → Option PyExpr → PyExpr
  | stdout : PyExpr → PyExpr
  | callPure : List PyExpr → PyExpr
  | opaque : String → PyExpr
  deriving Repr, Inhabited

inductive PyStmt : Type where
  | assign : String → PyExpr → PyStmt
  | expr : PyExpr → PyStmt
  | ifStmt : List PyStmt → List PyStmt → PyStmt
  | loop : List PyStmt → PyStmt
  /-- A `try` statement: the body, one body per handler, the `else`
  body and the `finally` body. Every part is decided against the
  entry environment; handler types and bound names are not modelled. -/
  | tryStmt : List PyStmt → List (List PyStmt) → List PyStmt → List PyStmt → PyStmt
  | import : String → List String → PyStmt
  | opaque : String → PyStmt
  deriving Repr, Inhabited

structure PyAst where
  stmts : List PyStmt
  deriving Repr, Inhabited

end Verish.Py
