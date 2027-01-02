import Verish.Core.EffectCore
import Verish.Sh.Ast
import Verish.Sh.WordDomain
import Verish.Py.Ast
import Verish.Py.Semantics

/-!
# Shell trace semantics

Concrete execution produces a list of `OsEvent`s.  A run is described by a
relation between an AST, the current directory, an environment, and the
observed event list.
-/
namespace Verish.Sh

open Verish.Py (PyAst runPy)

/-- Files named by arguments (non-flag strings). -/
def filesOf (args : List String) : List String :=
  args.filter (fun a => !a.startsWith "-")

/-- Non-flag operands, skipping values of flags that take a separate argument. -/
def operandsSkipping (valFlags : List String) (args : List String) : List String :=
  match args with
  | [] => []
  | a :: rest =>
    if valFlags.contains a then
      match rest with | [] => [] | _ :: t => operandsSkipping valFlags t
    else if a.startsWith "-" then operandsSkipping valFlags rest
    else a :: operandsSkipping valFlags rest

theorem operandsSkipping_nil (valFlags : List String) : operandsSkipping valFlags [] = [] := rfl

/-- `head`/`tail` operands: skip `-n`/`-c` values. -/
def headTailFiles (args : List String) : List String :=
  operandsSkipping ["-n", "-c"] args

/-- `grep`/`rg` file operands.  With `-e`/`-f` every non-flag is a file;
without them the first non-flag is the pattern. -/
def grepFiles (args : List String) : List String :=
  let rest := operandsSkipping ["-e", "-f", "-m", "-A", "-B", "-C"] args
  if args.contains "-e" || args.contains "-f" then rest else rest.drop 1

/-- The value of the `-t` option of `cp`/`mv`, if present. -/
def targetDir (args : List String) : Option String :=
  let rec go : List String → Option String
    | [] => none
    | a :: rest =>
      if a == "-t" then
        match rest with | [] => none | v :: _ => some v
      else go rest
  go args

/-- `cp`/`mv` operands: with `-t DEST` exactly one source, otherwise
exactly two operands. -/
def copyOperandsOk (args : List String) : Bool :=
  match targetDir args with
  | some dst => !dst.startsWith "-" && (operandsSkipping ["-t"] args).length == 1
  | none => (filesOf args).length == 2

/-- Output file of `sort -o FILE` (if present). -/
def sortOut (args : List String) : Option String :=
  let rec go : List String → Option String
    | [] => none
    | a :: rest =>
      if a == "-o" then
        match rest with | [] => none | v :: _ => if v.startsWith "-" then none else some v
      else go rest
  go args

/-- Sed file operands with `-e`/`-f`: every operand that is not a flag or a
script value, in order. -/
def sedEFiles : List String → List String
  | [] => []
  | "-e" :: _ :: rest => sedEFiles rest
  | "-f" :: _ :: rest => sedEFiles rest
  | a :: rest => if a.startsWith "-" then sedEFiles rest else a :: sedEFiles rest

/-- Sed file operands.  With `-e`/`-f` every remaining operand is a file;
otherwise the first non-flag is the script. -/
def sedFiles (args : List String) : List String :=
  if args.contains "-e" || args.contains "-f" then sedEFiles args
  else (operandsSkipping ["-e", "-f"] args).drop 1

/-- `diff` operands: skip the values of `-I`, `-D` and `-x` (separate or
attached), keep a bare `-` as an operand, and drop every other flag. -/
def diffOperands (args : List String) : List String :=
  let rec go : List String → List String
    | [] => []
    | a :: rest =>
      if a == "-I" || a == "-D" || a == "-x" then
        match rest with | [] => [] | _ :: t => go t
      else if a.startsWith "-I" || a.startsWith "-D" || a.startsWith "-x" then
        go rest
      else if a.startsWith "-" && a != "-" then go rest
      else a :: go rest
  go args

/-- Awk file operands. A leading `-F` separator (attached or separate) is
consumed with its value; the program follows, and every remaining
non-flag word is a file. The separator text is never interpreted. -/
def awkFiles : List String → List String
  | [] => []
  | "-F" :: _ :: rest => awkFiles rest
  | a :: rest => if a.startsWith "-F" && a.length > 2 then awkFiles rest
                 else rest.filter (fun b => !b.startsWith "-")

/-- A `-F` separator takes exactly one non-whitespace character. -/
def awkSepOk (v : List Char) : Bool :=
  v.length == 1 && !v.any Char.isWhitespace

/-- After the optional `-F` separator: exactly one program, then only
file operands. Any other option, or a missing program, is refused, so
the program is never read as a file operand by `awkFiles`. -/
def awkBodyOk : List String → Bool
  | [] => false
  | prog :: rest => !prog.startsWith "-" && rest.all fun b => !b.startsWith "-"

def awkOptionsOk : List String → Bool
  | [] => false
  | "-F" :: v :: rest => awkSepOk v.toList && awkBodyOk rest
  | a :: rest =>
    if a.startsWith "-F" && a.length > 2 then awkSepOk (a.toList.drop 2) && awkBodyOk rest
    else if a.startsWith "-" then false else awkBodyOk (a :: rest)

/-- Host of an http(s) URL. -/
def hostOf (u : String) : String :=
  (u.splitOn "://").drop 1 |>.headD u |>.splitOn "/" |>.headD u

/-- `find` flags whose next argument is a value, not a predicate.  The
value is consumed so a pattern such as `-name -exec` is not read as an
action.  `-printf` takes a format only and writes to stdout, like
`-print`, so its value is consumed here too and never read as a root. -/
def findValueFlags : List String :=
  ["-name", "-iname", "-path", "-ipath", "-regex", "-iregex", "-type",
   "-maxdepth", "-mindepth", "-size", "-mtime", "-atime", "-ctime",
   "-newer", "-perm", "-user", "-group", "-uid", "-gid", "-links", "-printf"]

/-- Files whose timestamps `find` compares with. -/
def findNewerFiles : List String → List String
  | [] => []
  | a :: rest =>
    if findValueFlags.contains a then
      match rest with
      | [] => []
      | v :: t => if a == "-newer" then v :: findNewerFiles t else findNewerFiles t
    else findNewerFiles rest

/-- The leading `find` roots: non-flag, non-operator words before the
expression. A value flag consumes its value, so `-newer ref` names no
root. `!`, `-a`, `-o`, `(`, `)` and `,` join predicates and name no
root either. -/
def findRoots : List String → List String
  | [] => []
  | a :: rest =>
    if a == "!" || a == "-a" || a == "-o" || a == "(" || a == ")" || a == "," then
      findRoots rest
    else if findValueFlags.contains a then
      match rest with
      | [] => []
      | _ :: t => findRoots t
    else if a.startsWith "-" then findRoots rest
    else a :: findRoots rest

/-- Split at the first `)`, keeping the head and the tail after it.
The second component is `none` when no `)` occurs. -/
def findGroupSplit : List String → List String × Option (List String)
  | [] => ([], none)
  | x :: rest =>
    if x == ")" then ([], some rest)
    else
      let (head, tail) := findGroupSplit rest
      (x :: head, tail)

/-- Whether a `find` group body is nonempty and contains no `)`. -/
def findGroupBodyOk : List String → Bool
  | [] => false
  | _ :: rest => findGroupBodyOk rest || true

