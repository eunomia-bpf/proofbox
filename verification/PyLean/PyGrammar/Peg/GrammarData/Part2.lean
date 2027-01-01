/-
SPDX-License-Identifier: Apache-2.0
Copyright 2026 David Andrews
From python-formalization (https://github.com/Broyojo/python-formalization), revision
638ff911e00af6fd70c1f431f7b7a0428bac840c.
Excerpts of CPython quoted in comments are Copyright (c) 2001 Python Software Foundation
and remain under the PSF License Version 2.
Modified: split into smaller files; declarations are unchanged.
-/
import PyLean.PyGrammar.Peg.GrammarData.Part1

/-! Rules of `Grammar/python.gram` as data (generated). -/

set_option maxRecDepth 8000

namespace PyLean.PyGrammar.Peg

def r152 : Rule := { name := "lambda_slash_no_default", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 351)), (.call (.tok 17)), (.call (.tok 12))], action := (some (.var 0)), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.rule 351)), (.call (.tok 17)), (.look true (.tok 11))], action := (some (.var 0)), nvars := 2, guardInvalid := false, extra := false }] }

def r153 : Rule := { name := "lambda_slash_with_default", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 349)), (.call (.rule 352)), (.call (.tok 17)), (.call (.tok 12))], action := (some (.call .slash_with_default [(.var 0), (.var 1)])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.rule 349)), (.call (.rule 352)), (.call (.tok 17)), (.look true (.tok 11))], action := (some (.call .slash_with_default [(.var 0), (.var 1)])), nvars := 3, guardInvalid := false, extra := false }] }

def r154 : Rule := { name := "lambda_star_etc", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 230))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.tok 16)), (.call (.rule 156)), (.call (.rule 353)), (.opt (.rule 155))], action := (some (.call .star_etc [(.var 1), (.var 2), (.var 3)])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.tok 16)), (.call (.tok 12)), (.call (.rule 354)), (.opt (.rule 155))], action := (some (.call .star_etc [.null, (.var 2), (.var 3)])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.rule 155))], action := (some (.call .star_etc [.null, .null, (.var 0)])), nvars := 1, guardInvalid := false, extra := false }] }

def r155 : Rule := { name := "lambda_kwds", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 231))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.tok 35)), (.call (.rule 156))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r156 : Rule := { name := "lambda_param_no_default", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 159)), (.call (.tok 12))], action := (some (.var 0)), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.rule 159)), (.look true (.tok 11))], action := (some (.var 0)), nvars := 1, guardInvalid := false, extra := false }] }

def r157 : Rule := { name := "lambda_param_with_default", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 159)), (.call (.rule 53)), (.call (.tok 12))], action := (some (.call .name_default_pair [(.var 0), (.var 1), .null])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.rule 159)), (.call (.rule 53)), (.look true (.tok 11))], action := (some (.call .name_default_pair [(.var 0), (.var 1), .null])), nvars := 2, guardInvalid := false, extra := false }] }

def r158 : Rule := { name := "lambda_param_maybe_default", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 159)), (.opt (.rule 53)), (.call (.tok 12))], action := (some (.call .name_default_pair [(.var 0), (.var 1), .null])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.rule 159)), (.opt (.rule 53)), (.look true (.tok 11))], action := (some (.call .name_default_pair [(.var 0), (.var 1), .null])), nvars := 2, guardInvalid := false, extra := false }] }

def r159 : Rule := { name := "lambda_param", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call .name)], action := (some (.mk .arg_ [(.field (.var 0) "id"), .null, .null, .extra0, .extra1, .extra2, .extra3])), nvars := 1, guardInvalid := false, extra := true }] }

def r160 : Rule := { name := "fstring_middle", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 161))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 60))], action := (some (.call .constant_from_token [(.var 0)])), nvars := 1, guardInvalid := false, extra := false }] }

def r161 : Rule := { name := "fstring_replacement_field", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 25)), (.call (.rule 12)), (.opt (.tok 22)), (.opt (.rule 162)), (.opt (.rule 163)), (.call (.tok 26))], action := (some (.call .formatted_value [(.var 1), (.var 2), (.var 3), (.var 4), (.var 5), .extra0, .extra1, .extra2, .extra3])), nvars := 6, guardInvalid := false, extra := true },
  { items := [(.call (.rule 269))], action := none, nvars := 1, guardInvalid := true, extra := false }] }

def r162 : Rule := { name := "fstring_conversion", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 54)), (.call .name)], action := (some (.call .check_fstring_conversion [(.var 0), (.var 1)])), nvars := 2, guardInvalid := false, extra := false }] }

def r163 : Rule := { name := "fstring_full_format_spec", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 11)), (.call (.rule 355))], action := (some (.call .setup_full_format_spec [(.var 0), (.var 1), .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true }] }

def r164 : Rule := { name := "fstring_format_spec", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 60))], action := (some (.call .decoded_constant_from_token [(.var 0)])), nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 161))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r165 : Rule := { name := "fstring", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 59)), (.call (.rule 356)), (.call (.tok 61))], action := (some (.call .joined_str [(.var 0), (.var 1), (.var 2)])), nvars := 3, guardInvalid := false, extra := false }] }

def r166 : Rule := { name := "tstring_format_spec_replacement_field", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 25)), (.call (.rule 12)), (.opt (.tok 22)), (.opt (.rule 162)), (.opt (.rule 168)), (.call (.tok 26))], action := (some (.call .formatted_value [(.var 1), (.var 2), (.var 3), (.var 4), (.var 5), .extra0, .extra1, .extra2, .extra3])), nvars := 6, guardInvalid := false, extra := true },
  { items := [(.call (.rule 271))], action := none, nvars := 1, guardInvalid := true, extra := false }] }

def r167 : Rule := { name := "tstring_format_spec", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 63))], action := (some (.call .decoded_constant_from_token [(.var 0)])), nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 166))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r168 : Rule := { name := "tstring_full_format_spec", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 11)), (.call (.rule 357))], action := (some (.call .setup_full_format_spec [(.var 0), (.var 1), .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true }] }

def r169 : Rule := { name := "tstring_replacement_field", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 25)), (.call (.rule 12)), (.opt (.tok 22)), (.opt (.rule 162)), (.opt (.rule 168)), (.call (.tok 26))], action := (some (.call .interpolation [(.var 1), (.var 2), (.var 3), (.var 4), (.var 5), .extra0, .extra1, .extra2, .extra3])), nvars := 6, guardInvalid := false, extra := true },
  { items := [(.call (.rule 271))], action := none, nvars := 1, guardInvalid := true, extra := false }] }

def r170 : Rule := { name := "tstring_middle", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 169))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 63))], action := (some (.call .constant_from_token [(.var 0)])), nvars := 1, guardInvalid := false, extra := false }] }

def r171 : Rule := { name := "tstring", kind := .normal, memo := true, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 62)), (.call (.rule 358)), (.call (.tok 64))], action := (some (.checkVersion (.int 14) (.str "t-strings are") (.call .template_str [(.var 0), (.var 1), (.var 2)]))), nvars := 3, guardInvalid := false, extra := false }] }

def r172 : Rule := { name := "string", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call .string)], action := (some (.call .constant_from_string [(.var 0)])), nvars := 1, guardInvalid := false, extra := false }] }

def r173 : Rule := { name := "strings", kind := .normal, memo := true, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 273))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.rule 359))], action := (some (.call .concatenate_strings [(.var 0), .extra0, .extra1, .extra2, .extra3])), nvars := 1, guardInvalid := false, extra := true },
  { items := [(.call (.rule 360))], action := (some (.call .concatenate_tstrings [(.var 0), .extra0, .extra1, .extra2, .extra3])), nvars := 1, guardInvalid := false, extra := true }] }

def r174 : Rule := { name := "list", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 9)), (.opt (.rule 115)), (.call (.tok 10))], action := (some (.mk .List [(.var 1), (.ctor .Load), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true }] }

def r175 : Rule := { name := "tuple", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 7)), (.opt (.rule 361)), (.call (.tok 8))], action := (some (.mk .Tuple [(.var 1), (.ctor .Load), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true }] }

def r176 : Rule := { name := "set", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 25)), (.call (.rule 115)), (.call (.tok 26))], action := (some (.mk .Set [(.var 1), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true }] }

def r177 : Rule := { name := "dict", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 25)), (.opt (.rule 178)), (.call (.tok 26))], action := (some (.mk .Dict [(.check (.call .get_keys [(.var 1)])), (.check (.call .get_values [(.var 1)])), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.tok 25)), (.call (.rule 263)), (.call (.tok 26))], action := none, nvars := 3, guardInvalid := false, extra := false }] }

def r178 : Rule := { name := "double_starred_kvpairs", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 363)), (.opt (.tok 12))], action := (some (.var 0)), nvars := 2, guardInvalid := false, extra := false }] }

