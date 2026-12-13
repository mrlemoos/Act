---
name: act-automation
description: Discover and operate the Act macOS screenwriting app, managed projects and live documents through its CLI or Automation window.
---

# Act automation

Use Act's app-owned service for live writing, including unsaved changes. Never replace Fountain or sidecar files directly.

Find the bundled CLI at `/Applications/Act.app/Contents/Helpers/act`, or use `act` if installed. For another app location, use its `Contents/Helpers/act`. Run `act schema` for current operations and parameter schemas. CLI output is JSON; check `ok` and errors before continuing.

Run `act documents list` and explicitly select the intended document ID. Never infer an edit target from window focus. Inspect current revisions with `act documents inspect --document ID` and source with `act source read --document ID`.

Automation mutations require a managed project beneath `~/Documents/Act`. Create or import using the current schema. Imports preserve originals and fail on collisions. Use absolute paths in JSON; a literal tilde is not expanded. Images require a saved screenplay.

For computer use without a terminal, open Act > Automation and submit the same versioned requests through its labelled controls. Inspect results there. If neither local execution nor computer use is available, explain the limitation rather than pretending to have operated Act.

Use stable request IDs for mutations. If interrupted after submission or given `uncertain_outcome`, inspect state and reconcile using the same request ID and payload. Never automatically repeat a mutation with a new ID. Report successful mutation separately from confirmed persistence. Never clear review history without an explicit user request.

Use act-screenplay-editing for source changes, act-shot-planning for shot lists, and act-image-workflows for characters and storyboard images.