mutual
  /-- Scan one predicate after a possible run of `!` and joiners, leaving
  the remainder for the caller. A `(`/`)` pair is handled by `findGroup`. -/
  def findPred : Nat → List String → Option (List String)
    | 0, _ => none
    | _ + 1, [] => none
    | fuel + 1, "!" :: rest => findPred fuel rest
    | fuel + 1, "-a" :: rest => findPred fuel rest
    | fuel + 1, "-o" :: rest => findPred fuel rest
    | fuel + 1, "," :: rest => findPred fuel rest
    | fuel + 1, "(" :: rest => findGroup fuel rest
    | _ + 1, ")" :: _ => none
    | _ + 1, a :: rest =>
      if findValueFlags.contains a then
        match rest with
        | [] => none
        | _ :: t => some t
      else if a.startsWith "-" then some rest
      else none

  /-- One parenthesised group: a nonempty body without `)`, then the tail. -/
  def findGroup : Nat → List String → Option (List String)
    | 0, _ => none
    | fuel + 1, rest =>
      let (body, tail) := findGroupSplit rest
      match tail with
      | none => none
      | some tail =>
        if findGroupBodyOk body then
          match findExprBody (fuel + 1) body with
          | true => some tail
          | false => none
        else none

  /-- A group body: predicates joined by `!`, `-a`, `-o` and `,`. -/
  def findExprBody : Nat → List String → Bool
    | 0, _ => false
    | _ + 1, [] => false
    | fuel + 1, rest =>
      match findPred fuel rest with
      | none => false
      | some rest => rest.isEmpty || findExprBody fuel rest
end

/-- Skip the leading roots, then validate the expression that follows.
A lone root list (`find .`) has no expression and is valid. -/
def findExprArgs : Nat → List String → Bool
  | 0, _ => false
  | _ + 1, [] => true
  | fuel + 1, "--" :: _ => false
  | fuel + 1, a :: rest =>
    if a.startsWith "-" || a == "!" || a == "(" || a == "," then
      findExprBody (fuel + 1) (a :: rest)
    else findExprArgs fuel rest

/-- Whether `find` args form a well-formed expression after their roots.
`!`, `-a`, `-o`, `(`, `)`, `,` and the bare predicates join the
value-flag predicates already accepted by `findActionOk`; anything
else — a dangling operator, an unbalanced group or a second root —
fails. Fuel is the argument count plus one, so every predicate scan
below is guaranteed a step; a body nested deeper than the argument
count cannot exist. -/
def findExpr (args : List String) : Bool := findExprArgs (args.length + 1) args

/-- Working-tree paths read by `git grep`. Only a leading `--cached` keeps it
in `.git`. A revision does too, but without `--` it looks like a path, so this
is an over-approximation. Paths after `--` limit the search. Without them, or
when one is a pattern or has `:` magic, every file below the working directory
may be read. -/
def gitGrepPaths (args : List String) : List String :=
  if (args.takeWhile fun a => a.startsWith "-" && a != "-e" && a != "--").contains "--cached" then []
  else
    let paths := (args.dropWhile (· != "--")).drop 1
    if paths.isEmpty || paths.any (fun p => p.toList.any (":*?[\\".toList.contains ·)) then ["."]
    else paths

/-- File primaries of `test` / `[`: each names one operand to stat. -/
def testFilePrimaries : List String :=
  ["-e", "-f", "-d", "-s", "-r", "-w", "-x", "-L", "-h", "-O", "-G", "-N",
   "-b", "-c", "-p", "-S"]

/-- Two-operand file primaries of `test` / `[`: each names two operands. -/
def testFileBinaryPrimaries : List String := ["-nt", "-ot", "-ef"]

/-- Integer primaries of `test` / `[`: both operands must be integers. -/
def testIntPrimaries : List String := ["-eq", "-ne", "-lt", "-le", "-gt", "-ge"]

/-- String primaries of `test` / `[`: two arbitrary operands. -/
def testStringPrimaries : List String := ["=", "!=", "<", ">", "=="]

def isDigitsStr (s : String) : Bool :=
  !s.isEmpty && s.toList.all Char.isDigit

def isIntStr (s : String) : Bool :=
  match s.toList with
  | '+' :: rest | '-' :: rest => !rest.isEmpty && rest.all Char.isDigit
  | _ => isDigitsStr s

mutual
  /-- Parse one `test` / `[` primary, collecting the file operands of file
  primaries in order.  String, integer and `-t` primaries name no file.  A bare
  operand is a string test.  Dangling primaries, unknown primaries and
  non-numeric operands fail.  Fuel bounds the descent, so a deep body is
  refused. -/
  def testPrimary : Nat → List String → Option (List String × List String)
    | 0, _ => none
    | fuel + 1, [] => none
    | fuel + 1, a :: rest =>
      if a == "!" then
        testPrimary fuel rest
      else if a == "(" then
        match testExpr fuel rest with
        | some (ops, ")" :: tail) => some (ops, tail)
        | _ => none
      else if testFilePrimaries.contains a then
        match rest with
        | op :: tail => some ([op], tail)
        | [] => none
      else if testFileBinaryPrimaries.contains a then
        match rest with
        | op1 :: op2 :: tail => some ([op1, op2], tail)
        | _ => none
      else if testIntPrimaries.contains a then
        match rest with
        | op1 :: op2 :: tail =>
          if isIntStr op1 && isIntStr op2 then some ([], tail) else none
        | _ => none
      else if testStringPrimaries.contains a then
        match rest with
        | _ :: _ :: tail => some ([], tail)
        | _ => none
      else if a == "-t" then
        match rest with
        | fd :: tail => if isDigitsStr fd then some ([], tail) else none
        | [] => none
      else if a == "-z" || a == "-n" then
        match rest with
        | _ :: tail => some ([], tail)
        | [] => none
      else if !a.startsWith "-" then
        -- A bare operand followed by a binary primary forms that primary:
        -- `a -nt b`, `1 -eq 2`, `x = y`.
        match rest with
        | p :: op2 :: tail =>
          if testFileBinaryPrimaries.contains p then
            some ([a, op2], tail)
          else if testIntPrimaries.contains p then
            if isIntStr a && isIntStr op2 then some ([], tail) else none
          else if testStringPrimaries.contains p then
            some ([], tail)
          else some ([], rest)
        | _ => some ([], rest)
      else none

  /-- Parse a `test` / `[` expression: one primary, then any number of `-a` /
  `-o` joins each followed by another primary.  File operands are collected in
  order; an empty body or a dangling operator fails. -/
  def testExpr : Nat → List String → Option (List String × List String)
    | 0, _ => none
    | fuel + 1, args =>
      match testPrimary fuel args with
      | none => none
      | some (ops, "-a" :: tail) | some (ops, "-o" :: tail) =>
        match testExpr fuel tail with
        | none => none
        | some (ops2, rest) => some (ops ++ ops2, rest)
      | some (ops, rest) => some (ops, rest)
end

/-- Fuel for a `test` / `[` body: twice the token count plus two, enough for
one descent step per token and one join step per operator. -/
def testFuel (args : List String) : Nat := 2 * args.length + 2

/-- Whether a `test` body parses as one complete expression. -/
def testBodyOk (args : List String) : Bool :=
  match testExpr (testFuel args) args with
  | some (_, []) => true
  | _ => false

/-- Whether `cmd args` is a supported `test` / `[` expression.  `[` requires
a closing `]`; the body must parse as a complete expression. -/
def testExprOk (cmd : String) (args : List String) : Bool :=
  match cmd with
  | "test" => testBodyOk args
  | "[" =>
    match args.reverse with
    | "]" :: rest => testBodyOk rest.reverse
    | _ => false
  | _ => false

