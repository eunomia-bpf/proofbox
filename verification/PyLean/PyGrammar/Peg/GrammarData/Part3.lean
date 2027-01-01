/-
SPDX-License-Identifier: Apache-2.0
Copyright 2026 David Andrews
From python-formalization (https://github.com/Broyojo/python-formalization), revision
638ff911e00af6fd70c1f431f7b7a0428bac840c.
Excerpts of CPython quoted in comments are Copyright (c) 2001 Python Software Foundation
and remain under the PSF License Version 2.
Modified: split into smaller files; declarations are unchanged.
-/
import PyLean.PyGrammar.Peg.GrammarData.Part2

/-! Rules of `Grammar/python.gram` as data (generated). -/

set_option maxRecDepth 8000

namespace PyLean.PyGrammar.Peg

def r305 : Rule := { name := "_loop0_28", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 47))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r306 : Rule := { name := "_loop1_29", kind := .loop1, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 45))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r307 : Rule := { name := "_loop1_30", kind := .loop1, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 47))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r308 : Rule := { name := "_loop0_31", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 48))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r309 : Rule := { name := "_loop1_32", kind := .loop1, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 48))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r310 : Rule := { name := "_loop0_33", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12)), (.call (.rule 60))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r311 : Rule := { name := "_gather_34", kind := .gather, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 60)), (.call (.rule 310))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r312 : Rule := { name := "_tmp_35", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 8))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 11))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r313 : Rule := { name := "_loop1_36", kind := .loop1, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 62))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r314 : Rule := { name := "_loop1_37", kind := .loop1, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 63))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r315 : Rule := { name := "_loop1_38", kind := .loop1, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 67))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r316 : Rule := { name := "_loop0_39", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 18)), (.call (.rule 73))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r317 : Rule := { name := "_gather_40", kind := .gather, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 73)), (.call (.rule 316))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r318 : Rule := { name := "_tmp_41", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 14))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 15))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r319 : Rule := { name := "_tmp_42", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call .string)], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 59))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 62))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r320 : Rule := { name := "_tmp_43", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 23))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 7))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 22))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r321 : Rule := { name := "_loop0_44", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12)), (.call (.rule 91))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r322 : Rule := { name := "_gather_45", kind := .gather, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 91)), (.call (.rule 321))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r323 : Rule := { name := "_loop0_46", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12)), (.call (.rule 95))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r324 : Rule := { name := "_gather_47", kind := .gather, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 95)), (.call (.rule 323))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r325 : Rule := { name := "_tmp_48", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 75))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 85))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r326 : Rule := { name := "_loop0_49", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12)), (.call (.rule 70))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r327 : Rule := { name := "_gather_50", kind := .gather, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 70)), (.call (.rule 326))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r328 : Rule := { name := "_loop0_51", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12)), (.call (.rule 100))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r329 : Rule := { name := "_gather_52", kind := .gather, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 100)), (.call (.rule 328))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r330 : Rule := { name := "_loop0_53", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12)), (.call (.rule 104))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r331 : Rule := { name := "_gather_54", kind := .gather, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 104)), (.call (.rule 330))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r332 : Rule := { name := "_loop1_55", kind := .loop1, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 293))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r333 : Rule := { name := "_loop1_56", kind := .loop1, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 439))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r334 : Rule := { name := "_loop0_57", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12)), (.call (.rule 116))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r335 : Rule := { name := "_gather_58", kind := .gather, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 116)), (.call (.rule 334))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r336 : Rule := { name := "_loop0_59", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12)), (.call (.rule 117))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r337 : Rule := { name := "_gather_60", kind := .gather, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 117)), (.call (.rule 336))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r338 : Rule := { name := "_loop1_61", kind := .loop1, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 440))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r339 : Rule := { name := "_loop1_62", kind := .loop1, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 441))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r340 : Rule := { name := "_loop1_63", kind := .loop1, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 124))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r341 : Rule := { name := "_tmp_64", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 28))], action := (some (.ite (.call .check_barry_as_flufl [(.var 0)]) .null (.var 0))), nvars := 1, guardInvalid := false, extra := false }] }

def r342 : Rule := { name := "_loop0_65", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12)), (.call (.rule 442))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r343 : Rule := { name := "_gather_66", kind := .gather, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 442)), (.call (.rule 342))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r344 : Rule := { name := "_tmp_67", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 11)), (.opt (.rule 109))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r345 : Rule := { name := "_tmp_68", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 185))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 175))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 148))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r346 : Rule := { name := "_tmp_69", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 183))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 174))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r347 : Rule := { name := "_tmp_70", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 186))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 184))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 177))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 176))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r348 : Rule := { name := "_tmp_71", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 111))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 119))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r349 : Rule := { name := "_loop0_72", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 156))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r350 : Rule := { name := "_loop0_73", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 157))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r351 : Rule := { name := "_loop1_74", kind := .loop1, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 156))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r352 : Rule := { name := "_loop1_75", kind := .loop1, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 157))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r353 : Rule := { name := "_loop0_76", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 158))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r354 : Rule := { name := "_loop1_77", kind := .loop1, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 158))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r355 : Rule := { name := "_loop0_78", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 164))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r356 : Rule := { name := "_loop0_79", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 160))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r357 : Rule := { name := "_loop0_80", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 167))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r358 : Rule := { name := "_loop0_81", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 170))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r359 : Rule := { name := "_loop1_82", kind := .loop1, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 433))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r360 : Rule := { name := "_loop1_83", kind := .loop1, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 171))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r361 : Rule := { name := "_tmp_84", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 117)), (.call (.tok 12)), (.opt (.rule 115))], action := (some (.call .seq_insert_in_front [(.var 0), (.var 2)])), nvars := 3, guardInvalid := false, extra := false }] }

