#!/usr/bin/env bash
# Fresh extraction of tools/c-filter/c_filter.c into CompCert Csyntax modules.
# Generated modules live under Cfilter/Generated/ and are never committed.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
if [ -z "${KLEAN_PROOFCERT:-}" ]; then
  for c in "$here/.lake/packages/compcertlean-verifier" /tmp/pc; do
    if [ -d "$c" ]; then KLEAN_PROOFCERT="$c"; break; fi
  done
fi
if [ -z "${KLEAN_PROOFCERT:-}" ] || [ ! -f "$KLEAN_PROOFCERT/verifier/tools/csem-extract.sh" ]; then
  echo "KLEAN_PROOFCERT must point to a proofcert checkout" >&2; exit 1
fi
if [ ! -x "$KLEAN_PROOFCERT/compcert-port/tools/csyntax2sexp-rs/target/release/csyntax2sexp-rs" ]; then
  (cd "$KLEAN_PROOFCERT/compcert-port/tools/csyntax2sexp-rs" && cargo build --release)
fi
rm -rf "$here/Cfilter/Generated"
mkdir -p "$here/Cfilter/Generated"
bash "$KLEAN_PROOFCERT/verifier/tools/csem-extract.sh" --ns Cfilter.Generated \
  --name-ids --first-unused 100000 --prog-module \
  --out-dir "$here/Cfilter/Generated" "$here/../c_filter.c" Filter
