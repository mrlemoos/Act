import { afterEach, expect, test } from 'bun:test';
import { mkdtempSync, readFileSync, realpathSync, rmSync, mkdirSync, symlinkSync, writeFileSync, existsSync } from 'node:fs';
import { join } from 'node:path';
import { tmpdir } from 'node:os';
import { spawnSync } from 'node:child_process';
import { exportSkills, installSkills, skills } from './skills';

const temporary: string[] = [];
function home() {
  const path = mkdtempSync(join(realpathSync(tmpdir()), 'act-skills-'));
  temporary.push(path);
  return path;
}
afterEach(() => { for (const path of temporary.splice(0)) rmSync(path, { recursive: true, force: true }); });

test('fresh installation reaches four agents, repeats safely and updates owned skills', () => {
  const root = home();
  const first = installSkills(root);
  expect(first.entries).toHaveLength(16);
  expect(first.entries.every(entry => entry.status === 'installed')).toBe(true);
  expect(first.entries.map(entry => entry.agent)).toContain('codex');
  for (const entry of first.entries) expect(readFileSync(entry.path, 'utf8')).toBe(skills[entry.name as keyof typeof skills]);
  expect(installSkills(root).entries.every(entry => entry.status === 'unchanged')).toBe(true);
  const next = { ...skills, 'act-automation': skills['act-automation'] + '\nUpdated workflow.\n' };
  const updated = installSkills(root, next);
  expect(updated.entries.filter(entry => entry.status === 'updated')).toHaveLength(4);
});

test('foreign and edited skills survive updates while other agents complete', () => {
  const root = home(), foreign = join(root, '.claude/skills/act-automation');
  mkdirSync(foreign, { recursive: true });
  writeFileSync(join(foreign, 'SKILL.md'), 'My workflow');
  const first = installSkills(root);
  expect(first.entries.filter(entry => entry.status === 'conflict')).toHaveLength(1);
  const edited = first.entries.find(entry => entry.agent === 'cursor')!;
  writeFileSync(edited.path, 'User changes');
  const next = installSkills(root, { ...skills, 'act-automation': 'New bundled skill' });
  expect(next.entries.filter(entry => entry.status === 'conflict')).toHaveLength(2);
  expect(readFileSync(join(foreign, 'SKILL.md'), 'utf8')).toBe('My workflow');
  expect(readFileSync(edited.path, 'utf8')).toBe('User changes');
});

test('symlink directories and dangling files never redirect installation', () => {
  const root = home(), outside = home();
  symlinkSync(outside, join(root, '.grok'));
  const folder = join(root, '.claude/skills/act-automation');
  mkdirSync(folder, { recursive: true });
  symlinkSync(join(outside, 'missing'), join(folder, 'SKILL.md'));
  const report = installSkills(root);
  expect(report.entries.filter(entry => entry.agent === 'grok').every(entry => entry.status === 'error')).toBe(true);
  expect(report.entries.find(entry => entry.agent === 'claude')?.status).toBe('conflict');
  expect(existsSync(join(outside, 'skills'))).toBe(false);
  expect(existsSync(join(outside, 'missing'))).toBe(false);
});

test('identical unowned skills stay protected on a later release', () => {
  const root = home(), folder = join(root, '.claude/skills/act-automation');
  mkdirSync(folder, { recursive: true });
  writeFileSync(join(folder, 'SKILL.md'), skills['act-automation']);
  installSkills(root);
  const report = installSkills(root, { ...skills, 'act-automation': 'New release' });
  expect(report.entries.find(entry => entry.agent === 'claude')?.status).toBe('conflict');
});

test('ChatGPT export produces readable ZIPs and refuses overwrites', () => {
  const root = home();
  const result = exportSkills(root);
  expect(result.paths).toHaveLength(4);
  for (const path of result.paths) {
    const name = path.split('/').at(-1)!.replace('.zip', '') as keyof typeof skills;
    const extracted = spawnSync('/usr/bin/unzip', ['-p', path, `${name}/SKILL.md`], { encoding: 'utf8' });
    expect(extracted.status).toBe(0);
    expect(extracted.stdout).toBe(skills[name]);
  }
  expect(() => exportSkills(root)).toThrow('Export already exists');
});
