import { access, mkdir, writeFile } from 'node:fs/promises';
import { constants } from 'node:fs';
import { join, resolve } from 'node:path';

export type Run = (argv: string[], env: Record<string, string>) => Promise<void>;

const executable = async (path: string) => {
  try { await access(path, constants.X_OK); return true; } catch { return false; }
};

export async function ensureMLX(directory: string, run: Run = runCommand): Promise<string> {
  const root = resolve(directory);
  const runtime = join(root, 'venv/bin/mlx_lm.generate');
  const env = {
    UV_UNMANAGED_INSTALL: join(root, 'bin'),
    UV_PYTHON_INSTALL_DIR: join(root, 'python'),
    UV_CACHE_DIR: join(root, 'cache'),
    UV_NO_PROGRESS: '1',
    UV_NO_CONFIG: '1',
    HF_HUB_OFFLINE: '1',
    TRANSFORMERS_OFFLINE: '1',
  };
  if (await executable(runtime)) {
    try { await run([runtime, '--help'], env); return runtime; } catch { /* Repair an incomplete installation. */ }
  }
  await mkdir(root, { recursive: true });
  const uv = join(root, 'bin/uv');
  if (!await executable(uv)) {
    const installer = join(root, 'uv-install.sh');
    await run(['/usr/bin/curl', '--fail', '--location', '--silent', '--show-error', '--max-time', '120',
      '--proto', '=https', '--proto-redir', '=https', '--output', installer, 'https://astral.sh/uv/install.sh'], env);
    await run(['/bin/sh', installer], env);
  }
  const python = join(root, 'venv/bin/python');
  if (!await executable(python)) {
    await run([uv, 'venv', '--python', '3.12', '--managed-python', join(root, 'venv')], env);
  }
  await run([uv, 'pip', 'install', '--python', python, 'mlx-lm'], env);
  await run([runtime, '--help'], env);
  if (!await executable(runtime)) throw new Error('MLX-LM did not install its generation command.');
  await writeFile(join(root, 'ready.json'), JSON.stringify({ executable: runtime, python: '3.12' }) + '\n');
  return runtime;
}

async function runCommand(argv: string[], env: Record<string, string>): Promise<void> {
  const child = Bun.spawn(argv, { env: { ...process.env, ...env }, stdin: 'ignore', stdout: 'pipe', stderr: 'pipe' });
  const timer = setTimeout(() => child.kill('SIGKILL'), 480_000);
  try {
    const [code, stdout, stderr] = await Promise.all([child.exited, new Response(child.stdout).text(), new Response(child.stderr).text()]);
    if (code !== 0) throw new Error(`${argv[0]} failed: ${(stderr || stdout).slice(-1800)}`);
  } finally { clearTimeout(timer); }
}

if (import.meta.main) {
  try {
    const directory = process.argv[2];
    if (!directory || process.argv.length !== 3) throw new Error('Usage: act-runtime DIRECTORY');
    console.log(await ensureMLX(directory));
  } catch (error) {
    console.error(error instanceof Error ? error.message : String(error));
    process.exitCode = 1;
  }
}
