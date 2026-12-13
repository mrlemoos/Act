import { afterEach, describe, expect, test } from 'bun:test';
import { createServer, type Server, type Socket } from 'node:net';
import { chmodSync, mkdtempSync, rmSync, writeFileSync } from 'node:fs';
import { tmpdir } from 'node:os';
import { dirname, join } from 'node:path';
import { Effect } from 'effect';
import { command, exchange, parseArguments, ServicesLive, type Request } from './main';
import { Automation, AutomationLive } from './client';
import { commandError } from './errors';
import { Platform, PlatformLive } from './platform';

const cleanups: (() => void)[] = [];
afterEach(() => { for (const cleanup of cleanups.splice(0)) cleanup(); });

async function socketServer(listener: (socket: Socket) => void): Promise<string> {
  const directory = mkdtempSync(join(tmpdir(), 'act-cli-'));
  const path = join(directory, 'socket');
  const server = createServer(listener) as Server;
  await new Promise<void>((fulfil, reject) => { server.once('error', reject); server.listen(path, fulfil); });
  cleanups.push(() => { server.close(); rmSync(directory, { recursive: true, force: true }); });
  return path;
}

async function invoke(args: readonly string[], input?: string, environment: Record<string, string> = {}) {
  const child = Bun.spawn([process.execPath, join(import.meta.dir, 'main.ts'), ...args], {
    env: { ...process.env, ACT_APP_PATH: '/missing/Act.app', ...environment },
    stdin: input === undefined ? 'ignore' : new Response(input), stdout: 'pipe', stderr: 'pipe',
  });
  const [stdout, stderr, code] = await Promise.all([new Response(child.stdout).text(), new Response(child.stderr).text(), child.exited]);
  return { code, stdout, stderr, response: JSON.parse(stdout) };
}

function expectJSONOutput(output: Awaited<ReturnType<typeof invoke>>) {
  expect(output.stderr).toBe('');
  expect(output.stdout.trim().split('\n')).toHaveLength(1);
}

const request: Request = { version: 1, requestID: 'stable', operation: 'edits.apply', parameters: {} };

describe('command contract', () => {
  test('literal prompts and explicit identity survive argument parsing', async () => {
    const prompt = 'Keep $HOME, `literal`, emoji 🎬 and\nline breaks.';
    const args = ['images', 'prepare', '--document', 'doc', '--revision', 'rev', '--request-id', 'once', '--json', JSON.stringify({ targetKind: 'shot', targetID: 'shot', prompt })];

    const { request } = await Effect.runPromise(parseArguments(args).pipe(Effect.provide(ServicesLive)));

    expect(request.parameters.prompt).toBe(prompt);
    expect(request.operation).toBe('images.prepare');
    expect(request.requestID).toBe('once');
    expect(request.expectedRevision).toBe('rev');
  });

  test.each([
    { args: ['documents', 'list', '--approve', 'yes'], message: 'Unknown option' },
    { args: ['documents', 'list', '--json', '[]'], message: 'must contain an object' },
    { args: ['status', '--timeout-ms', 'NaN'], message: '100–60000' },
  ])('invalid arguments fail before launch: $args', async ({ args, message }) => {
    const operation = parseArguments(args).pipe(Effect.provide(ServicesLive), Effect.result);

    const result = await Effect.runPromise(operation);

    expect(result).toMatchObject({ _tag: 'Failure', failure: { message: expect.stringContaining(message) } });
  });
});

test('socket client assembles fragmented UTF-8 responses and validates identity', async () => {
  const request: Request = { version: 1, requestID: 'r1', operation: 'status', parameters: {} };
  let received: unknown;
  const path = await socketServer(client => {
    client.once('data', data => {
      received = JSON.parse(data.toString());
      const bytes = Buffer.from(JSON.stringify({ version: 1, requestID: 'r1', operation: 'status', ok: true, result: 'Éva' }) + '\n');
      const split = bytes.indexOf(Buffer.from('É')) + 1;
      client.write(bytes.subarray(0, split));
      setTimeout(() => client.end(bytes.subarray(split)), 10);
    });
  });

  const response = await Effect.runPromise(exchange(path, request, 1000));

  expect(received).toEqual({ version: 1, requestID: 'r1', operation: 'status', parameters: {} });
  expect(response.result).toBe('Éva');
});

