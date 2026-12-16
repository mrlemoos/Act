// JavaScriptCore evaluates this TypeScript file directly.
function renderShotMarkdown(documentJSON = "") {
    const { anchors, shots } = JSON.parse(documentJSON);
    const inline = (value = "") => value.replace(/\s+/gu, " ").trim()
        .replace(/[&<>]/gu, character => {
            if (character === "&") return "&amp;";
            return character === "<" ? "&lt;" : "&gt;";
        })
        .replace(/[\\`*_{}\[\]#|]/gu, "\\$&");

    const sections = ["# Shots"];
    for (const { id, heading } of anchors) {
        const entries = [];
        for (const { sceneID, framing, cameraMovement, action, rationale } of shots) {
            if (sceneID !== id) continue;

            const size = framing.trim();
            const movement = cameraMovement.trim();
            const stationary = /^(?:static|locked[- ]off|fixed|none)[.!]?$/iu.test(movement);
            const prefix = [size, stationary ? "" : movement].filter(Boolean).join(" ") || movement || "Shot";
            const marker = `${entries.length + 1}. `;
            const note = rationale.trim();
            const notes = note && note !== action.trim() ? `\n\n${" ".repeat(marker.length)}${inline(note)}` : "";
            entries.push(`${marker}**${inline(prefix)}**. ${inline(action)}`.trimEnd() + notes);
        }
        if (entries.length) sections.push(`## ${inline(heading)}\n\n${entries.join("\n")}`);
    }
    return sections.join("\n\n") + "\n";
}
