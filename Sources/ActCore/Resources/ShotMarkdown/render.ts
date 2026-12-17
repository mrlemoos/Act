// JavaScriptCore evaluates this TypeScript file directly.
function escapeShotMarkdown(value = "") {
    return value.replace(/\s+/gu, " ")
        .replace(/[&<>]/gu, character => {
            if (character === "&") return "&amp;";
            return character === "<" ? "&lt;" : "&gt;";
        })
        .replace(/[\\`*_{}\[\]#|]/gu, "\\$&");
}

function shotInline(value = "") {
    return escapeShotMarkdown(value.trim());
}

function shotProse(value = "") {
    return value.split(/(\*{1,3}[^*\s](?:[^*]*[^*\s])?\*{1,3})/gu)
        .map((part, index) => {
            if (index % 2 === 0) return escapeShotMarkdown(part);
            const emphasis = /^(\*{1,3})([^*]+)\1$/u.exec(part);
            if (!emphasis) return escapeShotMarkdown(part);
            const [, mark, content] = emphasis;
            return mark + shotInline(content) + mark;
        })
        .join("").trim();
}

function shotType(framing = "", cameraMovement = "") {
    const size = framing.trim();
    const movement = cameraMovement.trim();
    const stationary = /^(?:static|locked[- ]off|fixed|none)[.!]?$/iu.test(movement);
    return [size, stationary ? "" : movement].filter(Boolean).join(" ") || movement || "Shot";
}

function shotDescription(action = "", rationale = "", markdownDescription = null) {
    return markdownDescription ?? shotProse([...new Set([action.trim(), rationale.trim()].filter(Boolean))].join(" "));
}

function renderShotMarkdown(documentJSON = "", editing = false) {
    const { anchors, shots } = JSON.parse(documentJSON);
    const marker = (kind = "", id = "") => editing ? ` <!-- act-${kind}:${encodeURIComponent(id)} -->` : "";
    const sections = [];
    for (const { id, heading, markdownNotes } of anchors) {
        const entries = [];
        for (const shot of shots) {
            if (shot.sceneID !== id) continue;

            const prefix = shotProse(shotType(shot.framing, shot.cameraMovement));
            const title = shotProse(shot.title ?? "") || `Shot ${entries.length + 1}`;
            const paragraph = shotDescription(shot.action, shot.rationale, shot.markdownDescription);
            entries.push(`## ${prefix}${marker("shot", shot.id)}\n\n### ${title}` + (paragraph ? `\n\n${paragraph}` : ""));
        }
        const sceneHeading = `# ${shotProse(heading)}${marker("scene", id)}`;
        sections.push([sceneHeading, markdownNotes, ...entries].filter(Boolean).join("\n\n"));
    }
    return sections.length ? sections.join("\n\n") + "\n" : "";
}

