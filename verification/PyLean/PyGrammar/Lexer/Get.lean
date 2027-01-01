/-
SPDX-License-Identifier: Apache-2.0
Copyright 2026 David Andrews
From python-formalization (https://github.com/Broyojo/python-formalization), revision
638ff911e00af6fd70c1f431f7b7a0428bac840c.
Excerpts of CPython quoted in comments are Copyright (c) 2001 Python Software Foundation
and remain under the PSF License Version 2.
Modified: split into smaller files; declarations are unchanged.
-/
import PyLean.PyGrammar.Lexer.GetBase

namespace PyLean.PyGrammar.Lexer


/-- Two- and three-character tokens. -/
def punctTwo (c : Int) : M Unit := do
  -- Check for two-character token
  let c2 ← nextc
  let barry := (← get).barryAsBdfl
  let tok2 :=
    if c == ch! '<' && c2 == ch! '>' && !barry then TokKind.OP.num else twoChars c c2
  if tok2 != TokKind.OP.num then
    let c3 ← nextc
    let tok3 := threeChars c c2 c3
    let t ←
      if tok3 != TokKind.OP.num then pure tok3
      else do
        backup c3
        pure tok2
    let s ← get
    emit t (s.start.getD 0) s.cur
  backup c2

/-- Keep track of parentheses nesting level. -/
def punctBracket (c : Int) : M Unit := do
  -- Keep track of parentheses nesting level
  let s ← get
  let cur := s.mode
  if c == ch! '(' || c == ch! '[' || c == ch! '{' then
    openBracket c
  else if c == ch! ')' || c == ch! ']' || c == ch! '}' then
    if s.insideFString && cur.curlyDepth == 0 && c == ch! '}' then
      errMsg s!"{cur.prefixStr}-string: single '}' is not allowed"
    if !s.extraTokens && s.level == 0 then
      errMsg s!"unmatched '{chStr c.toNat}'"
    if s.level > 0 then
      let (opening, openLine, _) := s.parenstack.headD (0, 0, 0)
      modify fun s => { s with level := s.level - 1, parenstack := s.parenstack.drop 1 }
      if !((opening == ch! '(' && c == ch! ')') ||
          (opening == ch! '[' && c == ch! ']') || (opening == ch! '{' && c == ch! '}')) then
        if s.insideFString && opening == ch! '{' then
          let previous := cur.curlyDepth - 1
          if previous == cur.curlyExprStart then
            errMsg s!"{cur.prefixStr}-string: unmatched '{chStr c.toNat}'"
        -- With `tok_extra_tokens` other mismatched brackets are allowed.
        if s.extraTokens then pure ()
        else if openLine != s.lineno then
          errMsg (s!"closing parenthesis '{chStr c.toNat}' does not match "
            ++ s!"opening parenthesis '{chStr opening}' on line {openLine}")
        else
          errMsg (s!"closing parenthesis '{chStr c.toNat}' does not match "
            ++ s!"opening parenthesis '{chStr opening}'")
    if s.insideFString then
      modify fun s => s.setMode fun m => { m with curlyDepth := m.curlyDepth - 1 }
      let m := (← get).mode
      if m.curlyDepth < 0 then
        errMsg s!"{m.prefixStr}-string: unmatched '{chStr c.toNat}'"
      if c == ch! '}' && m.curlyDepth == m.curlyExprStart then
        modify fun s =>
          if s.insideFString then
            s.setMode fun m =>
              { m with curlyExprStart := m.curlyExprStart - 1, fstringMode := true,
                       inFormatSpec := false, inDebug := false }
          else s

/-- The last checks, and the one-character token. -/
def punctFinal {α : Type} (c : Int) : M α := do
  if !isPrintable c.toNat then
    errMsg s!"invalid non-printable character U+{hex4 c.toNat}"
  if c == ch! '=' && (← get).mode.insideExprAtTop then
    modify fun s => s.setMode fun m => { m with inDebug := true }
  let s ← get
  emit (oneChar c) (s.start.getD 0) s.cur

/-- Everything after the string branches for a character that starts no token so far:
`Parser/lexer/lexer.c:1220-1359`. -/
def punctuation {α : Type} (c : Int) : M α := do
  punctFString c
  punctTwo c
  punctBracket c
  punctFinal c

/-- `f_string_quote:` onward, `Parser/lexer/lexer.c:1009-1359`, for a `c` that the
earlier branches left alone. The line continuation returns to `again:`. -/
def fromFStringQuote (c : Int) (fuel : Nat) : M Unit := do
  let s ← get
  let c0 := toLower (s.at (s.start.getD 0))
  if (c0 == ch! 'f' || c0 == ch! 'r' || c0 == ch! 't') && (c == ch! '\'' || c == ch! '"') then
    fStringQuote c
  if c == ch! '\'' || c == ch! '"' then letterQuote c fuel
  if c == ch! '\\' then
    let c ← continuationLine
    if c == -1 then errTok
    modify fun s => { s with contLine := true }
    return
  punctuation c

/-- What to do after one pass over `again:`. -/
inductive Jump where
  | nextline | again
  deriving Repr

/-- Result of the prefix loop, `Parser/lexer/lexer.c:704-741`. -/
inductive Prefix where
  | fQuote (c : Int)
  | lQuote (c : Int)
  | ident (c : Int)

/-- `Parser/lexer/lexer.c:704-741`. -/
def prefixLoop : Nat → Bool → Bool → Bool → Bool → Bool → Int → M Prefix
  | 0, _, _, _, _, _, _ => fuelOut
  | f + 1, b, r, u, ff, t, c => do
    let (b', r', u', ff', t', go) :=
      if !b && (c == ch! 'b' || c == ch! 'B') then (true, r, u, ff, t, true)
      else if !u && (c == ch! 'u' || c == ch! 'U') then (b, r, true, ff, t, true)
      else if !r && (c == ch! 'r' || c == ch! 'R') then (b, true, u, ff, t, true)
      else if !ff && (c == ch! 'f' || c == ch! 'F') then (b, r, u, true, t, true)
      else if !t && (c == ch! 't' || c == ch! 'T') then (b, r, u, ff, true, true)
      else (b, r, u, ff, t, false)
    if !go then return .ident c
    let c ← nextc
    if c == ch! '"' || c == ch! '\'' then
      if ← prefixError b' r' u' ff' t' then errTok
      if ff' || t' then return .fQuote c
      return .lQuote c
    prefixLoop f b' r' u' ff' t' c

/-- The body of a comment and type-comment handling, `Parser/lexer/lexer.c:610-685`.
Returns the character after the comment. -/
def commentBranch (fuel : Nat) (blankline : Bool) (c : Int) : M Int := do
  let rec eat : Nat → Int → M Int
    | 0, _ => fuelOut
    | f + 1, c =>
      if c != EOF && c != ch! '\n' && c != ch! '\r' then do
        let c ← nextc
        eat f c
      else return c
  let c ← eat fuel c
  let s ← get
  let st := s.start.getD 0
  if s.typeComments then
    -- `prefix = "# type: "`; spaces mean zero or more spaces or tabs.
    let pfx : List Nat := [ch! '#', ch! ' ', ch! 't', ch! 'y', ch! 'p', ch! 'e', ch! ':', ch! ' ']
    let rec skipWs : Nat → Nat → Int → Nat × Int
      | 0, p, col => (p, col)
      | f + 1, p, col =>
        if s.at p == ch! ' ' || s.at p == ch! '\t' then skipWs f (p + 1) (col + 1) else (p, col)
    let rec go : List Nat → Nat → Int → Option (Nat × Int)
      | [], p, col => some (p, col)
      | x :: xs, p, col =>
        if p ≥ s.cur then none
        else if x == ch! ' ' then
          let (p, col) := skipWs (s.cur - p + 1) p col
          go xs p col
        else if x == s.at p then go xs (p + 1) (col + 1)
        else none
    match go pfx st s.startingColOffset with
    | some (p, col) =>
      let ignoreEnd := p + 6
      let ignoreEndCol := col + 6
      backup c
      let s ← get
      let isIgnore :=
        s.cur ≥ ignoreEnd && s.slice p ignoreEnd == [ch! 'i', ch! 'g', ch! 'n', ch! 'o', ch! 'r', ch! 'e']
        && !(s.cur > ignoreEnd && (s.at ignoreEnd ≥ 128 || isAlnum (s.at ignoreEnd)))
      if isIgnore then
        if blankline then
          let _ ← nextc
          modify fun s => { s with atbol := true }
        let s ← get
        throw { type := TokKind.TYPE_IGNORE.num, pStart := ignoreEnd, pEnd := s.cur,
                typeCols := some (ignoreEndCol, s.colOffset) }
      else
        throw { type := TokKind.TYPE_COMMENT.num, pStart := p, pEnd := s.cur,
                typeCols := some (col, s.colOffset) }
    | none => pure ()
  if s.extraTokens then
    backup c
    modify fun s => { s with commentNewline := blankline }
    let s ← get
    emit TokKind.COMMENT.num st s.cur
  return c

/-- One pass from `again:`, `Parser/lexer/lexer.c:598-1359`. Every path either emits or
jumps back. -/
def againPass (fuel : Nat) (blankline : Bool) : M Jump := do
  modify fun s => { s with start := none }
  let c ← skipWhile (fun c => c == ch! ' ' || c == ch! '\t' || c == 12) fuel
  modify fun s => { s with start := some (s.cur - (if s.cur == 0 then 0 else 1)),
                           startingColOffset := s.colOffset - 1 }
  -- Skip comment, unless it's a type comment
  let c ← if c == ch! '#' then commentBranch fuel blankline c else pure c
  let s ← get
  if s.done == E_INTERACT_STOP then emit0 TokKind.ENDMARKER.num
  -- Check for EOF and errors now
  if c == EOF then
    if s.level != 0 then errTok
    emit0 (if s.done == E_EOF then TokKind.ENDMARKER.num else TokKind.ERRORTOKEN.num)
  -- Identifier
  if isIdStart c then
    match ← prefixLoop 8 false false false false false c with
    | .fQuote c =>
      fromFStringQuote c fuel
      return .again
    | .lQuote c => letterQuote c fuel
    | .ident c =>
      let rec idTail : Nat → Int → Bool → M (Int × Bool)
        | 0, _, _ => fuelOut
        | f + 1, c, n =>
          if isIdChar c then do
            let n := n || 128 ≤ c
            let c ← nextc
            idTail f c n
          else return (c, n)
      let (c, nonascii) ← idTail fuel c false
      backup c
      if nonascii then
        if !(← verifyIdentifier) then errTok
      let s ← get
      emit TokKind.NAME.num (s.start.getD 0) s.cur
  let c ← if c == ch! '\r' then nextc else pure c
  -- Newline
  if c == ch! '\n' then
    modify fun s => { s with atbol := true }
    let s ← get
    let st := s.start.getD 0
    if blankline || s.level > 0 then
      if s.extraTokens then
        modify fun s => { s with commentNewline := false }
        emit TokKind.NL.num st s.cur
      return .nextline
    if s.commentNewline && s.extraTokens then
      modify fun s => { s with commentNewline := false }
      emit TokKind.NL.num st s.cur
    modify fun s => { s with contLine := false }
    emit TokKind.NEWLINE.num st (s.cur - 1)
  -- Period or number starting with period?
  if c == ch! '.' then
    let c ← nextc
    if isDigit c then fractionPart fuel c
    if c == ch! '.' then
      let c ← nextc
      if c == ch! '.' then
        let s ← get
        emit TokKind.ELLIPSIS.num (s.start.getD 0) s.cur
      backup c
      backup (ch! '.')
    else backup c
    let s ← get
    emit TokKind.DOT.num (s.start.getD 0) s.cur
  if isDigit c then numberBranch c fuel
  fromFStringQuote c fuel
  return .again

/-- The dedent loop of the indentation check. -/
def popIndents (col : Nat) : Nat → M Unit
  | 0 => pure ()
  | f + 1 => fun s =>
    if s.indent > 0 && col < s.indstack.headD 0 then
      popIndents col f { s with pendin := s.pendin - 1, indent := s.indent - 1,
                                indstack := s.indstack.drop 1,
                                altindstack := s.altindstack.drop 1 }
    else .ok () s

/-- The `MAXINDENT` check failing. -/
def tooDeep : M Unit := do
  modify fun s => { s with done := E_TOODEEP, cur := s.inp }
  errTok

/-- `return MAKE_TOKEN(_PyTokenizer_indenterror(tok))`. -/
def tabError : M Unit := do
  let t ← indenterror
  emit0 t

/-- `tok->indstack[++tok->indent] = col`, after its depth check. -/
def pushIndent (col altcol : Nat) : M Unit := fun s =>
  if s.indent + 1 ≥ MAXINDENT then tooDeep s
  else if altcol ≤ s.altindstack.headD 0 then tabError s
  else
    .ok () { s with pendin := s.pendin + 1, indent := s.indent + 1,
                    indstack := col :: s.indstack, altindstack := altcol :: s.altindstack }

/-- The dedent branch: pop, then the indentation must match the stack. -/
def dedentTo (col altcol n : Nat) : M Unit := do
  popIndents col n
  let s ← get
  if col != s.indstack.headD 0 then
    modify fun s => { s with done := E_DEDENT, cur := s.inp }
    errTok
  if altcol != s.altindstack.headD 0 then tabError

/-- Comparing a line's indentation with the stack, `Parser/lexer/lexer.c:609-668`. -/
def indentStack (col altcol : Nat) : M Unit := fun s =>
  if col == s.indstack.headD 0 then
    if altcol != s.altindstack.headD 0 then tabError s else .ok () s
  else if col > s.indstack.headD 0 then pushIndent col altcol s
  else dedentTo col altcol (s.indent + 1) s

/-- The indentation block, `Parser/lexer/lexer.c:472-569`. Returns `blankline`. -/
def indentation (fuel : Nat) : M Bool := do
  modify fun s => { s with atbol := false }
  let rec scan : Nat → Nat → Nat → Nat → M (Nat × Nat × Nat × Int)
    | 0, _, _, _ => fuelOut
    | f + 1, col, altcol, contCol => do
      let c ← nextc
      if c == ch! ' ' then scan f (col + 1) (altcol + 1) contCol
      else if c == ch! '\t' then
        let t := (← get).tabsize
        scan f ((col / t + 1) * t) (altcol + 1) contCol
      else if c == 12 then scan f 0 0 contCol
      else if c == ch! '\\' then
        let contCol := if contCol != 0 then contCol else col
        let c ← continuationLine
        if c == -1 then errTok
        scan f col altcol contCol
      else if c == EOF && (← get).err.isSome then errTok
      else return (col, altcol, contCol, c)
  let (col, altcol, contCol, c) ← scan fuel 0 0 0
  backup c
  let s ← get
  let (blankline, col, altcol) :=
    if c == ch! '#' || c == ch! '\n' || c == ch! '\r' then
      if col == 0 && c == ch! '\n' && s.prompt then (false, col, altcol)
      else if s.prompt && s.lineno == 1 then (false, 0, 0)
      else (true, col, altcol)
    else (false, col, altcol)
  if !blankline && s.level == 0 then
    indentStack (if contCol != 0 then contCol else col) (if contCol != 0 then contCol else altcol)
  return blankline

/-- `tok_get_normal_mode`, `Parser/lexer/lexer.c:459-1360`. The `nextline:` and `again:`
labels are the two states of the loop. Never returns normally. -/
def normalMode (fuel : Nat) : Nat → Option Bool → M Unit
  | 0, _ => fuelOut
  | f + 1, none => do
    -- nextline:
    modify fun s => { s with start := none, startingColOffset := -1 }
    let blankline ← if (← get).atbol then indentation fuel else pure false
    modify fun s => { s with start := some s.cur, startingColOffset := s.colOffset }
    -- Return pending indents/dedents
    let s ← get
    if s.pendin != 0 then
      if s.pendin < 0 then
        modify fun s => { s with pendin := s.pendin + 1 }
        if s.extraTokens then emit TokKind.DEDENT.num s.cur s.cur
        emit0 TokKind.DEDENT.num
      else
        modify fun s => { s with pendin := s.pendin - 1 }
        if s.extraTokens then emit TokKind.INDENT.num s.buf s.cur
        emit0 TokKind.INDENT.num
    -- Peek ahead at the next character
    let c ← nextc
    backup c
    normalMode fuel f (some blankline)
  | f + 1, some blankline => do
    match ← againPass fuel blankline with
    | .nextline => normalMode fuel f none
    | .again => normalMode fuel f (some blankline)

/-- `FTSTRING_MIDDLE` of the current mode. -/
def Mode.middle (m : Mode) : Nat :=
  if m.tstring then TokKind.TSTRING_MIDDLE.num else TokKind.FSTRING_MIDDLE.num

/-- `FTSTRING_END` of the current mode. -/
def Mode.end_ (m : Mode) : Nat :=
  if m.tstring then TokKind.TSTRING_END.num else TokKind.FSTRING_END.num

/-- The `f_string_middle:` loop, `Parser/lexer/lexer.c:1417-1567`. Returns when
`end_quote_size == quote_size`. -/
def fstringMiddle : Nat → Nat → Bool → M Unit
  | 0, _, _ => fuelOut
  | f + 1, endQuoteSize, unicodeEscape => do
    let cur := (← get).mode
    if endQuoteSize == cur.quoteSize then return
    let c ← nextc
    let s ← get
    if s.done == E_ERROR || s.done == E_DECODE then errTok
    let inFormatSpec := cur.inFormatSpec && cur.insideExpr
    let st := s.start.getD 0
    if c == EOF || (cur.quoteSize == 1 && c == ch! '\n') then
      if s.decodingErred then errTok
      if inFormatSpec && c == ch! '\n' then
        if cur.quoteSize == 1 then
          let p := cur.prefixStr
          errMsg (s!"{p}-string: newlines are not allowed in format specifiers for "
            ++ s!"single quoted {p}-strings")
        backup c
        modify fun s => s.setMode fun m => { m with fstringMode := false, inFormatSpec := false }
        let s ← get
        emit cur.middle st s.cur
      let start := s.lineno
      modify fun s => { s with cur := cur.start + 1, lineStart := cur.multiLineStart,
                               lineno := cur.firstLine }
      if cur.quoteSize == 3 then
        let _ ← syntaxerror
          s!"unterminated triple-quoted {cur.prefixStr}-string literal (detected at line {start})"
        if c != ch! '\n' then modify fun s => { s with done := E_EOFS }
        errTok
      else
        errMsg s!"unterminated {cur.prefixStr}-string literal (detected at line {start})"
    if c == (cur.quote : Int) then fstringMiddle f (endQuoteSize + 1) unicodeEscape
    else if c == ch! '{' then
      let peek ← nextc
      if peek != ch! '{' || inFormatSpec then
        backup peek
        setExprStart
        backup c
        modify fun s => s.setMode fun m => { m with curlyExprStart := m.curlyExprStart + 1 }
        if cur.curlyExprStart + 1 ≥ MAX_EXPR_NESTING then
          errMsg s!"{cur.prefixStr}-string: expressions nested too deeply"
        modify fun s => s.setMode fun m => { m with fstringMode := false, inFormatSpec := false }
        let s ← get
        emit cur.middle st s.cur
      else
        let s ← get
        emit cur.middle st (s.cur - 1)
    else if c == ch! '}' then
      if unicodeEscape then
        let s ← get
        emit cur.middle st s.cur
      let peek ← nextc
      if peek == ch! '}' && !inFormatSpec && cur.curlyDepth == 0 then
        let s ← get
        emit cur.middle st (s.cur - 1)
      else
        backup peek
        backup c
        modify fun s => s.setMode fun m => { m with fstringMode := false, inFormatSpec := false }
        let s ← get
        emit cur.middle st s.cur
    else if c == ch! '\\' then
      let peek ← nextc
      let peek ← if peek == ch! '\r' then nextc else pure peek
      if peek == ch! '{' || peek == ch! '}' then
        if !cur.raw then warnInvalidEscape peek.toNat
        backup peek
        fstringMiddle f 0 unicodeEscape
      else if !cur.raw && peek == ch! 'N' then
        let peek ← nextc
        if peek == ch! '{' then fstringMiddle f 0 true
        else
          backup peek
          fstringMiddle f 0 unicodeEscape
      else fstringMiddle f 0 unicodeEscape
    else fstringMiddle f 0 unicodeEscape

/-- `tok_get_fstring_mode`, `Parser/lexer/lexer.c:1363-1577`. -/
def fstringMode (fuel : Nat) : M Unit := do
  modify fun s => { s with start := some s.cur, firstLineno := s.lineno,
                           startingColOffset := s.colOffset }
  let cur := (← get).mode
  let startChar ← nextc
  if startChar == ch! '{' then
    let peek1 ← nextc
    backup peek1
    if peek1 != ch! '{' then setExprStart
    backup startChar
    if peek1 != ch! '{' then
      modify fun s => s.setMode fun m => { m with curlyExprStart := m.curlyExprStart + 1 }
      if cur.curlyExprStart + 1 ≥ MAX_EXPR_NESTING then
        errMsg s!"{cur.prefixStr}-string: expressions nested too deeply"
      modify fun s => s.setMode fun m => { m with fstringMode := false }
      normalMode fuel fuel none
  else backup startChar
  -- Check if we are at the end of the string
  let rec atEnd : Nat → M Bool
    | 0 => return true
    | n + 1 => do
      let q ← nextc
      if q != (cur.quote : Int) then
        backup q
        return false
      atEnd n
  if ← atEnd cur.quoteSize then
    let s ← get
    let st := s.start.getD 0
    popMode
    emit cur.end_ st s.cur
  -- f_string_middle:
  modify fun s => { s with multiLineStart := s.lineStart }
  fstringMiddle fuel 0 false
  -- Backup the quotes to emit a final FSTRING_MIDDLE; the FSTRING_END comes next time.
  (List.replicate cur.quoteSize (cur.quote : Int)).forM fun q => backup q
  let s ← get
  emit cur.middle (s.start.getD 0) s.cur

/-- `_PyTokenizer_Get` over `tok_get`, `Parser/lexer/lexer.c:1580-1588`:
returns the state, the token type and the token. `metadata` is per-token. -/
def tokenizerGet (s : TokState) : TokState × Nat × LexTok :=
  let s := { s with metadata := none }
  let fuel := s.src.size + 16
  let body : M Unit := if s.mode.fstringMode then fstringMode fuel else normalMode fuel fuel none
  let (s, r) : TokState × Ret :=
    match body s with
    | .ok _ s => (s, { type := TokKind.ERRORTOKEN.num, fuelOut := true })
    | .error r s => (s, r)
  if r.fuelOut then
    ({ s with err := some { cls := "<model fuel exhausted>", msg := "" }, done := E_ERROR },
      TokKind.ERRORTOKEN.num, tokenSetup s r)
  else
    let t := tokenSetup s r
    if s.decodingErred then ({ s with done := E_DECODE }, TokKind.ERRORTOKEN.num, t)
    else (s, r.type, t)

end PyLean.PyGrammar.Lexer