def r362 : Rule := { name := "_loop0_85", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12)), (.call (.rule 179))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r363 : Rule := { name := "_gather_86", kind := .gather, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 179)), (.call (.rule 362))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r364 : Rule := { name := "_loop1_87", kind := .loop1, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 182))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r365 : Rule := { name := "_loop0_88", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 443))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r366 : Rule := { name := "_tmp_89", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 118))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 109)), (.look false (.tok 53))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 190))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r367 : Rule := { name := "_loop0_90", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12)), (.call (.rule 444))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r368 : Rule := { name := "_gather_91", kind := .gather, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 444)), (.call (.rule 367))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r369 : Rule := { name := "_tmp_92", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12)), (.call (.rule 189))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r370 : Rule := { name := "_loop0_93", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12)), (.call (.rule 191))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r371 : Rule := { name := "_gather_94", kind := .gather, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 191)), (.call (.rule 370))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r372 : Rule := { name := "_loop0_95", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12)), (.call (.rule 192))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r373 : Rule := { name := "_gather_96", kind := .gather, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 192)), (.call (.rule 372))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r374 : Rule := { name := "_loop0_97", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 445))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r375 : Rule := { name := "_loop0_98", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12)), (.call (.rule 196))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r376 : Rule := { name := "_gather_99", kind := .gather, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 196)), (.call (.rule 375))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r377 : Rule := { name := "_loop1_100", kind := .loop1, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 445))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r378 : Rule := { name := "_tmp_101", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.look false (.tok 16)), (.call (.rule 196))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r379 : Rule := { name := "_loop0_102", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12)), (.call (.rule 204))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r380 : Rule := { name := "_gather_103", kind := .gather, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 204)), (.call (.rule 379))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r381 : Rule := { name := "_loop0_104", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12)), (.call (.rule 109))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r382 : Rule := { name := "_gather_105", kind := .gather, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 109)), (.call (.rule 381))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r383 : Rule := { name := "_tmp_106", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 4)), (.call (.tok 5))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r384 : Rule := { name := "_tmp_107", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 446))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 189))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r385 : Rule := { name := "_loop0_108", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12)), (.call (.rule 447))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r386 : Rule := { name := "_gather_109", kind := .gather, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 447)), (.call (.rule 385))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r387 : Rule := { name := "_tmp_110", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 188))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 109)), (.call (.rule 181))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r388 : Rule := { name := "_tmp_111", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 188)), (.call (.tok 12))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r389 : Rule := { name := "_tmp_112", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 8))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r390 : Rule := { name := "_tmp_113", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 627))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 629))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 628))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r391 : Rule := { name := "_tmp_114", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call .name), (.call (.tok 22))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r392 : Rule := { name := "_loop1_115", kind := .loop1, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 448))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r393 : Rule := { name := "_tmp_116", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call .name), (.call .string)], action := none, nvars := 2, guardInvalid := false, extra := false },
  { items := [(.call .softKeywordToken)], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r394 : Rule := { name := "_tmp_117", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 704))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 11))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r395 : Rule := { name := "_tmp_118", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 16))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 17))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 18))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r396 : Rule := { name := "_tmp_119", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 22))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 53))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r397 : Rule := { name := "_tmp_120", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 174))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 175))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 185))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 627))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 628))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 629))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r398 : Rule := { name := "_loop0_121", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 114))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r399 : Rule := { name := "_loop0_122", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 436))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r400 : Rule := { name := "_tmp_123", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 9))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 25))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r401 : Rule := { name := "_tmp_124", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 41))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 42))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r402 : Rule := { name := "_tmp_125", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 45))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r403 : Rule := { name := "_tmp_126", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 8))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 12))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r404 : Rule := { name := "_tmp_127", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 8))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 12)), (.call (.rule 449))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r405 : Rule := { name := "_tmp_128", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 45))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 12))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r406 : Rule := { name := "_tmp_129", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 16))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 35))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 17))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r407 : Rule := { name := "_tmp_130", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 152))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 153))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r408 : Rule := { name := "_loop0_131", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12)), (.call (.rule 159))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r409 : Rule := { name := "_gather_132", kind := .gather, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 159)), (.call (.rule 408))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r410 : Rule := { name := "_tmp_133", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 156))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r411 : Rule := { name := "_tmp_134", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 11))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 12)), (.call (.rule 450))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r412 : Rule := { name := "_tmp_135", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 156))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 12))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r413 : Rule := { name := "_tmp_136", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 135)), (.call (.rule 451)), (.opt (.tok 12))], action := none, nvars := 3, guardInvalid := false, extra := false }] }

