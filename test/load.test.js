// test/load.test.js
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, mkdir, writeFile, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { loadTree } from '../lib/load.js';

async function fixture() {
  const dir = await mkdtemp(join(tmpdir(), 'st-'));
  const w = async (rel, obj) => {
    await mkdir(join(dir, rel, '..'), { recursive: true }).catch(() => {});
    await writeFile(join(dir, rel), JSON.stringify(obj));
  };
  await w('index.json', { children: ['math'] });
  await w('math/index.json', { id: 'math', name: 'Mathematics', description: 'M', children: ['math.real-analysis'] });
  await w('math/real-analysis.json', {
    id: 'math.real-analysis', name: 'Real Analysis', description: 'RA',
    sources: [{ slug: 'rudin', title: 'PMA', type: 'book', url: 'u' }],
    skills: [{ id: 'math.real-analysis.limits', name: 'Limits', description: 'L', level: 'foundational', prerequisites: [], readings: ['rudin'] }]
  });
  return dir;
}

test('loadTree builds id->node map across files', async () => {
  const dir = await fixture();
  try {
    const { nodes, tree, duplicates } = await loadTree(dir);
    assert.deepEqual(duplicates, []);
    assert.equal(tree.domains.length, 1);
    assert.equal(nodes.get('math').kind, 'domain');
    assert.equal(nodes.get('math.real-analysis').kind, 'subdomain');
    assert.equal(nodes.get('math.real-analysis.limits').kind, 'skill');
    assert.equal(nodes.get('math.real-analysis.limits').subdomainId, 'math.real-analysis');
  } finally {
    await rm(dir, { recursive: true, force: true });
  }
});

test('loadTree reports duplicate ids', async () => {
  const dir = await fixture();
  try {
    // inject a duplicate skill id by reusing the subdomain file content
    await writeFile(join(dir, 'math/index.json'),
      JSON.stringify({ id: 'math', name: 'M', description: 'M', children: ['math.real-analysis', 'math.real-analysis'] }));
    const { duplicates } = await loadTree(dir);
    assert.ok(duplicates.includes('math.real-analysis'));
  } finally {
    await rm(dir, { recursive: true, force: true });
  }
});
