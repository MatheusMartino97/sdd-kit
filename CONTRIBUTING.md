# Contributing

Pre-1.0: only the maintainer writes. This file is for the maintainer and for anyone forking.

## Rules

- Skills (`plugins/*/skills/**/SKILL.md`), adapters and schemas are written for a model: English, imperative, dense. Docs for people follow the project language.
- Never commit a secret, a company or client name, a machine path or personal data (design D3). gitleaks 8.30.1 runs in pre-push and CI; enable the hook once per clone with `git config core.hooksPath .githooks`.
- Third-party files: read at the source, pinned SHA, note in `docs/vendor-review/<skill>.md` before copying, license kept as the source has it (design 15).
- Eval runs write results under the plugin; pass `--output-dir` outside the repo, or delete `evals/results/` before pushing (it holds machine paths).

## Checks

```bash
uvx check-jsonschema==0.40.0 --schemafile schema/sdd-kit.schema.json schema/examples/sdd-kit.yml
```

```bash
claude plugin validate .
```
