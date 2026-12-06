# 0004. Shared creative context in Fountain comments

Status: accepted
Date: 2026-12-06
Deciders: Leo

## Context

Character sheets, storyboards, shot planning and blocking need consistent creative direction, such as a Western animation style with strong lines. Leo requested that shared context travel in the Fountain file because that file is the source of truth. He rejected JSON and explicit metadata versioning in favour of Markdown inside a comment block. Existing shot lists, character marks and generated image history already have separate persistence contracts.

## Decision

Store shared creative context as free-form Markdown in one `/** */` comment whose first non-blank content line is `# Act context`. The marker distinguishes this context from ordinary comments; headings beneath it are writer-defined, without a required schema or version field.

A Context workspace edits this same block through the document's native source mutation and undo. Applying a panel draft changes only the marked block. Source edits remain authoritative. Conflicting drafts, duplicate marked blocks and unterminated marked comments require correction rather than silently selecting or replacing content.

Character image requests, storyboard requests, local shot planning and both blocking-generation stages consume the current applied context. Specific request directions override shared creative defaults. Context does not override output contracts, establish physical screenplay evidence, or authorise tool execution. Physical-trait extraction continues to use only marked screenplay evidence.

Images and planning jobs retain outgoing context snapshots for provenance and detect context changes before accepting queued results. These snapshots are not another editable source of truth. Existing character marks, shot lists, image history and scene identities remain in their current sidecars.

## Alternatives

### JSON with a metadata version

Rejected by Leo. These are human-authored creative notes, and neither a fixed field schema nor a version number is needed to interpret their Markdown content.

### Separate context file or app preference

Would separate creative direction from the screenplay when it is copied or opened elsewhere. Leo explicitly chose the Fountain file as its portable source of truth.

### Treat every comment as context

Would transmit unrelated notes and discarded screenplay passages. The reserved heading makes inclusion explicit.

## Consequences

- Shared direction travels with the screenplay and remains editable in other text editors.
- Standard Fountain comment handling excludes the block from screenplay presentation and PDF output.
- A literal `*/` cannot be stored inside the block; the panel rejects it before mutating source.
- Large contexts remain subject to each generation path's existing input limits. No silent truncation occurs.
- Changing shared context makes pending creative results stale without deleting prior assets.

## Evidence

- Leo's 2026-12-06 discussion approved Markdown comments, the reserved heading, all four creative consumers and a Context panel with native undo. “confirmed. implement this.” authorised implementation.
- [Fountain comment presentation](../../Sources/ActCore/Fountain.swift) already hides boneyards without normalising raw source.
- [App-owned source contract](0002-app-owned-automation.md) keeps unsaved document state authoritative.

## Linked specs

- [Shared creative context](../specs/shared-creative-context.md)