def r179 : Rule := { name := "double_starred_kvpair", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 35)), (.call (.rule 135))], action := (some (.call .key_value_pair [.null, (.var 1)])), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.rule 180))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r180 : Rule := { name := "kvpair", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 109)), (.call (.tok 11)), (.call (.rule 109))], action := (some (.call .key_value_pair [(.var 0), (.var 2)])), nvars := 3, guardInvalid := false, extra := false }] }

def r181 : Rule := { name := "for_if_clauses", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 364))], action := (some (.var 0)), nvars := 1, guardInvalid := false, extra := false }] }

def r182 : Rule := { name := "for_if_clause", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 716)), (.call (.tok 712)), (.call (.rule 193)), (.call (.tok 713)), .cut, (.call (.rule 120)), (.call (.rule 365))], action := (some (.checkVersion (.int 6) (.str "Async comprehensions are") (.mk .comprehension_ [(.var 2), (.var 5), (.var 6), (.int 1)]))), nvars := 7, guardInvalid := false, extra := false },
  { items := [(.call (.tok 712)), (.call (.rule 193)), (.call (.tok 713)), .cut, (.call (.rule 120)), (.call (.rule 365))], action := (some (.mk .comprehension_ [(.var 1), (.var 4), (.var 5), (.int 0)])), nvars := 6, guardInvalid := false, extra := false },
  { items := [(.call (.rule 234))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.rule 235))], action := none, nvars := 1, guardInvalid := true, extra := false }] }

def r183 : Rule := { name := "listcomp", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 9)), (.call (.rule 116)), (.call (.rule 181)), (.call (.tok 10))], action := (some (.mk .ListComp [(.var 1), (.var 2), .extra0, .extra1, .extra2, .extra3])), nvars := 4, guardInvalid := false, extra := true },
  { items := [(.call (.rule 222))], action := none, nvars := 1, guardInvalid := true, extra := false }] }

def r184 : Rule := { name := "setcomp", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 25)), (.call (.rule 116)), (.call (.rule 181)), (.call (.tok 26))], action := (some (.mk .SetComp [(.var 1), (.var 2), .extra0, .extra1, .extra2, .extra3])), nvars := 4, guardInvalid := false, extra := true },
  { items := [(.call (.rule 222))], action := none, nvars := 1, guardInvalid := true, extra := false }] }

def r185 : Rule := { name := "genexp", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 7)), (.call (.rule 366)), (.call (.rule 181)), (.call (.tok 8))], action := (some (.mk .GeneratorExp [(.var 1), (.var 2), .extra0, .extra1, .extra2, .extra3])), nvars := 4, guardInvalid := false, extra := true },
  { items := [(.call (.rule 222))], action := none, nvars := 1, guardInvalid := true, extra := false }] }

def r186 : Rule := { name := "dictcomp", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 25)), (.call (.rule 180)), (.call (.rule 181)), (.call (.tok 26))], action := (some (.mk .DictComp [(.attr (.var 1) "key"), (.attr (.var 1) "value"), (.var 2), .extra0, .extra1, .extra2, .extra3])), nvars := 4, guardInvalid := false, extra := true },
  { items := [(.call (.tok 25)), (.call (.tok 35)), (.call (.rule 109)), (.call (.rule 181)), (.call (.tok 26))], action := (some (.mk .DictComp [(.var 2), .null, (.var 3), .extra0, .extra1, .extra2, .extra3])), nvars := 5, guardInvalid := false, extra := true }] }

def r187 : Rule := { name := "arguments", kind := .normal, memo := true, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 188)), (.opt (.tok 12)), (.look true (.tok 8))], action := (some (.var 0)), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.rule 208))], action := none, nvars := 1, guardInvalid := true, extra := false }] }

def r188 : Rule := { name := "args", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 368)), (.opt (.rule 369))], action := (some (.call .collect_call_seqs [(.var 0), (.var 1), .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true },
  { items := [(.call (.rule 189))], action := (some (.mk .Call [(.call .dummy_name []), (.checkNull (.call .seq_extract_starred_exprs [(.var 0)])), (.checkNull (.call .seq_delete_starred_exprs [(.var 0)])), .extra0, .extra1, .extra2, .extra3])), nvars := 1, guardInvalid := false, extra := true }] }

def r189 : Rule := { name := "kwargs", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 371)), (.call (.tok 12)), (.call (.rule 373))], action := (some (.call .join_sequences [(.var 0), (.var 2)])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.rule 371))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 373))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r190 : Rule := { name := "starred_expression", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 266))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.tok 16)), (.call (.rule 109))], action := (some (.mk .Starred [(.var 1), (.ctor .Load), .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true },
  { items := [(.call (.rule 268))], action := none, nvars := 1, guardInvalid := true, extra := false }] }

def r191 : Rule := { name := "kwarg_or_starred", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 209))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call .name), (.call (.tok 22)), (.call (.rule 109))], action := (some (.call .keyword_or_starred [(.check (.mk .keyword_ [(.field (.var 0) "id"), (.var 2), .extra0, .extra1, .extra2, .extra3])), (.int 1)])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.rule 190))], action := (some (.call .keyword_or_starred [(.var 0), (.int 0)])), nvars := 1, guardInvalid := false, extra := false }] }

def r192 : Rule := { name := "kwarg_or_double_starred", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 209))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call .name), (.call (.tok 22)), (.call (.rule 109))], action := (some (.call .keyword_or_starred [(.check (.mk .keyword_ [(.field (.var 0) "id"), (.var 2), .extra0, .extra1, .extra2, .extra3])), (.int 1)])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.tok 35)), (.call (.rule 109))], action := (some (.call .keyword_or_starred [(.check (.mk .keyword_ [.null, (.var 1), .extra0, .extra1, .extra2, .extra3])), (.int 1)])), nvars := 2, guardInvalid := false, extra := true }] }

def r193 : Rule := { name := "star_targets", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 196)), (.look false (.tok 12))], action := (some (.var 0)), nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 196)), (.call (.rule 374)), (.opt (.tok 12))], action := (some (.mk .Tuple [(.check (.call .seq_insert_in_front [(.var 0), (.var 1)])), (.ctor .Store), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true }] }

def r194 : Rule := { name := "star_targets_list_seq", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 376)), (.opt (.tok 12))], action := (some (.var 0)), nvars := 2, guardInvalid := false, extra := false }] }

def r195 : Rule := { name := "star_targets_tuple_seq", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 196)), (.call (.rule 377)), (.opt (.tok 12))], action := (some (.call .seq_insert_in_front [(.var 0), (.var 1)])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.rule 196)), (.call (.tok 12))], action := (some (.call .singleton_seq [(.var 0)])), nvars := 2, guardInvalid := false, extra := false }] }

def r196 : Rule := { name := "star_target", kind := .normal, memo := true, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.tok 16)), (.call (.rule 378))], action := (some (.mk .Starred [(.check (.call .set_expr_context [(.var 1), (.ctor .Store)])), (.ctor .Store), .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true },
  { items := [(.call (.rule 197))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r197 : Rule := { name := "target_with_star_atom", kind := .normal, memo := true, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 201)), (.call (.tok 23)), (.call .name), (.look false (.rule 202))], action := (some (.mk .Attribute [(.var 0), (.field (.var 2) "id"), (.ctor .Store), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.rule 201)), (.call (.tok 9)), (.call (.rule 145)), (.call (.tok 10)), (.look false (.rule 202))], action := (some (.mk .Subscript [(.var 0), (.var 2), (.ctor .Store), .extra0, .extra1, .extra2, .extra3])), nvars := 4, guardInvalid := false, extra := true },
  { items := [(.call (.rule 198))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r198 : Rule := { name := "star_atom", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call .name)], action := (some (.call .set_expr_context [(.var 0), (.ctor .Store)])), nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 7)), (.call (.rule 197)), (.call (.tok 8))], action := (some (.call .set_expr_context [(.var 1), (.ctor .Store)])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.tok 7)), (.opt (.rule 195)), (.call (.tok 8))], action := (some (.mk .Tuple [(.var 1), (.ctor .Store), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.tok 9)), (.opt (.rule 194)), (.call (.tok 10))], action := (some (.mk .List [(.var 1), (.ctor .Store), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true }] }

def r199 : Rule := { name := "single_target", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 200))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call .name)], action := (some (.call .set_expr_context [(.var 0), (.ctor .Store)])), nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 7)), (.call (.rule 199)), (.call (.tok 8))], action := (some (.var 1)), nvars := 3, guardInvalid := false, extra := false }] }

def r200 : Rule := { name := "single_subscript_attribute_target", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 201)), (.call (.tok 23)), (.call .name), (.look false (.rule 202))], action := (some (.mk .Attribute [(.var 0), (.field (.var 2) "id"), (.ctor .Store), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.rule 201)), (.call (.tok 9)), (.call (.rule 145)), (.call (.tok 10)), (.look false (.rule 202))], action := (some (.mk .Subscript [(.var 0), (.var 2), (.ctor .Store), .extra0, .extra1, .extra2, .extra3])), nvars := 4, guardInvalid := false, extra := true }] }

