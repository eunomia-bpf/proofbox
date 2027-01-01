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
  let rec go : List String → List String
    | [] => []
    | a :: rest =>
      if valFlags.contains a then
        match rest with | [] => [] | _ :: t => go t
      else if a.startsWith "-" then go rest
      else a :: go rest
  go args

/-- `head`/`tail` operands: skip `-n`/`-c` values. -/
def headTailFiles (args : List String) : List String :=
  operandsSkipping ["-n", "-c"] args

/-- `grep`/`rg` file operands.  With `-e`/`-f` every non-flag is a file;
without them the first non-flag is the pattern. -/
def grepFiles (args : List String) : List String :=
  let rest := operandsSkipping ["-e", "-f", "-m", "-A", "-B", "-C"] args
  if args.contains "-e" || args.contains "-f" then rest else rest.drop 1

/-- Output file of `sort -o FILE` (if present). -/
def sortOut (args : List String) : Option String :=
  let rec go : List String → Option String
    | [] => none
    | a :: rest =>
      if a == "-o" then
        match rest with | [] => none | v :: _ => if v.startsWith "-" then none else some v
      else go rest
  go args

/-- Sed file operands.  With `-e`/`-f` every remaining operand is a file;
otherwise the first non-flag is the script. -/
def sedFiles (args : List String) : List String :=
  let rec go : List String → List String
    | [] => []
    | a :: rest =>
      if a == "-e" || a == "-f" then
        match rest with | [] => [] | _ :: t => go t
      else if a.startsWith "-" then go rest
      else rest.drop 1
  let rest := operandsSkipping ["-e", "-f"] args
  if args.contains "-e" || args.contains "-f" then
    (let rec skip (l : List String) : List String :=
      match l with
      | [] => []
      | a :: r =>
        if a == "-e" || a == "-f" then
          match r with | [] => [] | _ :: t => skip t
        else if a.startsWith "-" then skip r
        else a :: skip r
    skip args)
  else rest.drop 1

/-- Awk file operands (after program). -/
def awkFiles (args : List String) : List String :=
  (args.drop 1).filter (fun a => !a.startsWith "-")

/-- Host of an http(s) URL. -/
def hostOf (u : String) : String :=
  (u.splitOn "://").drop 1 |>.headD u |>.splitOn "/" |>.headD u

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
  | "grep" | "rg" =>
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
    let roots := operandsSkipping ["-name", "-iname", "-type", "-maxdepth", "-mindepth",
      "-path", "-ipath", "-newer", "-size", "-mtime", "-atime", "-ctime", "-perm",
      "-user", "-group", "-links"] args
    roots.map (fun r => .read (joinPath cwd r)) ++
      (if args.contains "-delete" then roots.map (fun r => .delete (joinPath cwd r)) else [])
  | "cp" | "mv" =>
    match files with
    | s :: d :: _ => [.read (joinPath cwd s), .write (joinPath cwd d),
                      .flow (joinPath cwd s) (joinPath cwd d)]
    | _ => []
  | "rm" => files.map (fun a => .delete (joinPath cwd a))
  | "mkdir" => files.map (fun a => .write (joinPath cwd a))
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
  | "diff" | "cmp" =>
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
  | "sha256sum" | "md5sum" | "sha1sum" =>
    let fs := args.filter (fun a => !a.startsWith "-")
    fs.map (fun a => .read (joinPath cwd a))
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

/-- `find` predicates whose next argument is a value, not a predicate.  The
value is consumed so a pattern such as `-name -exec` is not read as an
action. -/
def findValueFlags : List String :=
  ["-name", "-iname", "-path", "-ipath", "-regex", "-iregex", "-type",
   "-maxdepth", "-mindepth", "-size", "-mtime", "-atime", "-ctime",
   "-newer", "-perm", "-user", "-group", "-uid", "-gid", "-links"]

/-- `find` actions the specification does not describe: commands run per
matched path (`-exec`, `-execdir`, `-ok`, `-okdir`) and actions writing a
named file (`-fprintf`, `-fls`, `-fprint0`).  These are refused; the
predicates the model does describe (`-print`, `-ls`, `-prune`, `-delete`)
stay.  A missing value for a predicate is refused too. -/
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
def sedScripts (args : List String) : List String :=
  let rec values : List String → List String
    | "-e" :: script :: rest => script :: values rest
    | _ :: rest => values rest
    | [] => []
  if args.contains "-e" then values args else (args.filter (!·.startsWith "-")).take 1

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
  | "rg" => !(grepFiles args).isEmpty && optionsOk "cFilnosvwx" "eABCm" "ABCm" false args
  | "find" => findActionOk args
  | "sed" => optionsOk "n" "e" "" true args && !(sedScripts args).isEmpty &&
      (sedScripts args).all sedScriptOk
  | "curl" => fetchOptionsOk args
  | "wget" => false
  | _ => true

