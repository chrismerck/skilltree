// test/seed.test.js
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, readFile, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { materializeSeed } from '../lib/seed.js';

test('materializeSeed writes root index + domain stubs', async () => {
  const dir = await mkdtemp(join(tmpdir(), 'st-'));
  try {
    const seed = { domains: [
      { id: 'math', name: 'Mathematics', description: 'M.' },
      { id: 'ai', name: 'AI Fundamentals', description: 'A.' }
    ]};
    await materializeSeed(seed, dir);

    const root = JSON.parse(await readFile(join(dir, 'index.json')));
    assert.deepEqual(root.children, ['math', 'ai']);

    const math = JSON.parse(await readFile(join(dir, 'math/index.json')));
    assert.equal(math.id, 'math');
    assert.equal(math.name, 'Mathematics');
    assert.deepEqual(math.children, []);
    assert.deepEqual(math._sources, []);
  } finally {
    await rm(dir, { recursive: true, force: true });
  }
});
