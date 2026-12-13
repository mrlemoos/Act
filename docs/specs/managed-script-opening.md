# Managed script opening and recent scripts

Status: active
Domain: Screenwriting
Owner: Leo Lemos
Related ADRs: [0002. App-owned automation](../adr/0002-app-owned-automation.md)
Tickets: none

## Problem

Automation can edit only managed projects beneath `~/Documents/Act`. Its import operations already copy screenplays and linked assets while preserving originals. Ordinary native opening still reads the selected file directly, so a writer can open a script that automation cannot edit.

The File menu exposes Open but has no recent-script menu. Writers need to return to their working copies without finding the original again.

## Intended behaviour

Opening an external screenplay first copies it into a managed project beneath `~/Documents/Act`, then opens the managed copy. The original remains unchanged. A successful open leaves the editor and automation referring to the same managed screenplay, including its current unsaved state.

Apply this rule consistently to the Open panel, Finder open requests, recent-script selection and screenplay links opened from a project board. Opening a screenplay already within the managed root uses that screenplay directly, without making another copy. An already-open managed screenplay reuses its document and preserves unsaved edits.

Copy the screenplay and its linked planning assets using the existing import contracts. Preserve relative references and separate screenplay metadata. Validate the destination before exposing an editable document. Import or validation failure presents an actionable error and never falls back to editing the external original. Failed imports do not enter recent scripts.

Add a recent-script submenu to File. Successful screenplay opens record the managed working path. Selecting an entry opens that working copy. Recent entries survive relaunch and do not accumulate duplicates for the same working copy. A missing or inaccessible copy produces an actionable error; it never silently opens the original instead.

## Acceptance checks

- [ ] Open an external Fountain screenplay through the Open panel. The visible document points beneath `~/Documents/Act`; saving manual or approved AI edits changes the copy and leaves the original bytes unchanged.
- [ ] Open the same external screenplay through Finder and a project-board link. Each route obeys the same managed-copy rule.
- [ ] Import a screenplay with linked planning assets. The working copy retains its associations without writing to the original assets.
- [ ] Open a managed screenplay and reopen an already-open managed screenplay. Neither operation creates another copy or discards unsaved writing.
- [ ] Refuse a destination collision or a resolved path escaping the managed root. Preserve existing files and report the failure without opening the original.
- [ ] Exercise unreadable source, invalid screenplay bytes and failed destination writes. No editable external document or successful recent entry results.
- [ ] Open the recent-script submenu after successful opens and after relaunch. Entries identify managed scripts and selecting one opens the expected working copy.
- [ ] Repeatedly open one managed script. Only one recent entry represents it.
- [ ] Select a missing or inaccessible recent copy. Report the problem without substituting or reimporting the original.
- [ ] Open a copied script, make an unsaved manual edit and inspect it through automation. Automation observes that same document revision; approved edits retain existing native undo and review behaviour.

## Decisions and contracts

The requested `Act/` folder means the existing managed root, `~/Documents/Act`, as defined in [domain language](../Language.md). This interpretation reuses the current project boundary and remains subject to confirmation if a different folder was intended.

This specification extends ordinary native screenplay opening. It replaces only the statement in [AI editing and automation](ai-cli.md) that changing native opening was not agreed. Existing automation approval, revision, undo and app-owned mutation contracts remain applicable. Making a copy does not authorise an agent to bypass them through direct filesystem writes.

Existing imports reject collisions, preserve originals and check resolved paths. Native opening must retain those guarantees. Repeated opening of an external source needs an explicit identity policy before implementation; a matching filename alone cannot establish that two files are the same screenplay.

The copy is the working screenplay. There is no automatic synchronisation back to its external source.

## Test seam

Approved by Leo on 2026-11-26: use the existing native `ActAppTests` seam around `ActDocumentController` with temporary source and managed directories. Exercise actual copy/open handling, backing document URLs, recent entries and save behaviour. Reuse the automation service integration seam to prove that the opened copy is editable through the same document state.

Prior art:

- `Tests/ActAppTests/NativeDocumentTests.swift` checks native saves and external-change conflicts.
- `Tests/ActAppTests/AutomationTests.swift`, particularly `importPreservesOriginalsAndRejectsCollisionsAndEscapingPaths`, checks managed import safety.
- `Sources/Act/FountainDocument.swift` owns native document creation and the Open panel.
- `Sources/Act/ActMain.swift` owns Finder open requests and the File menu.

Visible native verification must cover menu selection, Finder opening, window identity and relaunch persistence. Hidden-window tests alone cannot prove those interactions.

## Validation

```sh
swift test --no-parallel
scripts/build-app.sh
node .galicia/check.ts
```

Before completion, record automated results and native interaction evidence for each acceptance outcome. This draft contains no implementation or validation claim.

## Exclusions

- Synchronising changes back to external originals.
- Relaxing automation review, revision or managed-root restrictions.
- Changing `.actboard` document storage merely because a screenplay link is opened.
- Deleting originals or existing managed projects.

## Unresolved decisions

- Leo: confirm reuse of `~/Documents/Act` as the requested root if a different `Act/` folder was intended.
- Leo: choose destination project selection for native imports. Recommendation: reuse an established source-to-copy association; on first import, offer a managed project destination.
- Leo: choose repeated external-source handling, including sources changed since import. Recommendation: reopen the established working copy and require an explicit separate import for a new version. Never overwrite working edits.
- Leo: settle recent-menu label, ordering, entry limit, clear-list action and handling of legacy external recent entries. Recommendation: `File > Open Recent`, most recently opened first, with managed paths and enough project context to distinguish duplicate titles.
- Leo: settle untitled documents and Save As destinations. Recommendation: first-save into the managed root so new scripts meet the same AI-editing boundary. Explicit export can produce an external copy without switching the working document.
- Leo: settle transfer of already-open external documents with unsaved edits. Recommendation: preserve live document contents and undo before switching to the managed copy; never silently import stale disk bytes.

These decisions block implementation readiness, not recording the requested behaviour. If persistent source-to-copy identity requires a new durable storage contract, recommend a focused ADR and an authorised small-model review of identity, collisions and recovery before implementation. No review agent has been spawned.
