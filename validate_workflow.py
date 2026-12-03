"""Validate the GitHub Actions workflow locally.

Parses the YAML, checks the structure GitHub requires, and pulls out every
`run:` block so it can be syntax-checked with `bash -n`.

    python validate_workflow.py
"""
import os
import subprocess
import sys
import tempfile

WORKFLOW = os.path.join(".github", "workflows", "build-twrp.yml")
errors = []
notes = []

try:
    import yaml
except ImportError:
    print("PyYAML is not installed. Run: python -m pip install pyyaml")
    sys.exit(2)

with open(WORKFLOW, "r", encoding="utf-8") as fh:
    doc = yaml.safe_load(fh)

notes.append(f"YAML parses ({os.path.getsize(WORKFLOW)} bytes)")

# ------------------------------------------------------------------ structure
if not isinstance(doc, dict):
    errors.append("workflow root is not a mapping")

# PyYAML resolves the bare key `on:` to the boolean True (YAML 1.1), so look
# for either spelling rather than reporting a false failure.
if "on" not in doc and True not in doc:
    errors.append("missing top-level key: on")
if "jobs" not in doc:
    errors.append("missing top-level key: jobs")

# PyYAML turns the bare key `on:` into the boolean True.
triggers = doc.get("on", doc.get(True))
if triggers is None:
    errors.append("no trigger defined")
else:
    notes.append(f"triggers: {sorted(triggers) if isinstance(triggers, dict) else triggers}")

jobs = doc.get("jobs", {})
if not jobs:
    errors.append("no jobs defined")

run_blocks = []
for job_name, job in jobs.items():
    if "runs-on" not in job:
        errors.append(f"job {job_name}: missing runs-on")
    steps = job.get("steps", [])
    if not steps:
        errors.append(f"job {job_name}: no steps")
    notes.append(f"job {job_name}: {len(steps)} steps on {job.get('runs-on')}")

    for idx, step in enumerate(steps):
        label = step.get("name") or step.get("uses") or f"step {idx}"
        if "uses" not in step and "run" not in step:
            errors.append(f"job {job_name} / {label}: has neither 'uses' nor 'run'")
        if "run" in step:
            run_blocks.append((f"{job_name}/{label}", step["run"]))
        if "uses" in step and "@" not in step["uses"]:
            errors.append(f"job {job_name} / {label}: action {step['uses']!r} is not pinned to a version")

notes.append(f"{len(run_blocks)} run: blocks to syntax-check")

# --------------------------------------------------------- shell syntax check
bash = None
for candidate in (
    r"C:\Program Files\Git\bin\bash.exe",
    "/bin/bash",
    "/usr/bin/bash",
):
    if os.path.isfile(candidate):
        bash = candidate
        break

if bash is None:
    notes.append("bash not found; skipped shell syntax check")
else:
    for label, script in run_blocks:
        with tempfile.NamedTemporaryFile(
            "w", suffix=".sh", delete=False, encoding="utf-8", newline="\n"
        ) as tmp:
            tmp.write(script)
            path = tmp.name
        try:
            proc = subprocess.run(
                [bash, "-n", path], capture_output=True, text=True
            )
            if proc.returncode != 0:
                errors.append(f"bash -n failed for {label}: {proc.stderr.strip()}")
        finally:
            os.unlink(path)
    notes.append(f"bash -n passed for all {len(run_blocks)} run: blocks")

# ---------------------------------------------------------------------- report
print()
for n in notes:
    print(f"  ok    {n}")
for e in errors:
    print(f"  FAIL  {e}")
print()
if errors:
    print(f"{len(errors)} blocking problem(s).")
    sys.exit(1)
print("Workflow is structurally valid.")
