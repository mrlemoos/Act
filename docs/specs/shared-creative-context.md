# Shared creative context

Status: complete
Domain: Screenwriting
Owner: Leo
Related ADRs: [0004](../adr/0004-shared-context-in-fountain-comments.md)
Tickets: none

## Problem

Writers need visual direction and world rules to travel with their screenplay and apply consistently across creative generation without copying those notes into every prompt.

## Intended behaviour

The screenplay owns one Markdown context block:

```fountain
/**
# Act context
## Visual direction
Western animation with strong lines.

## World
A dusty frontier.
*/
```

Only a `/** */` comment beginning with the reserved `# Act context` heading qualifies. Ordinary comments, notes and unmarked comment blocks remain untouched. No JSON, required subsection names or metadata version is introduced. An absent or empty block adds nothing to generation prompts.

The Context workspace shows an editable Markdown draft. Apply context updates the Fountain source in one native undo step. Reload context discards the panel draft and reads current source. Draft text survives switching workspaces in the same document. Unrelated source edits are preserved; an externally edited context blocks applying an older panel draft until reload. Saving and reopening uses the existing Fountain document persistence path.

Applied context participates in character sheet generation and iteration, prepared storyboard/character image requests, native and automation shot planning, and both local blocking-generation stages. Image approvals display the combined outgoing prompt. Specific request directions override shared defaults. Extraction of physical traits remains based on marked screenplay evidence only.

Duplicate or unterminated context blocks produce visible errors. The panel rejects a literal comment terminator before changing source. Requests fail at existing combined input limits rather than silently dropping context. Metadata remains hidden from the screenplay outline, rendered screenplay and PDF.

Prepared image requests and accepted blocking plans include context in input fingerprints or snapshots. Context edits invalidate pending approvals/drafts. Native shot generation rejects changed inputs before replacing existing shots. Prior image versions and sidecars remain intact.

## Acceptance checks

- [x] Markdown round-trips through source, save/reopen and native undo/redo while unrelated text and line endings survive.
- [x] Ordinary comments and notes are excluded; duplicate or malformed marked blocks fail visibly.
- [x] Shared context reaches character images, storyboards, native/automation shot planning and both blocking stages.
- [x] Context edits make queued results stale and prevent silent replacement of current planning work.
- [x] Native Context workspace is inspected at standard and minimum window sizes in light and dark appearances.

## Decisions and contracts

[ADR 0004](../adr/0004-shared-context-in-fountain-comments.md) owns the storage rationale and boundaries. The native application follows the existing Swift implementation contract; blocking generation remains TypeScript. This change does not migrate any sidecars into Fountain or alter physical-evidence extraction.

## Test seam

Core tests exercise exact source mutations, Markdown selection, invalid comments, PDF omission and context-bearing subprocess input. Native tests exercise document undo/redo, persistence, conflicting drafts, prepared image payloads and stale image results. Blocking tests inspect both real subprocess prompt files and verify that context changes invalidate draft acceptance.

## Validation

```sh
swift test --filter 'FountainContextTests|GenerationTests|CharacterSheetTests|LocalisationTests'
swift test --filter ContextWorkspaceTests
swift test --filter imageRequestIncludesCurrentSharedContextAndContextEditsMakeItStale
swift test --filter ShotWorkspaceTests
swift test --filter BlockingPlanTests
ACT_TEST_CONTEXT_PREVIEW_DIRECTORY=/private/tmp/act-context-preview swift test --filter ContextWorkspaceTests
cd CLI
bun test src/blocking/model.test.ts
bun run typecheck
```

Verified locally on 2026-12-07:

- Core context, generation, character and localisation regressions: 48 XCTest cases, four explicitly gated integration cases skipped, no failures. Nine additional planning/board localisation tests passed.
- Native Context tests passed save/reopen, undo/redo and draft conflict checks. Light 1100-point and dark 820-point workspace renders were inspected, including visible Apply/Reload controls.
- Image request tests passed combined-prompt inclusion, context-change staleness and approval-before-execution. Six native shot-workspace regressions passed.
- Isolated native blocking integration passed through the real compiled helper and both context-bearing model prompt files. Ten TypeScript blocking tests and `bun run typecheck` passed.
- `zsh scripts/build-app.sh` produced `.build/Act.app`; `git diff --check` and `node .galicia/check.ts` passed. Galicia reports metadata review signals only.

The combined native run did not produce a complete result; native blocking, image and shot suites passed separately. Actual paid image generation and real local model output remain unverified. The local bundle was not installed or published.

## Exclusions

- Migrating character marks, shot lists, generated images or scene identities into Fountain.
- Automatic rewriting of per-character or per-shot prompts when context changes.
- Unapproved external generation, tool installation or account changes.

## Unresolved decisions

- None for the approved scope.


### Native typing regression, 2026-12-07

The installed Context field focused but rejected typing. A real `ActWindowController` reproduction failed on the first insertion with `NSUndoManager ... must begin a group before registering undo`. Earlier preview and document-method tests did not attach the editor to the document's explicit-group undo manager and missed this failure.

Context and character prompt inputs now use the same explicit native undo-grouping implementation as the screenplay editor. Draft bindings participate in that group so Undo and Redo restore both visible text and the pending model value. Applying context remains a separate source transaction.

`swift test --no-parallel --filter 'NativeEditorTests|LineStylingTests|CharacterWorkspaceTests|ContextWorkspaceTests'` passed 42 native cases, including document-window typing, draft Undo/Redo, character-prompt typing and unchanged screenplay source. Future text-input regressions must attach the real document window and exercise native insertion; screenshots alone do not prove editability.


The scoped source snapshot passed 41 native cases; the working tree passed 42, including an unrelated local regression. Both release builds passed. The installed `/Applications/Act.app` matches the scoped release and passes strict signature verification; the local `.build/Act.app` also contains the fix while retaining unrelated working-tree changes.

Live verification in a disposable Untitled document confirmed keyboard input appears, Apply enables, Command-Z removes typed input and Command-Shift-Z restores it. REMORA was reopened after restart. No live verification prompt was applied to REMORA.
