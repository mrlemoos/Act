# Domain language

Define business concepts, not frameworks, libraries or implementation types. One authoritative definition per term. Root glossary links domain-owned glossaries when needed.

| Term | Meaning | Example | Distinction |
|---|---|---|---|
| Screenplay | Authoritative UTF-8 Fountain source edited by the writer | FirstLight.fountain | AI planning never rewrites it |
| Scene anchor | Stored persistent scene identity and source fingerprint used to associate planned shots | A saved scene ID plus its text hash | A changed or missing scene requires review; the visible number does not define identity |
| Scene number | Editable label stored in a Fountain heading suffix | `#12A#` for an inserted scene | A production reference, distinct from persistent scene identity |
| Persistent scene identity | Saved scene ID carried in the screenplay's `.scenes.json` sidecar | Existing shots retain their scene ID after renumbering | Ambiguous external edits require explicit relinking |
| Shared creative context | Writer-authored Markdown direction in the screenplay's marked Act context comment | Western animation with strong lines | Shared defaults for creative generation, distinct from physical screenplay evidence |
| Shot list | Separate editable planning document linked to screenplay scenes | FirstLight.shots.json | Not embedded into Fountain source |
| Character mark | Explicitly selected name occurrence inside an action paragraph, linked to a character and colour | ORLEANS highlighted in his introduction | Does not automatically mark other occurrences or change Fountain |
| Action paragraph | Contiguous Fountain action lines containing a marked name, bounded by blank lines or another element type | A physical introduction split across two lines | Dialogue and adjacent paragraphs are excluded |
| Character reference sheet | Generated visual reference with front, profile, back and expressions | ORLEANS turnaround and expressions | An image asset, distinct from a written profile or inference model |
| Physical evidence | Exact phrase supporting a locally extracted physical detail | calloused fingers | Status, props and unspecified appearance are not physical facts |
| Managed project | Folder containing screenplays and their planning assets beneath `~/Documents/Act` | `First Light/Draft.fountain` | Separate from the visual `.actboard` organisation document |
| Edit batch | Reviewed set of exact source changes applied together against one document revision | Replace an action and move another paragraph | One native undo step; planning metadata is separate |
| AI review history | Persistent before/after records for automated screenplay edits | A removed paragraph and its former location | Survives relaunch outside Fountain; native undo need not survive |
| Storyboard image | Versioned raster image linked to a shot-list entry | A wide frame of the courtyard | Separate from shot text and character reference sheets |
| Image request | Prepared description, selected references and intended image target | A reviewed shot prompt with two character sheets | Preparation/export does not itself transmit or generate an image |
| Overhead blocking plan | Editable scene geography with selectable shot overlays for actors, camera positions, framing and movement | A kitchen plan showing the camera for a medium shot | An overhead camera plot, distinct from a storyboard image; inferred geography requires review |

Record ambiguity as unresolved. Agree meaning before updating contracts or acceptance checks. Use these terms consistently in code, specs, tickets and ADRs.