def r201 : Rule := { name := "t_primary", kind := .normal, memo := false, leftRec := true, leader := true, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 201)), (.call (.tok 23)), (.call .name), (.look true (.rule 202))], action := (some (.mk .Attribute [(.var 0), (.field (.var 2) "id"), (.ctor .Load), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.rule 201)), (.call (.tok 9)), (.call (.rule 145)), (.call (.tok 10)), (.look true (.rule 202))], action := (some (.mk .Subscript [(.var 0), (.var 2), (.ctor .Load), .extra0, .extra1, .extra2, .extra3])), nvars := 4, guardInvalid := false, extra := true },
  { items := [(.call (.rule 201)), (.call (.rule 185)), (.look true (.rule 202))], action := (some (.mk .Call [(.var 0), (.check (.call .singleton_seq [(.var 1)])), .null, .extra0, .extra1, .extra2, .extra3])), nvars := 2, guardInvalid := false, extra := true },
  { items := [(.call (.rule 201)), (.call (.tok 7)), (.opt (.rule 187)), (.call (.tok 8)), (.look true (.rule 202))], action := (some (.mk .Call [(.var 0), (.ite (.var 2) (.field (.var 2) "args") .null), (.ite (.var 2) (.field (.var 2) "keywords") .null), .extra0, .extra1, .extra2, .extra3])), nvars := 4, guardInvalid := false, extra := true },
  { items := [(.call (.rule 147)), (.look true (.rule 202))], action := (some (.var 0)), nvars := 1, guardInvalid := false, extra := false }] }

def r202 : Rule := { name := "t_lookahead", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 7))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 9))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 23))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r203 : Rule := { name := "del_targets", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 380)), (.opt (.tok 12))], action := (some (.var 0)), nvars := 2, guardInvalid := false, extra := false }] }

def r204 : Rule := { name := "del_target", kind := .normal, memo := true, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call (.rule 201)), (.call (.tok 23)), (.call .name), (.look false (.rule 202))], action := (some (.mk .Attribute [(.var 0), (.field (.var 2) "id"), (.ctor .Del), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.rule 201)), (.call (.tok 9)), (.call (.rule 145)), (.call (.tok 10)), (.look false (.rule 202))], action := (some (.mk .Subscript [(.var 0), (.var 2), (.ctor .Del), .extra0, .extra1, .extra2, .extra3])), nvars := 4, guardInvalid := false, extra := true },
  { items := [(.call (.rule 205))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r205 : Rule := { name := "del_t_atom", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := false, alts := [
  { items := [(.call .name)], action := (some (.call .set_expr_context [(.var 0), (.ctor .Del)])), nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 7)), (.call (.rule 204)), (.call (.tok 8))], action := (some (.call .set_expr_context [(.var 1), (.ctor .Del)])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.tok 7)), (.opt (.rule 203)), (.call (.tok 8))], action := (some (.mk .Tuple [(.var 1), (.ctor .Del), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true },
  { items := [(.call (.tok 9)), (.opt (.rule 203)), (.call (.tok 10))], action := (some (.mk .List [(.var 1), (.ctor .Del), .extra0, .extra1, .extra2, .extra3])), nvars := 3, guardInvalid := false, extra := true }] }

def r206 : Rule := { name := "type_expressions", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 382)), (.call (.tok 12)), (.call (.tok 16)), (.call (.rule 109)), (.call (.tok 12)), (.call (.tok 35)), (.call (.rule 109))], action := (some (.call .seq_append_to_end [(.check (.call .seq_append_to_end [(.var 0), (.var 3)])), (.var 6)])), nvars := 7, guardInvalid := false, extra := false },
  { items := [(.call (.rule 382)), (.call (.tok 12)), (.call (.tok 16)), (.call (.rule 109))], action := (some (.call .seq_append_to_end [(.var 0), (.var 3)])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.rule 382)), (.call (.tok 12)), (.call (.tok 35)), (.call (.rule 109))], action := (some (.call .seq_append_to_end [(.var 0), (.var 3)])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.tok 16)), (.call (.rule 109)), (.call (.tok 12)), (.call (.tok 35)), (.call (.rule 109))], action := (some (.call .seq_append_to_end [(.check (.call .singleton_seq [(.var 1)])), (.var 4)])), nvars := 5, guardInvalid := false, extra := false },
  { items := [(.call (.tok 16)), (.call (.rule 109))], action := (some (.call .singleton_seq [(.var 1)])), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.tok 35)), (.call (.rule 109))], action := (some (.call .singleton_seq [(.var 1)])), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.rule 382))], action := (some (.var 0)), nvars := 1, guardInvalid := false, extra := false }] }

def r207 : Rule := { name := "func_type_comment", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 4)), (.call (.tok 57)), (.look true (.rule 383))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.rule 232))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.tok 57))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r208 : Rule := { name := "invalid_arguments", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 384)), (.call (.tok 12)), (.call (.rule 386))], action := (some (.call .RAISE_SYNTAX_ERROR_STARTING_FROM [(.var 1), (.str "iterable argument unpacking follows keyword argument unpacking")])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.rule 109)), (.call (.rule 181)), (.call (.tok 12)), (.opt (.rule 387))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 0), (.call .get_last_comprehension_item [(.call .seq_last_item [(.var 1)])]), (.str "Generator expression must be parenthesized")])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call .name), (.call (.tok 22)), (.call (.rule 109)), (.call (.rule 181))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 0), (.var 1), (.str "invalid syntax. Maybe you meant '==' or ':=' instead of '='?")])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.opt (.rule 388)), (.call .name), (.call (.tok 22)), (.look true (.rule 389))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 1), (.var 2), (.str "expected argument value expression")])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.rule 188)), (.call (.rule 181))], action := (some (.call .nonparen_genexp_in_call [(.var 0), (.var 1)])), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.rule 188)), (.call (.tok 12)), (.call (.rule 109)), (.call (.rule 181))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 2), (.call .get_last_comprehension_item [(.call .seq_last_item [(.var 3)])]), (.str "Generator expression must be parenthesized")])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.rule 188)), (.call (.tok 12)), (.call (.rule 188))], action := (some (.call .arguments_parsing_error [(.var 0)])), nvars := 3, guardInvalid := false, extra := false }] }

def r209 : Rule := { name := "invalid_kwarg", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 390)), (.call (.tok 22))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 0), (.var 1), (.str "cannot assign to %s"), (.call .PyBytes_AS_STRING [(.attr (.var 0) "bytes")])])), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call .name), (.call (.tok 22)), (.call (.rule 109)), (.call (.rule 181))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 0), (.var 1), (.str "invalid syntax. Maybe you meant '==' or ':=' instead of '='?")])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.look false (.rule 391)), (.call (.rule 109)), (.call (.tok 22))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 0), (.var 1), (.str "expression cannot contain assignment, perhaps you meant \"==\"?")])), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.tok 35)), (.call (.rule 109)), (.call (.tok 22)), (.call (.rule 109))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 0), (.var 3), (.str "cannot assign to keyword argument unpacking")])), nvars := 4, guardInvalid := false, extra := false }] }

def r210 : Rule := { name := "expression_without_invalid", kind := .normal, memo := false, leftRec := false, leader := false, extra := true, withoutInvalid := true, alts := [
  { items := [(.call (.rule 120)), (.call (.tok 700)), (.call (.rule 120)), (.call (.tok 704)), (.call (.rule 109))], action := (some (.mk .IfExp [(.var 2), (.var 0), (.var 4), .extra0, .extra1, .extra2, .extra3])), nvars := 5, guardInvalid := false, extra := true },
  { items := [(.call (.rule 120))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 149))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r211 : Rule := { name := "invalid_legacy_expression", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call .name), (.look false (.tok 7)), (.call (.rule 112))], action := (some (.ite (.call .check_legacy_stmt [(.var 0)]) (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 0), (.var 1), (.str "Missing parentheses in call to '%U'. Did you mean %U(...)?"), (.field (.var 0) "id"), (.field (.var 0) "id")]) .null)), nvars := 2, guardInvalid := false, extra := false }] }

def r212 : Rule := { name := "invalid_type_param", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 16)), (.call .name), (.call (.tok 11)), (.call (.rule 109))], action := (some (.call .RAISE_SYNTAX_ERROR_STARTING_FROM [(.var 2), (.ite (.eq (.kind (.var 3)) (.ctor .Tuple)) (.str "cannot use constraints with TypeVarTuple") (.str "cannot use bound with TypeVarTuple"))])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.tok 35)), (.call .name), (.call (.tok 11)), (.call (.rule 109))], action := (some (.call .RAISE_SYNTAX_ERROR_STARTING_FROM [(.var 2), (.ite (.eq (.kind (.var 3)) (.ctor .Tuple)) (.str "cannot use constraints with ParamSpec") (.str "cannot use bound with ParamSpec"))])), nvars := 4, guardInvalid := false, extra := false }] }

