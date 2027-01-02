import Lean
import Verish.Core.EffectCore
import Verish.Core.PolicyCheck
import Verish.Core.Compose
import Verish.Sh.Ast
import Verish.Sh.WordDomain
import Verish.Py.Ast
import Verish.Py.Semantics
import Verish.Sh.Semantics
import Verish.Sh.ToolSpec
import Verish.Sh.Analyzer
import Verish.Sh.Pipeline
import Verish.Sh.Compose
import Verish.Sh.EmbeddedRedirect
import Verish.Sh.ToolOptions
import Verish.Sh.IfElse
import Verish.Sh.WhileDo
import Verish.Sh.Select
import Verish.Sh.Neg
import Verish.Sh.RedirectAssign
import Verish.Sh.CompoundRedirect
import Verish.Sh.BashLeanSyntax
import Verish.Sh.BashLeanEnv
import Verish.Py.Analyzer
import Verish.Py.CallPure
import Verish.Py.SourceTests
import Verish.OS.Witness
import Verish.OS.AmbientEnv

/-!
# Verish verified core

Compile-time meta-audit: checks that the core soundness theorems exist and that
every one of them depends only on `{propext, Classical.choice, Quot.sound}`.
-/
namespace Verish

open Lean Meta

/-- Theorems that must be present with only standard axioms. -/
def auditedTheorems : List Name :=
  [ `Verish.checkPolicy_sound
  , `Verish.opaque_rejected
  , `Verish.compose_sound
  , `Verish.Sh.analyzeSh_sound
  , `Verish.Sh.analyzeSh_safe
  , `Verish.Sh.analyzeSh_stuck_rejected
  , `Verish.Sh.analyzeSh_secret_stdout
  , `Verish.Sh.evalShSummary_of_eval
  , `Verish.Sh.crossFlows_mem
  , `Verish.Sh.joinTraces_flow
  , `Verish.Sh.evalSh_pipe
  , `Verish.Sh.analyzeSh_eventMem
  , `Verish.Sh.analyzeSh_pipe_flow
  , `Verish.Sh.pipe_secret_rejected
  , `Verish.Sh.evalSh_seq
  , `Verish.Sh.evalSh_and
  , `Verish.Sh.evalSh_or
  , `Verish.Sh.analyzeSh_seq_flow
  , `Verish.Sh.analyzeSh_and_flow
  , `Verish.Sh.analyzeSh_or_flow
  , `Verish.Sh.evalSh_pipe3
  , `Verish.Sh.analyzeSh_pipe3_flow
  , `Verish.Sh.pipe3_secret_rejected
  , `Verish.Sh.evalSh_simple
  , `Verish.Sh.simpleEvents_write_mem
  , `Verish.Sh.simpleEvents_flow_mem
  , `Verish.Sh.evalSh_simple_write
  , `Verish.Sh.analyzeSh_simple_write
  , `Verish.Sh.analyzeSh_simple_write_rejected
  , `Verish.Sh.retargetFlows_mem
  , `Verish.Sh.evalSh_redirectedPython
  , `Verish.Sh.redirectedPython_summary
  , `Verish.Sh.redirectedPython_rejected
  , `Verish.Sh.redirectedPython_open_rejected
  , `Verish.Sh.cmdEvents_options
  , `Verish.Sh.evalSh_options
  , `Verish.Sh.analyzeSh_options_rejected
  , `Verish.Sh.evalSh_ifElse
  , `Verish.Sh.analyzeSh_ifElse_cond_eventMem
  , `Verish.Sh.analyzeSh_ifElse_then_eventMem
  , `Verish.Sh.analyzeSh_ifElse_else_eventMem
  , `Verish.Sh.ifElse_secret_condition_rejected
  , `Verish.Sh.evalSh_whileDo
  , `Verish.Sh.analyzeSh_whileDo_cond_eventMem
  , `Verish.Sh.analyzeSh_whileDo_body_eventMem
  , `Verish.Sh.whileDo_secret_condition_rejected
  , `Verish.Sh.evalSh_neg
  , `Verish.Sh.analyzeSh_neg_eventMem
  , `Verish.Sh.simpleEvents_errOut
  , `Verish.Sh.simpleEvents_errAppend
  , `Verish.Sh.simpleEvents_errMerge
  , `Verish.Sh.simpleEvents_outRedir_eq_append
  , `Verish.Sh.evalSh_simple_literal
  , `Verish.Sh.evalSh_assignPrefix
  , `Verish.Sh.evalSh_assignPrefix_unbound
  , `Verish.Sh.analyzeSh_pipe3_first_flow
  , `Verish.Sh.analyzeSh_pipe3_second_flow
  , `Verish.Sh.analyzeSh_errOut_write
  , `Verish.Sh.analyzeSh_errOut_flow
  , `Verish.Sh.analyzeSh_errMerge_flow
  , `Verish.Py.analyzePy_sound
  , `Verish.Py.analyzePy_safe
  , `Verish.Py.analyzePy_stuck_rejected
  , `Verish.Py.open_unknown_mode
  , `Verish.Py.analyzePy_unknown_mode_rejected
  , `Verish.Py.analyzePy_secret_flow
  , `Verish.Py.analyzePy_secret_net
  , `Verish.Py.evalPySummary_check
  , `Verish.Py.callPure_argument
  , `Verish.Py.callPure_stdout_trace
  , `Verish.Py.callPure_stdout_summary
  , `Verish.Py.callPure_stdout_rejected
  , `Verish.Py.callPure_open_rejected
  , `Verish.Py.callPure_checked_open_rejected
  , `Verish.Py.Source.analyzeSource_sound
  , `Verish.Py.Source.analyzeSource_rejected
  , `Verish.Py.Source.analyzeSource_safe
  , `Verish.Py.open_undetermined
  , `Verish.Py.analyzePy_undetermined_read_rejected
  , `Verish.Py.runPy_concat_read
  , `Verish.checkPolicy_reads
  , `Verish.checkPolicy_writes
  , `Verish.checkPolicy_deletes
  , `Verish.checkPolicy_net
  , `Verish.checkPolicy_execs
  , `Verish.checkPolicy_secret_flow
  , `Verish.checkPolicy_secret_net
  , `Verish.OS.native_execution_sound
  , `Verish.Sh.evalWord_extends
  , `Verish.Sh.evalShCwd_extends
  , `Verish.OS.checked_shell_sound
  , `Verish.OS.native_py_sound
  , `Verish.OS.capture_captures
  , `Verish.OS.captures_reject_of_ifs
  , `Verish.OS.captures_reject_of_en
  , `Verish.OS.captures_reject_of_libraryPath
  , `Verish.OS.captures_reject_of_output
  , `Verish.OS.captures_reject_of_fsmonitor
  , `Verish.OS.captures_reject_of_pager
  , `Verish.OS.captures_reject_of_diffExternal
  , `Verish.OS.captures_reject_of_attributes
  , `Verish.OS.captures_reject_of_bashFuncs
  , `Verish.OS.captures_reject_of_filters
  , `Verish.OS.preloadEntries_split
  , `Verish.OS.preloadEntries_tab
  , `Verish.OS.colonFields_keep_empty
  , `Verish.OS.dirty_watchlist_ifs
  , `Verish.OS.dirty_watchlist_libraryPath
  , `Verish.OS.precond_hooks
  , `Verish.OS.payloads_nil
  , `Verish.OS.snapshot_sound
  , `Verish.OS.ready_run_sound
  , `Verish.OS.no_hijack
  , `Verish.OS.preload_dirty
  , `Verish.OS.bashEnv_dirty
  , `Verish.OS.pythonPath_dirty
  , `Verish.OS.gitHook_dirty
  , `Verish.OS.echo_clean
  , `Verish.OS.commit_clean
  , `Verish.OS.py_clean
  , `Verish.OS.precond_toctou
  , `Verish.OS.precond_tools
  , `Verish.OS.precond_libraryPath
  , `Verish.OS.precond_bashFuncs
  , `Verish.OS.precond_pth
  , `Verish.OS.precond_pager
  , `Verish.OS.native_secret_stdout
  , `Verish.Py.analyzePy_opaque_rejected
  , `Verish.Sh.cmdSound_traceCovered
  , `Verish.Sh.resolveWord_sound
  , `Verish.Sh.BashLean.pipeline_stage_count
  , `Verish.Sh.BashLean.andOr_pipeline_count
  , `Verish.Sh.BashLean.simpleRedirections_append
  , `Verish.Sh.BashLean.hereDocsIn_append
  , `Verish.Sh.BashLean.span_read?_size
  , `Verish.Sh.BashLean.script_fragments_lossless
  , `Verish.Sh.BashLeanEnv.envLookup_set_same
  , `Verish.Sh.BashLeanEnv.hookDirty_false_paths
  , `Verish.Sh.BashLeanEnv.mem_dirtyVars
  , `Verish.Sh.BashLeanEnv.dirtyVars_nil_iff
  , `Verish.Sh.BashLeanEnv.underRoot_sound
  , `Verish.Sh.BashLeanEnv.pathLookup_of_slash
  , `Verish.Sh.BashLeanEnv.pathLookup_eq_some_iff
  , `Verish.Sh.BashLeanEnv.pathLookup_eq_none_iff
  , `Verish.Sh.BashLeanEnv.executable_of_pathLookup
  , `Verish.Sh.BashLeanEnv.pathDirs_startupSearchEnv
  , `Verish.Sh.BashLeanEnv.snapshot_sound
  , `Verish.Sh.BashLeanEnv.startup_lookup_trusted
  , `Verish.Sh.BashLeanEnv.hookEvents_nil
  , `Verish.Sh.BashLeanEnv.pathEvents_nil
  , `Verish.Sh.BashLeanEnv.evalOS_no_hijack
  , `Verish.Sh.BashLeanEnv.evalWorldOS_no_hijack
  , `Verish.Sh.BashLeanEnv.clean_accepted
  , `Verish.Sh.BashLeanEnv.clean_evalOS
  , `Verish.Sh.BashLeanEnv.ldPreload_rejected
  , `Verish.Sh.BashLeanEnv.ldPreload_hijack
  , `Verish.Sh.BashLeanEnv.bashEnv_rejected
  , `Verish.Sh.BashLeanEnv.bashEnv_hijack
  , `Verish.Sh.BashLeanEnv.prefix_spellings_untrusted
  , `Verish.Sh.BashLeanEnv.trusted_spellings_accepted
  , `Verish.Sh.BashLeanEnv.worldClean_ready
  , `Verish.Sh.BashLeanEnv.worldClean_evalWorldOS
  , `Verish.Sh.BashLeanEnv.worldWritablePath_rejects
  , `Verish.Sh.BashLeanEnv.worldWritablePath_not_ready
  , `Verish.Sh.BashLeanEnv.worldLD_hijack_rejected
  , `Verish.Sh.BashLeanEnv.worldBashEnv_hijack_rejected
  , `Verish.Sh.BashLeanEnv.absent_path_rejected
  , `Verish.Sh.BashLeanEnv.default_path_searches_cwd
  , `Verish.Sh.BashLeanEnv.hookDirty_of_untrusted
  , `Verish.Sh.BashLeanEnv.checkEnvPrecondition_false_of_dirty
  , `Verish.Sh.BashLeanEnv.worldClean_no_hijack
  , `Verish.Sh.BashLeanEnv.worldLD_hook_event ]

#eval show MetaM Unit from do
  let env ← getEnv
  for n in auditedTheorems do
    match env.find? n with
    | none => throwError s!"missing audited theorem: {n}"
    | some _ =>
      let axs ← collectAxioms n
      for a in axs do
        unless a == `propext || a == `Classical.choice || a == `Quot.sound do
          throwError s!"disallowed axiom {a} in {n}"

end Verish