/-- Does `cmd args` have an audited specification?  Unknown commands and
unsupported `python3` argument shapes are rejected (fail-closed). -/
def cmdSpecOk (cmd : String) (args : List String) : Bool :=
  match cmd with
  | "echo" | "printf" | "true" | "false" | "pwd" | "cat" | "wc" | "cut" | "sort"
  | "uniq" | "head" | "tail" | "grep" | "rg" | "tr" | "ls" | "sed" | "awk" | "find"
  | "cp" | "mv" | "rm" | "mkdir" | "git" | "curl" | "wget" | "diff" | "cmp" | "comm"
  | "du" | "sha256sum" | "md5sum" | "sha1sum" | "c_filter" => true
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

/-- Directory prefixes of glob arguments.  Each placeholder stands for
every file the expansion may name, so the read is charged to the whole
directory subtree rather than to one file. -/
def globReads (cwd : NormPath) (args : List String) : List OsEvent :=
  args.filterMap (fun a => match globPrefix a with
    | none => none
    | some p => some (OsEvent.read (joinPath cwd (globPlaceholder p))))

/-- Only these read-only operand commands take glob file arguments.
Everything else (`python3`, `sed`, `find`, `git`, writers) never
widens, whatever its argument strings contain. -/
def globCommand (cmd : String) : Bool :=
  cmd == "cat" || cmd == "wc" || cmd == "grep" || cmd == "rg" ||
    cmd == "head" || cmd == "tail" || cmd == "cut" || cmd == "sort" ||
    cmd == "uniq" || cmd == "ls" || cmd == "echo" || cmd == "printf" ||
    cmd == "true" || cmd == "false" || cmd == "pwd" || cmd == "jq" ||
    cmd == "comm" || cmd == "du" || cmd == "diff" || cmd == "cmp" ||
    cmd == "sha256sum" || cmd == "md5sum" || cmd == "sha1sum"

/-- Widen a read-only command's events with the directory reads its
glob arguments may name.  The extra reads feed the same flow
derivation as ordinary reads, so a secret directory reached through
a glob is refused by a policy that denies secret output. -/
def globExpand (cwd : NormPath) (cmd : String) (args : List String)
    (cevs : List OsEvent) : List OsEvent :=
  if globCommand cmd then
    let reads := globReads cwd args
    let readPaths := reads.filterMap fun ev => match ev with
      | .read p => some p
      | _ => none
    let outTargets := cevs.filterMap fun ev => match ev with
      | .write p => some p
      | _ => none
    reads ++ readPaths.flatMap fun src => outTargets.map fun dst => OsEvent.flow src dst
  else []

/-- A literal argument with no magic character has no glob prefix. -/
theorem findIdx?_eq_none_of_all_false {α : Type} (p : α → Bool) (l : List α)
    (h : ∀ c ∈ l, p c = false) : l.findIdx? p = none := by
  induction l with
  | nil => rfl
  | cons c cs ih =>
    rw [List.findIdx?_cons]
    have hc : p c = false := h c List.mem_cons_self
    rw [ite_eq_right (by simp [hc])]
    rw [ih (fun d hd => h d (List.mem_cons_of_mem _ hd))]
    rfl

theorem globPrefix_eq_none_of_no_magic {s : String}
    (h : ∀ c ∈ s.toList, c ≠ '*' ∧ c ≠ '?' ∧ c ≠ '[') :
    globPrefix s = none := by
  unfold globPrefix globFixed
  have hnone : s.toList.findIdx? (fun c => c == '*' || c == '?' || c == '[') = none :=
    findIdx?_eq_none_of_all_false _ _ (fun c hc => by
      have hcc := h c hc
      simp [hcc.1, hcc.2.1, hcc.2.2])
  simp [hnone]

/-- No glob argument means no widening, whatever the command events. -/
theorem globExpand_nil_of_no_glob {cwd : NormPath} {cmd : String} {args : List String}
    (h : ∀ a ∈ args, globPrefix a = none) (cevs : List OsEvent) :
    globExpand cwd cmd args cevs = [] := by
  by_cases hg : globCommand cmd = true
  · have hreads : globReads cwd args = [] := by
      simp only [globReads]
      rw [List.filterMap_eq_nil_iff]
      intro a ha
      simp [h a ha]
    simp [globExpand, hg, hreads]
  · simp [globExpand, hg]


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
    some (base ++ flows ++ globExpand cwd cmd args base)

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
the right, and a loop threads each iteration's cwd. -/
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
          match as with
          | [d] =>
            if d.isEmpty then none
            else some (joinPath cwd d, [])
          | _ => none
        else
          match embeddedEvents cwd (.simple cmd args redirs envs emb) rs with
          | some pe =>
            match simpleEvents cwd c as rs with
            | some se => some (cwd, se ++ pe)
            | none => none
          | none => none
      | _, _, _, _ => none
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

/-- Concrete word evaluation over a string environment, resolving redirects. -/
def evalSh (env : List (String × String)) (cwd : NormPath) (ast : ShAst) :
    Option (List OsEvent) :=
  (evalShCwd env cwd ast).map (fun p => p.2)

end Verish.Sh
