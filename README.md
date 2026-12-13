<p align="center">
  <img src="Resources/Brand/Act.png" width="168" alt="Act app icon: a white fountain-pen nib on a dark rounded tile">
</p>

<h1 align="center">Act</h1>

<p align="center">
  Write the screenplay on your Mac.<br>
  Keep it as Fountain. Plan the shoot beside the page.
</p>

Act is a native screenplay app for people who want a proper page, a shot list, and a face for the cast, without giving the script to a proprietary format or a cloud editor.

**What it is.** A Fountain editor with scene navigation and PDF export, in one document window. Two further workspaces sit beside the screenplay: a shot list for the scene you are planning, and character reference sheets for names you mark yourself.

**Why it exists.** The screenplay is the work. Plans go stale, models invent detail, and image tools cost money and leave the machine. Act treats the UTF-8 Fountain file as the only source of truth. Shot lists and character libraries are separate files. Local inference reads a scene or a marked paragraph. It does not rewrite the page. An image request goes out only after you approve the prompt.

**How you use it.** Open a `.fountain` file and write in the formatted view; the markers stay in the file. Switch to the shot list and add shots yourself, or generate them for the selected scene with a model on your Mac. Mark a character name in action, extract physical detail locally, then send a prompt you have already read.

The sections below are the working guide: install, writing, shots, local models, and character sheets.

---

## Download

