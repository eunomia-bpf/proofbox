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

/-- Sed operands after option script flags. -/
def sedFiles (args : List String) : List String :=
  (args.dropWhile (fun a => a == "-n" || a == "-e")).drop 1

/-- Awk file operands (after program). -/
def awkFiles (args : List String) : List String :=
  (args.drop 1).filter (fun a => !a.startsWith "-")

/-- Non-flag operands, skipping the argument of flags that take a separate
value (e.g. `sort -k 2 FILE`, `cut -d ":" -f 1 FILE`). -/
def valueFlagFiles (valFlags : List String) (args : List String) : List String :=
  let rec go : List String → List String
    | [] => []
    | a :: rest =>
      if valFlags.contains a then
        match rest with | [] => [] | _ :: t => go t
      else if a.startsWith "-" then go rest
      else a :: go rest
  go args

/-- Output file of `sort -o FILE` (if present). -/
def sortOut (args : List String) : Option String :=
  let rec go : List String → Option String
    | [] => none
    | a :: rest =>
      if a == "-o" then
        match rest with | [] => none | v :: _ => if v.startsWith "-" then none else some v
      else go rest
  go args

/-- Host of an http(s) URL. -/
def hostOf (u : String) : String :=
  (u.splitOn "://").drop 1 |>.headD u |>.splitOn "/" |>.headD u

/-- Concrete command event list given evaluated strings. -/
def cmdEvents (cwd : NormPath) (cmd : String) (args : List String) : List OsEvent :=
  let files := filesOf args
  match cmd with
  | "cat" | "head" | "tail" | "wc" =>
    files.map (fun a => .read (joinPath cwd a))
  | "cut" =>
    (valueFlagFiles ["-d", "-b", "-c", "-f", "--output-delimiter"] args).map
      (fun a => .read (joinPath cwd a))
  | "sort" =>
    let ins := valueFlagFiles ["-k", "-t", "-o", "-S", "-T", "--key", "--field-separator"] args
    ins.map (fun a => .read (joinPath cwd a)) ++
      (match sortOut args with
       | some o =>
         [.write (joinPath cwd o)] ++ ins.map (fun a => .flow (joinPath cwd a) (joinPath cwd o))
       | none => [])
  | "uniq" =>
    (valueFlagFiles ["-f", "-s", "-w"] args).map (fun a => .read (joinPath cwd a))
  | "grep" | "rg" =>
    (files.drop 1).map (fun a => .read (joinPath cwd a))
  | "sed" =>
    let hasI := args.contains "-i"
    let rest := sedFiles args
    rest.map (fun a => .read (joinPath cwd a)) ++
      (if hasI then rest.map (fun a => .write (joinPath cwd a)) else [])
  | "awk" =>
    (awkFiles args).map (fun a => .read (joinPath cwd a))
  | "find" =>
    match files with
    | d :: _ => [.read (joinPath cwd d)] ++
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

/-- Run embedded Python attached to a simple command, if present. -/
def embeddedEvents (cwd : NormPath) (ast : ShAst) : Option (List OsEvent) :=
  match ast with
  | .simple _ _ _ _ (some py) => Verish.Py.runPy cwd py
  | _ => some []
end Verish.Sh

namespace Verish.Sh

/-- Concrete word evaluation over a string environment, resolving redirects. -/
def evalSh (env : List (String × String)) (cwd : NormPath) :
    ShAst → Option (List OsEvent)
  | .opaque _ => none
  | .simple cmd args redirs envs emb =>
    match evalWord env cmd, args.mapM (evalWord env),
      redirs.mapM (fun r => match evalWord env r.target with
        | some t => some (r.kind, t) | none => none),
      envs.mapM (fun kv => match evalWord env kv.2 with
        | some v => some (kv.1, v) | none => none), emb with
    | some c, some as, some rs, some newEnv, _ =>
      match embeddedEvents cwd (.simple cmd args redirs envs emb) with
      | some pe => some (simpleEvents cwd c as rs ++ pe)
      | none => none
    | _, _, _, _, _ => none
  | .pipe l r | .seq l r | .and l r | .or l r =>
    match evalSh env cwd l, evalSh env cwd r with
    | some t1, some t2 => some (t1 ++ t2)
    | _, _ => none
  | .forIn _ items body =>
    items.mapM (evalWord env) |>.bind fun _ =>
      evalSh env cwd body
  | .ifElse _ t e =>
    match evalSh env cwd t, evalSh env cwd e with
    | some tt, some te => some (tt ++ te)
    | _, _ => none

end Verish.Sh