test('lost responses report uncertainty instead of automatically repeating writes', async () => {
  let count = 0;
  const path = await socketServer(client => { client.once('data', () => { count++; client.end(); }); });

  const result = await Effect.runPromise(exchange(path, request, 1000).pipe(Effect.result));

  expect(result).toMatchObject({ _tag: 'Failure', failure: { code: 'uncertain_outcome', message: 'Act closed the connection before returning a result.' } });
  expect(count).toBe(1);
});

test('JSON files retain literal input when parsed', async () => {
  const directory = mkdtempSync(join(tmpdir(), 'act-arguments-'));
  cleanups.push(() => rmSync(directory, { recursive: true, force: true }));
  const path = join(directory, 'input.json');
  const parameters = { prompt: 'Éva\n$HOME `literal`' };
  writeFileSync(path, JSON.stringify(parameters));

  const parsed = await Effect.runPromise(parseArguments(['images.prepare', '--json', '@' + path]).pipe(Effect.provide(PlatformLive)));

  expect(parsed.request.parameters).toEqual(parameters);
});

test.each([
  { args: [], operation: 'help' },
  { args: ['help'], operation: 'help' },
  { args: ['--help'], operation: 'help' },
  { args: ['schema'], operation: 'schema' },
])('local discovery works without Act: $args', async ({ args, operation }) => {
  const environment = { ACT_APP_PATH: '/missing/Act.app' };

  const output = await invoke(args, undefined, environment);

  expectJSONOutput(output);
  expect(output.code).toBe(0);
  expect(output.response).toMatchObject({ ok: true, operation });
});

test.each([
  { parameters: [] }, { parameters: null }, { parameters: 'text' },
])('raw envelope rejects invalid parameters locally: $parameters', async ({ parameters }) => {
  const input = JSON.stringify({ ...request, parameters });

  const output = await invoke(['call', '--stdin'], input);

  expectJSONOutput(output);
  expect(output.code).toBe(1);
  expect(output.response.error.code).toBe('invalid_arguments');
});

test('unsupported raw protocol version retains request identity in its error', async () => {
  const input = JSON.stringify({ ...request, version: 2 });

  const output = await invoke(['call', '--stdin'], input);

  expectJSONOutput(output);
  expect(output.code).toBe(1);
  expect(output.response).toMatchObject({ requestID: 'stable', operation: 'edits.apply', ok: false, error: { code: 'unsupported_version', retryable: false } });
});

test('raw stdin above 4 MiB fails locally with a structured size error', async () => {
  const input = ' '.repeat(4 * 1024 * 1024 + 1);

  const output = await invoke(['call', '--stdin'], input);

  expectJSONOutput(output);
  expect(output.code).toBe(1);
  expect(output.response.error.code).toBe('request_too_large');
});

test('malformed JSON arguments fail locally with a structured error', async () => {
  const args = ['status', '--json', '{'];

  const output = await invoke(args);

  expectJSONOutput(output);
  expect(output.code).toBe(1);
  expect(output.response.error.code).toBe('invalid_arguments');
});

test.each([
  '{broken',
  'null',
  JSON.stringify({ ...request, requestID: 'different', ok: true }),
  JSON.stringify({ ...request, operation: 'status', ok: true }),
  JSON.stringify({ ...request, version: 2, ok: true }),
  JSON.stringify({ ...request, ok: 'true' }),
  JSON.stringify({ ...request, ok: false }),
])('invalid response fails without replay: %s', async text => {
  let count = 0;
  const path = await socketServer(client => client.once('data', () => { count++; client.end(text + '\n'); }));

  const result = await Effect.runPromise(exchange(path, request, 1000).pipe(Effect.result));

  expect(result).toMatchObject({ _tag: 'Failure', failure: { code: 'invalid_response' } });
  expect(count).toBe(1);
});