/-- File operands of a `test` / `[` expression, in order.  Only file primaries
name files.  An invalid shape yields no operands, but `testExprOk` refuses
it before any event is built. -/
def testFiles (cmd : String) (args : List String) : List String :=
  let body := match cmd with
    | "[" => match args.reverse with
      | "]" :: rest => rest.reverse
      | _ => []
    | _ => args
  match testExpr (testFuel body) body with
  | some (ops, []) => ops
  | _ => []

/-- Events of a tool with an audited specification. -/
def cmdEventsList (cwd : NormPath) (cmd : String) (args : List String) : List OsEvent :=
  let files := filesOf args
  match cmd with
  | "echo" | "printf" | "true" | "false" | "pwd" => []
  | "cat" | "wc" =>
    files.map (fun a => OsEvent.read (joinPath cwd a))
  | "cut" =>
    (operandsSkipping ["-d", "-b", "-c", "-f", "--output-delimiter"] args).map
      (fun a => .read (joinPath cwd a))
  | "sort" =>
    let ins := operandsSkipping ["-k", "-t", "-o", "-S", "-T", "--key", "--field-separator"] args
    ins.map (fun a => .read (joinPath cwd a)) ++
      (match sortOut args with
       | some o =>
         [.write (joinPath cwd o)] ++ ins.map (fun a => .flow (joinPath cwd a) (joinPath cwd o))
       | none => [])
  | "uniq" =>
    let ins := operandsSkipping ["-f", "-s", "-w"] args
    match ins with
    | [] => []
    | [a] => [.read (joinPath cwd a)]
    | a :: b :: _ =>
      [.read (joinPath cwd a), .write (joinPath cwd b),
       .flow (joinPath cwd a) (joinPath cwd b)]
  | "head" | "tail" =>
    (headTailFiles args).map (fun a => .read (joinPath cwd a))
  | "grep" =>
    (grepFiles args).map (fun a => .read (joinPath cwd a))
  | "rg" =>
    -- `--files` takes no pattern, so every non-flag operand is a
    -- directory or file to list.
    if args.contains "--files" then
      (args.filter (fun a => !a.startsWith "-")).map (fun a => .read (joinPath cwd a))
    else
      (grepFiles args).map (fun a => .read (joinPath cwd a))
  | "tr" =>
    let ops := operandsSkipping [] args
    let rest := if args.contains "-d" || args.contains "--delete" then ops.drop 1 else ops.drop 2
    rest.map (fun a => .read (joinPath cwd a))
  | "ls" =>
    let fs := filesOf args
    if fs.isEmpty then [.read cwd] else fs.map (fun a => .read (joinPath cwd a))
  | "sed" =>
    let hasI := args.contains "-i"
    let rest := sedFiles args
    rest.map (fun a => .read (joinPath cwd a)) ++
      (if hasI then rest.map (fun a => .write (joinPath cwd a)) else [])
  | "awk" =>
    (awkFiles args).map (fun a => .read (joinPath cwd a))
  | "find" =>
    let roots := findRoots args
    (roots ++ findNewerFiles args).map (fun r => .read (joinPath cwd r)) ++
      (if args.contains "-delete" then roots.map (fun r => .delete (joinPath cwd r)) else [])
  | "cp" | "mv" =>
    let operands := match targetDir args with
      | some dst => operandsSkipping ["-t"] args ++ [dst]
      | none => files
    match operands with
    | [s, d] =>
      [.read (joinPath cwd s), .write (joinPath cwd d), .flow (joinPath cwd s) (joinPath cwd d)] ++
        (if cmd == "mv" then [.delete (joinPath cwd s)] else [])
    | _ => []
  | "rm" => files.map (fun a => .delete (joinPath cwd a))
  | "mkdir" =>
    (operandsSkipping ["-m"] args).map (fun a => .write (joinPath cwd a))
  | "tee" =>
    -- Copies stdin to each file operand. A pipeline join supplies
    -- the flow from an upstream read; an input redirection adds
    -- its own read through `simpleEvents`.
    (operandsSkipping [] args).map (fun a => .write (joinPath cwd a))
  | "touch" =>
    -- Updates timestamps or creates each named file.
    (operandsSkipping ["-d", "-t"] args).map (fun a => .write (joinPath cwd a))
  | "git" =>
    let gitDir := cwd ++ [".git"]
    match args with
    | [] => [OsEvent.read gitDir]
    | "add" :: rest =>
      [OsEvent.read gitDir, OsEvent.write gitDir] ++
        rest.map (fun a => OsEvent.read (joinPath cwd a))
    | sub :: rest =>
      let fs := rest.filter (fun a => !a.startsWith "-")
      if sub == "commit" then
        let paths := operandsSkipping ["-m", "--message", "-F", "--file", "-C",
          "--reuse-message", "--author", "--date"] rest
        [OsEvent.read gitDir, OsEvent.write gitDir] ++
          paths.map (fun a => OsEvent.read (joinPath cwd a))
      else if sub == "checkout" || sub == "reset" || sub == "restore" then
        [OsEvent.read gitDir, OsEvent.write gitDir, OsEvent.write cwd]
      else if sub == "clean" then
        [OsEvent.read gitDir, OsEvent.read cwd, OsEvent.delete cwd]
      else if sub == "rm" then
        [OsEvent.read gitDir, OsEvent.write gitDir] ++
          fs.map (fun a => OsEvent.delete (joinPath cwd a))
      else if sub == "mv" then
        match fs with
        | a :: b :: _ =>
          [OsEvent.read gitDir, OsEvent.write gitDir, OsEvent.read (joinPath cwd a),
           OsEvent.write (joinPath cwd b), OsEvent.flow (joinPath cwd a) (joinPath cwd b)]
        | _ => [OsEvent.read gitDir, OsEvent.write gitDir]
      else if sub == "push" then
        [OsEvent.read gitDir, OsEvent.net "git"]
      else if sub == "grep" then
        OsEvent.read gitDir :: (gitGrepPaths rest).map (fun a => OsEvent.read (joinPath cwd a))
      else if sub == "describe" && rest.any (·.startsWith "--dirty") then
        -- `--dirty` compares tracked files and refreshes the index.
        [OsEvent.read gitDir, OsEvent.write gitDir, OsEvent.read cwd]
      else
        [OsEvent.read gitDir]
  | "curl" | "wget" =>
    (args.filter (fun a => a.startsWith "http")).map (fun u => .net (hostOf u))
  | "python3" | "python" =>
    match args with
    | "-m" :: "json.tool" :: files => files.map (fun a => .read (joinPath cwd a))
    | [script] =>
      if script.startsWith "-" then []
      else [.read (joinPath cwd script)]
    | _ => []
  | "cmp" =>
    let fs := filesOf args
    match fs with
    | a :: b :: _ => [.read (joinPath cwd a), .read (joinPath cwd b)]
    | fs => fs.map (fun a => .read (joinPath cwd a))
  | "comm" =>
    let fs := filesOf args
    match fs with
    | a :: b :: _ => [.read (joinPath cwd a), .read (joinPath cwd b)]
    | fs => fs.map (fun a => .read (joinPath cwd a))
  | "du" =>
    (operandsSkipping ["-d", "--max-depth", "-B", "--block-size", "-t", "--threshold"]
      args).map (fun a => .read (joinPath cwd a))
  | "diff" =>
    -- GNU diff reads its one or two operands (a single operand is
    -- compared with stdin, which names no file). The `-D` labels are
    -- not files, but `--output` names the destination, so it is
    -- refused in `toolOptionsOk`.
    match diffOperands args with
    | [] => []
    | [a] => [.read (joinPath cwd a)]
    | a :: b :: _ => [.read (joinPath cwd a), .read (joinPath cwd b)]
  | "sha256sum" | "md5sum" | "sha1sum" =>
    let fs := args.filter (fun a => !a.startsWith "-")
    fs.map (fun a => .read (joinPath cwd a))
  | "test" | "[" =>
    (testFiles cmd args).map (fun a => .read (joinPath cwd a))
  | "c_filter" =>
    -- The project's own verified filter utility
    -- (`tools/c-filter/verification/Cfilter/FilterProof.lean`): it filters a
    -- line stream by a prefix byte, reading the file operands (or stdin) and
    -- emitting filtered lines on stdout (flow added by `simpleEvents`).
    files.map (fun a => .read (joinPath cwd a))
  | _ => []

