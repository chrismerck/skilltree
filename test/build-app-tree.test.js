import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { loadTree } from '../lib/load.js';
import { buildAppTree } from '../bin/build-app-tree.js';

test('buildAppTree emits one slug per domain/subdomain/leaf', async () => {
  const { tree, nodes } = await loadTree(process.cwd());
  const data = buildAppTree(tree);

  const domains = data.domains.length;
  const subs = data.domains.reduce((n, d) => n + d.subdomains.length, 0);
  const leaves = data.domains.reduce(
    (n, d) => n + d.subdomains.reduce((m, s) => m + s.skills.length, 0), 0);

  // Every node in the authoritative loader must be representable in the bundle.
  assert.equal(domains + subs + leaves, nodes.size);
  assert.ok(leaves > 1500, `expected >1500 leaves, got ${leaves}`);

  // Leaf shape is exactly what get_subdomain returns to the model.
  const leaf = data.domains[0].subdomains[0].skills[0];
  assert.deepEqual(Object.keys(leaf).sort(), ['description', 'id', 'level', 'name']);
});
