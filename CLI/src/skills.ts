import { createHash } from 'node:crypto';
import { lstatSync, mkdirSync, readFileSync, writeFileSync, renameSync, unlinkSync } from 'node:fs';
import { dirname, join, resolve } from 'node:path';
import { homedir } from 'node:os';
import { spawnSync } from 'node:child_process';
import automation from '../skills/act-automation/SKILL.md' with { type: 'text' };
import editing from '../skills/act-screenplay-editing/SKILL.md' with { type: 'text' };
import shots from '../skills/act-shot-planning/SKILL.md' with { type: 'text' };
import images from '../skills/act-image-workflows/SKILL.md' with { type: 'text' };
import { commandError } from './errors';
import type { Result } from './protocol';

export const skills = {
  'act-automation': automation,
  'act-screenplay-editing': editing,
  'act-shot-planning': shots,
  'act-image-workflows': images,
};
const roots = { codex: '.agents/skills', claude: '.claude/skills', grok: '.grok/skills', cursor: '.cursor/skills' };
const digest = (text: string) => createHash('sha256').update(text).digest('hex');

function stat(path: string) {
  try { return lstatSync(path); }
  catch (error) { if ((error as NodeJS.ErrnoException).code !== 'ENOENT') throw error; return undefined; }
}

// Refuse symlink ancestors so an agent's configuration cannot redirect writes elsewhere.
function directory(path: string) {
  const parent = dirname(path);
  if (parent !== path) directory(parent);
  const existing = stat(path);
  if (existing) {
    if (!existing.isDirectory() || existing.isSymbolicLink()) throw new Error(`Not a regular directory: ${path}`);
  } else mkdirSync(path);
}

function atomicWrite(path: string, content: string | Uint8Array) {
  directory(dirname(path));
  const temporary = `${path}.${crypto.randomUUID()}.tmp`;
  try {
    writeFileSync(temporary, content, { flag: 'wx', mode: 0o600 });
    renameSync(temporary, path);
  } finally { if (stat(temporary)) unlinkSync(temporary); }
}

type Entry = { agent: string; name: string; path: string; status: 'installed' | 'updated' | 'unchanged' | 'conflict' | 'error'; message?: string };

export function installSkills(home = homedir(), contents: Record<string, string> = skills) {
  home = resolve(home);
  const support = join(home, 'Library/Application Support/Act/AgentSkills');
  directory(support);
  const manifestPath = join(support, 'installed.json');
  let previous: Record<string, string> = {};
  const manifest = stat(manifestPath);
  if (manifest) {
    if (!manifest.isFile() || manifest.isSymbolicLink()) throw new Error('Skill manifest must be a regular file.');
    const value: unknown = JSON.parse(readFileSync(manifestPath, 'utf8'));
    if (!value || typeof value !== 'object' || !('version' in value) || value.version !== 1 || !('files' in value)
      || !value.files || typeof value.files !== 'object' || Array.isArray(value.files)
      || Object.values(value.files).some(hash => typeof hash !== 'string')) throw new Error('Unsupported skill manifest.');
    previous = value.files as Record<string, string>;
  }
  const files = { ...previous }, entries: Entry[] = [];
  for (const [agent, root] of Object.entries(roots)) {
    for (const [name, content] of Object.entries(contents)) {
      if (!/^[a-z0-9-]+$/.test(name)) throw new Error('Invalid skill name.');
      const path = join(home, root, name, 'SKILL.md');
      try {
        directory(dirname(path));
        const existing = stat(path);
        if (existing && (!existing.isFile() || existing.isSymbolicLink())) {
          entries.push({ agent, name, path, status: 'conflict', message: 'Existing path is not a regular file.' });
          continue;
        }
        const current = existing ? digest(readFileSync(path, 'utf8')) : undefined;
        const next = digest(content);
        if (current === next) {
          // Identical unowned files remain unowned, so later releases cannot replace them.
          if (previous[path] === current) files[path] = next;
          entries.push({ agent, name, path, status: 'unchanged' });
        } else if (current !== undefined && previous[path] !== current) {
          entries.push({ agent, name, path, status: 'conflict', message: 'Existing or edited skill preserved.' });
        } else {
          atomicWrite(path, content);
          files[path] = next;
          entries.push({ agent, name, path, status: existing ? 'updated' : 'installed' });
        }
      } catch (error) { entries.push({ agent, name, path, status: 'error', message: String(error) }); }
    }
  }
  atomicWrite(manifestPath, JSON.stringify({ version: 1, files }, null, 2) + '\n');
  const report = { entries, chatgpt: { status: 'manual_import_required', exportCommand: 'act skills export --directory PATH' } };
  atomicWrite(join(support, 'status.json'), JSON.stringify(report, null, 2) + '\n');
  return report;
}

export function exportSkills(destination: string) {
  const directoryPath = resolve(destination);
  directory(directoryPath);
  const paths: string[] = [];
  for (const name of Object.keys(skills)) {
    const path = join(directoryPath, name);
    // Export refuses collisions, including dangling symlinks.
    if (stat(path) || stat(`${path}.zip`)) throw commandError('name_collision', `Export already exists: ${path}`);
  }
  for (const [name, content] of Object.entries(skills)) {
    const path = join(directoryPath, name);
    directory(path);
    atomicWrite(join(path, 'SKILL.md'), content);
    const zipped = spawnSync('/usr/bin/ditto', ['-c', '-k', '--keepParent', path, `${path}.zip`], { encoding: 'utf8' });
    if (zipped.status !== 0) throw new Error(zipped.stderr || zipped.error?.message || 'Skill ZIP export failed.');
    paths.push(`${path}.zip`);
  }
  return { paths, installation: 'Upload each ZIP in ChatGPT Plugins > Skills > Add > Upload from your computer. Claude web/desktop also needs its supported skill import flow. Local installation does not install account skills.' };
}

export function skillsCommand(args: readonly string[]): Result {
  if (args.length === 1 && args[0] === 'install') {
    const result = installSkills();
    const ok = result.entries.every(entry => entry.status !== 'error' && entry.status !== 'conflict');
    return { version: 1, requestID: null, operation: 'skills.install', ok, result,
      ...(!ok ? { error: { code: 'skill_install_incomplete', message: 'Some skills were preserved or could not be installed. Inspect result.entries.', retryable: false } } : {}) };
  }
  if (args.length === 3 && args[0] === 'export' && args[1] === '--directory' && args[2]) {
    return { version: 1, requestID: null, operation: 'skills.export', ok: true, result: exportSkills(args[2]) };
  }
  throw commandError('invalid_arguments', 'Usage: act skills install | act skills export --directory PATH');
}