function applyShotMarkdown(markdown = "", documentJSON = "", sceneJSON = "", newIDsJSON = "[]") {
    const document = JSON.parse(documentJSON);
    if (markdown.trim() === renderShotMarkdown(documentJSON, true).trim()) {
        return JSON.stringify({ document });
    }
    const availableScenes = new Map(JSON.parse(sceneJSON).map(scene => [scene.id, scene]));
    for (const anchor of document.anchors) availableScenes.set(anchor.id, anchor);
    const oldShots = new Map();
    const sceneCounts = new Map();
    for (const shot of document.shots) {
        const ordinal = (sceneCounts.get(shot.sceneID) ?? 0) + 1;
        sceneCounts.set(shot.sceneID, ordinal);
        oldShots.set(shot.id, { shot, title: shot.title?.trim() || `Shot ${ordinal}` });
    }
    const newIDs = JSON.parse(newIDsJSON);
    const anchors = [];
    const shots = [];
    const usedScenes = new Set();
    const usedShots = new Set();

    const decode = (value = "") => value.replace(/\\([\\`*_{}\[\]#|])/gu, "$1")
        .replace(/&(amp|lt|gt);/gu, (_, entity) => entity === "amp" ? "&" : entity === "lt" ? "<" : ">");
    const splitMarker = (value = "", kind = "") => {
        const match = /^(.*?)\s+<!-- act-(scene|shot):([^\s]+) -->$/u.exec(value);
        if (!match) return { text: decode(value.trim()), id: undefined };
        if (match[2] !== kind) throw new Error("The heading has the wrong Act identifier.");
        return { text: decode(match[1].trim()), id: decodeURIComponent(match[3]) };
    };

    let scene = null;
    let pending = null;
    let notes = [];
    let sceneHasShots = false;
    let lineNumber = 0;
    const finishNotes = () => {
        if (!scene) return;
        const paragraph = notes.join("\n").trim();
        if (paragraph) scene.markdownNotes = paragraph;
        else delete scene.markdownNotes;
    };
    const finish = () => {
        if (!pending) return;
        const { type, title, body, original } = pending;
        if (!title) throw new Error("Add a ### title below each ## shot type.");
        const paragraph = body.join("\n").trim();
        const shot = original ? { ...original, sceneID: scene.id } : {
            id: newIDs.shift(), sceneID: scene.id, framing: type, cameraMovement: "", action: "", rationale: ""
        };
        if (!shot.id) throw new Error("The shot list contains too many new shots.");
        if (!original || type !== shotType(original.framing, original.cameraMovement)) {
            const suffix = original?.cameraMovement?.trim() ?? "";
            const keepsMovement = suffix && type.endsWith(" " + suffix);
            shot.framing = keepsMovement ? type.slice(0, -suffix.length).trimEnd() : type;
            shot.cameraMovement = keepsMovement ? original.cameraMovement : "";
        }
        if (!original || title !== (original.title?.trim() || pending.originalTitle)) shot.title = title;
        if (!original || paragraph !== shotDescription(original.action, original.rationale, original.markdownDescription)) {
            shot.action = paragraph;
            shot.rationale = "";
            shot.markdownDescription = paragraph;
        }
        shots.push(shot);
        pending = null;
    };

    try {
        for (const line of markdown.split(/\r\n|\n|\r/u)) {
            lineNumber++;
            const heading = /^(#{1,3})[ \t]+(.+?)\s*$/u.exec(line);
            if (!heading) {
                if (pending?.title) pending.body.push(line);
                else if (scene && !pending && !sceneHasShots) notes.push(line);
                else if (line.trim()) throw new Error("Place text below a # scene heading or ### shot title.");
                continue;
            }
            const [, level, value] = heading;
            if (level === "#") {
                finish();
                finishNotes();
                notes = [];
                sceneHasShots = false;
                const { text, id } = splitMarker(value, "scene");
                const matches = [...availableScenes.values()].filter(anchor => anchor.heading.trim() === text);
                const anchor = id ? availableScenes.get(id) : matches.length === 1 ? matches[0] : undefined;
                if (!anchor || !text || usedScenes.has(anchor.id)) throw new Error("Use a unique screenplay scene or keep its Act identifier.");
                scene = { ...anchor, heading: text };
                anchors.push(scene);
                usedScenes.add(anchor.id);
            } else if (level === "##") {
                finish();
                if (!scene) throw new Error("Start with a # scene heading.");
                sceneHasShots = true;
                const { text, id } = splitMarker(value, "shot");
                if (!text || (id && (!oldShots.has(id) || usedShots.has(id)))) throw new Error("Each shot needs a type and a unique Act identifier.");
                const existing = oldShots.get(id);
                if (id) usedShots.add(id);
                pending = { type: text, title: "", original: existing?.shot, originalTitle: existing?.title, body: [] };
            } else {
                if (!pending || pending.title) throw new Error("Place one ### title below each ## shot type.");
                pending.title = decode(value.trim());
            }
        }
        finish();
        finishNotes();
        for (const anchor of document.anchors) {
            if (usedScenes.has(anchor.id)) continue;
            const retained = { ...anchor };
            delete retained.markdownNotes;
            anchors.push(retained);
        }
        return JSON.stringify({ document: { ...document, anchors, shots } });
    } catch (error) {
        return JSON.stringify({ error: `Line ${lineNumber}. ${error.message}` });
    }
}