/-- A cluster of short options.  A letter in `joined` takes the nonempty rest
of the cluster as its value. -/
def clusterOk (plain joined : String) : List Char → Bool
  | [] => true
  | c :: cs => (plain.contains c && clusterOk plain joined cs) ||
      (joined.contains c && !cs.isEmpty)

/-- A separate option value.  One that looks like an option is refused, because
the operand functions above could read it as one.  `-5` and `-` are plain values,
except as the output file of `sort -o`. -/
def valueOk (flag : Char) (v : String) : Bool :=
  match v.toList with
  | '-' :: rest => flag != 'o' && (match rest with | [] => true | d :: _ => d.isDigit)
  | _ => true

/-- Accept only options whose file effects the specification describes: letters
without a value (`plain`), with a separate value (`apart`) or with an attached
one (`joined`).  Long options are refused, and so is a file named like an option
after `--`.  `dash` permits `-` as an operand. -/
def optionsOk (plain apart joined : String) (dash : Bool) : List String → Bool
  | [] => true
  | a :: rest =>
    if a == "--" then rest.all fun b => !b.startsWith "-" || (dash && b == "-") else
    match a.toList with
    | ['-'] => dash && optionsOk plain apart joined dash rest
    | ['-', c] =>
      if apart.contains c then
        match rest with
        | [] => false
        | v :: t => valueOk c v && optionsOk plain apart joined dash t
      else plain.contains c && optionsOk plain apart joined dash rest
    | '-' :: cs => clusterOk plain joined cs && optionsOk plain apart joined dash rest
    | _ => optionsOk plain apart joined dash rest

/-- `find` actions the specification does not describe: commands run per
matched path (`-exec`, `-execdir`, `-ok`, `-okdir`) and actions writing a
named file (`-fprintf`, `-fls`, `-fprint0`).  These are refused; the
predicates the model does describe (`-print`, `-ls`, `-prune`, `-delete`,
and `-printf`, whose format writes to stdout) stay.  A missing value for
a predicate or `-printf` is refused too. -/
def findActionOk : List String → Bool
  | [] => true
  | "--" :: _ => true
  | a :: rest =>
    if a ∈ ["-exec", "-execdir", "-ok", "-okdir", "-fprintf", "-fls", "-fprint0"] then
      false
    else if findValueFlags.contains a then
      match rest with
      | [] => false
      | _ :: t => findActionOk t
    else findActionOk rest

/-- `curl` options whose effects the model describes: no options at all,
only valueless flags, and `http`/`https` URLs.  Output, data, config and
resume flags name files the model would never record, and a bare host
operand produces no event at all, so both are refused.  So is `-L`, since
the server chooses the hosts it contacts.  `wget` is refused
outright: it writes a local file named from the URL by default, which the
model does not describe. -/
def fetchPlainFlags : String := "sSkiIjvq46#N"

def isHttpUrl (u : String) : Bool :=
  u.startsWith "http://" || u.startsWith "https://"

def fetchOptionsOk : List String → Bool
  | [] => true
  | a :: rest =>
    if a == "--" then rest.all isHttpUrl
    else if isHttpUrl a then fetchOptionsOk rest
    else if a.startsWith "--" then false
    else match a.toList with
      | '-' :: cs => !cs.isEmpty && cs.all (fun c => fetchPlainFlags.contains c) &&
          fetchOptionsOk rest
      | _ => false

/-- The text after the next unescaped `/`.  A bracket is refused, because tools
disagree on a `/` inside one, and so is a newline, which could start another
command. -/
def sedSegment : List Char → Option (List Char)
  | [] => none
  | '/' :: cs => some cs
  | '\\' :: c :: cs => if c == '/' || c == '\n' then none else sedSegment cs
  | c :: cs => if c == '\\' || c == '[' || c == '\n' then none else sedSegment cs

/-- The text after one address: a line number, `$` or `/regex/`. -/
def sedAddress : List Char → Option (List Char)
  | '/' :: cs => sedSegment cs
  | '$' :: cs => some cs
  | c :: cs => if c.isDigit then some (cs.dropWhile Char.isDigit) else none
  | [] => none

/-- One print, delete or substitute command, with at most two addresses.  Other
commands and flags can name files (`r`, `w`) or run programs (`e`). -/
def sedScriptOk (script : String) : Bool :=
  let command : List Char → Bool
    | ['p'] | ['d'] => true
    | 's' :: '/' :: cs =>
      match (sedSegment cs).bind sedSegment with
      | some flags => flags.all fun c => c == 'g' || c == 'p'
      | none => false
    | _ => false
  let cs := script.toList
  match sedAddress cs with
  | none => command cs
  | some (',' :: rest) => (sedAddress rest).any command
  | some rest => command rest

/-- The scripts of a `sed` call, split from the files as in `sedFiles`. -/
def sedScripts : List String → List String
  | [] => []
  | "-e" :: script :: rest => script :: sedScripts rest
  | _ :: rest => sedScripts rest

def sedScriptsOf (args : List String) : List String :=
  if args.contains "-e" then sedScripts args else (args.filter (!·.startsWith "-")).take 1


