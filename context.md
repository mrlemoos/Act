# Context map

Read this map, then relevant domain context only. Follow ancestor AGENTS.md instructions. Do not recursively load every link.

| Scope | Context | Language | Decisions |
|---|---|---|---|
| Repository | This file | [Domain language](docs/Language.md) | [ADRs](docs/adr/README.md) |

Add one row per business domain when needed, pointing to its local context.md. Domain files own purpose, boundaries, contracts, test commands and links to active specs. Technical packages link to owning domain; they do not duplicate its definitions. Shared contracts have one owner.

Small repo: describe purpose, boundaries and validation here. Split only when independent domains need separate loading.

## Active changes

Link relevant [specs](docs/specs/README.md). Completed changes retain durable rationale through ADRs. No automatic deletion.

## Screenwriting

[Scene numbering](docs/specs/scene-numbering.md) adds editable Fountain numbers, insertion labels, native undo and editor/PDF margins. [ADR 0003](docs/adr/0003-scene-numbers-and-persistent-identities.md) owns portable scene identities and planning-link preservation.

[Overhead blocking plans](docs/specs/overhead-blocking-plans.md) adds TypeScript-backed local generation of editable scene plans after shot lists, with review, change flags and PDF/PNG export. Reference images guide manual placement; geometry notes guide the text model. See linked validation for evidence and limits.

Act is a macOS-only Swift app for editing UTF-8 Fountain and planning shots with offline Apple Silicon inference. Raw Fountain remains authoritative. Shot lists are separate versioned JSON files; generation never edits screenplay source.

Active specification: [Act screenwriting v1](docs/specs/screenwriting/spec.md). Formatted editing restyles per line, not per keystroke: [ADR 0001](docs/adr/0001-line-scoped-editor-styling.md). Validation: `swift test`, `scripts/build-app.sh`, and `node .galicia/check.ts`. See [README](README.md) for native checks and model setup.

[Screenplay pinch zoom](docs/specs/screenplay-zoom.md) adds window-session magnification and bottom-right controls without changing document typography or PDF output. Native regressions and visible controls pass; physical trackpad validation remains open.

[Character reference sheets](docs/specs/screenwriting/character-sheets.md) adds manually marked action names, local MLX physical extraction and explicitly approved image-agent requests. Libraries live beside the screenplay; image generation never changes Fountain source.

[Project board](docs/specs/project-board.md) defines the implemented visual project organisation follow-up; native gesture/relaunch verification remains open.

[App localisation](docs/specs/localisation.md) adds seven interface locales through native macOS language preferences; document content remains literal.

[AI editing and automation](docs/specs/ai-cli.md) adds a standalone TypeScript CLI and accessible Automation window backed by one app-owned Swift service. Managed projects live under `~/Documents/Act`. Source edits use preview, revision checks and native undo, with persistent visual review outside Fountain. [ADR 0002](docs/adr/0002-app-owned-automation.md) owns the process boundary; [validation](docs/specs/ai-cli/validation.md) records evidence and limits.

[Screenplay autocomplete](docs/specs/autocomplete.md) adds local cue, heading and transition completions through native document undo, preserving line-scoped styling.

[Shared creative context](docs/specs/shared-creative-context.md) stores portable Markdown direction in one Fountain comment, editable through the Context workspace and shared by creative generation. [ADR 0004](docs/adr/0004-shared-context-in-fountain-comments.md) owns its source-of-truth boundary.