def r213 : Rule := { name := "invalid_expression", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call .string), (.call (.rule 392)), (.call .string)], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.call .seq_first_item [(.var 1)]), (.call .seq_last_item [(.var 1)]), (.str "invalid syntax. Is this intended to be part of the string?")])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.look false (.rule 393)), (.call (.rule 120)), (.call (.rule 210))], action := (some (.call .raise_error_for_missing_comma [(.var 0), (.var 1)])), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.rule 120)), (.call (.tok 700)), (.call (.rule 120)), (.look false (.rule 394))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 0), (.var 2), (.str "expected 'else' after 'if' expression")])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.rule 120)), (.call (.tok 700)), (.call (.rule 120)), (.call (.tok 704)), (.look false (.rule 109))], action := (some (.call .RAISE_SYNTAX_ERROR_ON_NEXT_TOKEN [(.str "expected expression after 'else', but statement is given")])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.rule 395)), (.call (.tok 700)), (.call (.rule 120)), (.call (.tok 704)), (.call (.rule 9))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 0), (.str "expected expression before 'if', but statement is given")])), nvars := 5, guardInvalid := false, extra := false },
  { items := [(.call (.tok 622)), (.opt (.rule 150)), (.call (.tok 11)), (.look true (.tok 60))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 0), (.var 2), (.str "f-string: lambda expressions are not allowed without parentheses")])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.tok 622)), (.opt (.rule 150)), (.call (.tok 11)), (.look true (.tok 63))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 0), (.var 2), (.str "t-string: lambda expressions are not allowed without parentheses")])), nvars := 3, guardInvalid := false, extra := false }] }

def r214 : Rule := { name := "invalid_if_expression", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 120)), (.call (.tok 700)), (.call (.rule 120)), (.call (.tok 704)), (.call (.tok 16))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 4), (.str "cannot unpack only part of a conditional expression")])), nvars := 5, guardInvalid := false, extra := false },
  { items := [(.call (.rule 120)), (.call (.tok 700)), (.call (.rule 120)), (.call (.tok 704)), (.call (.tok 35))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 4), (.str "cannot use dict unpacking on only part of a conditional expression")])), nvars := 5, guardInvalid := false, extra := false }] }

def r215 : Rule := { name := "invalid_named_expression", kind := .normal, memo := true, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 109)), (.call (.tok 53)), (.call (.rule 109))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 0), (.str "cannot use assignment expressions with %s"), (.call .get_expr_name [(.var 0)])])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call .name), (.call (.tok 22)), (.call (.rule 135)), (.look false (.rule 396))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 0), (.var 2), (.str "invalid syntax. Maybe you meant '==' or ':=' instead of '='?")])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.look false (.rule 397)), (.call (.rule 135)), (.call (.tok 22)), (.call (.rule 135)), (.look false (.rule 396))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 0), (.str "cannot assign to %s here. Maybe you meant '==' instead of '='?"), (.call .get_expr_name [(.var 0)])])), nvars := 3, guardInvalid := false, extra := false }] }

def r216 : Rule := { name := "invalid_assignment", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 217)), (.call (.tok 11)), (.call (.rule 109))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 0), (.str "only single target (not %s) can be annotated"), (.call .get_expr_name [(.var 0)])])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.rule 116)), (.call (.tok 12)), (.call (.rule 398)), (.call (.tok 11)), (.call (.rule 109))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 0), (.str "only single target (not tuple) can be annotated")])), nvars := 5, guardInvalid := false, extra := false },
  { items := [(.call (.rule 109)), (.call (.tok 11)), (.call (.rule 109))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 0), (.str "illegal target for annotation")])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.rule 399)), (.call (.rule 112)), (.call (.tok 22))], action := (some (.call .RAISE_SYNTAX_ERROR_INVALID_TARGET [(.int 0), (.var 1)])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.rule 399)), (.call (.rule 111)), (.call (.tok 22))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 1), (.str "assignment to yield expression not possible")])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.rule 112)), (.call (.rule 13)), (.call (.rule 12))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 0), (.str "'%s' is an illegal expression for augmented assignment"), (.call .get_expr_name [(.var 0)])])), nvars := 3, guardInvalid := false, extra := false }] }

def r217 : Rule := { name := "invalid_ann_assign_target", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 174))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 175))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 7)), (.call (.rule 217)), (.call (.tok 8))], action := (some (.var 1)), nvars := 3, guardInvalid := false, extra := false }] }

def r218 : Rule := { name := "invalid_raise_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 632)), (.call (.tok 650))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 0), (.var 1), (.str "did you forget an expression between 'raise' and 'from'?")])), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.tok 632)), (.call (.rule 109)), (.call (.tok 650))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 2), (.str "did you forget an expression after 'from'?")])), nvars := 3, guardInvalid := false, extra := false }] }

def r219 : Rule := { name := "invalid_del_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 634)), (.call (.rule 112))], action := (some (.call .RAISE_SYNTAX_ERROR_INVALID_TARGET [(.int 1), (.var 1)])), nvars := 2, guardInvalid := false, extra := false }] }

def r220 : Rule := { name := "invalid_assert_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 638)), (.call (.rule 109)), (.call (.tok 22)), (.call (.rule 109))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 1), (.var 3), (.str "cannot assign to %s here. Maybe you meant '==' instead of '='?"), (.call .get_expr_name [(.var 1)])])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.tok 638)), (.call (.rule 109)), (.call (.tok 12)), (.call (.rule 109)), (.call (.tok 22)), (.call (.rule 109))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 3), (.var 5), (.str "cannot assign to %s here. Maybe you meant '==' instead of '='?"), (.call .get_expr_name [(.var 3)])])), nvars := 6, guardInvalid := false, extra := false },
  { items := [(.call (.tok 638)), (.call (.rule 109)), (.call (.tok 53)), (.call (.rule 109))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 1), (.var 3), (.str "cannot use named expression without parentheses here")])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.tok 638)), (.call (.rule 109)), (.call (.tok 12)), (.call (.rule 109)), (.call (.tok 53)), (.call (.rule 109))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 3), (.var 5), (.str "cannot use named expression without parentheses here")])), nvars := 6, guardInvalid := false, extra := false }] }

def r221 : Rule := { name := "invalid_block", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 4)), (.look false (.tok 5))], action := (some (.call .RAISE_INDENTATION_ERROR [(.str "expected an indented block")])), nvars := 1, guardInvalid := false, extra := false }] }

def r222 : Rule := { name := "invalid_comprehension", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 9)), (.call (.tok 35)), (.call (.rule 109)), (.call (.rule 181))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 1), (.var 2), (.str "cannot use dict unpacking in list comprehension")])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.tok 7)), (.call (.tok 35)), (.call (.rule 109)), (.call (.rule 181))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 1), (.var 2), (.str "cannot use dict unpacking in generator expression")])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.rule 400)), (.call (.rule 116)), (.call (.tok 12)), (.call (.rule 114)), (.call (.rule 181))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 1), (.call .seq_last_item [(.var 3)]), (.str "did you forget parentheses around the comprehension target?")])), nvars := 5, guardInvalid := false, extra := false },
  { items := [(.call (.rule 400)), (.call (.rule 116)), (.call (.tok 12)), (.call (.rule 181))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 1), (.var 2), (.str "did you forget parentheses around the comprehension target?")])), nvars := 4, guardInvalid := false, extra := false }] }

def r223 : Rule := { name := "invalid_parameters", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 17)), (.call (.tok 12))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 0), (.str "at least one parameter must precede /")])), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.rule 401)), (.call (.rule 308)), (.call (.tok 17))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 2), (.str "/ may appear only once")])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.opt (.rule 41)), (.call (.rule 304)), (.call (.rule 227)), (.call (.rule 45))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 3), (.str "parameter without a default follows parameter with a default")])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.rule 304)), (.call (.tok 7)), (.call (.rule 306)), (.opt (.tok 12)), (.call (.tok 8))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 1), (.var 4), (.str "Function parameters cannot be parenthesized")])), nvars := 5, guardInvalid := false, extra := false },
  { items := [(.opt (.rule 401)), (.call (.rule 308)), (.call (.tok 16)), (.call (.rule 402)), (.call (.rule 308)), (.call (.tok 17))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 5), (.str "/ must be ahead of *")])), nvars := 6, guardInvalid := false, extra := false },
  { items := [(.call (.rule 309)), (.call (.tok 17)), (.call (.tok 16))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 2), (.str "expected comma between / and *")])), nvars := 3, guardInvalid := false, extra := false }] }

def r224 : Rule := { name := "invalid_default", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 22)), (.look true (.rule 403))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 0), (.str "expected default value expression")])), nvars := 1, guardInvalid := false, extra := false }] }

def r225 : Rule := { name := "invalid_star_etc", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 16)), (.call (.rule 404))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 0), (.str "named parameters must follow bare *")])), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.tok 16)), (.call (.tok 12)), (.call (.tok 57))], action := (some (.call .RAISE_SYNTAX_ERROR [(.str "bare * has associated type comment")])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.tok 16)), (.call (.rule 49)), (.call (.tok 22))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 2), (.str "var-positional parameter cannot have default value")])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.tok 16)), (.call (.rule 405)), (.call (.rule 308)), (.call (.tok 16)), (.call (.rule 405))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 3), (.str "* may appear only once")])), nvars := 5, guardInvalid := false, extra := false }] }

