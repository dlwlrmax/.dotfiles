## ECC workflow (plan -> test -> implement -> review -> verify -> remember -> improve)

Use this flow for non-trivial coding work: multi-file changes, features, behavior-changing bug
fixes, or work touching APIs, DB/state, security, migrations, or deployment. Keep typo, text,
docs, and CSS-only edits lightweight.

1. **Plan** — Delegate to `planner` (read-only) when scope, approach, or dependencies are unclear.
   For small clear changes, state a one-line plan directly. Plans name files, risks, and the
   verification path. High-risk or irreversible work waits for the user's approval before edits.
2. **Test** — For behavior changes, delegate to `tdd-guide` with the `tdd-workflow` skill: write the
   failing test first, run it and confirm the failure, implement the smallest change to green,
   then refactor. Skip only when tests are genuinely impossible; say why and name the substitute
   check.
3. **Implement** — Delegate bounded edits to `fixer`, or make them directly when context is already
   held. Preserve existing behavior and conventions; keep writes scoped.
4. **Review (mandatory gate)** — Run `oracle` read-only before ANY commit/push of non-trivial work
   (>=2 files changed, behavior change, or anything touching APIs, DB/state, security, migrations,
   deployment). Do NOT wait for the user to say "review", and do NOT commit/push until the oracle
   review has completed and findings are fixed or explicitly triaged. Skip only typo, text/docs-only,
   or 1-line format edits. Scope: paths/commit; safety limits; compact findings-only contract
   (severity-ranked, `file:line`, concrete fix). Route fixes to `fixer` or `tdd-guide`; `oracle`
   never edits. Load `security-review` for auth, input, secrets, payments, or API endpoints.
5. **Verify** — After edits settle, delegate to `verifier` (or run the checks directly) using
   `verification-loop`. Use repo-provided commands only; capture exact command, exit status, and
   result. Inspect failures before fixing; re-run affected checks after edits. Never claim green
   without command evidence.
6. **Remember** — Report concisely: changed files, skills applied, review findings fixed, exact
   verification evidence, and real open items/caveats. Record durable lessons only when asked or
   in the project's own docs/tests.
7. **Improve** — When a defect escapes or a check fails, add the smallest focused regression test
   or fix the relevant skill/workflow note in its own reversible change.

Workflow skills: `tdd-workflow`, `verification-loop`, `security-review`, `coding-standards`,
`strategic-compact`. Load `strategic-compact` at natural phase boundaries when context grows.