/-- Options of the tools whose arguments the shell frontend passes on unchecked.
`grep` and `uniq` give operands a meaning by position, so `-` is refused there.
Recursive `grep`, and `rg`, search the working directory without an operand. -/
def toolOptionsOk (cmd : String) (args : List String) : Bool :=
  match cmd with
  | "cat" => optionsOk "AbeEnstTuv" "" "" true args
  | "wc" => optionsOk "clmwL" "" "" true args
  | "head" | "tail" => optionsOk "qvz0123456789" "nc" "nc" true args
  | "cut" => optionsOk "nsz" "bcdf" "bcdf" true args
  | "ls" => optionsOk "aAbBcCdDfFgGhHiklLmnNopqQrRsStuUvxXZ1" "" "" true args
  | "sort" => optionsOk "bcCdfghiMmnRrsuVz" "kotS" "ktS" true args
  | "uniq" => optionsOk "cdDiuz" "fsw" "fsw" false args
  | "grep" =>
    let plain := "abcEFGhHiILlnoPqsvwxyzZ0123456789"
    optionsOk (if (grepFiles args).isEmpty then plain else plain ++ "rR")
      "eABCm" "ABCm" false args
  | "find" => findActionOk args && findExpr args && !(findRoots args).isEmpty
  | "awk" => awkOptionsOk args
  | "sed" => optionsOk "n" "e" "" true args && !(sedScriptsOf args).isEmpty &&
      (sedScriptsOf args).all sedScriptOk
  | "curl" => fetchOptionsOk args
  | "wget" => false
  -- Backups (`-b`, `-S`) write a second file. After `cp -l` or `cp -s`, a write
  -- to the new name changes the source. `targetDir` needs `-t` and its value apart.
  | "cp" => optionsOk "adfHhLnPprvx" "t" "" false args && copyOperandsOk args
  | "mv" => optionsOk "fhHinv" "t" "" false args && copyOperandsOk args
  | "rm" => optionsOk "dfirRv" "" "" false args && !(filesOf args).isEmpty
  -- `mkdir -p new/../d` also creates `new`.
  | "mkdir" =>
      let dirs := operandsSkipping ["-m"] args
      optionsOk "pv" "m" "m" false args && !dirs.isEmpty &&
        dirs.all fun d => !(d.splitOn "/").contains ".."
  | "test" | "[" => testExprOk cmd args
  -- `du` reads only its path operands; `-d`/`-B`/`-t` take values the
  -- event model skips. `--output` and `--files-from` name files, and
  -- long options are not gated, so they stay refused.
  | "du" =>
    optionsOk "abcDhHhLstx" "dBt" "dBt" true args &&
      !(operandsSkipping ["-d", "--max-depth", "-B", "--block-size", "-t", "--threshold"]
        args).isEmpty
  -- `tee` writes exactly its file operands; a bare `-` is stdin,
  -- which names no file. Long options are refused.
  | "tee" => optionsOk "a" "" "" true args && !(filesOf args).isEmpty
  -- `touch` writes each named file. `-r` names a reference file
  -- whose timestamp is read, and `-t`/`-d` take values; all stay refused.
  | "touch" => optionsOk "acfhLmn" "" "" false args && !(filesOf args).isEmpty
  -- `diff` reads exactly one or two file operands. The `-I`, `-D` and
  -- `-x` values are patterns and labels, not files; `--output` names a
  -- destination and `--` operands stay operands.
  | "diff" => optionsOk "abBcEepqrnsStuw0123456789" "IDx" "IDx" true args &&
      (diffOperands args).length ∈ [1, 2]
  -- `cmp` reads its two operands; `-s` and `-l` only change the report.
  -- A bare `-` is stdin, which names no file.
  | "cmp" => optionsOk "sl" "" "" true args &&
      (args.filter (fun a => a == "-" || !a.startsWith "-")).length == 2
  -- `comm` reads its two operands, or one against stdin. `-1`/`-2`/`-3`
  -- only suppress columns.
  | "comm" => optionsOk "123" "" "" true args &&
      (args.filter (fun a => a == "-" || !a.startsWith "-")).length ∈ [1, 2]
  -- The checksum tools read their file operands. `-c`/`--check` reads
  -- a checksum list instead of hashing, which is a different effect
  -- shape, so it stays refused.
  | "sha256sum" | "md5sum" | "sha1sum" =>
    optionsOk "bzt" "" "" false args && !(filesOf args).isEmpty
  -- `rg` searches its file operands like `grep`; `--pre`/`--pre-glob`
  -- run a program, `--files-from` names a list file, and `--output`
  -- names a destination, so all stay refused.
  -- `--files` lists files only and names no file itself: it takes no
  -- pattern, so every non-flag operand is a directory to list.
  | "rg" =>
    if args.contains "--files" then
      !(args.filter (fun a => !a.startsWith "-")).isEmpty &&
        optionsOk "cFilnosvwx" "eABCm" "ABCm" false (args.filter (· != "--files"))
    else !(grepFiles args).isEmpty &&
      optionsOk "cFilnosvwx" "eABCm" "ABCm" false args
  | _ => true

/-- Does `cmd args` have an audited specification?  Unknown commands and
unsupported `python3` argument shapes are rejected (fail-closed). -/
def cmdSpecOk (cmd : String) (args : List String) : Bool :=
  match cmd with
  | "echo" | "printf" | "true" | "false" | "pwd" | "cat" | "wc" | "cut" | "sort"
  | "uniq" | "head" | "tail" | "grep" | "rg" | "tr" | "ls" | "sed" | "awk" | "find"
  | "cp" | "mv" | "rm" | "mkdir" | "git" | "curl" | "wget" | "diff" | "cmp" | "comm"
  | "du" | "sha256sum" | "md5sum" | "sha1sum" | "c_filter" | "test" | "[" | "tee" | "touch" => true
  | "python3" | "python" =>
    match args with
    | ["-c", _] => true
    | "-m" :: "json.tool" :: (_ :: _) => true
    | [script] => !script.startsWith "-"
    | _ => false
  | _ => false

/-- Concrete command event list given evaluated strings.  A command with no
audited tool specification is `none` (fail-closed: the whole program becomes
opaque instead of silently assuming no effects). -/
def cmdEvents (cwd : NormPath) (cmd : String) (args : List String) :
    Option (List OsEvent) :=
  if cmdSpecOk cmd args && toolOptionsOk cmd args then some (cmdEventsList cwd cmd args) else none

/-- stdout pseudo-path for content emitted by a command. -/
def stdoutPath : NormPath := ["__stdout__"]

/-- Events of a simple command including redirects. -/
def devNull : NormPath := ["dev", "null"]

/-- Is this redirection the null device (safe discard)? -/
def isNullTarget (r : RedirKind × String) : Bool :=
  (r.1 == .outRedir || r.1 == .append || r.1 == .errOut || r.1 == .errAppend)
    && r.2 == "/dev/null"

def simpleEvents (cwd : NormPath) (cmd : String) (args : List String)
    (redirs : List (RedirKind × String)) : Option (List OsEvent) :=
  match cmdEvents cwd cmd args with
  | none => none
  | some cevs =>
    let base :=
      (redirs.flatMap fun r =>
        match r.1 with
        | .inRedir => [.read (joinPath cwd r.2)]
        | .outRedir =>
          if r.2 == "/dev/null" then [] else [.write (joinPath cwd r.2)]
        | .append =>
          if r.2 == "/dev/null" then [] else [.write (joinPath cwd r.2)]
        | .errOut =>
          if r.2 == "/dev/null" then [] else [.write (joinPath cwd r.2)]
        | .errAppend =>
          if r.2 == "/dev/null" then [] else [.write (joinPath cwd r.2)]
        | .errMerge => []) ++ cevs
    let reads := (base.filterMap fun ev => match ev with
      | .read p => some p
      | _ => none)
    let outTargets : List NormPath :=
      let outs := redirs.filterMap fun r => match r.1 with
        | .outRedir => if r.2 == "/dev/null" then none else some (joinPath cwd r.2)
        | .append => if r.2 == "/dev/null" then none else some (joinPath cwd r.2)
        | .errOut => if r.2 == "/dev/null" then none else some (joinPath cwd r.2)
        | .errAppend => if r.2 == "/dev/null" then none else some (joinPath cwd r.2)
        | .inRedir => none
        | .errMerge => some stdoutPath
      let stdout :=
        if redirs.any (fun r => r.1 == .outRedir || r.1 == .append)
        then [] else [stdoutPath]
      stdout ++ outs
    let flows := reads.flatMap fun src => outTargets.map fun dst => OsEvent.flow src dst
    some (base ++ flows)

