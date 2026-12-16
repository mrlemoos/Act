// JavaScriptCore evaluates this TypeScript file directly.
function renderShotMarkdown(documentJSON = "") {
    const { anchors, shots } = JSON.parse(documentJSON);
    const inline = (value = "") => value.replace(/\s+/gu, " ").trim()
        .replace(/[&<>]/gu, character => {
            if (character === "&") return "&amp;";
            return character === "<" ? "&lt;" : "&gt;";
        })
        .replace(/[\\`*_{}\[\]#|]/gu, "\\$&");

    const sections = [];
    for (const { id, heading } of anchors) {
        const entries = [];
        for (const { sceneID, framing, cameraMovement, title, action, rationale } of shots) {
            if (sceneID !== id) continue;

            const size = framing.trim();
            const movement = cameraMovement.trim();
            const stationary = /^(?:static|locked[- ]off|fixed|none)[.!]?$/iu.test(movement);
            const prefix = [size, stationary ? "" : movement].filter(Boolean).join(" ") || movement || "Shot";
            const heading = inline(title ?? "") || `Shot ${entries.length + 1}`;
            const details = [action.trim(), rationale.trim()].filter(Boolean);
            const paragraph = inline([...new Set(details)].join(" "));
            entries.push(`## ${inline(prefix)}\n\n### ${heading}` + (paragraph ? `\n\n${paragraph}` : ""));
        }
        if (entries.length) sections.push(`# ${inline(heading)}\n\n${entries.join("\n\n")}`);
    }
    return sections.length ? sections.join("\n\n") + "\n" : "";
}
