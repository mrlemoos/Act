import { afterEach, expect, test } from 'bun:test';
import { chmod, mkdir, mkdtemp, rm, writeFile } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { ensureMLX, type Run } from './install';

const roots: string[] = [];
afterEach(async () => { await Promise.all(roots.splice(0).map(root => rm(root, { recursive: true, force: true }))); });
async function fixture() {
  const root = await mkdtemp(join(tmpdir(), 'act-runtime-test-'));
  roots.push(root);
  return root;
}
async function installed(root: string) {
  await mkdir(join(root, 'venv/bin'), { recursive: true });
  await writeFile(join(root, 'venv/bin/mlx_lm.generate'), 'fixture');
  await chmod(join(root, 'venv/bin/mlx_lm.generate'), 0o700);
}

test('first setup bootstraps app-owned uv and Python, installs MLX and verifies the command', async () => {
  const root = await fixture();
  const calls: { argv: string[]; env: Record<string, string> }[] = [];
  const run: Run = async (argv, env) => {
    calls.push({ argv, env });
    if (argv[1] === 'pip') await installed(root);
  };

  const result = await ensureMLX(root, run);

  expect(result).toBe(join(root, 'venv/bin/mlx_lm.generate'));
  expect(calls.map(call => call.argv)).toEqual([
    ['/usr/bin/curl', '--fail', '--location', '--silent', '--show-error', '--max-time', '120', '--proto', '=https', '--proto-redir', '=https', '--output', join(root, 'uv-install.sh'), 'https://astral.sh/uv/install.sh'],
    ['/bin/sh', join(root, 'uv-install.sh')],
    [join(root, 'bin/uv'), 'venv', '--python', '3.12', '--managed-python', join(root, 'venv')],
    [join(root, 'bin/uv'), 'pip', 'install', '--python', join(root, 'venv/bin/python'), 'mlx-lm'],
    [result, '--help'],
  ]);
  expect(calls[0]?.env.UV_UNMANAGED_INSTALL).toBe(join(root, 'bin'));
  expect(calls[0]?.env.UV_PYTHON_INSTALL_DIR).toBe(join(root, 'python'));
  expect(calls[0]?.env.HF_HUB_OFFLINE).toBe('1');
});

test('reopening a working installation checks it without downloading or reinstalling', async () => {
  const root = await fixture();
  await installed(root);
  const calls: string[][] = [];

  await ensureMLX(root, async argv => { calls.push(argv); });

  expect(calls).toEqual([[join(root, 'venv/bin/mlx_lm.generate'), '--help']]);
});

test('offline bootstrap reports failure without declaring an installation ready', async () => {
  const root = await fixture();

  const result = ensureMLX(root, async () => { throw new Error('Network unavailable'); });

  await expect(result).rejects.toThrow('Network unavailable');
  expect(await Bun.file(join(root, 'ready.json')).exists()).toBe(false);
});

test('failed verification rejects an installed but unusable runtime', async () => {
  const root = await fixture();
  const run: Run = async argv => {
    if (argv[1] === 'pip') await installed(root);
    if (argv[1] === '--help') throw new Error('MLX import failed');
  };

  const result = ensureMLX(root, run);

  await expect(result).rejects.toThrow('MLX import failed');
  expect(await Bun.file(join(root, 'ready.json')).exists()).toBe(false);
});
