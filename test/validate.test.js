// test/validate.test.js
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { validateTree } from '../lib/validate.js';

// Build an in-memory loaded-tree shape: { tree, nodes, duplicates }.
function build(domains) {
  const nodes = new Map();
  const tree = { domains: [] };
  for (const d of domains) {
    nodes.set(d.id, { ...d, kind: 'domain' });
    d._subdomains = d._subdomains ?? [];
    for (const s of d._subdomains) {
      nodes.set(s.id, { ...s, kind: 'subdomain' });
      for (const sk of s.skills ?? []) nodes.set(sk.id, { ...sk, kind: 'skill', subdomainId: s.id });
    }
    tree.domains.push(d);
  }
  return { tree, nodes, duplicates: [] };
}

const goodSkill = (id, extra = {}) => ({
  id, name: id, description: 'd', level: 'foundational', prerequisites: [], readings: ['src'], ...extra
});
const goodSub = (id, skills) => ({ id, name: id, description: 'd', sources: [{ slug: 'src', title: 't', type: 'book', url: 'u' }], skills });

test('a well-formed tree has no errors', () => {
  const loaded = build([{ id: 'math', name: 'M', description: 'd',
    children: ['math.ra'], _subdomains: [goodSub('math.ra', [goodSkill('math.ra.limits')])] }]);
  const { errors } = validateTree(loaded);
  assert.deepEqual(errors, []);
});

test('unresolved prerequisite is an error', () => {
  const loaded = build([{ id: 'math', name: 'M', description: 'd',
    children: ['math.ra'], _subdomains: [goodSub('math.ra',
      [goodSkill('math.ra.limits', { prerequisites: ['math.ra.nope'] })])] }]);
  const { errors } = validateTree(loaded);
  assert.ok(errors.some(e => e.includes('math.ra.nope')));
});

test('reading slug not in subdomain sources is an error', () => {
  const loaded = build([{ id: 'math', name: 'M', description: 'd',
    children: ['math.ra'], _subdomains: [goodSub('math.ra',
      [goodSkill('math.ra.limits', { readings: ['ghost'] })])] }]);
  const { errors } = validateTree(loaded);
  assert.ok(errors.some(e => e.includes('ghost')));
});

test('invalid level is an error', () => {
  const loaded = build([{ id: 'math', name: 'M', description: 'd',
    children: ['math.ra'], _subdomains: [goodSub('math.ra',
      [goodSkill('math.ra.limits', { level: 'wizard' })])] }]);
  const { errors } = validateTree(loaded);
  assert.ok(errors.some(e => e.includes('wizard')));
});

test('prerequisite cycle is an error', () => {
  const a = goodSkill('math.ra.a', { prerequisites: ['math.ra.b'] });
  const b = goodSkill('math.ra.b', { prerequisites: ['math.ra.a'] });
  const loaded = build([{ id: 'math', name: 'M', description: 'd',
    children: ['math.ra'], _subdomains: [goodSub('math.ra', [a, b])] }]);
  const { errors } = validateTree(loaded);
  assert.ok(errors.some(e => e.toLowerCase().includes('cycle')));
});

test('anchor-text coverage check (with seed) flags a missing anchor', () => {
  const loaded = build([{ id: 'hw', name: 'H', description: 'd',
    children: ['hw.embedded'], _subdomains: [goodSub('hw.embedded', [goodSkill('hw.embedded.rtos')])] }]);
  const seed = { domains: [{ id: 'hw', anchorTexts: [{ slug: 'lee-seshia-embedded' }] }] };
  const { errors } = validateTree(loaded, { seed });
  assert.ok(errors.some(e => e.includes('lee-seshia-embedded')));
});