Download an Apple Silicon ZIP from [GitHub Releases](https://github.com/mrlemoos/Act/releases). Each successful push to `main` produces a separate release targeting that commit. Actions generates version `0.1.<run number>`, tag `v0.1.<run number>` and the matching app marketing version. Reruns keep the same version; failed runs can leave gaps. Requires macOS 15 or later on an Apple Silicon Mac. Intel Macs are not supported by these downloads.

Extract `Act.app` and copy it to Applications. These builds are ad-hoc signed, not Developer ID signed or notarised. Gatekeeper may block opening the app. If you trust the download, review the warning and use System Settings > Privacy & Security > Open Anyway where macOS offers it. Do not disable Gatekeeper.

The app and bundled CLI run without Swift, Bun or Node. Local inference requires a separate runtime and model, described below. Releases include SHA-256 checksums for the ZIP.

Release automation needs no manually configured secrets. Rerun a failed Actions run to resume an unpublished draft. Published releases retain their existing downloads on rerun. Every push has its own release identity and does not cancel earlier pushes. Automation does not change the default latest release, so publication order cannot make an older commit replace a newer download there. Choose a release by its recorded commit.

## Run

Requires macOS 15 or later, a Swift 6 toolchain and Bun to build the bundled CLI. The built app and CLI require neither Bun nor Node.

```sh
scripts/build-app.sh
swift test --no-parallel
open .build/Act.app
```

The script creates a locally ad-hoc signed development app. It is not a notarised distribution release. Open `Examples/FirstLight.fountain` for a short sample.

## Interface language

Act supports British English, US English, Brazilian Portuguese, Spanish from Spain, French from France, German and Italian. It follows macOS app language preferences. Choose Act's language in Language & Region settings and relaunch the app. Unsupported languages fall back to British English.

Interface labels, menus, messages and style examples are translated. Screenplay text, existing board content, prompts, generated shots and exported screenplay content retain their original language.

## Write

Open a `.fountain` file with Command-O. Save with Command-S. Act preserves UTF-8 source and its byte order marker. The formatted view dims Fountain markers outside the current element. Source mode shows the original text. The outline includes `#` sections and `=` synopsis bodies beneath their scene or section. Each entry navigates to its own source line. Section headings use pink for `#`, blue for `##` and orange for `###` and deeper levels, in both editor and outline. The scene outline is hidden by default. Show it with Command-Option-1 to move through the screenplay. Source and PDF export are in the toolbar menu; the editor has no persistent counters or status bar.

Command-F opens Find. Command-Shift-M toggles source mode, Command-Option-1 toggles the outline and Command-Shift-E exports a PDF. Screenplays use native document autosave and undo. If the backing file has changed externally, Act refuses to overwrite it. Use Save As to keep your version separately, or Revert to Saved to reload.

Typed straight apostrophes automatically become right curly apostrophes. Loaded files and multi-character pastes retain their text. Undo and redo use the normal document history.

Return inserts two line breaks between screenplay blocks. Character cues, dialogue and parentheticals use one. Press Return twice to leave a dialogue block. Existing LF, CRLF or CR line endings are preserved, and each Return remains one undo step.

## Scene numbers

In the screenplay's **View and export** menu, choose **Number scenes** to number headings, or **Scene numbers…** to review labels and explicitly renumber the draft. Click a number beside its heading to edit it, including letter suffixes such as `12A`.

Existing numbers stay fixed when scenes move or disappear. Once numbering is enabled, new scenes receive insertion labels. Numbers appear in both PDF margins and remain portable Fountain suffixes such as `#12A#`. Keep the companion `.scenes.json` file with the screenplay to preserve scene identities and planning links. Each numbering action supports Undo. See [scene numbering](docs/specs/scene-numbering.md) for recovery and validation details.

## Writing settings

Open the right settings sidebar with Act > Settings, Command-comma or the toolbar menu. Live examples show each style change alongside the screenplay. Close the sidebar with its upper-right control. Choose an installed font and point size, one or two blank lines before scene headings, bold or regular scene headings, and automatic dialogue CONT'D. Preferences apply across windows and PDF export and survive app restarts. Defaults are Courier 12 pt, two blank lines, bold headings and continuations on. The editor uses a readable zoom relative to print size.

Automatic CONT'D appears when the same speaker resumes after action within a scene. PDF page breaks also add MORE and repeated continued cues. Turning the option off leaves explicit cues already written in the source untouched. These are display/export changes; Fountain source and whitespace stay unchanged.

## AI editing and automation

Open **Act > Automation** to submit structured commands from a computer-use application, or use the bundled standalone `act` CLI. Both edit the same live documents, including unsaved writing. New AI edits show inline highlights, deletion markers and linked move feedback. **Review AI changes** opens a popup with before/after cards and Accept/Reject controls. Accept keeps the applied edits; Reject safely reverts them. Review does not open a side panel or narrow the screenplay.

Automation projects live under `~/Documents/Act/{project name}`. Import copies screenplays and linked assets while preserving originals. Commands preview precise text edits, check document revisions and apply each batch as one native undo step. Source saving, shot planning and character metadata remain distinct operations.

Storyboard requests can be exported for image tools such as ChatGPT Work and imported into shot entries. Configured terminal providers require per-request approval in a popup showing the exact description and references. Accept starts generation; Reject cancels the pending request. Image versions and persistent edit review stay outside Fountain.

```sh
.build/Act.app/Contents/Helpers/act install
~/.local/bin/act schema
```

Act installs its four workflow skills for local Codex, Claude Code, Grok Build and Cursor sessions on normal app launch. Existing or edited skills are preserved. ChatGPT and Claude account skills require manual ZIP import, available through `act skills export --directory PATH`. The command installer refuses to replace another command and does not change PATH. [CLI and computer-use guide](CLI/README.md) covers exact requests, generation jobs, persistence and recovery.

## Plan shots

Select Shot list. Add shots yourself or open Local AI to configure generation. Shot lists save separately as `.shots.json`; framing and action stay visible, while Details reveals camera movement and rationale. Right-click a shot to delete it. Open, Save Copy and Local AI are in the shot-list menu. Command-S saves the active workspace. Save Copy preserves another version.

Scene text changes flag existing shots for review. Deleted or renamed unnumbered scenes leave their shots visible in a separate section. Explicit Fountain scene numbers give more stable links when headings change. Inserting or deleting repeated unnumbered headings can change their references; review the warnings before using old plans.

Act keeps local shot-list recovery data under `~/Library/Application Support/Act/ShotRecovery`. Recovery records preserve saved paths and migrate when the screenplay is first saved or renamed. A native restored untitled screenplay can recover a unique matching unsaved shot list. Ambiguous matches remain untouched. Close Without Saving discards the recovery copy. Native crash/relaunch recovery still needs manual validation.

## Local AI

Install the local runtime if necessary:

```sh
brew install llama.cpp
```

Act discovers the Homebrew runtime, preferring `llama-completion` for clean structured output. You can select a runtime executable yourself. Local AI offers an explicit download of the official Qwen2.5 7B Instruct Q4_K_M model, about 4.68 GB across two verified shards. Downloaded files use pinned sizes and SHA-256 hashes. Alternatively, select a compatible existing GGUF instruct model. A split model requires all sibling shards in the same folder; select the first shard.

Generation passes only the selected scene to a local subprocess, using Metal and the runtime's offline flag. There is no cloud fallback. Cancel stops the subprocess; failed generation preserves existing shots. Successful regeneration replaces shots for the selected scene after explicit confirmation. Generated suggestions need editorial review.

Models are stored under `~/Library/Application Support/Act/Models`. Runtime and model paths are stored in local preferences. Inference has a 12,000-byte scene limit and a 180-second deadline. The production downloader and actual offline inference have been verified with the recommended 7B model. Suggestions can still invent details and need review. The verified model already exists in `.scratch/recommended-model`; choose its first shard in Local AI to reuse it without another download.

To run the opt-in real-model adapter check:

```sh
ACT_TEST_MODEL=/absolute/path/to/model.gguf swift test --filter GenerationTests
```

## Overhead blocking plans

With shots ready for a scene, open **Shot list > Blocking plan…**. Generate a local draft, select each shot's overlay and review inferred geography before accepting it. Named overhead people, furniture and a camera/tripod piece can be dragged directly around the scene. Pull their handles to turn people or aim the camera. Movement paths remain editable; numeric controls are available on selection. Actor positions can apply to the selected shot or the shared starting layout. Undo/redo works within the open editor. Changes recover beside Act's other application data; save an explicit `.blocking.json` file to keep an editable, portable plan.

Optional PNG/JPEG floor plans and photographs can guide manual placement. The existing local text model reads their geometry notes, not image pixels. It performs separate geography and camera passes using the runtime/model selected in Local AI. Conflicting directions and changed shots require review; regeneration never silently replaces accepted work. PDF/PNG export captures the selected shot, with draft or stale labels where applicable. [Scope, validation and limits](docs/specs/overhead-blocking-plans-validation.md).

## Character reference sheets

Select a character name inside an action paragraph, right-click and choose **Mark as New Character**. To add another introduction or appearance description to the same character, select that occurrence and choose **Link to Character**. Command-M does the same from the keyboard: it links the selection to an existing character with the same name, ignoring case, or creates a new one. Without a markable selection, Command-M minimises the window as usual. Marks have persistent character colours and are stored separately from Fountain. Act does not discover or mark other characters automatically.

Open **Characters** beside Screenplay and Shot list. On first interactive launch, Act reuses an existing MLX runtime or installs `mlx-lm` into its own Application Support directory in the background. Character Tools shows installation progress, cancellation and retry. Setup needs an internet connection and downloads the runtime and Python dependencies. It leaves shell profiles and existing Python installations unchanged.

Choose an existing MLX model folder in **Character tools**. Model weights are not downloaded automatically. MLX models use safetensors weights; the shot planner's GGUF model is a different format.

Choose **Extract physical details** to process only the marked action paragraphs locally. Review the evidence and any conflicting values. Extraction fills an empty model-sheet prompt. Existing prompt edits remain intact; **Use extracted details** explicitly replaces them after confirmation. Missing appearance remains unspecified.

Character tools supports Codex, Claude Code, Grok Build and Cursor Agent. Sign in and configure image tools in the chosen terminal agent first. Use **Test generation**, approve its sample prompt and inspect the returned image. Only successful, confirmed connections appear in the generation picker. **Test editing** independently enables iteration with a reference image. Tests and generation use the agent's account and may incur charges; a subscription or installed executable alone does not establish image capability. Cursor must use `cursor-agent`, not the ambiguous `agent` alias.

Edit the prompt and choose **Generate new sheet** when ready. Act previews the outgoing description and reference image, if any, before each external request. It starts the chosen CLI in the background and imports only a validated raster image. **Iterate on active sheet** sends the active image with your edited prompt. Every success adds a version, retaining earlier images and their prompts. Cancellation or failure keeps your work. No provider fallback occurs.

For `Draft.fountain`, characters live in `Draft.characters/characters.json` with an `images` folder. Move or share that folder with the screenplay. Metadata autosaves separately; Save As copies the library while preserving the original. Changed action paragraphs require review and explicit re-extraction. Changed or missing name anchors require relinking, with the old occurrence removable in Characters.

The local MLX path has been tested with the ORLEANS example and an existing Qwen3.5 4B MLX model. Live paid image-agent generation is still subject to each account's explicit in-app capability tests. [Validation and limits](docs/specs/screenwriting/character-sheets-validation.md).

## Project records

The [specification](docs/specs/screenwriting/spec.md) links eight approved tickets. [Inference research](docs/specs/screenwriting/local-inference-research.md) records runtime/model sources and actual verification. [Validation](docs/specs/screenwriting/validation.md) distinguishes automated checks from native UI and model evidence.

## Tests

Run `swift test` for core and hidden native-view regressions. The three real-model checks are opt-in. [Coverage and commands](Tests/README.md) distinguish automated evidence from remaining desktop checks.