def r226 : Rule := { name := "invalid_kwds", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 35)), (.call (.rule 49)), (.call (.tok 22))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 2), (.str "var-keyword parameter cannot have default value")])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.tok 35)), (.call (.rule 49)), (.call (.tok 12)), (.call (.rule 49))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 3), (.str "parameters cannot follow var-keyword parameter")])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.tok 35)), (.call (.rule 49)), (.call (.tok 12)), (.call (.rule 406))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 3), (.str "parameters cannot follow var-keyword parameter")])), nvars := 4, guardInvalid := false, extra := false }] }

def r227 : Rule := { name := "invalid_parameters_helper", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 42))], action := (some (.call .singleton_seq [(.var 0)])), nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 307))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r228 : Rule := { name := "invalid_lambda_parameters", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 17)), (.call (.tok 12))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 0), (.str "at least one parameter must precede /")])), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.rule 407)), (.call (.rule 353)), (.call (.tok 17))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 2), (.str "/ may appear only once")])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.opt (.rule 152)), (.call (.rule 349)), (.call (.rule 229)), (.call (.rule 156))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 3), (.str "parameter without a default follows parameter with a default")])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.rule 349)), (.call (.tok 7)), (.call (.rule 409)), (.opt (.tok 12)), (.call (.tok 8))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 1), (.var 4), (.str "Lambda expression parameters cannot be parenthesized")])), nvars := 5, guardInvalid := false, extra := false },
  { items := [(.opt (.rule 407)), (.call (.rule 353)), (.call (.tok 16)), (.call (.rule 410)), (.call (.rule 353)), (.call (.tok 17))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 5), (.str "/ must be ahead of *")])), nvars := 6, guardInvalid := false, extra := false },
  { items := [(.call (.rule 354)), (.call (.tok 17)), (.call (.tok 16))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 2), (.str "expected comma between / and *")])), nvars := 3, guardInvalid := false, extra := false }] }

def r229 : Rule := { name := "invalid_lambda_parameters_helper", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 153))], action := (some (.call .singleton_seq [(.var 0)])), nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 352))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r230 : Rule := { name := "invalid_lambda_star_etc", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 16)), (.call (.rule 411))], action := (some (.call .RAISE_SYNTAX_ERROR [(.str "named parameters must follow bare *")])), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.tok 16)), (.call (.rule 159)), (.call (.tok 22))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 2), (.str "var-positional parameter cannot have default value")])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.tok 16)), (.call (.rule 412)), (.call (.rule 353)), (.call (.tok 16)), (.call (.rule 412))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 3), (.str "* may appear only once")])), nvars := 5, guardInvalid := false, extra := false }] }

def r231 : Rule := { name := "invalid_lambda_kwds", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 35)), (.call (.rule 159)), (.call (.tok 22))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 2), (.str "var-keyword parameter cannot have default value")])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.tok 35)), (.call (.rule 159)), (.call (.tok 12)), (.call (.rule 159))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 3), (.str "parameters cannot follow var-keyword parameter")])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.tok 35)), (.call (.rule 159)), (.call (.tok 12)), (.call (.rule 406))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 3), (.str "parameters cannot follow var-keyword parameter")])), nvars := 4, guardInvalid := false, extra := false }] }

def r232 : Rule := { name := "invalid_double_type_comments", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 57)), (.call (.tok 4)), (.call (.tok 57)), (.call (.tok 4)), (.call (.tok 5))], action := (some (.call .RAISE_SYNTAX_ERROR [(.str "Cannot have two type comments on def")])), nvars := 5, guardInvalid := false, extra := false }] }

def r233 : Rule := { name := "invalid_with_item", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 109)), (.call (.tok 698)), (.call (.rule 109)), (.look true (.rule 312))], action := (some (.call .RAISE_SYNTAX_ERROR_INVALID_TARGET [(.int 0), (.var 2)])), nvars := 3, guardInvalid := false, extra := false }] }

def r234 : Rule := { name := "invalid_for_if_clause", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.opt (.tok 716)), (.call (.tok 712)), (.call (.rule 413)), (.look false (.tok 713))], action := (some (.call .RAISE_SYNTAX_ERROR [(.str "'in' expected after for-loop variables")])), nvars := 3, guardInvalid := false, extra := false }] }

def r235 : Rule := { name := "invalid_for_target", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.opt (.tok 716)), (.call (.tok 712)), (.call (.rule 112))], action := (some (.call .RAISE_SYNTAX_ERROR_INVALID_TARGET [(.int 2), (.var 2)])), nvars := 3, guardInvalid := false, extra := false }] }

def r236 : Rule := { name := "invalid_group", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 7)), (.call (.rule 190)), (.call (.tok 8))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 1), (.str "cannot use starred expression here")])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.tok 7)), (.call (.tok 35)), (.call (.rule 109)), (.call (.tok 8))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 1), (.str "cannot use double starred expression here")])), nvars := 4, guardInvalid := false, extra := false }] }

def r237 : Rule := { name := "invalid_import", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 651)), (.call (.rule 415)), (.call (.tok 650)), (.call (.rule 32))], action := (some (.call .RAISE_SYNTAX_ERROR_STARTING_FROM [(.var 0), (.str "Did you mean to use 'from ... import ...' instead?")])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.tok 651)), (.call (.tok 4))], action := (some (.call .RAISE_SYNTAX_ERROR_STARTING_FROM [(.var 1), (.str "Expected one or more names after 'import'")])), nvars := 2, guardInvalid := false, extra := false }] }

def r238 : Rule := { name := "invalid_dotted_as_name", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 32)), (.call (.tok 698)), (.look false (.rule 416)), (.call (.rule 109))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 2), (.str "cannot use %s as import target"), (.call .get_expr_name [(.var 2)])])), nvars := 3, guardInvalid := false, extra := false }] }

def r239 : Rule := { name := "invalid_import_from_as_name", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call .name), (.call (.tok 698)), (.look false (.rule 416)), (.call (.rule 109))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 2), (.str "cannot use %s as import target"), (.call .get_expr_name [(.var 2)])])), nvars := 3, guardInvalid := false, extra := false }] }

def r240 : Rule := { name := "invalid_import_from", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 650)), (.call (.rule 294)), (.call (.rule 32)), (.call (.softKw [108, 97, 122, 121])), (.call (.tok 651)), (.call (.rule 27))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 3), (.str "use 'lazy from ... ' instead of 'from ... lazy import'")])), nvars := 6, guardInvalid := false, extra := false }] }

def r241 : Rule := { name := "invalid_import_from_targets", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 28)), (.call (.tok 12)), (.call (.tok 4))], action := (some (.call .RAISE_SYNTAX_ERROR [(.str "trailing comma not allowed without surrounding parentheses")])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.tok 4))], action := (some (.call .RAISE_SYNTAX_ERROR_STARTING_FROM [(.var 0), (.str "Expected one or more names after 'import'")])), nvars := 1, guardInvalid := false, extra := false }] }

def r242 : Rule := { name := "invalid_with_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.opt (.tok 716)), (.call (.tok 665)), (.call (.rule 418)), (.call (.tok 12)), (.call (.tok 11))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 3), (.str "the last 'with' item has a trailing comma")])), nvars := 5, guardInvalid := false, extra := false },
  { items := [(.opt (.tok 716)), (.call (.tok 665)), (.call (.rule 418)), (.call (.tok 4))], action := (some (.call .RAISE_SYNTAX_ERROR [(.str "expected ':'")])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.opt (.tok 716)), (.call (.tok 665)), (.call (.tok 7)), (.call (.rule 420)), (.opt (.tok 12)), (.call (.tok 8)), (.call (.tok 4))], action := (some (.call .RAISE_SYNTAX_ERROR [(.str "expected ':'")])), nvars := 7, guardInvalid := false, extra := false }] }

def r243 : Rule := { name := "invalid_with_stmt_indent", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.opt (.tok 716)), (.call (.tok 665)), (.call (.rule 418)), (.call (.tok 11)), (.call (.tok 4)), (.look false (.tok 5))], action := (some (.call .RAISE_INDENTATION_ERROR [(.str "expected an indented block after 'with' statement on line %d"), (.attr (.var 1) "lineno")])), nvars := 5, guardInvalid := false, extra := false },
  { items := [(.opt (.tok 716)), (.call (.tok 665)), (.call (.tok 7)), (.call (.rule 420)), (.opt (.tok 12)), (.call (.tok 8)), (.call (.tok 11)), (.call (.tok 4)), (.look false (.tok 5))], action := (some (.call .RAISE_INDENTATION_ERROR [(.str "expected an indented block after 'with' statement on line %d"), (.attr (.var 1) "lineno")])), nvars := 8, guardInvalid := false, extra := false }] }

