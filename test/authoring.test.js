// test/authoring.test.js
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { TEMPLATES, SCHEMAS, interpolate } from '../lib/authoring.js';
import { structureArgs, leavesArgs } from '../lib/build-args.js';

test('interpolate replaces all occurrences of a placeholder', () => {
  assert.equal(interpolate('a {{X}} b {{X}}', { X: '1' }), 'a 1 b 1');
});

test('pass1 template carries every placeholder the workflow fills', () => {
  for (const p of ['ALL_DOMAINS_LIST','TARGET_DOMAIN_ID','TARGET_DOMAIN_NAME',
                   'TARGET_DOMAIN_DESCRIPTION','DOMAIN_HINTS','DOMAIN_ANCHOR_TEXTS','DOMAIN_INDEX_PATH']) {
    assert.ok(TEMPLATES.pass1.includes(`{{${p}}}`), `pass1 missing {{${p}}}`);
  }
});

test('pass2 template carries every placeholder', () => {
  for (const p of ['ALL_DOMAINS_SHORT','PARENT_DOMAIN_ID','PARENT_DOMAIN_NAME','PARENT_DOMAIN_DESCRIPTION',
                   'SIBLING_SUBDOMAINS_LIST','TARGET_SUBDOMAIN_ID','TARGET_SUBDOMAIN_NAME',
                   'TARGET_SUBDOMAIN_DESCRIPTION','SUBDOMAIN_SOURCES','SUBDOMAIN_PATH','REVIEW_FINDINGS']) {
    assert.ok(TEMPLATES.pass2.includes(`{{${p}}}`), `pass2 missing {{${p}}}`);
  }
});

test('schemas constrain level and source type enums', () => {
  const level = SCHEMAS.pass2.properties.skills.items.properties.level;
  assert.deepEqual(level.enum, ['foundational','intermediate','advanced','expert']);
  const srcType = SCHEMAS.pass2.properties.sources.items.properties.type;
  assert.deepEqual(srcType.enum, ['book','paper','docs','lectures','course']);
  assert.equal(SCHEMAS.review.properties.verdict.enum.join(','), 'pass,revise');
});

test('structureArgs bundles domains + templates + schemas', () => {
  const seed = { domains: [{ id: 'math', name: 'M', description: 'd' }] };
  const a = structureArgs(seed);
  assert.equal(a.domains.length, 1);
  assert.ok(a.templates.pass1.includes('{{ALL_DOMAINS_LIST}}'));
  assert.ok(a.schemas.pass1 && a.schemas.audit);
});

test('leavesArgs carries the skeleton + templates + schemas', () => {
  const skeleton = [{ id: 'math', name: 'M', description: 'd', children: [] }];
  const a = leavesArgs(skeleton);
  assert.equal(a.skeleton[0].id, 'math');
  assert.ok(a.templates.pass2 && a.schemas.pass2 && a.schemas.review && a.schemas.critic);
});
