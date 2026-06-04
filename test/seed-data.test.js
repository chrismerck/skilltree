// test/seed-data.test.js
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { readFile } from 'node:fs/promises';
import { isValidSlug } from '../lib/ids.js';

const seed = JSON.parse(await readFile(new URL('../seed/domains.json', import.meta.url)));
const SRC_TYPES = new Set(['book', 'paper', 'docs', 'lectures', 'course']);

test('there are 13 domains with unique slug ids and required fields', () => {
  assert.equal(seed.domains.length, 13);
  const ids = seed.domains.map(d => d.id);
  assert.equal(new Set(ids).size, 13, 'domain ids unique');
  for (const d of seed.domains) {
    assert.ok(isValidSlug(d.id), `domain id slug: ${d.id}`);
    assert.ok(d.name && d.description, `name+description: ${d.id}`);
  }
  assert.deepEqual(ids, ['math','phys','ee','hw','cs','swe','sys','sec','ai','aai','phil','comm','bus']);
});

test('hints are strings; anchorTexts are well-formed and slug-unique across the whole seed', () => {
  const allSlugs = new Set();
  for (const d of seed.domains) {
    for (const h of d.hints ?? []) assert.equal(typeof h, 'string');
    for (const a of d.anchorTexts ?? []) {
      assert.ok(isValidSlug(a.slug), `anchor slug: ${a.slug}`);
      assert.ok(a.title, `anchor title: ${a.slug}`);
      assert.ok(SRC_TYPES.has(a.type), `anchor type: ${a.slug}`);
      assert.equal(allSlugs.has(a.slug), false, `anchor slug unique: ${a.slug}`);
      allSlugs.add(a.slug);
    }
  }
});

test('required anchor texts are present', () => {
  const slugs = new Set(seed.domains.flatMap(d => (d.anchorTexts ?? []).map(a => a.slug)));
  for (const s of ['lee-seshia-embedded','bostrom-superintelligence','jurafsky-slp3',
                   'vaswani-attention','llama3','deepseek-r1','horowitz-hill-aoe',
                   'arrl-handbook','tanenbaum-mos','tanenbaum-networks','garey-johnson']) {
    assert.ok(slugs.has(s), `missing anchor: ${s}`);
  }
});
