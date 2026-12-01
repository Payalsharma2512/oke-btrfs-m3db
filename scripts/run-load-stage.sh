#!/usr/bin/env bash
set -euo pipefail

namespace="${NAMESPACE:-m3db-btrfs}"
writers="${1:?usage: run-load-stage.sh <writer-count> [points-per-writer]}"
points="${2:-100}"
[[ "$points" =~ ^[1-9][0-9]*$ ]] || { echo "points must be a positive integer" >&2; exit 2; }
work_dir="${WORK_DIR:-.work/load-test}"
mkdir -p "$work_dir"

case "$writers" in
  1|6|12|24|48|72) ;;
  *) echo "ERROR: writer-count should be one of: 1, 6, 12, 24, 48, 72" >&2; exit 1 ;;
esac

rendered="${work_dir}/writer-job-${writers}.yaml"
python3 - "$writers" "$points" kubernetes/load-test/writer-job.yaml "$rendered" <<PY
from pathlib import Path
import sys
writers, points, src, dst = sys.argv[1:]
text = Path(src).read_text()
text = text.replace("name: m3db-writer-job", f"name: m3db-writer-{writers}")
text = text.replace("completions: 12", f"completions: {writers}")
text = text.replace("parallelism: 12", f"parallelism: {writers}")
text = text.replace('value: "100"', f'value: "{points}"')
Path(dst).write_text(text)
PY

kubectl -n "$namespace" delete job "m3db-writer-${writers}" --ignore-not-found=true
kubectl apply -f "$rendered"
kubectl -n "$namespace" wait --for=condition=complete "job/m3db-writer-${writers}" --timeout=45m
kubectl -n "$namespace" logs -l app=m3db-writer --tail=50

