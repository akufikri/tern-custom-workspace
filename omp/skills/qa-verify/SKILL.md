---
name: qa-verify
description: "Verify a change end to end with evidence: run the project checks, probe the real surface, cover named edge cases, and report pass/fail without unrequested edits."
---

# QA verify

1. Read the task and map it to concrete changed files or behavior.
2. Probe the real surface: run the project's own check/test for that change; use a throwaway script or browser when no test exists.
3. Cover each edge case named in the task; reasoning alone does not count as verification.
4. Report evidence per claim: command run, exit code/output snippet, and pass/fail. No claim without a check.
5. Keep edits out of product code unless the task explicitly asks for a fix; if a fix is needed, report it to the coordinator.