def r244 : Rule := { name := "invalid_try_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 674)), (.call (.tok 11)), (.call (.tok 4)), (.look false (.tok 5))], action := (some (.call .RAISE_INDENTATION_ERROR [(.str "expected an indented block after 'try' statement on line %d"), (.attr (.var 0) "lineno")])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.tok 674)), (.call (.tok 11)), (.call (.rule 33)), (.look false (.rule 421))], action := (some (.call .RAISE_SYNTAX_ERROR [(.str "expected 'except' or 'finally' block")])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.tok 674)), (.call (.tok 11)), (.call (.rule 422)), (.call (.rule 313)), (.call (.tok 695)), (.call (.tok 16)), (.call (.rule 109)), (.opt (.rule 298)), (.call (.tok 11))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 4), (.var 5), (.str "cannot have both 'except' and 'except*' on the same 'try'")])), nvars := 9, guardInvalid := false, extra := false },
  { items := [(.call (.tok 674)), (.call (.tok 11)), (.call (.rule 422)), (.call (.rule 314)), (.call (.tok 695)), (.opt (.rule 423)), (.call (.tok 11))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 4), (.str "cannot have both 'except' and 'except*' on the same 'try'")])), nvars := 7, guardInvalid := false, extra := false }] }

def r245 : Rule := { name := "invalid_except_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 695)), (.call (.rule 109)), (.call (.tok 12)), (.call (.rule 108)), (.call (.tok 698)), (.call .name), (.call (.tok 11))], action := (some (.call .RAISE_SYNTAX_ERROR_STARTING_FROM [(.var 1), (.str "multiple exception types must be parenthesized when using 'as'")])), nvars := 7, guardInvalid := false, extra := false },
  { items := [(.call (.tok 695)), (.call (.rule 109)), (.opt (.rule 298)), (.call (.tok 4))], action := (some (.call .RAISE_SYNTAX_ERROR [(.str "expected ':'")])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.tok 695)), (.call (.tok 4))], action := (some (.call .RAISE_SYNTAX_ERROR [(.str "expected ':'")])), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.tok 695)), (.call (.rule 109)), (.call (.tok 698)), (.call (.rule 109)), (.call (.tok 11)), (.call (.rule 33))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 3), (.str "cannot use except statement with %s"), (.call .get_expr_name [(.var 3)])])), nvars := 6, guardInvalid := false, extra := false }] }

def r246 : Rule := { name := "invalid_except_star_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 695)), (.call (.tok 16)), (.call (.rule 109)), (.call (.tok 12)), (.call (.rule 108)), (.call (.tok 698)), (.call .name), (.call (.tok 11))], action := (some (.call .RAISE_SYNTAX_ERROR_STARTING_FROM [(.var 2), (.str "multiple exception types must be parenthesized when using 'as'")])), nvars := 8, guardInvalid := false, extra := false },
  { items := [(.call (.tok 695)), (.call (.tok 16)), (.call (.rule 109)), (.opt (.rule 298)), (.call (.tok 4))], action := (some (.call .RAISE_SYNTAX_ERROR [(.str "expected ':'")])), nvars := 5, guardInvalid := false, extra := false },
  { items := [(.call (.tok 695)), (.call (.tok 16)), (.call (.rule 424))], action := (some (.call .RAISE_SYNTAX_ERROR [(.str "expected one or more exception types")])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.tok 695)), (.call (.tok 16)), (.call (.rule 109)), (.call (.tok 698)), (.call (.rule 109)), (.call (.tok 11)), (.call (.rule 33))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 4), (.str "cannot use except* statement with %s"), (.call .get_expr_name [(.var 4)])])), nvars := 7, guardInvalid := false, extra := false }] }

def r247 : Rule := { name := "invalid_finally_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 691)), (.call (.tok 11)), (.call (.tok 4)), (.look false (.tok 5))], action := (some (.call .RAISE_INDENTATION_ERROR [(.str "expected an indented block after 'finally' statement on line %d"), (.attr (.var 0) "lineno")])), nvars := 3, guardInvalid := false, extra := false }] }

def r248 : Rule := { name := "invalid_except_stmt_indent", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 695)), (.call (.rule 109)), (.opt (.rule 298)), (.call (.tok 11)), (.call (.tok 4)), (.look false (.tok 5))], action := (some (.call .RAISE_INDENTATION_ERROR [(.str "expected an indented block after 'except' statement on line %d"), (.attr (.var 0) "lineno")])), nvars := 5, guardInvalid := false, extra := false },
  { items := [(.call (.tok 695)), (.call (.tok 11)), (.call (.tok 4)), (.look false (.tok 5))], action := (some (.call .RAISE_INDENTATION_ERROR [(.str "expected an indented block after 'except' statement on line %d"), (.attr (.var 0) "lineno")])), nvars := 3, guardInvalid := false, extra := false }] }

def r249 : Rule := { name := "invalid_except_star_stmt_indent", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 695)), (.call (.tok 16)), (.call (.rule 109)), (.opt (.rule 298)), (.call (.tok 11)), (.call (.tok 4)), (.look false (.tok 5))], action := (some (.call .RAISE_INDENTATION_ERROR [(.str "expected an indented block after 'except*' statement on line %d"), (.attr (.var 0) "lineno")])), nvars := 6, guardInvalid := false, extra := false }] }

def r250 : Rule := { name := "invalid_match_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.softKw [109, 97, 116, 99, 104])), (.call (.rule 66)), (.call (.tok 4))], action := (some (.checkVersion (.int 10) (.str "Pattern matching is") (.call .RAISE_SYNTAX_ERROR [(.str "expected ':'")]))), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.softKw [109, 97, 116, 99, 104])), (.call (.rule 66)), (.call (.tok 11)), (.call (.tok 4)), (.look false (.tok 5))], action := (some (.call .RAISE_INDENTATION_ERROR [(.str "expected an indented block after 'match' statement on line %d"), (.attr (.var 0) "lineno")])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.softKw [99, 97, 115, 101])), (.call (.rule 69)), (.opt (.rule 68)), (.call (.tok 11)), (.call (.rule 33))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 0), (.var 3), (.str "case statement must be inside match statement")])), nvars := 5, guardInvalid := false, extra := false }] }

def r251 : Rule := { name := "invalid_case_block", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.softKw [99, 97, 115, 101])), (.call (.rule 69)), (.opt (.rule 68)), (.call (.tok 4))], action := (some (.call .RAISE_SYNTAX_ERROR [(.str "expected ':'")])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.softKw [99, 97, 115, 101])), (.call (.rule 69)), (.opt (.rule 68)), (.call (.tok 11)), (.call (.tok 4)), (.look false (.tok 5))], action := (some (.call .RAISE_INDENTATION_ERROR [(.str "expected an indented block after 'case' statement on line %d"), (.attr (.var 0) "lineno")])), nvars := 5, guardInvalid := false, extra := false }] }

def r252 : Rule := { name := "invalid_as_pattern", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 72)), (.call (.tok 698)), (.call (.softKw [95]))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 2), (.str "cannot use '_' as a target")])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.rule 72)), (.call (.tok 698)), (.call (.rule 109))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 2), (.str "cannot use %s as pattern target"), (.call .get_expr_name [(.var 2)])])), nvars := 3, guardInvalid := false, extra := false }] }

def r253 : Rule := { name := "invalid_class_pattern", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 86)), (.call (.tok 7)), (.call (.rule 255))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.call .seq_first_item [(.var 2)]), (.call .seq_last_item [(.var 2)]), (.str "positional patterns follow keyword patterns")])), nvars := 3, guardInvalid := false, extra := false }] }

def r254 : Rule := { name := "invalid_mapping_pattern", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 25)), (.opt (.rule 425)), (.call (.rule 96)), (.call (.tok 12)), (.call (.rule 94)), (.opt (.tok 12)), (.call (.tok 26))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 2), (.str "double star pattern must be the last (right-most) subpattern in the mapping pattern")])), nvars := 7, guardInvalid := false, extra := false }] }

def r255 : Rule := { name := "invalid_class_argument_pattern", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.opt (.rule 426)), (.call (.rule 99)), (.call (.tok 12)), (.call (.rule 98))], action := (some (.var 3)), nvars := 4, guardInvalid := false, extra := false }] }

