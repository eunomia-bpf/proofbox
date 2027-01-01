# Contributing to proofbox

Start with the smallest input and policy that show the change. Give the
expected and observed decisions. For language changes, include the emitted
IR, the effects that need coverage, a nearby unsupported case and whether
native execution is supported. Test that a refusal leaves output untouched.

Read the [code of conduct](CODE_OF_CONDUCT.md). Use the
[private reporting process](SECURITY.md) for sensitive findings.

## License and sign-off

Unless you explicitly state otherwise, any contribution you intentionally
submit for inclusion in proofbox is offered under the full
[Apache License, Version 2.0](LICENSE), without additional terms or
conditions, as provided by section 5. Any separate license agreement with
the licensor governing that contribution continues to apply. The license
includes the copyright grant in section 2, patent grant and termination
terms in section 3, redistribution conditions in section 4, and warranty
and liability terms in sections 7–9. Contributors retain their copyright.

Read the [Developer Certificate of Origin 1.1](https://developercertificate.org/).
Sign off each commit you are entitled to submit with `git commit -s`.
The resulting `Signed-off-by` line records your certification of origin
and permission to contribute under the indicated license. Your name,
email, sign-off and contribution become part of the public project record.

## Vendoring proof code

For compatible upstream proof code, copy the needed sources directly into
the package. Keep Lake dependencies empty, including in nested packages.
Review the license of every included component and its transitive sources.

- Preserve copyright, license and attribution headers. Use the applicable
  `SPDX-License-Identifier` for each file and keep the license text with it.
- Record the upstream URL, exact revision, included paths, modifications
  and required attributions in [NOTICE](NOTICE). Preserve upstream notices
  and mark modified files prominently.
- Explain why redistribution is compatible, how to reproduce the import,
  and which definitions or assumptions enter the proof. Run the proof and
  axiom checks after updating the sources.

## Pull requests

Use a focused feature branch. Run the [development checks](AGENTS.md) and
include the versions, results and any gaps. Document changes to the JSON
interface, policy and trust assumptions. Compare performance with the same
workload and build settings.

Begin the [template](.github/pull_request_template.md) with an ID from the
[requirements allowlist](docs/REQUIREMENTS_ALLOWLIST.md) on its own line,
then copy its entire blockquote, including additional paragraphs. Repeat
for each source. Put your interpretation in the description. To check the
completed body locally, run `python3 .github/scripts/check_pr_template.py body.md`.
