import BashLean.Syntax.Properties

/-!
# BashLean syntax projections

Verish's own shell model in `Verish.Sh.Ast` is a checked subset; the
fuller shell syntax, and the proofs that its projections preserve
order and bytes, live in the `bashlean` Lake dependency. This module
re-exports the dependency's structural projections behind Verish names
and transfers its count, append and losslessness theorems, so Verish
statements about pipelines and redirections can cite the shared
formalization instead of restating it. The dependency is built from
its own pinned revision and audited by its own trust-base gate; the
theorems below add no new axioms.
-/
namespace Verish.Sh.BashLean

open BashLean.Syntax

/-- Number of stages of a BashLean pipeline. -/
def pipelineStageCount (p : PipelineF Command) : Nat := p.stages.length

/-- A pipeline with `rest` following commands has one stage more. -/
theorem pipeline_stage_count (ps : List PipelinePrefix) (first : Located Command)
    (rest : List (PipeOp × Located Command)) :
    pipelineStageCount (PipelineF.commands ps first rest) = rest.length + 1 :=
  PipelineF.stage_count ps first rest

/-- Number of pipelines in a BashLean `&&` / `||` chain. -/
def andOrPipelineCount (chain : AndOrF Command) : Nat := chain.pipelines.length

/-- A chain with `rest` following pipelines has one pipeline more. -/
theorem andOr_pipeline_count (chain : AndOrF Command) :
    andOrPipelineCount chain = chain.rest.length + 1 :=
  AndOrF.pipeline_count chain

/-- Redirections of a simple command, in encounter order. -/
def simpleRedirections (parts : List (SimplePartF Command)) :
    List (RedirectionF Command) :=
  redirections parts

/-- Splitting the parts splits the redirection list the same way. -/
theorem simpleRedirections_append (xs ys : List (SimplePartF Command)) :
    simpleRedirections (xs ++ ys) = simpleRedirections xs ++ simpleRedirections ys :=
  redirections_append xs ys

/-- Heredocs of a redirection list, in encounter order. -/
def hereDocsIn (rs : List (RedirectionF Command)) : List (HereDocF Command) :=
  hereDocs rs

/-- Splitting the redirections splits the heredoc list the same way. -/
theorem hereDocsIn_append (xs ys : List (RedirectionF Command)) :
    hereDocsIn (xs ++ ys) = hereDocsIn xs ++ hereDocsIn ys :=
  hereDocs_append xs ys

/-- A successful span read returns exactly the span's length. -/
theorem span_read?_size {s : Span} {src bytes : ByteArray}
    (h : s.read? src = some bytes) : bytes.size = s.length :=
  Span.read?_size h

/-- A successful fragment split reproduces the command nodes and every
input byte of the script. -/
theorem script_fragments_lossless (s : Script) (fs : List (Fragment Command))
    (h : s.fragments? = some fs) :
    fs.filterMap Fragment.node? = s.body.commands ∧ render fs = s.source :=
  Script.fragments_lossless s fs h

#guard pipelineStageCount (PipelineF.prefixOnly ⟨.negate, []⟩) = 0
#guard simpleRedirections ([] : List (SimplePartF Command)) = []
#guard hereDocsIn ([] : List (RedirectionF Command)) = []

end Verish.Sh.BashLean