test.each([
  { name: 'structured server failure', fields: { ok: false, error: { code: 'revision_conflict', message: 'Writing changed.', retryable: false } } },
  { name: 'successful pending persistence', fields: { ok: true, result: { revision: 'next', persistence: 'pending' } } },
])('transport preserves response fields: $name', async ({ fields }) => {
  const response = { version: 1, requestID: request.requestID, operation: request.operation, ...fields };
  const path = await socketServer(client => client.once('data', () => client.end(JSON.stringify(response) + '\n')));

  const result = await Effect.runPromise(exchange(path, request, 1000));

  expect(result).toEqual(response);
});

test('timeout bounds the whole exchange even when bytes keep arriving and closes the socket', async () => {
  let count = 0;
  let closed!: () => void;
  const connectionClosed = new Promise<void>(resolve => { closed = resolve; });
  const path = await socketServer(client => {
    client.once('data', () => { count++; });
    const timer = setInterval(() => client.write(' '), 10);
    client.once('close', () => { clearInterval(timer); closed(); });
  });

  const result = await Effect.runPromise(exchange(path, request, 80).pipe(Effect.result));
  await connectionClosed;

  expect(result).toMatchObject({ _tag: 'Failure', failure: { code: 'uncertain_outcome' } });
  expect(count).toBe(1);
});

test('interrupting an Effect exchange releases its socket', async () => {
  const controller = new AbortController();
  let closed!: () => void;
  const connectionClosed = new Promise<void>(resolve => { closed = resolve; });
  const path = await socketServer(client => {
    client.once('data', () => controller.abort());
    client.once('close', closed);
  });

  const exit = await Effect.runPromiseExit(exchange(path, request, 1000), { signal: controller.signal });
  await connectionClosed;

  expect(exit._tag).toBe('Failure');
});

test('CLI cancellation returns one uncertain result with original identity and never replays', async () => {
  let child: Bun.Subprocess<'ignore', 'pipe', 'pipe'>;
  let count = 0;
  const path = await socketServer(client => client.once('data', () => { count++; child.kill('SIGTERM'); }));
  const directory = dirname(path);
  chmodSync(directory, 0o700); chmodSync(path, 0o600);
  writeFileSync(join(directory, 'endpoint.json'), JSON.stringify({ version: 1, socketPath: path }));

  child = Bun.spawn([process.execPath, join(import.meta.dir, 'main.ts'), 'edits', 'apply', '--request-id', request.requestID], {
    env: { ...process.env, ACT_AUTOMATION_DIRECTORY: directory, ACT_APP_PATH: '/missing/Act.app' }, stdin: 'ignore', stdout: 'pipe', stderr: 'pipe',
  });
  const [stdout, stderr, code] = await Promise.all([new Response(child.stdout).text(), new Response(child.stderr).text(), child.exited]);

  expect(code).toBe(1);
  expect(stderr).toBe('');
  expect(stdout.trim().split('\n')).toHaveLength(1);
  expect(JSON.parse(stdout)).toMatchObject({ requestID: 'stable', operation: 'edits.apply', ok: false, error: { code: 'uncertain_outcome', retryable: false } });
  expect(count).toBe(1);
});

test('oversized response closes transport with explicit error', async () => {
  const path = await socketServer(client => {
    client.on('error', () => {});
    client.once('data', () => client.end(' '.repeat(32 * 1024 * 1024 + 1)));
  });

  const result = await Effect.runPromise(exchange(path, request, 15000).pipe(Effect.result));

  expect(result).toMatchObject({ _tag: 'Failure', failure: { code: 'response_too_large' } });
}, 20000);

