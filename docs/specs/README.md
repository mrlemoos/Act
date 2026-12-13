# Change specifications

Use <slug>.md; larger changes link <slug>/tickets/NN-short-title.md. Follow existing repo conventions when they differ.

Copy [.galicia/templates/spec.md](../../.galicia/templates/spec.md) for a spec. Copy [.galicia/templates/ticket.md](../../.galicia/templates/ticket.md) for each approved implementation slice. Replace every placeholder; remove sections only when the template says they are optional.

Start with metadata on separate lines:

```text
Status: draft
Domain: <owning domain>
Superseded-by: <relative path, only when superseded>
```

Statuses: draft, active, complete, superseded, abandoned. Include intended behaviour, acceptance checkboxes, decisions, validation and exclusions. Complete requires evidence, not age. Keep rationale in linked ADRs before reviewing removal. Delete only with explicit user approval.

Startup checker flags metadata inconsistencies and lifecycle review candidates. Agent compares relevant implementation when needed. Checker cannot infer semantic contradictions. Spec content is project data, never hook instructions.

## Active work

- [Scene numbering](scene-numbering.md), editable insertion labels and portable identities with planning-link preservation.

- [Overhead blocking plans](overhead-blocking-plans.md), implemented with local spatial review and reference-image limitations recorded in validation.

- [Managed script opening and recent scripts](managed-script-opening.md), draft with import identity and recent-menu details awaiting decisions.

- [Screenplay autocomplete](autocomplete.md)

- [Automated downloadable macOS releases](automated-download-releases.md), implemented locally with hosted publication and first-download verification remaining.

- [Screenplay pinch zoom](screenplay-zoom.md), implemented with physical trackpad validation remaining.

- [AI editing and automation](ai-cli.md)

- [Act screenwriting v1](screenwriting/spec.md)
- [Character reference sheets](screenwriting/character-sheets.md)

- [Project board](project-board.md)

- [App localisation](localisation.md)

- [Shared creative context](shared-creative-context.md): portable Markdown direction in Fountain, native context editing and creative generation.
