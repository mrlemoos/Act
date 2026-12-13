---
name: act-screenplay-editing
description: Edit Fountain screenplay text in Act using exact source anchors, revision-checked previews, native undo and visible change review.
---

# Edit a screenplay in Act

Use Act's CLI or Automation window, never direct file writes. Discover commands with `act schema`. Find the intended live document using `act documents list`, inspect its current source revision, and read source and scene IDs with `act source read --document ID`. Unsaved writing is authoritative.

Build insert, replace, remove or move operations from the exact current source and schema. Use explicit scene IDs and unambiguous anchors. Preserve untouched text and line endings. Do not guess matches, silently choose the first duplicate, or implement a move as unrelated deletion and insertion.

Submit `act edits preview --document ID --revision REVISION --json @edits.json`. Inspect the returned changes. Apply the returned preview ID with the same expected revision and a stable request ID. A stale revision requires rereading and preparing a new preview; never force it through. A batch applies atomically as one native undo step.

Act shows changes in its review popup and inline markers. Do not accept, dismiss, clear or revert review history unless requested. Reversion must use Act's conflict checks so later writing survives. Do not steal focus or navigate the writer to changes unless requested.

Check result persistence independently of application success. After an uncertain outcome, reconcile current state and the original request ID instead of creating a duplicate mutation.