def r256 : Rule := { name := "invalid_if_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 700)), (.call (.rule 119)), (.call (.tok 4))], action := (some (.call .RAISE_SYNTAX_ERROR [(.str "expected ':'")])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.tok 700)), (.call (.rule 119)), (.call (.tok 11)), (.call (.tok 4)), (.look false (.tok 5))], action := (some (.call .RAISE_INDENTATION_ERROR [(.str "expected an indented block after 'if' statement on line %d"), (.attr (.var 0) "lineno")])), nvars := 4, guardInvalid := false, extra := false }] }

def r257 : Rule := { name := "invalid_elif_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 705)), (.call (.rule 119)), (.call (.tok 4))], action := (some (.call .RAISE_SYNTAX_ERROR [(.str "expected ':'")])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.tok 705)), (.call (.rule 119)), (.call (.tok 11)), (.call (.tok 4)), (.look false (.tok 5))], action := (some (.call .RAISE_INDENTATION_ERROR [(.str "expected an indented block after 'elif' statement on line %d"), (.attr (.var 0) "lineno")])), nvars := 4, guardInvalid := false, extra := false }] }

def r258 : Rule := { name := "invalid_else_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 704)), (.call (.tok 11)), (.call (.tok 4)), (.look false (.tok 5))], action := (some (.call .RAISE_INDENTATION_ERROR [(.str "expected an indented block after 'else' statement on line %d"), (.attr (.var 0) "lineno")])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.tok 704)), (.call (.tok 11)), (.call (.rule 33)), (.call (.tok 705))], action := (some (.call .RAISE_SYNTAX_ERROR [(.str "'elif' block follows an 'else' block")])), nvars := 4, guardInvalid := false, extra := false }] }

def r259 : Rule := { name := "invalid_while_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 707)), (.call (.rule 119)), (.call (.tok 4))], action := (some (.call .RAISE_SYNTAX_ERROR [(.str "expected ':'")])), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.tok 707)), (.call (.rule 119)), (.call (.tok 11)), (.call (.tok 4)), (.look false (.tok 5))], action := (some (.call .RAISE_INDENTATION_ERROR [(.str "expected an indented block after 'while' statement on line %d"), (.attr (.var 0) "lineno")])), nvars := 4, guardInvalid := false, extra := false }] }

def r260 : Rule := { name := "invalid_for_stmt", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.opt (.tok 716)), (.call (.tok 712)), (.call (.rule 193)), (.call (.tok 713)), (.call (.rule 112)), (.call (.tok 4))], action := (some (.call .RAISE_SYNTAX_ERROR [(.str "expected ':'")])), nvars := 6, guardInvalid := false, extra := false },
  { items := [(.opt (.tok 716)), (.call (.tok 712)), (.call (.rule 193)), (.call (.tok 713)), (.call (.rule 112)), (.call (.tok 11)), (.call (.tok 4)), (.look false (.tok 5))], action := (some (.call .RAISE_INDENTATION_ERROR [(.str "expected an indented block after 'for' statement on line %d"), (.attr (.var 1) "lineno")])), nvars := 7, guardInvalid := false, extra := false }] }

def r261 : Rule := { name := "invalid_def_raw", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.opt (.tok 716)), (.call (.tok 717)), (.call .name), (.opt (.rule 102)), (.call (.tok 7)), (.opt (.rule 39)), (.call (.tok 8)), (.opt (.rule 303)), (.call (.tok 11)), (.call (.tok 4)), (.look false (.tok 5))], action := (some (.call .RAISE_INDENTATION_ERROR [(.str "expected an indented block after function definition on line %d"), (.attr (.var 1) "lineno")])), nvars := 10, guardInvalid := false, extra := false },
  { items := [(.opt (.tok 716)), (.call (.tok 717)), (.call .name), (.opt (.rule 102)), (.call (.forcedTok 7 "(")), (.opt (.rule 39)), (.call (.tok 8)), (.opt (.rule 303)), (.call (.forcedTok 11 ":")), (.opt (.rule 207)), (.call (.rule 33))], action := none, nvars := 11, guardInvalid := false, extra := false }] }

def r262 : Rule := { name := "invalid_class_def_raw", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 719)), (.call .name), (.opt (.rule 102)), (.opt (.rule 302)), (.call (.tok 4))], action := (some (.call .RAISE_SYNTAX_ERROR [(.str "expected ':'")])), nvars := 5, guardInvalid := false, extra := false },
  { items := [(.call (.tok 719)), (.call .name), (.opt (.rule 102)), (.opt (.rule 302)), (.call (.tok 11)), (.call (.tok 4)), (.look false (.tok 5))], action := (some (.call .RAISE_INDENTATION_ERROR [(.str "expected an indented block after class definition on line %d"), (.attr (.var 0) "lineno")])), nvars := 6, guardInvalid := false, extra := false }] }

def r263 : Rule := { name := "invalid_double_starred_kvpairs", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 264)), (.opt (.tok 12))], action := none, nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.rule 363)), (.call (.tok 12)), (.call (.rule 427))], action := none, nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.rule 109)), (.call (.tok 11)), (.look true (.rule 428))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 1), (.str "expression expected after dictionary key and ':'")])), nvars := 2, guardInvalid := false, extra := false }] }

def r264 : Rule := { name := "invalid_kvpair_unpacking", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 35)), (.call (.rule 110))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 0), (.var 1), (.str "invalid double starred expression. Did you forget to wrap the conditional expression in parentheses?")])), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.tok 16)), (.call (.rule 135)), (.call (.tok 11)), (.call (.rule 109))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 0), (.var 1), (.str "cannot use a starred expression in a dictionary key")])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.tok 35)), (.call (.rule 135)), (.call (.tok 11)), (.call (.rule 109))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 0), (.var 1), (.str "cannot use dict unpacking in a dictionary key")])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.rule 109)), (.call (.tok 11)), (.call (.tok 16)), (.call (.rule 135))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 2), (.var 3), (.str "cannot use a starred expression in a dictionary value")])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.rule 109)), (.call (.tok 11)), (.call (.tok 35)), (.call (.rule 135))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 2), (.var 3), (.str "cannot use dict unpacking in a dictionary value")])), nvars := 4, guardInvalid := false, extra := false }] }

def r265 : Rule := { name := "invalid_kvpair", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 109)), (.look false (.tok 11))], action := (some (.call .RAISE_ERROR_KNOWN_LOCATION [(.str "SyntaxError"), (.attr (.var 0) "lineno"), (.sub (.attr (.var 0) "end_col_offset") (.int 1)), (.attr (.var 0) "end_lineno"), (.sub (.int 0) (.int 1)), (.str "':' expected after dictionary key")])), nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 109)), (.call (.tok 11)), (.call (.tok 16)), (.call (.rule 135))], action := (some (.call .RAISE_SYNTAX_ERROR_STARTING_FROM [(.var 2), (.str "cannot use a starred expression in a dictionary value")])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.rule 109)), (.call (.tok 11)), (.call (.tok 35)), (.call (.rule 135))], action := (some (.call .RAISE_SYNTAX_ERROR_STARTING_FROM [(.var 2), (.str "cannot use dict unpacking in a dictionary value")])), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.rule 109)), (.call (.tok 11)), (.look true (.rule 428))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 1), (.str "expression expected after dictionary key and ':'")])), nvars := 2, guardInvalid := false, extra := false }] }

def r266 : Rule := { name := "invalid_starred_expression_unpacking", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 16)), (.call (.rule 110))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 0), (.var 1), (.str "invalid starred expression. Did you forget to wrap the conditional expression in parentheses?")])), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.tok 16)), (.call (.rule 109)), (.call (.tok 22)), (.call (.rule 109))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 0), (.var 3), (.str "cannot assign to iterable argument unpacking")])), nvars := 4, guardInvalid := false, extra := false }] }

def r267 : Rule := { name := "invalid_starred_expression_unpacking_sequence", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 35)), (.call (.rule 135))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 0), (.str "cannot use dict unpacking here")])), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.rule 266))], action := none, nvars := 1, guardInvalid := true, extra := false }] }

def r268 : Rule := { name := "invalid_starred_expression", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 16))], action := (some (.call .RAISE_SYNTAX_ERROR [(.str "Invalid star expression")])), nvars := 1, guardInvalid := false, extra := false }] }

def r269 : Rule := { name := "invalid_fstring_replacement_field", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 25)), (.call (.tok 22))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 1), (.str "f-string: valid expression required before '='")])), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.tok 25)), (.call (.tok 54))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 1), (.str "f-string: valid expression required before '!'")])), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.tok 25)), (.call (.tok 11))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 1), (.str "f-string: valid expression required before ':'")])), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.tok 25)), (.call (.tok 26))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 1), (.str "f-string: valid expression required before '}'")])), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.tok 25)), (.look false (.rule 12))], action := (some (.call .RAISE_SYNTAX_ERROR_ON_NEXT_TOKEN [(.str "f-string: expecting a valid expression after '{'")])), nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 25)), (.call (.rule 12)), (.look false (.rule 429))], action := (some (.ite (.call .PyErr_Occurred []) .null (.call .RAISE_SYNTAX_ERROR_ON_NEXT_TOKEN [(.str "f-string: expecting '=', or '!', or ':', or '}'")]))), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.tok 25)), (.call (.rule 12)), (.call (.tok 22)), (.look false (.rule 430))], action := (some (.ite (.call .PyErr_Occurred []) .null (.call .RAISE_SYNTAX_ERROR_ON_NEXT_TOKEN [(.str "f-string: expecting '!', or ':', or '}'")]))), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.tok 25)), (.call (.rule 12)), (.opt (.tok 22)), (.call (.rule 270))], action := none, nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.tok 25)), (.call (.rule 12)), (.opt (.tok 22)), (.opt (.rule 431)), (.look false (.rule 432))], action := (some (.ite (.call .PyErr_Occurred []) .null (.call .RAISE_SYNTAX_ERROR_ON_NEXT_TOKEN [(.str "f-string: expecting ':' or '}'")]))), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.tok 25)), (.call (.rule 12)), (.opt (.tok 22)), (.opt (.rule 431)), (.call (.tok 11)), (.call (.rule 355)), (.look false (.tok 26))], action := (some (.ite (.call .PyErr_Occurred []) .null (.call .RAISE_SYNTAX_ERROR_ON_NEXT_TOKEN [(.str "f-string: expecting '}', or format specs")]))), nvars := 6, guardInvalid := false, extra := false },
  { items := [(.call (.tok 25)), (.call (.rule 12)), (.opt (.tok 22)), (.opt (.rule 431)), (.look false (.tok 26))], action := (some (.ite (.call .PyErr_Occurred []) .null (.call .RAISE_SYNTAX_ERROR_ON_NEXT_TOKEN [(.str "f-string: expecting '}'")]))), nvars := 4, guardInvalid := false, extra := false }] }

