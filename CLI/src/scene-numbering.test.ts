import { expect, test } from 'bun:test';
import { Effect } from 'effect';
import { operations } from '../contract';
import { parseArguments, ServicesLive } from './main';

test('scene-number edits preserve the stable scene identity and literal label across the CLI', async () => {
  const { request } = await Effect.runPromise(parseArguments([
    'scenes', 'edit-number', '--document', 'document', '--revision', 'revision',
    '--request-id', 'number-once', '--json', JSON.stringify({ sceneID: 'persistent-scene', number: '12aa' }),
  ]).pipe(Effect.provide(ServicesLive)));

  expect(request).toMatchObject({
    operation: 'scenes.edit-number', documentID: 'document', expectedRevision: 'revision', requestID: 'number-once',
    parameters: { sceneID: 'persistent-scene', number: '12aa' },
  });
});

test('renumbering requires explicit confirmation in the shared native contract', () => {
  expect(operations['scenes.renumber']!.parameters).toMatchObject({ required: ['confirm'], properties: { confirm: { const: true } } });
  expect(operations['scenes.renumber']!.revision).toBe('source');
});