/-- Retarget embedded-Python stdout flows to the command's output redirections. -/
def retargetFlows (redirs : List (RedirKind × String)) (cwd : NormPath)
    (evs : List OsEvent) : List OsEvent :=
  let outs := redirs.filterMap fun r => match r.1 with
    | .outRedir => if r.2 == "/dev/null" then none else some (joinPath cwd r.2)
    | .append => if r.2 == "/dev/null" then none else some (joinPath cwd r.2)
    | .errOut => if r.2 == "/dev/null" then none else some (joinPath cwd r.2)
    | .errAppend => if r.2 == "/dev/null" then none else some (joinPath cwd r.2)
    | .inRedir => none
    | .errMerge => some stdoutPath
  let flows := evs.filterMap fun ev => match ev with
    | .flow src dst =>
      if dst == stdoutPath then some (src, outs) else none
    | _ => none
  flows.flatMap fun p => p.2.map fun dst => OsEvent.flow p.1 dst

/-- Run embedded Python attached to a simple command, if present. -/
def embeddedEvents (cwd : NormPath) (ast : ShAst) (redirs : List (RedirKind × String)) :
    Option (List OsEvent) :=
  match ast with
  | .simple _ _ _ _ (some py) =>
    match Verish.Py.runPy cwd py with
    | none => none
    | some evs => some (evs ++ retargetFlows redirs cwd evs)
  | _ => some []

/-- Taint flows across a command boundary: each path read in the first trace
becomes a flow to each path written in the second trace. -/
def crossFlows (t1 t2 : List OsEvent) : List OsEvent :=
  let reads := t1.filterMap fun ev => match ev with
    | .read p => some p
    | _ => none
  let writes := t2.filterMap fun ev => match ev with
    | .write p => some p
    | _ => none
  reads.flatMap fun src => writes.map fun dst => OsEvent.flow src dst

/-- Concatenate two consecutive traces, adding cross-boundary flows. -/
def joinTraces (t1 t2 : List OsEvent) : List OsEvent :=
  t1 ++ t2 ++ crossFlows t1 t2
end Verish.Sh

namespace Verish.Sh

/-- Concrete evaluation carrying the working directory across commands:
`cd DIR` updates it, sequential/pipe/and/or threads the left result into
the right, and a loop threads each iteration's cwd. This assumes that every
`cd` succeeds and runs in the main shell. `evalSh` refuses programs where
that matters, see `cdOk`. -/
def evalShCwd (env : List (String × String)) (cwd : NormPath) :
    ShAst → Option (NormPath × List OsEvent)
  | .opaque _ => none
  | .simple cmd args redirs envs emb =>
    match envs.mapM (fun kv => match evalWord env kv.2 with
      | some v => some (kv.1, v) | none => none) with
    | none => none
    | some _ =>
      -- The shell expands these words before the assignments take effect.
      match evalWord env cmd, args.mapM (evalWord env),
        redirs.mapM (fun r => match evalWord env r.target with
          | some t => some (r.kind, t) | none => none), emb with
      | some c, some as, some rs, _ =>
        if c == "cd" then
          -- A redirection would name a file the trace does not record.
          match as, rs with
          | [d], [] =>
            if d.isEmpty then none
            else some (joinPath cwd d, [])
          | _, _ => none
        else
          match embeddedEvents cwd (.simple cmd args redirs envs emb) rs with
          | some pe =>
            match simpleEvents cwd c as rs with
            | some se => some (cwd, se ++ pe)
            | none => none
          | none => none
      | _, _, _, _ => none
  | .neg inner => evalShCwd env cwd inner
  -- A `cd` in a subshell ends with the subshell.
  | .subshell inner => (evalShCwd env cwd inner).map fun r => (cwd, r.2)
  | .pipe l r | .seq l r | .and l r | .or l r =>
    match evalShCwd env cwd l with
    | none => none
    | some (c1, t1) =>
      match evalShCwd env c1 r with
      | none => none
      | some (c2, t2) => some (c2, joinTraces t1 t2)
  | .forIn v items body =>
    let rec go (is : List Word) (cur : NormPath) (acc : List OsEvent) :
        Option (NormPath × List OsEvent) :=
      match is with
      | [] => some (cur, acc)
      | w :: ws =>
        match evalWord env w with
        | none => none
        | some val =>
          match evalShCwd ((v, val) :: env.filter (fun kv => kv.1 != v)) cur body with
          | some (c', t) => go ws c' (acc ++ t)
          | none => none
    go items cwd []
  | .ifElse c t e =>
    -- The condition runs first: its effects and directory change apply to
    -- both branches. Its events are part of the trace, so a condition that
    -- reads or writes cannot hide behind the branches.
    match evalShCwd env cwd c with
    | none => none
    | some (cc, tc) =>
      match evalShCwd env cc t, evalShCwd env cc e with
      | some (ct, tt), some (ce, te) =>
        if ct == ce then some (ct, tc ++ tt ++ te) else none
      | _, _ => none

/-- May this program change the directory of the commands after it? A command
name that is not literal may be `cd`. -/
def usesCd : ShAst → Bool
  | .opaque _ => false
  | .simple cmd _ _ _ _ => match cmd with
    | .lit c => c == "cd"
    | _ => true
  | .neg inner => usesCd inner
  | .subshell _ => false
  | .pipe l r | .seq l r | .and l r | .or l r => usesCd l || usesCd r
  | .forIn _ _ body => usesCd body
  | .ifElse c t e => usesCd c || usesCd t || usesCd e

/-- Is the working directory of every command known? A failed `cd` leaves the
directory unchanged, so only commands joined by `&&` may follow one. Pipeline
stages run in subshells, where `cd` does not affect the next command, so it is
refused there. So are `cd -`, options, which select `$OLDPWD` or `$HOME`, and
assignments, which may set `CDPATH`. An inherited `CDPATH` is assumed unset. -/
def cdOk : ShAst → Bool
  | .opaque _ => true
  | .simple cmd args _ envs _ => match cmd with
    | .lit c => c != "cd" || (envs.isEmpty && args.all fun a => match a with
      | .lit d => !d.startsWith "-"
      | _ => false)
    | _ => true
  -- `! cd d && c` runs `c` only when `cd` fails, so in the old directory.
  | .neg inner => !usesCd inner
  | .subshell inner => cdOk inner
  | .and l r => cdOk l && cdOk r
  | .seq l r => !usesCd l && cdOk r
  | .pipe l r | .or l r => !usesCd l && !usesCd r
  | .forIn _ _ body => !usesCd body
  | .ifElse c t e => !usesCd c && !usesCd t && !usesCd e

/-- Concrete word evaluation over a string environment, resolving redirects.
A program whose working directory is not known has no evaluation. -/
def evalSh (env : List (String × String)) (cwd : NormPath) (ast : ShAst) :
    Option (List OsEvent) :=
  if cdOk ast then (evalShCwd env cwd ast).map (fun p => p.2) else none

theorem evalSh_of_cdOk {env : List (String × String)} {cwd : NormPath} {ast : ShAst}
    (h : cdOk ast = true) : evalSh env cwd ast = (evalShCwd env cwd ast).map (·.2) := by
  simp [evalSh, h]

theorem evalSh_cd_refused {env : List (String × String)} {cwd : NormPath} {ast : ShAst}
    (h : cdOk ast = false) : evalSh env cwd ast = none := by
  simp [evalSh, h]

-- `cd` accepts one nonempty directory and threads it into the next
-- command; extra arguments, no argument and an empty directory are
-- refused, matching the frontend's single-literal-argument check.
theorem evalShCwd_cd (cwd : NormPath) (d : String) (hd : d ≠ "") :
    evalShCwd [] cwd (.simple (.lit "cd") [.lit d] [] [] none)
      = some (joinPath cwd d, []) := by
  unfold evalShCwd
  simp [evalWord, hd]

theorem evalShCwd_cd_no_arg (cwd : NormPath) :
    evalShCwd [] cwd (.simple (.lit "cd") [] [] [] none) = none := by
  unfold evalShCwd
  simp [evalWord]

theorem evalShCwd_cd_empty (cwd : NormPath) :
    evalShCwd [] cwd (.simple (.lit "cd") [.lit ""] [] [] none) = none := by
  unfold evalShCwd
  simp [evalWord]

theorem evalShCwd_cd_two_args (cwd : NormPath) (a b : String) :
    evalShCwd [] cwd (.simple (.lit "cd") [.lit a, .lit b] [] [] none) = none := by
  unfold evalShCwd
  simp [evalWord]

-- A single redirection evaluates to either `none` or a one-element list,
-- so the accepting `cd` arm (`[d], []`) is never reached.
theorem mapM_single_redir (env : List (String × String)) (r : Redir) :
    ([r].mapM (fun (r : Redir) => match evalWord env r.target with
      | some t => some (r.kind, t) | none => none))
      = none ∨ ∃ t, ([r].mapM (fun (r : Redir) => match evalWord env r.target with
      | some t => some (r.kind, t) | none => none)) = some [(r.kind, t)] := by
  cases h : evalWord env r.target with
  | none => left; simp [h]
  | some t => right; exact ⟨t, by simp [h]⟩

theorem evalShCwd_cd_redirected (cwd : NormPath) (d : String) (r : Redir) :
    evalShCwd [] cwd (.simple (.lit "cd") [.lit d] [r] [] none) = none := by
  unfold evalShCwd
  simp only [evalWord, List.mapM_cons, List.mapM_nil]
  cases h : evalWord [] r.target with
  | none => simp
  | some t => simp

private def cd (d : String) : ShAst := .simple (.lit "cd") [.lit d] [] [] none
private def catData : ShAst := .simple (.lit "cat") [.lit "data"] [] [] none

#guard [cd "sub", .and (cd "sub") catData, .and (.and (cd "a") (cd "..")) catData,
    .seq catData (.and (cd "sub") catData), .or catData catData, .pipe catData catData,
    .seq (.subshell (.and (cd "sub") catData)) catData].all cdOk