def r270 : Rule := { name := "invalid_fstring_conversion_character", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 54)), (.look true (.rule 432))], action := (some (.call .RAISE_SYNTAX_ERROR_ON_NEXT_TOKEN [(.str "f-string: missing conversion character")])), nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 54)), (.look false .name)], action := (some (.call .RAISE_SYNTAX_ERROR_ON_NEXT_TOKEN [(.str "f-string: invalid conversion character")])), nvars := 1, guardInvalid := false, extra := false }] }

def r271 : Rule := { name := "invalid_tstring_replacement_field", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 25)), (.call (.tok 22))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 1), (.str "t-string: valid expression required before '='")])), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.tok 25)), (.call (.tok 54))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 1), (.str "t-string: valid expression required before '!'")])), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.tok 25)), (.call (.tok 11))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 1), (.str "t-string: valid expression required before ':'")])), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.tok 25)), (.call (.tok 26))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_LOCATION [(.var 1), (.str "t-string: valid expression required before '}'")])), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.tok 25)), (.look false (.rule 12))], action := (some (.call .RAISE_SYNTAX_ERROR_ON_NEXT_TOKEN [(.str "t-string: expecting a valid expression after '{'")])), nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 25)), (.call (.rule 12)), (.look false (.rule 429))], action := (some (.ite (.call .PyErr_Occurred []) .null (.call .RAISE_SYNTAX_ERROR_ON_NEXT_TOKEN [(.str "t-string: expecting '=', or '!', or ':', or '}'")]))), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.tok 25)), (.call (.rule 12)), (.call (.tok 22)), (.look false (.rule 430))], action := (some (.ite (.call .PyErr_Occurred []) .null (.call .RAISE_SYNTAX_ERROR_ON_NEXT_TOKEN [(.str "t-string: expecting '!', or ':', or '}'")]))), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.tok 25)), (.call (.rule 12)), (.opt (.tok 22)), (.call (.rule 272))], action := none, nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.tok 25)), (.call (.rule 12)), (.opt (.tok 22)), (.opt (.rule 431)), (.look false (.rule 432))], action := (some (.ite (.call .PyErr_Occurred []) .null (.call .RAISE_SYNTAX_ERROR_ON_NEXT_TOKEN [(.str "t-string: expecting ':' or '}'")]))), nvars := 4, guardInvalid := false, extra := false },
  { items := [(.call (.tok 25)), (.call (.rule 12)), (.opt (.tok 22)), (.opt (.rule 431)), (.call (.tok 11)), (.call (.rule 355)), (.look false (.tok 26))], action := (some (.ite (.call .PyErr_Occurred []) .null (.call .RAISE_SYNTAX_ERROR_ON_NEXT_TOKEN [(.str "t-string: expecting '}', or format specs")]))), nvars := 6, guardInvalid := false, extra := false },
  { items := [(.call (.tok 25)), (.call (.rule 12)), (.opt (.tok 22)), (.opt (.rule 431)), (.look false (.tok 26))], action := (some (.ite (.call .PyErr_Occurred []) .null (.call .RAISE_SYNTAX_ERROR_ON_NEXT_TOKEN [(.str "t-string: expecting '}'")]))), nvars := 4, guardInvalid := false, extra := false }] }

def r272 : Rule := { name := "invalid_tstring_conversion_character", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 54)), (.look true (.rule 432))], action := (some (.call .RAISE_SYNTAX_ERROR_ON_NEXT_TOKEN [(.str "t-string: missing conversion character")])), nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 54)), (.look false .name)], action := (some (.call .RAISE_SYNTAX_ERROR_ON_NEXT_TOKEN [(.str "t-string: invalid conversion character")])), nvars := 1, guardInvalid := false, extra := false }] }

def r273 : Rule := { name := "invalid_string_tstring_concat", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 359)), (.call (.rule 171))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.call .seq_last_item [(.var 0)]), (.var 1), (.str "cannot mix t-string literals with string or bytes literals")])), nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call (.rule 360)), (.call (.rule 433))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.call .seq_last_item [(.var 0)]), (.var 1), (.str "cannot mix t-string literals with string or bytes literals")])), nvars := 2, guardInvalid := false, extra := false }] }

def r274 : Rule := { name := "invalid_arithmetic", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 139)), (.call (.rule 434)), (.call (.tok 721)), (.call (.rule 122))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 2), (.var 3), (.str "'not' after an operator must be parenthesized")])), nvars := 4, guardInvalid := false, extra := false }] }

def r275 : Rule := { name := "invalid_factor", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 435)), (.call (.tok 721)), (.call (.rule 141))], action := (some (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 1), (.var 2), (.str "'not' after an operator must be parenthesized")])), nvars := 3, guardInvalid := false, extra := false }] }

def r276 : Rule := { name := "invalid_type_params", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 9)), (.call (.tok 10))], action := (some (.call .RAISE_SYNTAX_ERROR_STARTING_FROM [(.var 1), (.str "Type parameter list cannot be empty")])), nvars := 2, guardInvalid := false, extra := false }] }

def r277 : Rule := { name := "invalid_noteq", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 20)), (.call (.tok 21))], action := (some (.ite (.call .tokens_are_adjacent [(.var 0), (.var 1)]) (.call .RAISE_SYNTAX_ERROR_KNOWN_RANGE [(.var 0), (.var 1), (.str "invalid syntax.  Maybe you meant '!=' instead of '<>'?")]) .null)), nvars := 2, guardInvalid := false, extra := false }] }

def r278 : Rule := { name := "_loop0_1", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 4))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r279 : Rule := { name := "_loop1_2", kind := .loop1, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 5))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r280 : Rule := { name := "_loop0_3", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 13)), (.call (.rule 9))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r281 : Rule := { name := "_gather_4", kind := .gather, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 9)), (.call (.rule 280))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r282 : Rule := { name := "_tmp_5", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 651))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 650))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.softKw [108, 97, 122, 121]))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r283 : Rule := { name := "_tmp_6", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 717))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 49))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 716))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r284 : Rule := { name := "_tmp_7", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 719))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 49))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r285 : Rule := { name := "_tmp_8", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 665))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 716))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r286 : Rule := { name := "_tmp_9", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 712))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 716))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r287 : Rule := { name := "_tmp_10", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 22)), (.call (.rule 12))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r288 : Rule := { name := "_tmp_11", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 7)), (.call (.rule 199)), (.call (.tok 8))], action := (some (.var 1)), nvars := 3, guardInvalid := false, extra := false },
  { items := [(.call (.rule 200))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r289 : Rule := { name := "_loop1_12", kind := .loop1, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 436))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r290 : Rule := { name := "_loop0_13", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12)), (.call .name)], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r291 : Rule := { name := "_gather_14", kind := .gather, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call .name), (.call (.rule 290))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r292 : Rule := { name := "_tmp_15", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 13))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 4))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r293 : Rule := { name := "_tmp_16", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12)), (.call (.rule 109))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r294 : Rule := { name := "_loop0_17", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 437))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r295 : Rule := { name := "_loop1_18", kind := .loop1, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 437))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r296 : Rule := { name := "_loop0_19", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12)), (.call (.rule 29))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r297 : Rule := { name := "_gather_20", kind := .gather, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 29)), (.call (.rule 296))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r298 : Rule := { name := "_tmp_21", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 698)), (.call .name)], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r299 : Rule := { name := "_loop0_22", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12)), (.call (.rule 31))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r300 : Rule := { name := "_gather_23", kind := .gather, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 31)), (.call (.rule 299))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r301 : Rule := { name := "_loop1_24", kind := .loop1, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 438))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r302 : Rule := { name := "_tmp_25", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 7)), (.opt (.rule 187)), (.call (.tok 8))], action := (some (.var 1)), nvars := 3, guardInvalid := false, extra := false }] }

def r303 : Rule := { name := "_tmp_26", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 51)), (.call (.rule 109))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r304 : Rule := { name := "_loop0_27", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 45))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

end PyLean.PyGrammar.Peg
