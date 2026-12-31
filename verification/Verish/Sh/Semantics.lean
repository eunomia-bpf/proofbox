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

/-- Concrete command event list given evaluated strings. -/
def cmdEvents (cwd : NormPath) (cmd : String) (args : List String) : List OsEvent :=
  let files := filesOf args
  match cmd with
  | "cat" | "wc" =>
    files.map (fun a => .read (joinPath cwd a))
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
    match roots with
    | d :: more =>
      [.read (joinPath cwd d)] ++ (more.map fun m => .read (joinPath cwd m)) ++
        (if args.contains "-delete" then [.delete (joinPath cwd d)] else [])
    | [] => []
  | "cp" | "mv" =>
    match files with
    | s :: d :: _ => [.read (joinPath cwd s), .write (joinPath cwd d),
                      .flow (joinPath cwd s) (joinPath cwd d)]
    | _ => []
  | "rm" => files.map (fun a => .delete (joinPath cwd a))
  | "mkdir" => files.map (fun a => .write (joinPath cwd a))
  | "git" =>
    match args with
    | [] => [.read (cwd ++ [".git"])]
    | "add" :: _ => [.read (cwd ++ [".git"]), .write (cwd ++ [".git"])]
    | "push" :: _ => [.read (cwd ++ [".git"]), .net "git"]
    | _ => [.read (cwd ++ [".git"])]
  | "curl" | "wget" =>
    (args.filter (fun a => a.startsWith "http")).map (fun u => .net (hostOf u))
  | "python3" =>
    match args with
    | "-m" :: "json.tool" :: files => files.map (fun a => .read (joinPath cwd a))
    | _ => []
  | _ => []

/-- stdout pseudo-path for content emitted by a command. -/
def stdoutPath : NormPath := ["__stdout__"]

/-- Events of a simple command including redirects. -/
def simpleEvents (cwd : NormPath) (cmd : String) (args : List String)
    (redirs : List (RedirKind × String)) : List OsEvent :=
  let base :=
    (redirs.flatMap fun r =>
      match r.1 with
      | .inRedir => [.read (joinPath cwd r.2)]
      | .outRedir => [.write (joinPath cwd r.2)]
      | .append => [.write (joinPath cwd r.2)]) ++ cmdEvents cwd cmd args
  let reads := (base.filterMap fun ev => match ev with
    | .read p => some p
    | _ => none)
  let outTargets : List NormPath :=
    match (redirs.filterMap fun r => match r.1 with
      | .outRedir => some (joinPath cwd r.2)
      | .append => some (joinPath cwd r.2)
      | .inRedir => none) with
    | [] => [stdoutPath]
    | ts => ts
  let flows := reads.flatMap fun src => outTargets.map fun dst => OsEvent.flow src dst
  base ++ flows

/-- Retarget embedded-Python stdout flows to the command's output redirections. -/
def retargetFlows (redirs : List (RedirKind × String)) (cwd : NormPath)
    (evs : List OsEvent) : List OsEvent :=
  let outs := redirs.filterMap fun r => match r.1 with
    | .outRedir => some (joinPath cwd r.2)
    | .append => some (joinPath cwd r.2)
    | .inRedir => none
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

/-- Concrete word evaluation over a string environment, resolving redirects. -/
def evalSh (env : List (String × String)) (cwd : NormPath) :
    ShAst → Option (List OsEvent)
  | .opaque _ => none
  | .simple cmd args redirs envs emb =>
    match envs.mapM (fun kv => match evalWord env kv.2 with
      | some v => some (kv.1, v) | none => none) with
    | none => none
    | some newEnv =>
      let env' := newEnv ++ env
      match evalWord env' cmd, args.mapM (evalWord env'),
        redirs.mapM (fun r => match evalWord env' r.target with
          | some t => some (r.kind, t) | none => none), emb with
      | some c, some as, some rs, _ =>
        match embeddedEvents cwd (.simple cmd args redirs envs emb) rs with
        | some pe => some (simpleEvents cwd c as rs ++ pe)
        | none => none
      | _, _, _, _ => none
  | .pipe l r | .seq l r | .and l r | .or l r =>
    match evalSh env cwd l, evalSh env cwd r with
    | some t1, some t2 => some (joinTraces t1 t2)
    | _, _ => none
  | .forIn v items body =>
    let rec go (is : List Word) (acc : List OsEvent) : Option (List OsEvent) :=
      match is with
      | [] => some acc
      | w :: ws =>
        match evalWord env w with
        | none => none
        | some val =>
          match evalSh ((v, val) :: env.filter (fun kv => kv.1 != v)) cwd body with
          | some t => go ws (acc ++ t)
          | none => none
    go items []
  | .ifElse _ t e =>
    match evalSh env cwd t, evalSh env cwd e with
    | some tt, some te => some (tt ++ te)
    | _, _ => none

end Verish.Sh
