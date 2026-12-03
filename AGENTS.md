## Documentation

If a question is about a library, framework, SDK, API, CLI tool, or cloud service, use Context7. First resolve the library ID. Then query the current documentation.

Do not use Context7 for general programming concepts, business logic debugging, code review, or refactoring.

Write every Markdown file in the repository in plain English: short sentences, active voice, and one idea per sentence. That includes `AGENTS.md`, `README.md`, `CONTRIBUTING.md`, `CREDITS.md`, `GLOSSARY.md`, and everything under `docs/`.

## Tests

The project tests through one seam, the headless game simulation. Read `tests/README.md` before you write a suite. Work test first: one failing scenario, then the code that passes it, one scenario at a time. Run every suite and luacheck before every commit, with the Docker commands in the test guide.

## Agent skills

### Issue tracker

Issues live in this repo's GitHub Issues, via the `gh` CLI. See `docs/agents/issue-tracker.md`.

### Triage labels

Default vocabulary: `needs-triage`, `needs-info`, `ready-for-agent`, `ready-for-human`, `wontfix`. See `docs/agents/triage-labels.md`.

### Domain docs

Single-context: `GLOSSARY.md` + `docs/adr/` at the repo root. See `docs/agents/domain.md`.
