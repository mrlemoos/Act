# 0003. Scene numbers and persistent identities

Status: accepted
Date: 2026-12-06
Deciders: Leo Lemos

## Context

Writers need sequential scene numbers and editable insertion labels without changing established numbers throughout a screenplay. Fountain remains authoritative for screenplay text. Existing planning assets must remain attached when numbers change.

The current parser derives scene identity from the number when present, otherwise the heading, with an occurrence index. Assigning or changing a number therefore changes scene identity. Shot anchors also fingerprint the complete scene text, including its heading. A source-only numbering change cannot preserve links under that contract.

## Decision

Persist scene identities independently of mutable scene numbers. Numbering and renumbering must preserve existing shot and image associations. Leo explicitly accepted the additional migration work after an authorised read-only Luna review identified the existing identity dependency.

Store visible numbers in authoritative Fountain heading suffixes such as `#12A#`. Present numbers beside headings in the editor and in PDF output. Provide a Number scenes command, editable number controls beside headings, and a separately confirmed Renumber all action.

Initial numbering is sequential. Once numbering is enabled, inserted scenes receive labels while existing numbers remain unchanged. Moving or deleting scenes never renumbers other scenes. Defaults are `12A`, `12B` after scene 12, `0A` before scene 1, `12AA` between `12A` and `12B`, and the next integer after the final scene. Number controls reject duplicate labels. Each numbering action supports native undo.

Store persistent scene identities in a portable sidecar beside the Fountain file. Ambiguous external edits require explicit relinking instead of guessed associations. The exact sidecar schema and legacy migration algorithm remain implementation design work.

Edited labels accept positive integers with uppercase alphabetic suffixes and zero-prefixed insertion labels such as `0A`. Normalise lowercase suffixes to uppercase and reject leading zeros. Existing duplicate or unsupported labels block automatic numbering until corrected; confirmed Renumber all can repair them. Exact duplicate labels cannot be committed through the number controls.

Leo authorised necessary Swift changes for the native editor, undo and PDF integration alongside TypeScript tooling, as an explicit exception to the general TypeScript-only instruction. Leo subsequently confirmed the shared understanding and explicitly authorised implementation on 2026-12-06.

## Alternatives

### Derive identity from scene number

Rejected because assigning or changing a number changes the identity used by existing planning links.

### Renumber all scenes automatically after insertion

Rejected because established scene references must remain stable. Full renumbering requires an explicit confirmed action.

### Display-only numbers

Rejected because the agreed behaviour stores numbers in Fountain for compatibility and includes them in PDF output.

## Consequences

- Identity migration must preserve planning associations, including across undo, save and reopen.
- Number-only changes must not silently acknowledge unrelated stale planning content.
- Persistent identity requires a defined legacy migration and unambiguous recovery behaviour. Ambiguous links must not be guessed.
- The identity sidecar must travel with the screenplay and its planning assets during Act project import and export. External copies missing that sidecar require recovery, not an assumption of continuity.
- Validation will cover numbering, native undo, planning links, save/reopen and PDF output. Agreed delivery is local review without committing.

## Evidence

- Leo's affirmative answers to interview decisions 1–13 on 2026-12-06 establish the accepted product behaviour, portable identity sidecar, label validation, and necessary Swift exception.
- Authorised Luna read-only review on 2026-12-06 identified the identity and fingerprint dependencies and display limitations. This is inspection evidence, not implementation validation.
- [Fountain parsing and identity](../../Sources/ActCore/Fountain.swift).
- [Shot anchor identity and fingerprint validation](../../Sources/ActCore/ShotList.swift).
- [App-owned automation](0002-app-owned-automation.md) establishes document ownership and native mutation boundaries.

## Linked specs

- [Scene numbering](../specs/scene-numbering.md).