def r414 : Rule := { name := "_loop0_137", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12)), (.call (.rule 32))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r415 : Rule := { name := "_gather_138", kind := .gather, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 32)), (.call (.rule 414))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r416 : Rule := { name := "_tmp_139", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call .name), (.call (.rule 452))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r417 : Rule := { name := "_loop0_140", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12)), (.call (.rule 453))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r418 : Rule := { name := "_gather_141", kind := .gather, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 453)), (.call (.rule 417))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r419 : Rule := { name := "_loop0_142", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12)), (.call (.rule 454))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r420 : Rule := { name := "_gather_143", kind := .gather, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 454)), (.call (.rule 419))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r421 : Rule := { name := "_tmp_144", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 695))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 691))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r422 : Rule := { name := "_loop0_145", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 33))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r423 : Rule := { name := "_tmp_146", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 109)), (.opt (.rule 298))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r424 : Rule := { name := "_tmp_147", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 4))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 11))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r425 : Rule := { name := "_tmp_148", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 94)), (.call (.tok 12))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r426 : Rule := { name := "_tmp_149", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 98)), (.call (.tok 12))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r427 : Rule := { name := "_tmp_150", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 265))], action := none, nvars := 1, guardInvalid := true, extra := false },
  { items := [(.call (.rule 264))], action := none, nvars := 1, guardInvalid := true, extra := false }] }

def r428 : Rule := { name := "_tmp_151", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 26))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 12))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r429 : Rule := { name := "_tmp_152", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 22))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 54))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 11))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 26))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r430 : Rule := { name := "_tmp_153", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 54))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 11))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 26))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r431 : Rule := { name := "_tmp_154", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 54)), (.call .name)], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r432 : Rule := { name := "_tmp_155", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 11))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 26))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r433 : Rule := { name := "_tmp_156", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 165))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 172))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r434 : Rule := { name := "_tmp_157", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 14))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 15))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 16))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 17))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 24))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 47))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 49))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r435 : Rule := { name := "_tmp_158", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 14))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 15))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 31))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r436 : Rule := { name := "_tmp_159", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 193)), (.call (.tok 22))], action := (some (.var 0)), nvars := 2, guardInvalid := false, extra := false }] }

def r437 : Rule := { name := "_tmp_160", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 23))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 52))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r438 : Rule := { name := "_tmp_161", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 49)), (.call (.rule 119)), (.call (.tok 4))], action := (some (.var 1)), nvars := 3, guardInvalid := false, extra := false }] }

def r439 : Rule := { name := "_tmp_162", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12)), (.call (.rule 113))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r440 : Rule := { name := "_tmp_163", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 589)), (.call (.rule 121))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r441 : Rule := { name := "_tmp_164", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 590)), (.call (.rule 122))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r442 : Rule := { name := "_tmp_165", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 146))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 190))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r443 : Rule := { name := "_tmp_166", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 700)), (.call (.rule 120))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r444 : Rule := { name := "_tmp_167", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 190))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 455)), (.look false (.tok 22))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r445 : Rule := { name := "_tmp_168", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12)), (.call (.rule 196))], action := (some (.var 1)), nvars := 2, guardInvalid := false, extra := false }] }

def r446 : Rule := { name := "_tmp_169", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 368)), (.call (.tok 12)), (.call (.rule 189))], action := none, nvars := 3, guardInvalid := false, extra := false }] }

def r447 : Rule := { name := "_tmp_170", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 190)), (.look false (.tok 22))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r448 : Rule := { name := "_tmp_171", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.look false .string), (.call (.rule 210))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r449 : Rule := { name := "_tmp_172", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 8))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 35))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r450 : Rule := { name := "_tmp_173", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 11))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 35))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r451 : Rule := { name := "_loop0_174", kind := .loop0, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 456))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r452 : Rule := { name := "_tmp_175", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 8))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 13))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.tok 4))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r453 : Rule := { name := "_tmp_176", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 109)), (.opt (.rule 457))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r454 : Rule := { name := "_tmp_177", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 108)), (.opt (.rule 457))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r455 : Rule := { name := "_tmp_178", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.rule 118))], action := none, nvars := 1, guardInvalid := false, extra := false },
  { items := [(.call (.rule 109)), (.look false (.tok 53))], action := none, nvars := 1, guardInvalid := false, extra := false }] }

def r456 : Rule := { name := "_tmp_179", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 12)), (.call (.rule 135))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

def r457 : Rule := { name := "_tmp_180", kind := .normal, memo := false, leftRec := false, leader := false, extra := false, withoutInvalid := false, alts := [
  { items := [(.call (.tok 698)), (.call (.rule 196))], action := none, nvars := 2, guardInvalid := false, extra := false }] }

end PyLean.PyGrammar.Peg