test('invalid endpoint permissions stop before launch or submission', async () => {
  let count = 0;
  const path = await socketServer(client => client.once('data', () => { count++; }));
  const directory = dirname(path);
  chmodSync(directory, 0o755);
  writeFileSync(join(directory, 'endpoint.json'), JSON.stringify({ version: 1, socketPath: path }));

  const output = await invoke(['status'], undefined, { ACT_AUTOMATION_DIRECTORY: directory });

  expectJSONOutput(output);
  expect(output.code).toBe(1);
  expect(output.response.error.code).toBe('invalid_endpoint');
  expect(count).toBe(0);
});

test('discovery recovery launches once and only retries before submission', async () => {
  let launches = 0, sends = 0;
  const path = await socketServer(client => client.once('data', () => {
    sends++;
    client.end(JSON.stringify({ version: 1, requestID: request.requestID, operation: request.operation, ok: true }) + '\n');
  }));
  const operation = Effect.gen(function* () {
    const platform = yield* Platform;
    const send = Effect.flatMap(Automation, client => client.send(request, 1000));
    return yield* send.pipe(Effect.provide(AutomationLive), Effect.provideService(Platform, {
      ...platform,
      endpoint: Effect.suspend(() => launches ? Effect.succeed(path) : Effect.fail(commandError('endpoint_unavailable', 'Not running.'))),
      launch: Effect.sync(() => { launches++; }),
    }));
  }).pipe(Effect.provide(PlatformLive));

  const response = await Effect.runPromise(operation);

  expect(response.ok).toBe(true);
  expect(launches).toBe(1);
  expect(sends).toBe(1);
});

test('lost mutation replies never trigger app launch or a second submission', async () => {
  let launches = 0, sends = 0;
  const path = await socketServer(client => client.once('data', () => { sends++; client.end(); }));
  const operation = Effect.gen(function* () {
    const platform = yield* Platform;
    return yield* Effect.flatMap(Automation, client => client.send(request, 1000)).pipe(
      Effect.provide(AutomationLive),
      Effect.provideService(Platform, { ...platform, endpoint: Effect.succeed(path), launch: Effect.sync(() => { launches++; }) }),
      Effect.result,
    );
  }).pipe(Effect.provide(PlatformLive));

  const result = await Effect.runPromise(operation);

  expect(result).toMatchObject({ _tag: 'Failure', failure: { code: 'uncertain_outcome' } });
  expect(sends).toBe(1);
  expect(launches).toBe(0);
});

test('startup deadline expires when no endpoint appears', async () => {
  let launches = 0;
  const operation = Effect.gen(function* () {
    const platform = yield* Platform;
    return yield* Effect.flatMap(Automation, client => client.send(request, 100)).pipe(
      Effect.provide(AutomationLive),
      Effect.provideService(Platform, {
        ...platform,
        endpoint: Effect.fail(commandError('endpoint_unavailable', 'Not running.')),
        launch: Effect.sync(() => { launches++; }),
      }),
      Effect.result,
    );
  }).pipe(Effect.provide(PlatformLive));

  const result = await Effect.runPromise(operation);

  expect(result).toMatchObject({ _tag: 'Failure', failure: { code: 'launch_timeout' } });
  expect(launches).toBe(1);
});

test('a command cancelled before execution never submits', async () => {
  const controller = new AbortController();
  controller.abort();
  let submissions = 0;
  const automation = { send: () => Effect.sync(() => { submissions++; return { version: 1, requestID: 'unexpected', operation: 'edits.apply', ok: true }; }) };

  const response = await Effect.runPromise(command(['edits', 'apply'], controller.signal).pipe(
    Effect.provideService(Automation, automation), Effect.provide(PlatformLive),
  ));

  expect(response).toMatchObject({ ok: false, error: { code: 'cancelled', retryable: false } });
  expect(submissions).toBe(0);
});
