---
name: act-image-workflows
description: Manage Act characters, reference sheets and storyboard images through reviewed image requests, external generation and versioned imports.
---

# Characters and images in Act

Run `act schema`, select the intended document and inspect its source, characters and shots. Images require a saved managed screenplay. Use each operation's declared revision domain. Never write sidecars directly.

Create characters explicitly. Mark exact name occurrences in action paragraphs, linking the selected character. Physical extraction uses local MLX; retain evidence and do not invent appearance from status, props or missing details. Inspect extraction jobs and stale-source results before using them.

Prepare an image request with images.prepare using the explicit target, prompt and selected character reference versions. Inspect the exact prepared payload. Export with images.export for an external image tool. Export alone does not generate or transmit an image.

When the user has authorised external generation, use available image tools with the reviewed prompt and references. If images are inaccessible, request access rather than inventing their contents. Never send a whole screenplay automatically. Import a real local raster result with images.import and the original job ID; inspect freshness before attachment. Stale results need explicit review and acknowledgement. Retain earlier versions.

For Act-started generation, inspect images.agents without triggering a paid test, choose the configured agent, and submit with images.submit. Act requires native user approval of the exact prompt and references. Never bypass or approve that popup through automation. A subscription or installed executable alone does not prove image capability.

Use jobs.status and jobs.cancel as needed. Cancellation does not prove provider cancellation or prevent charges. Never automatically resubmit interrupted or uncertain requests. A paid retry needs explicit user intent and fresh payload approval. Distinguish generation, import, attachment and active-version selection in results.
