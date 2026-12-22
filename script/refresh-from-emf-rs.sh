#!/bin/sh
# Refresh expectations/manifest.json from the emf-rs engine (the oracle).
#
# emf-rs emits its measured receipts over this corpus
# (`cargo run -p eikogram-emf-core --example receipts` in a eikogram/eikogram-emf checkout);
# this script turns that emission into the manifest, hashing every
# fixture for integrity.
set -e
cd "$(dirname "$0")/.."

EMF_RS="${EMF_RS:-$(dirname "$PWD")/emf-rs}"
python3 - "$EMF_RS" <<'PY'
import json, hashlib, pathlib, subprocess, sys

emf_rs = pathlib.Path(sys.argv[1])
receipts = json.loads(subprocess.run(
    ["cargo", "run", "--quiet", "-p", "eikogram-emf-core", "--example", "receipts", "--manifest-path", str(emf_rs / "Cargo.toml")],
    capture_output=True, text=True, check=True).stdout.strip().splitlines()[-1])

corpus = pathlib.Path("corpus")
fixtures = {}
for entry in receipts["corpus"]["fixtures"]:
    path = corpus / entry["path"]
    if not path.exists():
        continue
    data = path.read_bytes()
    item = {"sha256": hashlib.sha256(data).hexdigest(), "size": len(data), "parsed": bool(entry["parsed"])}
    if entry["parsed"]:
        item["format"] = entry["format"]
        item["records"] = entry["records"]
        item["round_trip_byte_identical"] = bool(entry["round_trip_byte_identical"])
    else:
        item["error"] = entry["error"]
    fixtures[entry["path"]] = item

manifest = {
    "schema": 1,
    "suite": "emf-testsuite",
    "oracle": {"engine": "emf-rs", "version": receipts["version"]},
    "fixtures": fixtures,
}
pathlib.Path("expectations/manifest.json").write_text(json.dumps(manifest, indent=2) + "\n")
print(f"wrote {len(fixtures)} fixture expectations")
PY
python3 script/validate.py
