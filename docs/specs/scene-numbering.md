# Scene numbering

Status: complete
Domain: Screenwriting
Owner: Leo Lemos
Related ADRs: [Scene numbers and persistent identities](../adr/0003-scene-numbers-and-persistent-identities.md)
Tickets: None. Implemented as one local feature.

## Problem

Writers need numbered scenes, editable letter suffixes for inserted scenes, and a deliberate way to renumber a draft. The previous parser derived scene IDs from mutable numbers; adding numbers could detach existing shots and planning assets.

## Intended behaviour

Use the screenplay toolbar's View and export menu to choose Number scenes or Scene numbers. The latter lists editable numbers and a separately confirmed Renumber all action. Numbered headings expose clickable number controls in the formatted editor. Fountain source mode retains literal suffixes such as `#12A#`.

Initial numbering is sequential from 1. Number scenes preserves valid existing labels and fills unnumbered headings. Automatic labels start only after numbering is enabled and a new heading is committed. Moving and deleting scenes preserve other labels. Insertions use `12A`, `12B`, `12AA` between `12A` and `12B`, `0A` before scene 1, and the next integer after the final scene. Where there is no available label, or a proposed label is already used, numbering stops with an actionable error instead of changing neighbours.

Edited labels accept positive integers with uppercase ASCII suffixes, plus `0A`-style insertions. Lowercase input normalises to uppercase. Leading zeros, punctuation, empty labels and integer overflow are rejected. Existing duplicate or unsupported labels block automatic numbering until repaired; confirmed Renumber all repairs them. A manual edit can repair one label while leaving other unsupported labels untouched.

Numbering is one native undo step, including the numbering-enabled state. Shot IDs and storyboard histories remain intact. Current shot anchors can refresh across number-only changes; already stale anchors retain their warning. Character marks are rebased through individual heading edits. The outline and shot picker show numbers without Fountain delimiters. PDF output places numbers in both margins beside the first line of each heading.

The portable companion file is `<screenplay>.scenes.json`, version 1. It records active scene IDs, a source fingerprint and scene records containing IDs, headings, canonical scene fingerprints and recognised number-only fingerprints. Initial IDs adopt existing parser IDs to preserve legacy planning. New identities use UUIDs. Existing scene IDs never change merely because numbers change.

Unchanged sources reopen using their saved active-ID order. Unique canonical scene text and unique active headings recover safe external edits. Live edits additionally use unchanged heading positions outside the edit span. Ambiguous changes retain missing identities for explicit relinking in Scene numbers. Relinking cannot displace a scene that already has shots, and does not acknowledge stale scene content. Missing identities referenced by a loaded shot list must be relinked before numbering. No missing identity file or collision is silently guessed.

The identity sidecar participates in managed project/document import and native Save As. Number-only fingerprint history allows a separately saved, closed shot list to recover current anchors when opened later. Board scene cards resolve the same identities. Sidecar conflicts and corrupt manifests block numbering rather than overwriting metadata. Source and companion files are individually atomic, not an atomic multi-file transaction; a companion write failure after the source save explicitly reports partial save and retains live state for retry.

## Acceptance checks

- [x] Initial and insertion numbering preserve other text, Unicode, heading comments and CRLF line endings.
- [x] Manual edits normalise case, reject duplicate/invalid labels and preserve neighbouring labels.
- [x] Native undo/redo restores numbering, source, identities, current anchors and character marks without deleting later shot edits.
- [x] Numbered scenes render in editor/PDF margins without literal Fountain number markers in formatted headings.
- [x] Save/reopen and managed imports preserve persistent IDs; external metadata conflicts leave source unchanged when detected before save.
- [x] Closed shot-list recovery retains stale warnings and original shot IDs.
- [x] Stored storyboard versions and active selections survive number edits.
- [x] Explicit missing-sidecar relinking preserves orphaned planning and stale-content warnings.
- [x] Packaged local app built, signed and opened with an isolated review screenplay.

## Decisions and contracts

See [ADR 0003](../adr/0003-scene-numbers-and-persistent-identities.md). Swift owns native source, undo, identity resolution and PDF/editor integration. The TypeScript-owned automation contract exposes `scenes.number`, `scenes.edit-number`, `scenes.renumber` and `scenes.relink`. All require an explicit document ID and current source revision. Renumber requires `confirm: true`. `source.read` returns the persistent ID and separate number for each scene.

Changing labels never changes shot UUIDs or rewrites stored image histories. Native saves check the companion baseline before replacing source. Number-only anchor migration requires a recognised fingerprint, never merely a matching number.

## Test seam

Core tests exercise source-preserving plans, grammar, identity resolution and PDF layout. Native document tests exercise the real undo manager, character marks, shots, save/reopen, conflict handling and margin controls. Automation tests exercise revision-checked numbering, real storyboard histories and managed import through the app-owned service. CLI tests preserve literal labels and stable IDs across argument parsing.

## Validation

```sh
zsh scripts/build-cli.sh
ACT_NUMBERING_PROOF_DIRECTORY=/tmp/ActSceneNumberingProof swift test --no-parallel
bun run --cwd CLI typecheck
bun test --cwd CLI
bun CLI/contract.ts --check
scripts/build-app.sh
node .galicia/check.ts
```

Full native suite passed locally before the final additional recovery/image assertions: 83 XCTest cases, three optional real-model checks skipped, 71 core Swift Testing cases and 113 native Swift Testing cases. Final targeted verification passed 13 core cases and 22 native automation/document cases, including image-version preservation and explicit missing-sidecar recovery. CLI checks passed with 54 tests. Typechecking, generated-contract checks, Galicia metadata review and whitespace checks passed.

Commit-scoped verification exported HEAD plus only the staged scene-numbering patch, excluding unrelated workspace changes. After building its required CLI/blocking helpers, this isolated snapshot passed all 83 XCTest cases with the same three optional skips, 71 core Swift Testing cases, 113 native Swift Testing cases, CLI typechecking and 37 CLI tests. Generated-contract and whitespace checks passed. The baseline metadata checker still flags a pre-existing completed overhead-blocking spec; that record was preserved.

The signed local build is `.build/Act.app`. Its actual bundled CLI created and saved an isolated screenplay at `/tmp/ActSceneNumberingPreview/Projects/Scene numbering review/Review.fountain`. Revision-checked scene numbering, manual editing and automatic insertion through native edit preview/apply produced exactly `1`, `1A`, `1AA`, `1B`, `2`. Persistent scene IDs and the identity sidecar were returned by the running packaged app. LaunchServices accepted opening that local review document. The installed `/Applications/Act.app` and actual REMORA drafts were not replaced or numbered.

Editor and PDF artifacts were visually inspected in `/tmp/ActSceneNumberingProof`. The desktop inspection tool failed with an expired continuation, so live mouse/keyboard interaction with the packaged popup remains unverified. Native tests verify editable number button targets, hidden formatted markers, source transactions, undo, persistence and actual app-service flows. The existing suite's review-gutter assertion now selects review buttons specifically, since scene-number controls share the editor view.

## Exclusions

- Releasing or replacing the installed application. Leo subsequently authorised committing and pushing this feature after local review.
- Renumbering the user's actual REMORA draft without a separate action in the app.
- Running paid image providers or optional real-model inference.
- Automatically resolving ambiguous external edits or clearing planning/review history.

## Unresolved decisions

None.
