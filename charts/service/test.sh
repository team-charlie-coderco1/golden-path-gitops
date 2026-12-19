#!/usr/bin/env bash
# Checks for the shared chart. Needs helm and python3 with PyYAML.
# Run from anywhere:  bash charts/service/test.sh
set -euo pipefail
cd "$(dirname "$0")"

VALUES=ci/minimal-values.yaml
OUT="$(mktemp)"
trap 'rm -f "$OUT"' EXIT

echo "1. helm lint"
helm lint . -f "$VALUES"

echo "2. helm template renders"
helm template demo . -f "$VALUES" > "$OUT"
echo "   ok"

echo "3. a missing probe path fails with a clear message"
if msg=$(helm template demo . -f "$VALUES" --set probes.liveness.path= 2>&1); then
  echo "   FAIL: it rendered without a liveness path"; exit 1
fi
echo "$msg" | grep -q "probes.liveness.path is required" \
  || { echo "   FAIL: the message was not clear:"; echo "$msg"; exit 1; }
if msg=$(helm template demo . -f "$VALUES" --set probes.readiness.path= 2>&1); then
  echo "   FAIL: it rendered without a readiness path"; exit 1
fi
echo "$msg" | grep -q "probes.readiness.path is required" \
  || { echo "   FAIL: the message was not clear:"; echo "$msg"; exit 1; }
echo "   ok"

echo "3b. a missing or malformed digest fails with a clear message"
if msg=$(helm template demo . -f "$VALUES" --set image.digest= 2>&1); then
  echo "   FAIL: it rendered without a digest"; exit 1
fi
echo "$msg" | grep -q "image.digest is required" \
  || { echo "   FAIL: the message was not clear:"; echo "$msg"; exit 1; }
if msg=$(helm template demo . -f "$VALUES" --set image.digest=latest 2>&1); then
  echo "   FAIL: it rendered with a tag-like digest"; exit 1
fi
echo "$msg" | grep -q "image.digest must look like sha256" \
  || { echo "   FAIL: the message was not clear:"; echo "$msg"; exit 1; }
echo "   ok"

echo "3c. the image is rendered by digest"
grep -Eq 'image: "[^"]+@sha256:[a-f0-9]{64}"' "$OUT" \
  || { echo "   FAIL: the image is not pulled by digest"; exit 1; }
echo "   ok"

echo "4. every object has the four labels and the owner annotation"
python3 - "$OUT" <<'PY'
import sys, yaml
labels = ["team", "service", "environment", "version"]
bad = 0
for doc in yaml.safe_load_all(open(sys.argv[1])):
    if not doc:
        continue
    places = [("object", doc["metadata"])]
    if doc["kind"] == "Deployment":
        places.append(("pod template", doc["spec"]["template"]["metadata"]))
    for where, meta in places:
        missing = [k for k in labels if k not in meta.get("labels", {})]
        if "owner" not in meta.get("annotations", {}):
            missing.append("owner (annotation)")
        status = "ok" if not missing else "MISSING " + ", ".join(missing)
        print(f"   {doc['kind']:15} {where:13} {status}")
        bad += bool(missing)
sys.exit(1 if bad else 0)
PY

echo "All checks passed."