-- The directory of a subshell ends with it, and its own `cd` rules still hold.
#guard reprStr (evalSh [] ["w"] (.and (.subshell (cd "sub")) catData)) == reprStr (evalSh [] ["w"] catData)
#guard reprStr (evalSh [] ["w"] (.subshell (.and (cd "sub") catData))) == reprStr (evalSh [] ["w", "sub"] catData)
#guard !cdOk (.subshell (.seq (cd "sub") catData))
-- A failed `cd`, a pipeline, another branch, `cd -`, `cd -P`, `CDPATH=/ cd sub`
-- and a command name that may be `cd`.
-- Repeated `-e` scripts: the checker validates every script and reads every
-- file operand, so a multi-`-e` call yields the same events as one script.
theorem cmdEvents_sed_multi_e :
    cmdEvents ["w"] "sed" ["-n", "-e", "1,2p", "-e", "4p", "data"] =
      some [OsEvent.read (joinPath ["w"] "data")] := by
  simp [cmdEvents, cmdEventsList, sedFiles, sedEFiles, sedScriptsOf, sedScripts,
    toolOptionsOk, sedScriptOk, sedAddress,
    optionsOk, cmdSpecOk, valueOk]

theorem cmdEvents_sed_multi_e_subst :
    cmdEvents ["w"] "sed" ["-e", "s/a/b/", "-e", "s/c/d/", "data"] =
      some [OsEvent.read (joinPath ["w"] "data")] := by
  simp [cmdEvents, cmdEventsList, sedFiles, sedEFiles, sedScriptsOf, sedScripts,
    toolOptionsOk, sedScriptOk, sedAddress, sedSegment,
    optionsOk, cmdSpecOk, valueOk]

theorem cmdEvents_sed_multi_e_bad_script :
    cmdEvents ["w"] "sed" ["-n", "-e", "1,2p", "-e", "2p;6p", "data"] = none := by
  simp [cmdEvents, toolOptionsOk, sedScriptsOf, sedScripts, sedScriptOk,
    sedAddress, sedSegment, optionsOk, clusterOk]

-- Awk `-F` separators and `$NF` prints: the separator is consumed, so
-- the program is never read as a file operand, and every file operand
-- after the program is read.
theorem cmdEvents_awk_sep_attached :
    cmdEvents ["w"] "awk" ["-F,", "NR>1 {n+=$2} END {print n}", "out/functions.csv"] =
      some [OsEvent.read (joinPath ["w"] "out/functions.csv")] := by
  have hlen : "-F,".length = 3 := rfl
  simp [cmdEvents, cmdEventsList, awkFiles, awkOptionsOk, awkBodyOk, awkSepOk,
    cmdSpecOk, toolOptionsOk, hlen]

theorem cmdEvents_awk_sep_separate :
    cmdEvents ["w"] "awk" ["-F", ".", "{print $NF}", "data"] =
      some [OsEvent.read (joinPath ["w"] "data")] := by
  simp [cmdEvents, cmdEventsList, awkFiles, awkOptionsOk, awkBodyOk, awkSepOk,
    cmdSpecOk, toolOptionsOk]

theorem cmdEvents_awk_last_field :
    cmdEvents ["w"] "awk" ["{print $NF}", "data"] =
      some [OsEvent.read (joinPath ["w"] "data")] := by
  simp [cmdEvents, cmdEventsList, awkFiles, awkOptionsOk, awkBodyOk, awkSepOk,
    cmdSpecOk, toolOptionsOk]

theorem cmdEvents_awk_bad_separator :
    cmdEvents ["w"] "awk" ["-F,,", "{print $1}", "data"] = none := by
  simp [cmdEvents, cmdEventsList, awkFiles, awkOptionsOk, awkBodyOk, awkSepOk,
    cmdSpecOk, toolOptionsOk]

-- `tee` writes each file operand (appending under `-a`), and `touch`
-- writes each named file; unmodelled options fail closed.
theorem cmdEvents_tee_writes_operands :
    cmdEvents ["w"] "tee" ["-a", "out/log", "out/extra"] =
      some [.write (joinPath ["w"] "out/log"), .write (joinPath ["w"] "out/extra")] := by
  have h1 : optionsOk "a" "" "" true ["-a", "out/log", "out/extra"] = true := by
    simp [optionsOk]
  have h2 : filesOf ["-a", "out/log", "out/extra"] = ["out/log", "out/extra"] := by
    simp [filesOf]
  have h3 : operandsSkipping [] ["-a", "out/log", "out/extra"] = ["out/log", "out/extra"] := by
    simp only [operandsSkipping]
    decide +kernel
  simp [cmdEvents, cmdEventsList, toolOptionsOk, cmdSpecOk, h1, h2, h3]

theorem cmdEvents_tee_bad_option :
    cmdEvents ["w"] "tee" ["-x", "out/log"] = none := by
  simp [cmdEvents, toolOptionsOk, optionsOk]

