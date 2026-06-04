// test/ids.test.js
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { isValidSlug, isValidId, idDepth, parentId, idToPath } from '../lib/ids.js';

test('isValidSlug accepts kebab, rejects junk', () => {
  assert.equal(isValidSlug('real-analysis'), true);
  assert.equal(isValidSlug('rf'), true);
  assert.equal(isValidSlug('Real-Analysis'), false);
  assert.equal(isValidSlug('real_analysis'), false);
  assert.equal(isValidSlug('-x'), false);
  assert.equal(isValidSlug(''), false);
});

test('isValidId requires every dotted segment to be a slug', () => {
  assert.equal(isValidId('math'), true);
  assert.equal(isValidId('math.real-analysis'), true);
  assert.equal(isValidId('math.real-analysis.metric-spaces'), true);
  assert.equal(isValidId('math..x'), false);
  assert.equal(isValidId('Math.x'), false);
});

test('idDepth and parentId', () => {
  assert.equal(idDepth('math'), 1);
  assert.equal(idDepth('math.real-analysis'), 2);
  assert.equal(idDepth('math.real-analysis.metric-spaces'), 3);
  assert.equal(parentId('math'), null);
  assert.equal(parentId('math.real-analysis'), 'math');
  assert.equal(parentId('math.real-analysis.metric-spaces'), 'math.real-analysis');
});

test('idToPath maps domains and subdomains to files; skills have none', () => {
  assert.equal(idToPath('math'), 'math/index.json');
  assert.equal(idToPath('math.real-analysis'), 'math/real-analysis.json');
  assert.throws(() => idToPath('math.real-analysis.metric-spaces'));
});
