---
name: act-shot-planning
description: Create and revise scene-anchored shot lists in Act while preserving screenplay source, existing shots and image history.
---

# Plan shots in Act

Discover the current contract using `act schema`. Select the intended live document, read its current scene source and inspect `act shots list --document ID`. Use the returned shotRevision for shot mutations, not the screenplay's source revision.

Ground shots in action lines and scene geography. Describe framing, action, camera movement and rationale. Distinguish inferred staging from explicit source details. Preserve character positions, screen direction and continuity between shots. Ask about consequential missing geography rather than asserting it as fact.

Use shots.add, shots.update and shots.remove through the CLI or Automation window. Change only requested fields and scenes. Never edit planning JSON or Fountain directly.

For offline generation, start shots.generate for the explicit scene and inspect the returned job using jobs.status. Existing shots remain until explicit shots.apply. Inspect the proposed result before replacement. If source or planning changed, refresh and reconcile rather than overwriting newer work. Keep stable mutation request IDs and reconcile uncertain outcomes.

Shot lists are separate from storyboard images and overhead blocking plans. The wire API does not expose board or blocking-plan operations; use supported native controls when those are requested. Shot removal does not authorise deleting retained image history.
