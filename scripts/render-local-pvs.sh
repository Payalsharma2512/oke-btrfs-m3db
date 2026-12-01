#!/usr/bin/env bash
set -euo pipefail

: "${REP0_NODE_NAME:?REP0_NODE_NAME is required}"
: "${REP1_NODE_NAME:?REP1_NODE_NAME is required}"
: "${REP2_NODE_NAME:?REP2_NODE_NAME is required}"

template="${1:-kubernetes/local-pv-example.yaml}"
output="${2:-.work/local-pvs.rendered.yaml}"
mkdir -p "$(dirname "$output")"

"${PYTHON3:-python3}" - "$template" "$output" <<PY
from pathlib import Path
import os, sys
text = Path(sys.argv[1]).read_text()
text = text.replace("<rep0_node_name>", os.environ["REP0_NODE_NAME"])
text = text.replace("<rep1_node_name>", os.environ["REP1_NODE_NAME"])
text = text.replace("<rep2_node_name>", os.environ["REP2_NODE_NAME"])
Path(sys.argv[2]).write_text(text)
PY

echo "$output"

