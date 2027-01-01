/-
SPDX-License-Identifier: Apache-2.0
Copyright 2026 David Andrews
From python-formalization (https://github.com/Broyojo/python-formalization), revision
638ff911e00af6fd70c1f431f7b7a0428bac840c.
Excerpts of CPython quoted in comments are Copyright (c) 2001 Python Software Foundation
and remain under the PSF License Version 2.
Modified: split into smaller files; declarations are unchanged.
-/
import PyLean.PyGrammar.Lexer.State

/-!
The tokenizer proper: a line-by-line mirror of `Parser/lexer/lexer.c` (3.15.2).
A C `goto` becomes a call of the function for its label, and `return MAKE_TOKEN(t)`
becomes `emit`, which throws the token out of the state monad with the state kept.
Loop bounds are `fuel` arguments; every call site passes more than the source can
consume, and `Ret.fuelOut` marks exhaustion, which is never a Python outcome.
-/

namespace PyLean.PyGrammar.Lexer

/-- `EOF` -/
def EOF : Int := -1

/-- A model fuel bound ran out. -/
def fuelOut {α : Type} : M α := throw { type := TokKind.ERRORTOKEN.num, fuelOut := true }

/-- `MAKE_TOKEN(t)` with no text. -/
@[inline] def emit0 {α : Type} (t : Nat) : M α := throw { type := t }

/-- `MAKE_TOKEN(t)` with `p_start`, `p_end`. -/
@[inline] def emit {α : Type} (t a b : Nat) : M α := throw { type := t, pStart := a, pEnd := b }

/-- `tok_underflow_string`, `Parser/tokenizer/string_tokenizer.c:8-27`, and the part of
`tok_underflow_readline` (`readline_tokenizer.c:70-102`) that survives once all lines
sit in one array. Returns `rc`. -/
def underflow (s : TokState) : Bool × TokState :=
  -- `strchr(tok->inp, '\n')`, then `strchr(tok->inp, '\0')`
  let n := s.src.size
  let rec findEnd : Nat → Nat → Option Nat
    | 0, _ => none
    | f + 1, i =>
      if i ≥ n then none
      else if s.src.getD i 0 == 10 then some (i + 1) else findEnd f (i + 1)
  let endPos := findEnd (n - s.inp + 1) s.inp
  match endPos with
  | none =>
    if s.inp ≥ n then
      if s.readline then
        let s1 := if s.start.isNone && !s.insideFString then { s with buf := s.cur } else s
        (false, { s1 with done := E_EOF, lineStart := s1.cur, implicitNewline := s1.implicitNewline })
      else (false, { s with done := E_EOF })
    else
      -- string tokenizer, last line without newline (`exec_input` false)
      let s1 := if s.start.isNone then { s with buf := s.cur } else s
      (true, { s1 with lineStart := s1.cur, lineno := s1.lineno + 1, colOffset := 0, inp := n })
  | some e =>
    if s.readline then
      let s1 := if s.start.isNone && !s.insideFString then { s with buf := s.cur } else s
      let fake := s1.fakeNewlineAt == some (e - 1)
      let s2 := { s1 with inp := e, implicitNewline := fake, lineStart := s1.cur }
      (true, { s2 with lineno := s2.lineno + 1, colOffset := 0 })
    else
      let s1 := if s.start.isNone then { s with buf := s.cur } else s
      (true, { s1 with lineStart := s1.cur, lineno := s1.lineno + 1, colOffset := 0, inp := e })

/-- The fast path of `tok_nextc`. -/
@[inline] def nextcFast (s : TokState) : Int × TokState :=
  if s.colOffset.toNat ≥ 2147483647 then (EOF, { s with done := E_COLUMNOVERFLOW })
  else
    ((s.at s.cur : Int), { s with colOffset := s.colOffset + 1, cur := s.cur + 1 })

/-- `tok_nextc`, `Parser/lexer/lexer.c:60-96`. After a successful `underflow`
`cur != inp`, so the C `for (;;)` runs at most twice. -/
def nextcS (s : TokState) : Int × TokState :=
  if s.cur != s.inp then nextcFast s
  else if s.done != E_OK then (EOF, s)
  else
    let (rc, s) := underflow s
    if !rc then (EOF, { s with cur := s.inp })
    else
      let s := { s with lineStart := s.cur }
      if (s.slice s.lineStart s.inp).contains 0 then
        (EOF, { syntaxErrorRange "source code cannot contain null bytes" (-1) (-1) s with
                cur := s.inp })
      else nextcFast s

/-- `tok_nextc` in the monad. -/
@[inline] def nextc : M Int := fun s =>
  let (c, s) := nextcS s
  .ok c s

/-- `tok_backup`, `Parser/lexer/lexer.c:100-111`. -/
@[inline] def backup (c : Int) : M Unit :=
  modify fun s =>
    if c != EOF then { s with cur := s.cur - 1, colOffset := s.colOffset - 1 } else s

/-- `set_ftstring_expr`, `Parser/lexer/lexer.c:114-237`. The expression is the source from
`last_expr_start` to `tok->start`; the second loop strips comments and, unlike the first
half of 3.14's, copies an escaped character without reading it as a quote or a comment. -/
def setFtstringExpr : M Bool := do
  let s ← get
  let m := s.mode
  if !(m.inDebug || m.tstring) || s.metadata.isSome then return false
  let bytes : List Nat := s.slice (m.lastExprStart.getD 0) (s.start.getD 0)
  -- First loop: look for `#` outside string literals.
  let rec scan : List Nat → Bool → Nat → Bool
    | [], _, _ => false
    | ch :: rest, inStr, q =>
      if ch == ch! '\\' then
        match rest with
        | [] => false
        | _ :: t => scan t inStr q
      else if ch == ch! '"' || ch == ch! '\'' then
        if !inStr then scan rest true ch
        else if ch == q then scan rest false q
        else scan rest inStr q
      else if ch == ch! '#' && !inStr then true
      else scan rest inStr q
  -- Second loop: drop comments, keeping a newline if one ends them.
  let rec strip : Nat → List Nat → Bool → Nat → List Nat
    | 0, _, _, _ => []
    | _ + 1, [], _, _ => []
    | f + 1, ch :: rest, inStr, q =>
      if ch == ch! '\\' then
        match rest with
        | [] => [ch]
        | e :: t => ch :: e :: strip f t inStr q
      else if ch == ch! '"' || ch == ch! '\'' then
        if !inStr then ch :: strip f rest true ch
        else if ch == q then ch :: strip f rest false q
        else ch :: strip f rest inStr q
      else if ch == ch! '#' && !inStr then
        match rest.dropWhile (· != 10) with
        | [] => []
        | _ :: t => 10 :: strip f t inStr q
      else ch :: strip f rest inStr q
  let out := if scan bytes false 0 then strip (bytes.length + 1) bytes false 0 else bytes
  -- `PyUnicode_DecodeUTF8(..., NULL)` is strict.
  match firstBadUtf8 (out.length + 1) out 0 with
  | some (i, b, why) =>
    modify fun s => { s with err := some (utf8Error i b why) }
    return true
  | none =>
    modify fun s => { s with metadata := some (utf8Decode out) }
    return false

/-- `current_tok->last_expr_start = tok->cur`, `Parser/lexer/lexer.c:1381` and `:1494`. -/
def setExprStart : M Unit :=
  modify fun s => s.setMode fun m => { m with lastExprStart := some s.cur }

/-- `lookahead`, `Parser/lexer/lexer.c:240-260`. -/
def lookahead (test : List Nat) : M Bool := do
  let rec go : List Nat → List Nat → M Bool
    | rest, consumed => do
      let c ← nextc
      match rest with
      | [] =>
        let res := !isIdChar c
        backup c
        consumed.forM fun x => backup x
        return res
      | t :: ts =>
        if c == (t : Int) then go ts (t :: consumed)
        else
          backup c
          consumed.forM fun x => backup x
          return false
  go test []

/-- `verify_end_of_number`, `Parser/lexer/lexer.c:263-318`. -/
def verifyEndOfNumber (c : Int) (kind : String) : M Bool := do
  if (← get).extraTokens then return true
  let r ←
    if c == ch! 'a' then lookahead [ch! 'n', ch! 'd']
    else if c == ch! 'e' then lookahead [ch! 'l', ch! 's', ch! 'e']
    else if c == ch! 'f' then lookahead [ch! 'o', ch! 'r']
    else if c == ch! 'i' then do
      let c2 ← nextc
      let r := c2 == ch! 'f' || c2 == ch! 'n' || c2 == ch! 's'
      backup c2
      pure r
    else if c == ch! 'o' then lookahead [ch! 'r']
    else if c == ch! 'n' then lookahead [ch! 'o', ch! 't']
    else pure false
  if r then
    backup c
    parserWarn "SyntaxWarning" s!"invalid {kind} literal"
    let _ ← nextc
  else if c < 128 && isIdChar c then
    backup c
    let _ ← syntaxerror s!"invalid {kind} literal"
    return false
  return true

/-- `verify_identifier`, `Parser/lexer/lexer.c:322-368`. `_PyUnicode_ScanIdentifier`
over the decoded token. -/
def verifyIdentifier : M Bool := do
  let s ← get
  if s.extraTokens then return true
  if s.decodingErred then return false
  let start := s.start.getD 0
  let cps := utf8Decode (s.slice start s.cur)
  -- `_PyUnicode_ScanIdentifier`
  let rec scan : List Nat → Nat → Nat
    | [], i => i
    | c :: rest, i => if isXidContinue c then scan rest (i + 1) else i
  let invalid : Nat :=
    match cps with
    | [] => 0
    | c :: rest => if isXidStart c then scan rest 1 else 0
  if invalid < cps.length then
    let ch := cps.getD invalid 0
    if invalid + 1 < cps.length then
      let n := (utf8Encode (cps.take (invalid + 1))).length
      modify fun s => { s with cur := start + n }
    if isPrintable ch then
      let _ ← syntaxerror s!"invalid character '{chStr ch}' (U+{hex4 ch})"
    else
      let _ ← syntaxerror s!"invalid non-printable character U+{hex4 ch}"
    return false
  return true

/-- `do { c = tok_nextc(tok); } while (p(c));` returning the first `c` failing `p`. -/
def skipWhile (p : Int → Bool) : Nat → M Int
  | 0 => fuelOut
  | f + 1 => do
    let c ← nextc
    if p c then skipWhile p f else return c

/-- `tok_decimal_tail`, `Parser/lexer/lexer.c:371-390`. -/
def decimalTail : Nat → M Int
  | 0 => fuelOut
  | f + 1 => do
    let c ← skipWhile isDigit (f + 1)
    if c != ch! '_' then return c
    let c ← nextc
    if !isDigit c then
      backup c
      let _ ← syntaxerror "invalid decimal literal"
      return 0
    decimalTail f

/-- `tok_continuation_line`, `Parser/lexer/lexer.c:393-411`. -/
def continuationLine : M Int := do
  let c ← nextc
  let c ← if c == ch! '\r' then nextc else pure c
  if c != ch! '\n' then
    modify fun s => { s with done := E_LINECONT }
    return -1
  let c ← nextc
  if c == EOF then
    modify fun s => { s with done := E_EOF, cur := s.inp }
    return -1
  backup c
  return c

/-- `maybe_raise_syntax_error_for_string_prefixes`, `Parser/lexer/lexer.c:413-456`. -/
def prefixError (b r u f t : Bool) : M Bool := do
  let err (p q : String) : M Bool := do
    let s ← get
    let _ ← syntaxerrorKnownRange (((s.start.getD 0 : Int) + 1 - (s.lineStart : Int)))
      ((s.cur : Int) - (s.lineStart : Int)) s!"'{p}' and '{q}' prefixes are incompatible"
    return true
  if u && b then return ← err "u" "b"
  if u && r then return ← err "u" "r"
  if u && f then return ← err "u" "f"
  if u && t then return ← err "u" "t"
  if b && f then return ← err "b" "f"
  if b && t then return ← err "b" "t"
  if f && t then return ← err "f" "t"
  return false

/-- `MAKE_TOKEN(ERRORTOKEN)` -/
@[inline] def errTok {α : Type} : M α := emit0 TokKind.ERRORTOKEN.num

/-- `return MAKE_TOKEN(_PyTokenizer_syntaxerror(tok, msg))`. -/
def errMsg {α : Type} (msg : String) : M α := do
  let t ← syntaxerror msg
  emit0 t

/-- Common end of the number branch: `tok_backup`, then `MAKE_TOKEN(NUMBER)`,
`Parser/lexer/lexer.c:1003-1006`. -/
def endNumber {α : Type} (c : Int) : M α := do
  backup c
  let s ← get
  emit TokKind.NUMBER.num (s.start.getD 0) s.cur

/-- The `imaginary:` label, `Parser/lexer/lexer.c:992-997`. -/
def imaginaryPart {α : Type} : M α := do
  let c ← nextc
  if !(← verifyEndOfNumber c "imaginary") then errTok
  endNumber c

/-- `if (c == 'j' ...) ... else verify`, `Parser/lexer/lexer.c:990-1000`. -/
def afterExponent {α : Type} (c : Int) : M α := do
  if c == ch! 'j' || c == ch! 'J' then imaginaryPart
  else
    if !(← verifyEndOfNumber c "decimal") then errTok
    endNumber c

/-- The `exponent:` label, `Parser/lexer/lexer.c:963-989`. -/
def exponentPart {α : Type} (fuel : Nat) (e : Int) : M α := do
  let c ← nextc
  if c == ch! '+' || c == ch! '-' then
    let c ← nextc
    if !isDigit c then
      backup c
      errMsg "invalid decimal literal"
  else if !isDigit c then
    backup c
    if !(← verifyEndOfNumber e "decimal") then errTok
    backup e
    let s ← get
    emit TokKind.NUMBER.num (s.start.getD 0) s.cur
  let c ← decimalTail fuel
  if c == 0 then errTok
  afterExponent c

/-- From the `fraction:` label to the exponent check, `Parser/lexer/lexer.c:954-963`. -/
def fractionPart {α : Type} (fuel : Nat) (c : Int) : M α := do
  let c ←
    if isDigit c then do
      let c ← decimalTail fuel
      if c == 0 then errTok
      pure c
    else pure c
  if c == ch! 'e' || c == ch! 'E' then exponentPart fuel c else afterExponent c

/-- `do { if '_' ...; check digit; do nextc while digit } while (c == '_')` for a
radix `digit` predicate, with the messages of each radix. -/
def radixDigits (fuel : Nat) (isD : Int → Bool) (kind : String) (reportDigit : Bool) : Nat → M Int
  | 0 => fuelOut
  | f + 1 => do
    let c ← nextc
    radixBody fuel isD kind reportDigit f c
where
  radixBody (fuel : Nat) (isD : Int → Bool) (kind : String) (reportDigit : Bool) :
      Nat → Int → M Int
    | 0, _ => fuelOut
    | f + 1, c => do
      let c ← if c == ch! '_' then nextc else pure c
      if !isD c then
        if reportDigit && isDigit c then
          errMsg s!"invalid digit '{chStr c.toNat}' in {kind} literal"
        else
          backup c
          errMsg s!"invalid {kind} literal"
      let c ← skipWhile isD fuel
      if c == ch! '_' then radixBody fuel isD kind reportDigit f c else return c

/-- `Parser/lexer/lexer.c:815-1007`: the `Number` branch. Precondition: `c` is a digit. -/
def numberBranch {α : Type} (c : Int) (fuel : Nat) : M α := do
  if c == ch! '0' then
    let c ← nextc
    if c == ch! 'x' || c == ch! 'X' then
      let c ← radixDigits fuel isXDigit "hexadecimal" false fuel
      if !(← verifyEndOfNumber c "hexadecimal") then errTok
      endNumber c
    else if c == ch! 'o' || c == ch! 'O' then
      let c ← radixDigits fuel (fun c => 48 ≤ c && c < 56) "octal" true fuel
      if isDigit c then errMsg s!"invalid digit '{chStr c.toNat}' in octal literal"
      if !(← verifyEndOfNumber c "octal") then errTok
      endNumber c
    else if c == ch! 'b' || c == ch! 'B' then
      let c ← radixDigits fuel (fun c => c == 48 || c == 49) "binary" true fuel
      if isDigit c then errMsg s!"invalid digit '{chStr c.toNat}' in binary literal"
      if !(← verifyEndOfNumber c "binary") then errTok
      endNumber c
    else
      -- maybe old-style octal; `c` is its first char; '0' is allowed as a literal
      let rec zeros : Nat → Int → M Int
        | 0, _ => fuelOut
        | f + 1, c => do
          let c ←
            if c == ch! '_' then do
              let c ← nextc
              if !isDigit c then
                backup c
                errMsg "invalid decimal literal"
              pure c
            else pure c
          if c != ch! '0' then return c
          let c ← nextc
          zeros f c
      let c ← zeros fuel c
      let zerosEnd := (← get).cur
      let nonzero := isDigit c
      let c ←
        if isDigit c then do
          let c ← decimalTail fuel
          if c == 0 then errTok
          pure c
        else pure c
      if c == ch! '.' then
        let c ← nextc
        fractionPart fuel c
      else if c == ch! 'e' || c == ch! 'E' then exponentPart fuel c
      else if c == ch! 'j' || c == ch! 'J' then imaginaryPart
      else
        if nonzero && !(← get).extraTokens then
          backup c
          let s ← get
          let t ← syntaxerrorKnownRange ((s.start.getD 0 : Int) + 1 - (s.lineStart : Int))
            ((zerosEnd : Int) - (s.lineStart : Int))
            ("leading zeros in decimal integer literals are not permitted; "
              ++ "use an 0o prefix for octal integers")
          emit0 t
        if !(← verifyEndOfNumber c "decimal") then errTok
        endNumber c
  else
    let c ← decimalTail fuel
    if c == 0 then errTok
    if c == ch! '.' then
      let c ← nextc
      fractionPart fuel c
    else if c == ch! 'e' || c == ch! 'E' then exponentPart fuel c
    else afterExponent c

/-- The string-body loop, `Parser/lexer/lexer.c:1119-1204`. -/
def stringBody (quote quoteSize : Int) : Nat → Int → Bool → M Unit
  | 0, _, _ => fuelOut
  | f + 1, endQuoteSize, hasEscaped => do
    if endQuoteSize == quoteSize then return
    let c ← nextc
    let s ← get
    if s.done == E_ERROR then
      let t := s
      let _ := t
      errTok
    if s.done == E_DECODE then return
    if c == EOF || (quoteSize == 1 && c == ch! '\n') then
      -- shift the state's location to the start of the string and report from the quote
      modify fun s => { s with cur := s.start.getD 0 + 1, lineStart := s.multiLineStart,
                               lineno := s.firstLineno }
      let start := s.lineno
      let s ← get
      if s.insideFString then
        let m := s.mode
        if (m.quote : Int) == quote && (m.quoteSize : Int) == quoteSize then
          -- `tok->level - curly_bracket_depth + curly_bracket_expr_start_depth`, from the top
          let (_, lineno, _) := s.parenstack.getD (m.curlyDepth - m.curlyExprStart - 1).toNat (0, 0, 0)
          if lineno != s.lineno then
            errMsg s!"{m.prefixStr}-string: expecting '}' to close '\{' on line {lineno}"
          errMsg s!"{m.prefixStr}-string: expecting '}'"
      if quoteSize == 3 then
        let _ ← syntaxerror
          s!"unterminated triple-quoted string literal (detected at line {start})"
        if c != ch! '\n' then modify fun s => { s with done := E_EOFS }
        errTok
      else
        if hasEscaped then
          let _ ← syntaxerror
            (s!"unterminated string literal (detected at line {start}); "
              ++ "perhaps you escaped the end quote?")
        else
          let _ ← syntaxerror s!"unterminated string literal (detected at line {start})"
        if c != ch! '\n' then modify fun s => { s with done := E_EOLS }
        errTok
    if c == quote then stringBody quote quoteSize f (endQuoteSize + 1) hasEscaped
    else if c == ch! '\\' then
      let c ← nextc
      let hasEscaped := hasEscaped || c == quote
      if c == ch! '\r' then
        let _ ← nextc
      stringBody quote quoteSize f 0 hasEscaped
    else stringBody quote quoteSize f 0 hasEscaped

/-- The `letter_quote:` label through the end of the string branch,
`Parser/lexer/lexer.c:1088-1209`. Precondition: `c` is a quote. -/
def letterQuote {α : Type} (c : Int) (fuel : Nat) : M α := do
  let quote := c
  modify fun s => { s with firstLineno := s.lineno, multiLineStart := s.lineStart }
  -- Find the quote size and start of string
  let c ← nextc
  let (quoteSize, endQuoteSize, c) ←
    if c == quote then do
      let c ← nextc
      if c == quote then pure ((3 : Int), (0 : Int), c)
      else pure ((1 : Int), (1 : Int), c)
    else pure ((1 : Int), (0 : Int), c)
  if c != quote then backup c
  stringBody quote quoteSize fuel endQuoteSize false
  let s ← get
  emit TokKind.STRING.num (s.start.getD 0) s.cur

/-- The depth check failing in `f_string_quote:`. -/
def tooManyFStrings (t : Ret) : M Unit := do
  let e ← syntaxerror "too many nested f-strings or t-strings"
  throw { t with type := e }

/-- `tok_mode_stack[++tok_mode_stack_index]`, after its depth check. -/
def pushMode (m : Mode) (t : Ret) : M Unit := fun s =>
  if s.modeIndex + 1 ≥ MAXFSTRINGLEVEL then tooManyFStrings t s
  else .ok () { s with modes := m :: s.modes, modeIndex := s.modeIndex + 1 }

/-- `tok_mode_stack_index--`, at the end of an f-string. -/
def popMode : M Unit :=
  modify fun s => { s with modes := s.modes.drop 1, modeIndex := s.modeIndex - 1 }

/-- The depth check failing on an open bracket. -/
def tooManyParens : M Unit := errMsg "too many nested parentheses"

/-- `tok->parenstack[tok->level++] = c`, after its depth check. -/
def openBracket (c : Int) : M Unit := fun s =>
  if s.level ≥ MAXLEVEL then tooManyParens s
  else
    let col : Int := (s.start.getD 0 : Int) - (s.lineStart : Int)
    let s1 := { s with parenstack := (c.toNat, s.lineno, col) :: s.parenstack,
                       level := s.level + 1 }
    .ok () (if s1.insideFString then s1.setMode fun m => { m with curlyDepth := m.curlyDepth + 1 }
            else s1)

/-- The `f_string_quote:` branch, `Parser/lexer/lexer.c:1010-1085`. -/
def fStringQuote {α : Type} (c : Int) : M α := do
  let quote := c
  modify fun s => { s with firstLineno := s.lineno, multiLineStart := s.lineStart }
  let afterQuote ← nextc
  let quoteSize ←
    if afterQuote == quote then do
      let aa ← nextc
      if aa == quote then pure 3
      else
        backup aa
        backup afterQuote
        pure 1
    else pure 1
  if afterQuote != quote then backup afterQuote
  let s ← get
  let st := s.start.getD 0
  let t : Ret := { type := TokKind.ERRORTOKEN.num, pStart := st, pEnd := s.cur }
  let first := s.at st
  let second := toLower (s.at (st + 1))
  let (raw, tstr) :=
    if first == ch! 'T' || first == ch! 't' then (second == ch! 'r', true)
    else if first == ch! 'F' || first == ch! 'f' then (second == ch! 'r', false)
    else (true, second == ch! 't')
  let m : Mode :=
    { fstringMode := true, quote := quote.toNat, quoteSize := quoteSize, start := st,
      multiLineStart := s.lineStart, firstLine := s.lineno, lastExprStart := none,
      inFormatSpec := false, inDebug := false,
      raw, tstring := tstr, curlyDepth := 0, curlyExprStart := -1 }
  pushMode m t
  throw { t with type := if tstr then TokKind.TSTRING_START.num else TokKind.FSTRING_START.num }

/-- The start of punctuation handling, for an f-string expression's `:`, `}`, `!` and `{`. -/
def punctFString (c : Int) : M Unit := do
  let s ← get
  let cur := s.mode
  let isPunct := c == ch! ':' || c == ch! '}' || c == ch! '!' || c == ch! '{'
  if isPunct && s.insideFString && cur.insideExpr then
    let cursor : Int := cur.curlyDepth - (if c != ch! '{' then 1 else 0)
    let inFormatSpec := cur.inFormatSpec
    let withDebug := cursor == 1 && (cur.inDebug || inFormatSpec)
    let cursorValid := cursor == 0 || withDebug
    if cursorValid && c != ch! '{' then
      if ← setFtstringExpr then errTok
    if c == ch! ':' && cursor == cur.curlyExprStart then
      modify fun s =>
        if s.insideFString then s.setMode fun m => { m with fstringMode := true, inFormatSpec := true }
        else s
      let s ← get
      emit (oneChar c) (s.start.getD 0) s.cur

end PyLean.PyGrammar.Lexer
