"""Offline structural checks for examples, rendered writer stages and dashboard wiring."""
import json
import os
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path

import yaml

root = Path(__file__).resolve().parents[1]
bash = shutil.which("bash")
if not bash:
    raise SystemExit("Bash is required for the manifest rendering checks")
for path in sorted((root / "kubernetes").rglob("*.yaml")):
    for obj in yaml.safe_load_all(path.read_text(encoding="utf-8")):
        assert obj["apiVersion"] and obj["kind"] and obj["metadata"]["name"], path
        if obj["kind"] == "ConfigMap":
            for key, value in obj.get("data", {}).items():
                if key.endswith(".json"):
                    json.loads(value)
                elif key.endswith(".yaml"):
                    yaml.safe_load(value)

with tempfile.TemporaryDirectory() as tmp:
    output = Path(tmp) / "pvs.yaml"
    hosts = {f"REP{i}_NODE_NAME": f"test-worker-{i}" for i in range(3)}
    subprocess.run(
        [bash, "scripts/render-local-pvs.sh", "kubernetes/local-pv-example.yaml", output.as_posix()],
        cwd=root, env={**os.environ, **hosts, "PYTHON3": Path(sys.executable).as_posix()}, check=True,
    )
    volumes = list(yaml.safe_load_all(output.read_text()))
    assert len(volumes) == 3
    for i, volume in enumerate(volumes):
        spec = volume["spec"]
        terms = spec["nodeAffinity"]["required"]["nodeSelectorTerms"]
        assert terms[0]["matchExpressions"][0]["values"] == [f"test-worker-{i}"]
        assert spec["local"]["path"] == f"/mnt/m3db-btrfs/rep{i}/data"
        assert spec["persistentVolumeReclaimPolicy"] == "Retain"
        assert spec["claimRef"]["name"] == f"m3db-data-simple-cluster-btrfs-rep{i}-0"

for count in (6, 12, 24, 48, 72):
    stage = subprocess.check_output(
        [bash, "scripts/render-writers.sh", str(count)], cwd=root, text=True
    )
    objects = list(yaml.safe_load_all(stage))
    assert len({o["metadata"]["name"] for o in objects}) == 2 * count // 3
    for slot in range(count // 3):
        anchor, writer = objects[slot * 2 : slot * 2 + 2]
        assert anchor["spec"]["replicas"] == 1 and writer["spec"]["replicas"] == 3
        for deployment in (anchor, writer):
            pod = deployment["spec"]["template"]
            assert pod["spec"]["nodeSelector"]["karpenter.sh/nodepool"] == "btrfs-writer-e6-flex"
            assert pod["metadata"]["labels"]["scale-slot"] == str(slot)
        placement = writer["spec"]["template"]["spec"]["affinity"]["podAffinity"]
        labels = placement["requiredDuringSchedulingIgnoredDuringExecution"][0]["labelSelector"]["matchLabels"]
        assert labels.items() <= anchor["spec"]["template"]["metadata"]["labels"].items()
print("Kubernetes examples, dashboard data and five rendered writer stages passed.")