theorem cmdEvents_tee_no_operand :
    cmdEvents ["w"] "tee" ["-a"] = none := by
  simp [cmdEvents, toolOptionsOk, optionsOk, filesOf]

theorem cmdEvents_touch_writes_operands :
    cmdEvents ["w"] "touch" ["-c", "out/log", "data"] =
      some [.write (joinPath ["w"] "out/log"), .write (joinPath ["w"] "data")] := by
  have h1 : optionsOk "acfhLmn" "" "" false ["-c", "out/log", "data"] = true := by
    simp [optionsOk]
  have h2 : filesOf ["-c", "out/log", "data"] = ["out/log", "data"] := by
    simp [filesOf]
  have h3 : operandsSkipping ["-d", "-t"] ["-c", "out/log", "data"] = ["out/log", "data"] := by
    simp only [operandsSkipping]
    decide +kernel
  simp [cmdEvents, cmdEventsList, toolOptionsOk, cmdSpecOk, h1, h2, h3]

theorem cmdEvents_touch_reference :
    cmdEvents ["w"] "touch" ["-r", "ref", "out/log"] = none := by
  simp [cmdEvents, toolOptionsOk, optionsOk]

theorem cmdEvents_touch_value_option :
    cmdEvents ["w"] "touch" ["-t", "202701010101", "data"] = none := by
  simp [cmdEvents, toolOptionsOk, optionsOk]

-- `find` boolean structure: `!`, `-a`/`-o`, groups and `-print0` name
-- no path, so the events stay the reads of the roots and `-newer`
-- files only. A second root, a dangling operator or a root-less
-- expression fails closed.
theorem cmdEvents_find_or :
    cmdEvents ["w"] "find" [".", "-type", "f", "-o", "-type", "l", "-print"] =
      some [OsEvent.read (joinPath ["w"] ".")] := by
  have h : cmdEvents ["w"] "find" [".", "-type", "f", "-o", "-type", "l", "-print"] =
      some (cmdEventsList ["w"] "find" [".", "-type", "f", "-o", "-type", "l", "-print"]) := by
    simp [cmdEvents, toolOptionsOk, findActionOk, findExpr, findExprArgs, findExprBody,
      findPred, findGroup, findGroupSplit, findGroupBodyOk, findRoots, cmdSpecOk, findValueFlags]
  rw [h]
  simp [cmdEventsList, findRoots, findNewerFiles, findValueFlags]

theorem cmdEvents_find_group_and :
    cmdEvents ["w"] "find" [".", "(", "-type", "f", "-o", "-type", "l", ")", "-a",
      "-name", "*.log", "-print"] =
      some [OsEvent.read (joinPath ["w"] ".")] := by
  have hok : toolOptionsOk "find" [".", "(", "-type", "f", "-o", "-type", "l", ")", "-a",
      "-name", "*.log", "-print"] = true := by
    simp [toolOptionsOk, findActionOk, findExpr, findExprArgs, findExprBody,
      findPred, findGroup, findGroupSplit, findGroupBodyOk, findRoots, findValueFlags]
  rw [cmdEvents]
  simp only [hok, cmdSpecOk, ↓reduceIte, Bool.true_and, Bool.and_true]
  simp [cmdEventsList, findRoots, findNewerFiles, findValueFlags]

theorem cmdEvents_find_negated_empty :
    cmdEvents ["w"] "find" [".", "!", "-empty", "-print"] =
      some [OsEvent.read (joinPath ["w"] ".")] := by
  have hok : toolOptionsOk "find" [".", "!", "-empty", "-print"] = true := by
    simp [toolOptionsOk, findActionOk, findExpr, findExprArgs, findExprBody,
      findPred, findGroup, findGroupSplit, findGroupBodyOk, findRoots, findValueFlags]
  rw [cmdEvents]
  simp only [hok, cmdSpecOk, ↓reduceIte, Bool.true_and, Bool.and_true]
  simp [cmdEventsList, findRoots, findNewerFiles, findValueFlags]

theorem cmdEvents_find_two_roots :
    cmdEvents ["w"] "find" ["src", "data", "-type", "f"] =
      some [OsEvent.read (joinPath ["w"] "src"), OsEvent.read (joinPath ["w"] "data")] := by
  have h : cmdEvents ["w"] "find" ["src", "data", "-type", "f"] =
      some (cmdEventsList ["w"] "find" ["src", "data", "-type", "f"]) := by
    simp [cmdEvents, toolOptionsOk, findActionOk, findExpr, findExprArgs, findExprBody,
      findPred, findGroup, findGroupSplit, findGroupBodyOk, findRoots, cmdSpecOk, findValueFlags]
  rw [h]
  simp [cmdEventsList, findRoots, findNewerFiles, findValueFlags]

theorem cmdEvents_find_dangling_operator :
    cmdEvents ["w"] "find" [".", "-type", "f", "-a"] = none := by
  have h : toolOptionsOk "find" [".", "-type", "f", "-a"] = false := by
    simp [toolOptionsOk, findActionOk, findExpr, findExprArgs, findExprBody,
      findPred, findGroup, findGroupSplit, findGroupBodyOk, findRoots, findValueFlags]
  simp [cmdEvents, h]

theorem cmdEvents_find_unbalanced_group :
    cmdEvents ["w"] "find" [".", "(", "-type", "f"] = none := by
  have h : findExpr [".", "(", "-type", "f"] = false := by
    simp [findExpr, findExprArgs, findExprBody, findPred, findGroup, findGroupSplit,
      findGroupBodyOk, findValueFlags]
  simp [cmdEvents, toolOptionsOk, h]

theorem cmdEvents_find_no_root :
    cmdEvents ["w"] "find" ["!", "-name", "x", "-print"] = none := by
  have h : toolOptionsOk "find" ["!", "-name", "x", "-print"] = false := by
    simp [toolOptionsOk, findActionOk, findExpr, findExprArgs, findExprBody,
      findPred, findGroup, findGroupSplit, findGroupBodyOk, findRoots, findValueFlags]
  simp [cmdEvents, h]

theorem cmdEvents_awk_option_after_program :
    cmdEvents ["w"] "awk" ["{print $1}", "-F,", "data"] = none := by
  simp [cmdEvents, awkOptionsOk, awkBodyOk, toolOptionsOk]

theorem cmdEvents_sed_multi_e_option_after_file :
    cmdEvents ["w"] "sed" ["-n", "-e", "1,2p", "data", "-e", "y/a/b/"] = none := by
  simp [cmdEvents, toolOptionsOk, sedScriptsOf, sedScripts, sedScriptOk,
    sedAddress, sedSegment, optionsOk, clusterOk]

#guard [.seq (cd "sub") catData, .seq (.and (cd "sub") (cd "..")) catData, .or (cd "sub") catData,
    .and (.or catData (cd "sub")) catData, .pipe (cd "sub") catData, .pipe catData (cd "sub"),
    .ifElse (cd "sub") catData catData, .ifElse catData (cd "sub") catData,
    .forIn "d" [.lit "a"] (cd "sub"), .and (cd "-") catData, .and (cd "-P") catData,
    .and (.simple (.lit "cd") [.var "d"] [] [] none) catData,
    .simple (.lit "cd") [.lit "sub"] [] [("CDPATH", .lit "/")] none,
    .seq (.simple (.var "c") [.lit "sub"] [] [] none) catData].all (!cdOk ·)

end Verish.Sh
