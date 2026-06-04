---
title: Skill Tree — Implementation Plan
subtitle: Seed tooling, validator, and the two-pass curriculum-grounded authoring workflow
date: June 4, 2026
---

# Skill Tree Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development (recommended) or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the tooling that seeds and validates a 3-level JSON skill tree, plus the two-pass `Workflow` that authors its ~1300 curriculum-grounded skills with three self-review gates.

**Architecture:** Plain Node.js (ESM, built-in `node:test`, zero dependencies) provides the testable core — id helpers, a seed materializer, a tree loader, and a validator. Authoring is done by the `Workflow` tool: subagents do web research and write JSON files; the workflow script is pure orchestration that receives templates/schemas/seed via `args`. Pass 1 expands domains → subdomains (+ Gate 1 structure audit); Pass 2 expands subdomains → skills (+ Gate 2 per-subdomain review); Gate 3 is the Node validator plus a completeness critic. Spec: `docs/plans/2026-06-04-skill-tree-design.md`.

**Tech Stack:** Node.js ≥ 20 (ESM, `node:test`, `node:fs/promises`), no external packages. The Claude Code `Workflow` tool for the authoring run.

---

## File structure

```
package.json                      # ESM project, node:test, scripts
.gitignore
README.md                         # how to seed / validate / build
seed/domains.json                 # the 13 domains: name, description, hints, anchorTexts (single source of truth)
lib/ids.js                        # id slug/path helpers (pure)
lib/load.js                       # index-driven tree loader -> id->node map (+ duplicate detection)
lib/validate.js                   # all §9 deterministic checks (pure, takes loaded tree)
lib/authoring.js                  # prompt TEMPLATES, JSON SCHEMAS, interpolate() (the canon, tested)
lib/build-args.js                 # assemble the Workflow args {domains, templates, schemas} from seed + authoring
bin/seed.js                       # CLI: seed/domains.json -> root index.json + <domain>/index.json stubs
bin/validate.js                   # CLI: load tree + validate, print report, exit nonzero on errors
bin/print-build-args.js           # CLI: print Workflow args JSON (for the structure/leaves runs)
workflows/build-structure.mjs     # Workflow A: Pass 1 + Gate 1 (run via the Workflow tool)
workflows/build-leaves.mjs        # Workflow B: Pass 2 + Gate 2 + Gate 3 critic
test/ids.test.js
test/seed-data.test.js
test/seed.test.js
test/load.test.js
test/validate.test.js
test/authoring.test.js
# generated data tree (committed): index.json, <domain>/index.json, <domain>/<subdomain>.json
# build artifacts (committed for the human gate): build/skeleton.json, build/leaves.json
```

**Decisions locked here (implementation-level):** (1) The data tree lives at the repo root exactly as the spec §4 shows; the loader is *index-driven* (it only reads files referenced from `index.json` children), so tooling dirs never interfere. (2) Authoring subagents **write their own JSON files** and **also return** the schema-validated object (used for downstream context and gate review); the Node validator is the source of truth for correctness of the written files. (3) The two-pass split maps to two `Workflow` invocations with a human go/no-go between them; the Pass-1 skeleton is persisted to `build/skeleton.json` and fed to Pass 2 via `args`.

---

# Phase A — Tooling & seed

## Task 1: Project scaffold

**Files:**
- Create: `package.json`
- Create: `.gitignore`
- Create: `README.md`

- [ ] **Step 1: Create `package.json`**

```json
{
  "name": "skilltree",
  "version": "0.0.0",
  "private": true,
  "type": "module",
  "engines": { "node": ">=20" },
  "scripts": {
    "test": "node --test",
    "seed": "node bin/seed.js",
    "validate": "node bin/validate.js",
    "build-args": "node bin/print-build-args.js"
  }
}
```

- [ ] **Step 2: Create `.gitignore`**

```
node_modules/
*.log
.DS_Store
```

- [ ] **Step 3: Create `README.md`**

```markdown
# Skill Tree

A 3-level JSON skill tree (domain → subdomain → skill). See `docs/plans/2026-06-04-skill-tree-design.md`.

## Commands
- `npm test` — run the unit tests
- `npm run seed` — write root `index.json` + the 13 domain `index.json` stubs from `seed/domains.json`
- `npm run validate` — load and validate the whole tree
- `npm run build-args -- <structure|leaves>` — print the Workflow `args` JSON for an authoring run

## Build (authoring)
1. `npm run seed`
2. Run `workflows/build-structure.mjs` via the Workflow tool with `args` from `build-args structure`; save its `skeleton` to `build/skeleton.json`.
3. Review `build/skeleton.json`; `npm run validate` (structure-only).
4. Run `workflows/build-leaves.mjs` with `args` from `build-args leaves`.
5. `npm run validate`.
```

- [ ] **Step 4: Verify Node test runner works**

Run: `node --test`
Expected: exits 0 with "tests 0" (no test files yet) — confirms the toolchain runs.

- [ ] **Step 5: Commit**

```bash
git add package.json .gitignore README.md
git commit -m "chore: scaffold skilltree node project"
```

---

## Task 2: Id helpers (`lib/ids.js`)

**Files:**
- Create: `lib/ids.js`
- Test: `test/ids.test.js`

- [ ] **Step 1: Write the failing test**

```js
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
```

- [ ] **Step 2: Run test to verify it fails**

Run: `node --test test/ids.test.js`
Expected: FAIL — cannot find module `../lib/ids.js`.

- [ ] **Step 3: Write `lib/ids.js`**

```js
// Id helpers. Ids are dotted, lowercase, kebab-case slugs; segments are the tree path.
const SLUG_RE = /^[a-z0-9]+(?:-[a-z0-9]+)*$/;

export function isValidSlug(slug) {
  return typeof slug === 'string' && SLUG_RE.test(slug);
}

export function isValidId(id) {
  return typeof id === 'string' && id.length > 0 && id.split('.').every(isValidSlug);
}

export function idDepth(id) {
  return id.split('.').length; // 1=domain, 2=subdomain, 3=skill
}

export function parentId(id) {
  const parts = id.split('.');
  return parts.length <= 1 ? null : parts.slice(0, -1).join('.');
}

export function idToPath(id) {
  const parts = id.split('.');
  if (parts.length === 1) return `${parts[0]}/index.json`;
  if (parts.length === 2) return `${parts[0]}/${parts[1]}.json`;
  throw new Error(`skills are stored inline; no file path for id "${id}"`);
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `node --test test/ids.test.js`
Expected: PASS (4 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/ids.js test/ids.test.js
git commit -m "feat: id slug/path helpers"
```

---

## Task 3: Seed data (`seed/domains.json`)

**Files:**
- Create: `seed/domains.json`
- Test: `test/seed-data.test.js`

- [ ] **Step 1: Write the failing test (validates the seed data's shape/consistency)**

```js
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
```

- [ ] **Step 2: Run test to verify it fails**

Run: `node --test test/seed-data.test.js`
Expected: FAIL — cannot read `../seed/domains.json`.

- [ ] **Step 3: Write `seed/domains.json`**

```json
{
  "domains": [
    { "id": "math", "name": "Mathematics",
      "description": "Pure mathematical foundations spanning analysis, algebra, geometry, discrete mathematics, probability, logic, and optimization." },
    { "id": "phys", "name": "Physics",
      "description": "Classical and modern physics — mechanics, electromagnetism, thermodynamics, quantum mechanics, and the physics underlying devices." },
    { "id": "ee", "name": "Electrical Engineering",
      "description": "Circuits, signals and systems, control, electromagnetics, RF, power, and analog/digital design.",
      "hints": ["Go fairly deep on RF & wireless: lightly theoretical but largely practical (antennas, propagation, transmission lines, transceivers, modulation, SDR), including an amateur-radio / ham-licensing track."],
      "anchorTexts": [
        { "slug": "horowitz-hill-aoe", "title": "The Art of Electronics", "authors": "Horowitz & Hill", "type": "book", "url": "" },
        { "slug": "arrl-handbook", "title": "The ARRL Handbook for Radio Communications", "authors": "ARRL", "type": "book", "url": "" }
      ] },
    { "id": "hw", "name": "Hardware & Embedded",
      "description": "Digital logic, computer architecture, PCB design, firmware, FPGA, and embedded systems.",
      "anchorTexts": [
        { "slug": "lee-seshia-embedded", "title": "Introduction to Embedded Systems: A Cyber-Physical Systems Approach", "authors": "Lee & Seshia", "type": "book", "url": "" }
      ] },
    { "id": "cs", "name": "Computer Science",
      "description": "Theoretical foundations — algorithms, data structures, theory of computation, programming-language theory, and compilers.",
      "anchorTexts": [
        { "slug": "garey-johnson", "title": "Computers and Intractability: A Guide to the Theory of NP-Completeness", "authors": "Garey & Johnson", "type": "book", "url": "" }
      ] },
    { "id": "swe", "name": "Software Engineering",
      "description": "Programming languages in practice, software design and architecture, testing, tooling, and web/mobile development." },
    { "id": "sys", "name": "Systems & Infrastructure",
      "description": "Operating systems, networking, distributed systems, databases, cloud, and SRE/DevOps.",
      "anchorTexts": [
        { "slug": "tanenbaum-mos", "title": "Modern Operating Systems", "authors": "Andrew S. Tanenbaum", "type": "book", "url": "" },
        { "slug": "tanenbaum-networks", "title": "Computer Networks", "authors": "Andrew S. Tanenbaum", "type": "book", "url": "" }
      ] },
    { "id": "sec", "name": "Security & Cryptography",
      "description": "Cryptography, application and network security, reverse engineering, and defensive security." },
    { "id": "ai", "name": "AI Fundamentals",
      "description": "Machine learning, deep learning, data, the math of intelligence, AI safety (technical and societal), and staying current with foundational research from major AI labs.",
      "hints": [
        "Cover the complete AI system stack end-to-end — numerical foundations and backpropagation/autodiff, architectures (transformers et al.), training and optimization, inference and serving, and evaluation — so every moving piece of a full AI system is understood.",
        "Ground skills in seminal papers and key book chapters, not textbooks alone, since the field moves fast.",
        "Stay current with foundational research from Anthropic, OpenAI, and other major labs (scaling, alignment, interpretability)."
      ],
      "anchorTexts": [
        { "slug": "bostrom-superintelligence", "title": "Superintelligence: Paths, Dangers, Strategies", "authors": "Nick Bostrom", "type": "book", "url": "" },
        { "slug": "jurafsky-slp3", "title": "Speech and Language Processing (SLP3), sequence-models chapter", "authors": "Jurafsky & Martin", "type": "book", "url": "https://web.stanford.edu/~jurafsky/slp3/old_aug24/9.pdf" },
        { "slug": "vaswani-attention", "title": "Attention Is All You Need", "authors": "Vaswani et al.", "type": "paper", "url": "" },
        { "slug": "llama3", "title": "The Llama 3 Herd of Models", "authors": "Meta AI", "type": "paper", "url": "" },
        { "slug": "deepseek-r1", "title": "DeepSeek-R1: Incentivizing Reasoning Capability in LLMs via RL", "authors": "DeepSeek-AI", "type": "paper", "url": "" }
      ] },
    { "id": "aai", "name": "Applied AI",
      "description": "Using AI in products, AI-driven engineering, agentic systems and workflows, organizational AI security/governance, fluency in major-lab product documentation, and tracking new model/feature releases.",
      "hints": [
        "Cover agentic workflows / orchestration and building/operating agent harnesses (tool use, memory, planning loops, evals).",
        "Deep fluency in Anthropic and OpenAI product documentation (APIs, SDKs, tools, features).",
        "Track new model and feature releases from major labs and fold them into products and engineering."
      ] },
    { "id": "phil", "name": "Philosophy, Reasoning & Ethics",
      "description": "Logic, epistemology, philosophy of science, and ethics including technology ethics." },
    { "id": "comm", "name": "Communication & Languages",
      "description": "Natural/human languages, technical writing, presentation, and collaboration." },
    { "id": "bus", "name": "Business & Product",
      "description": "Product management, strategy, finance, operations, marketing/sales, and leadership/management." }
  ]
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `node --test test/seed-data.test.js`
Expected: PASS (3 tests).

- [ ] **Step 5: Commit**

```bash
git add seed/domains.json test/seed-data.test.js
git commit -m "feat: seed data for the 13 domains (hints + anchor texts)"
```

---

## Task 4: Seed materializer (`lib/seed.js`)

**Files:**
- Create: `lib/seed.js`
- Test: `test/seed.test.js`

- [ ] **Step 1: Write the failing test**

```js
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
```

- [ ] **Step 2: Run test to verify it fails**

Run: `node --test test/seed.test.js`
Expected: FAIL — cannot find `../lib/seed.js`.

- [ ] **Step 3: Write `lib/seed.js`**

```js
import { writeFile, mkdir } from 'node:fs/promises';
import { join, dirname } from 'node:path';

async function writeJson(root, rel, obj) {
  const p = join(root, rel);
  await mkdir(dirname(p), { recursive: true });
  await writeFile(p, JSON.stringify(obj, null, 2) + '\n');
}

// Writes root index.json (ordered domain ids) + one <domain>/index.json stub per domain.
export async function materializeSeed(seed, root = '.') {
  await writeJson(root, 'index.json', { children: seed.domains.map(d => d.id) });
  for (const d of seed.domains) {
    await writeJson(root, `${d.id}/index.json`, {
      id: d.id, name: d.name, description: d.description, children: [], _sources: []
    });
  }
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `node --test test/seed.test.js`
Expected: PASS.

- [ ] **Step 5: Commit**

```bash
git add lib/seed.js test/seed.test.js
git commit -m "feat: seed materializer (root index + domain stubs)"
```

---

## Task 5: Seed CLI (`bin/seed.js`) and generate the seed tree

**Files:**
- Create: `bin/seed.js`

- [ ] **Step 1: Write `bin/seed.js`**

```js
#!/usr/bin/env node
import { readFile } from 'node:fs/promises';
import { materializeSeed } from '../lib/seed.js';

const seed = JSON.parse(await readFile(new URL('../seed/domains.json', import.meta.url)));
await materializeSeed(seed, process.cwd());
console.log(`seeded ${seed.domains.length} domains: ${seed.domains.map(d => d.id).join(', ')}`);
```

- [ ] **Step 2: Run the seed CLI**

Run: `node bin/seed.js`
Expected: prints `seeded 13 domains: math, phys, ee, hw, cs, swe, sys, sec, ai, aai, phil, comm, bus` and creates `index.json` + 13 `<domain>/index.json` files.

- [ ] **Step 3: Spot-check output**

Run: `cat index.json && cat ai/index.json`
Expected: root lists 13 ids in order; `ai/index.json` has id/name/description with `children: []`.

- [ ] **Step 4: Commit the generated seed tree**

```bash
git add bin/seed.js index.json math phys ee hw cs swe sys sec ai aai phil comm bus
git commit -m "feat: seed CLI + generated root index and 13 domain stubs"
```

---

## Task 6: Tree loader (`lib/load.js`)

**Files:**
- Create: `lib/load.js`
- Test: `test/load.test.js`

- [ ] **Step 1: Write the failing test**

```js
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
```

- [ ] **Step 2: Run test to verify it fails**

Run: `node --test test/load.test.js`
Expected: FAIL — cannot find `../lib/load.js`.

- [ ] **Step 3: Write `lib/load.js`**

```js
import { readFile } from 'node:fs/promises';
import { join } from 'node:path';
import { idToPath } from './ids.js';

// Index-driven loader: reads only files referenced from index.json children.
// Returns { tree, nodes: Map<id,node>, duplicates: string[] }.
export async function loadTree(root = '.') {
  const readJson = async (rel) => JSON.parse(await readFile(join(root, rel), 'utf8'));
  const nodes = new Map();
  const duplicates = [];
  const set = (id, node) => { if (nodes.has(id)) duplicates.push(id); nodes.set(id, node); };

  const rootIndex = await readJson('index.json');
  const tree = { root: rootIndex, domains: [] };

  for (const domainId of rootIndex.children) {
    const domain = await readJson(idToPath(domainId));
    set(domain.id, { ...domain, kind: 'domain' });
    domain._subdomains = [];
    for (const subId of domain.children ?? []) {
      const sub = await readJson(idToPath(subId));
      set(sub.id, { ...sub, kind: 'subdomain' });
      for (const skill of sub.skills ?? []) {
        set(skill.id, { ...skill, kind: 'skill', subdomainId: sub.id });
      }
      domain._subdomains.push(sub);
    }
    tree.domains.push(domain);
  }
  return { tree, nodes, duplicates };
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `node --test test/load.test.js`
Expected: PASS (2 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/load.js test/load.test.js
git commit -m "feat: index-driven tree loader with duplicate detection"
```

---

## Task 7: Validator (`lib/validate.js`)

**Files:**
- Create: `lib/validate.js`
- Test: `test/validate.test.js`

- [ ] **Step 1: Write the failing test**

```js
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
```

- [ ] **Step 2: Run test to verify it fails**

Run: `node --test test/validate.test.js`
Expected: FAIL — cannot find `../lib/validate.js`.

- [ ] **Step 3: Write `lib/validate.js`**

```js
import { isValidId, idDepth, parentId } from './ids.js';

const LEVELS = new Set(['foundational', 'intermediate', 'advanced', 'expert']);
const inRange = (n, lo, hi) => n >= lo && n <= hi;

// loaded = { tree, nodes, duplicates }. opts.seed (optional) enables anchor-text coverage.
// Returns { errors: string[], warnings: string[] }.
export function validateTree(loaded, opts = {}) {
  const { tree, nodes, duplicates = [] } = loaded;
  const errors = [];
  const warnings = [];
  const err = (m) => errors.push(m);
  const warn = (m) => warnings.push(m);

  for (const id of duplicates) err(`duplicate id: ${id}`);
  if (!inRange(tree.domains.length, 8, 16)) warn(`domain count ${tree.domains.length} outside 8–16`);

  for (const [id] of nodes) if (!isValidId(id)) err(`malformed id: ${id}`);

  for (const domain of tree.domains) {
    if (idDepth(domain.id) !== 1) err(`domain id not depth 1: ${domain.id}`);
    const subs = domain._subdomains ?? [];
    if (!inRange(subs.length, 8, 13)) warn(`domain ${domain.id}: ${subs.length} subdomains (outside 8–13)`);

    for (const sub of subs) {
      if (parentId(sub.id) !== domain.id) err(`subdomain ${sub.id}: not under domain ${domain.id}`);
      const slugs = new Set();
      for (const s of sub.sources ?? []) {
        if (slugs.has(s.slug)) err(`subdomain ${sub.id}: duplicate source slug ${s.slug}`);
        slugs.add(s.slug);
      }
      const skills = sub.skills ?? [];
      if (!inRange(skills.length, 8, 13)) warn(`subdomain ${sub.id}: ${skills.length} skills (outside 8–13)`);
      for (const sk of skills) {
        if (!LEVELS.has(sk.level)) err(`skill ${sk.id}: invalid level "${sk.level}"`);
        if (parentId(sk.id) !== sub.id) err(`skill ${sk.id}: id not under subdomain ${sub.id}`);
        for (const slug of sk.readings ?? []) {
          if (!slugs.has(slug)) err(`skill ${sk.id}: reading "${slug}" not in subdomain sources`);
        }
        for (const pre of sk.prerequisites ?? []) {
          if (!nodes.has(pre)) err(`skill ${sk.id}: prerequisite "${pre}" does not resolve`);
        }
      }
    }
  }

  // Acyclicity over the prerequisite graph; subdomain pointers expand to their skills.
  const skillIds = [...nodes].filter(([, n]) => n.kind === 'skill').map(([id]) => id);
  const expand = (pre) => {
    const n = nodes.get(pre);
    if (!n) return [];
    if (n.kind === 'skill') return [pre];
    if (n.kind === 'subdomain') return (n.skills ?? []).map(s => s.id);
    return [];
  };
  const edges = new Map();
  for (const id of skillIds) {
    const outs = [];
    for (const pre of nodes.get(id).prerequisites ?? []) outs.push(...expand(pre));
    edges.set(id, outs);
  }
  const color = new Map(skillIds.map(id => [id, 0])); // 0 white, 1 gray, 2 black
  const stack = [];
  let cycle = null;
  const visit = (u) => {
    color.set(u, 1); stack.push(u);
    for (const v of edges.get(u) ?? []) {
      if (!color.has(v)) continue;
      if (color.get(v) === 1) { cycle = [...stack, v]; return true; }
      if (color.get(v) === 0 && visit(v)) return true;
    }
    stack.pop(); color.set(u, 2); return false;
  };
  for (const id of skillIds) { if (color.get(id) === 0 && visit(id)) break; }
  if (cycle) err(`prerequisite cycle: ${cycle.join(' -> ')}`);

  // Optional: every seeded anchor-text slug must appear in some subdomain's sources within its domain.
  if (opts.seed) {
    for (const d of opts.seed.domains ?? []) {
      const domain = tree.domains.find(x => x.id === d.id);
      if (!domain) continue;
      const present = new Set((domain._subdomains ?? []).flatMap(s => (s.sources ?? []).map(x => x.slug)));
      for (const a of d.anchorTexts ?? []) {
        if (!present.has(a.slug)) err(`domain ${d.id}: anchor text "${a.slug}" not found in any subdomain sources`);
      }
    }
  }

  return { errors, warnings };
}
```

- [ ] **Step 4: Run test to verify it passes**

Run: `node --test test/validate.test.js`
Expected: PASS (6 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/validate.js test/validate.test.js
git commit -m "feat: deterministic tree validator (§9 checks + anchor coverage)"
```

---

## Task 8: Validate CLI (`bin/validate.js`)

**Files:**
- Create: `bin/validate.js`

- [ ] **Step 1: Write `bin/validate.js`**

```js
#!/usr/bin/env node
import { readFile } from 'node:fs/promises';
import { loadTree } from '../lib/load.js';
import { validateTree } from '../lib/validate.js';

const seed = JSON.parse(await readFile(new URL('../seed/domains.json', import.meta.url)));
const loaded = await loadTree(process.cwd());
const { errors, warnings } = validateTree(loaded, { seed });

for (const w of warnings) console.warn(`WARN  ${w}`);
for (const e of errors) console.error(`ERROR ${e}`);
const skills = [...loaded.nodes.values()].filter(n => n.kind === 'skill').length;
console.log(`\n${loaded.tree.domains.length} domains, ${loaded.nodes.size} nodes, ${skills} skills — ${errors.length} errors, ${warnings.length} warnings`);
process.exit(errors.length ? 1 : 0);
```

- [ ] **Step 2: Run against the current seed-only tree**

Run: `node bin/validate.js`
Expected: many WARNs (domains have 0 subdomains; anchor texts not yet placed → those become ERRORs since sources are empty). This is expected before authoring. Confirm it runs and reports; exit code 1 is acceptable at this stage.

> Note: anchor-coverage and count checks only pass once authoring is done. Before Phase C, the CLI is expected to report errors/warnings — that's correct behavior, not a bug.

- [ ] **Step 3: Commit**

```bash
git add bin/validate.js
git commit -m "feat: validate CLI"
```

---

# Phase B — Authoring workflow

## Task 9: Prompt templates & schemas (`lib/authoring.js`)

**Files:**
- Create: `lib/authoring.js`
- Test: `test/authoring.test.js`

- [ ] **Step 1: Write the failing test**

```js
// test/authoring.test.js
import { test } from 'node:test';
import assert from 'node:assert/strict';
import { TEMPLATES, SCHEMAS, interpolate } from '../lib/authoring.js';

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
```

- [ ] **Step 2: Run test to verify it fails**

Run: `node --test test/authoring.test.js`
Expected: FAIL — cannot find `../lib/authoring.js`.

- [ ] **Step 3: Write `lib/authoring.js`**

```js
// Canonical prompt templates + output schemas for the authoring workflow.
// The Workflow script receives these via `args` (it cannot import modules), so this
// module is the single tested source of truth; bin/print-build-args.js ships it to the run.

export function interpolate(tpl, vars) {
  return Object.entries(vars).reduce((s, [k, v]) => s.split(`{{${k}}}`).join(v ?? ''), tpl);
}

const SOURCE_SCHEMA = {
  type: 'object',
  required: ['slug', 'title', 'type', 'url'],
  properties: {
    slug: { type: 'string' },
    title: { type: 'string' },
    authors: { type: 'string' },
    type: { type: 'string', enum: ['book', 'paper', 'docs', 'lectures', 'course'] },
    url: { type: 'string' }
  }
};

export const SCHEMAS = {
  pass1: {
    type: 'object',
    required: ['id', 'name', 'description', 'children'],
    properties: {
      id: { type: 'string' }, name: { type: 'string' }, description: { type: 'string' },
      _sources: { type: 'array', items: { type: 'string' } },
      children: {
        type: 'array',
        items: {
          type: 'object',
          required: ['id', 'name', 'description', 'sources'],
          properties: {
            id: { type: 'string' }, name: { type: 'string' }, description: { type: 'string' },
            sources: { type: 'array', items: SOURCE_SCHEMA }
          }
        }
      }
    }
  },
  pass2: {
    type: 'object',
    required: ['id', 'name', 'description', 'sources', 'skills'],
    properties: {
      id: { type: 'string' }, name: { type: 'string' }, description: { type: 'string' },
      sources: { type: 'array', items: SOURCE_SCHEMA },
      skills: {
        type: 'array',
        items: {
          type: 'object',
          required: ['id', 'name', 'description', 'level', 'prerequisites', 'readings'],
          properties: {
            id: { type: 'string' }, name: { type: 'string' }, description: { type: 'string' },
            level: { type: 'string', enum: ['foundational', 'intermediate', 'advanced', 'expert'] },
            prerequisites: { type: 'array', items: { type: 'string' } },
            readings: { type: 'array', items: { type: 'string' } }
          }
        }
      }
    }
  },
  review: {
    type: 'object',
    required: ['verdict', 'findings'],
    properties: {
      verdict: { type: 'string', enum: ['pass', 'revise'] },
      findings: {
        type: 'array',
        items: {
          type: 'object',
          required: ['severity', 'topic', 'message'],
          properties: { severity: { type: 'string' }, topic: { type: 'string' }, message: { type: 'string' } }
        }
      }
    }
  },
  audit: {
    type: 'object',
    required: ['findings'],
    properties: {
      findings: {
        type: 'array',
        items: {
          type: 'object',
          required: ['severity', 'domain', 'issue', 'suggestion'],
          properties: {
            severity: { type: 'string' }, domain: { type: 'string' },
            issue: { type: 'string' }, suggestion: { type: 'string' }
          }
        }
      }
    }
  },
  critic: {
    type: 'object',
    required: ['findings'],
    properties: {
      findings: {
        type: 'array',
        items: {
          type: 'object',
          required: ['severity', 'area', 'issue'],
          properties: { severity: { type: 'string' }, area: { type: 'string' }, issue: { type: 'string' } }
        }
      }
    }
  }
};

export const TEMPLATES = {
  pass1: `You are authoring one level of a hierarchical professional-development "skill tree" for a technology company spanning both hardware and software. The tree has EXACTLY 3 levels — DOMAIN -> SUBDOMAIN -> SKILL — each branching about 10 ways.

PROJECT INTENT: Map the domains of expertise a tech company needs, grounded in the curricula of reputable university programs and the practical systems work done in industry. It serves as a map for professional development.

THE TOP-LEVEL DOMAINS (context so you understand boundaries and do NOT stray into a sibling domain's territory):
{{ALL_DOMAINS_LIST}}

YOUR TASK: Produce the SUBDOMAIN breakdown for the domain **{{TARGET_DOMAIN_NAME}}** (id: \`{{TARGET_DOMAIN_ID}}\`). Description: {{TARGET_DOMAIN_DESCRIPTION}}

MUST-COVER (ensure your breakdown gives a clear home to each of these): {{DOMAIN_HINTS}}

ANCHOR TEXTS (canonical works that MUST appear in the appropriate subdomain's foundational \`sources\` — place each in the best-fitting subdomain, creating one if your breakdown lacks it, and reuse the given slug verbatim): {{DOMAIN_ANCHOR_TEXTS}}

- Output about 10 subdomains (8-12 acceptable) that cleanly partition this domain, following how reputable university programs structure their undergraduate and early-graduate curriculum.
- BEFORE writing, RESEARCH with web search: consult 2-4 real university curricula/course catalogs AND standard textbook tables of contents. Favor reputable programs (MIT, Stanford, CMU, Cambridge, Berkeley). Actually perform the searches; do not rely on memory alone.
- Avoid overlap with the OTHER domains (their scopes are listed above).
- Order subdomains in a sensible curriculum progression (foundational first).

For each subdomain provide: id (\`{{TARGET_DOMAIN_ID}}.<kebab-slug>\`), name, description (1-2 sentences), and a draft \`sources\` list — the FOUNDATIONAL/AUTHORITATIVE works (canonical textbooks; or where no canonical book exists, the authoritative documentation, lecture series, or papers). Each source: { slug (short, unique within the subdomain), title, authors (if any), type (book|paper|docs|lectures|course), url }. List 2-5 genuinely authoritative works. Include the ANCHOR TEXTS in the right subdomain, reusing their slugs.

FILE OUTPUT: Using the Write tool, write the domain index file to \`{{DOMAIN_INDEX_PATH}}\` as JSON: { "id", "name", "description", "children": [ordered subdomain ids], "_sources": [URL strings of curricula consulted] }.

Then RETURN as your structured output: { id, name, description, _sources, children: [ { id, name, description, sources } ] } — the full subdomain stubs WITH their draft sources.`,

  pass2: `You are authoring the LEAF level of a hierarchical professional-development "skill tree" for a technology company spanning hardware and software. The tree has EXACTLY 3 levels — DOMAIN -> SUBDOMAIN -> SKILL. You are filling in the ~10 SKILLS for ONE subdomain.

PROJECT INTENT: Map the domains of expertise a tech company needs, grounded in reputable university curricula and real industry practice.

=== ANCESTOR & SIBLING CONTEXT ===
TOP-LEVEL DOMAINS (great-uncles): {{ALL_DOMAINS_SHORT}}

PARENT DOMAIN — \`{{PARENT_DOMAIN_ID}}\` ({{PARENT_DOMAIN_NAME}}): {{PARENT_DOMAIN_DESCRIPTION}}

SIBLING SUBDOMAINS within \`{{PARENT_DOMAIN_ID}}\` (uncles — do NOT duplicate their material; point cross-subdomain prerequisites at them):
{{SIBLING_SUBDOMAINS_LIST}}

=== YOUR TARGET SUBDOMAIN ===
id: \`{{TARGET_SUBDOMAIN_ID}}\`
name: {{TARGET_SUBDOMAIN_NAME}}
description: {{TARGET_SUBDOMAIN_DESCRIPTION}}
DRAFT FOUNDATIONAL SOURCES (compiled by Pass 1 — treat as the canon; cite them from your skills, and refine/extend only if a genuinely authoritative work is missing):
{{SUBDOMAIN_SOURCES}}

=== YOUR TASK ===
Produce about 10 SKILLS (8-12 acceptable) following how a rigorous university sequence and standard texts organize this subdomain.
- BEFORE writing, RESEARCH with web search: consult a real syllabus or two AND a standard source's table of contents. Do not rely on memory alone.
- Each skill: id (\`{{TARGET_SUBDOMAIN_ID}}.<kebab-slug>\`), name, description (1-2 sentences: what the learner can do), level (EXACTLY one of "foundational"|"intermediate"|"advanced"|"expert"), prerequisites (array of skill ids: reference skills in THIS subdomain by full id; for outside deps reference a sibling subdomain id; [] if none), readings (array of source slugs from this subdomain's \`sources\`; >=1 for any non-trivial skill).
- You MAY add new sources to \`sources\` (additional readings, same shape) and cite them, but preserve the Pass 1 foundational canon.
- Order skills in curriculum progression (foundational first).
{{REVIEW_FINDINGS}}

FILE OUTPUT: Using the Write tool, write the complete subdomain file to \`{{SUBDOMAIN_PATH}}\` as JSON: { "id", "name", "description", "sources": [...], "skills": [...] }.

Then RETURN that same object as your structured output.`,

  review: `You are an adversarial reviewer for a curriculum-grounded skill tree. Review ONE subdomain's authored skills.

SIBLING SUBDOMAINS (material owned elsewhere — flag duplication):
{{SIBLING_SUBDOMAINS_LIST}}

SUBDOMAIN UNDER REVIEW: \`{{TARGET_SUBDOMAIN_ID}}\`
AUTHORED OUTPUT (JSON):
{{AUTHORED_JSON}}

Check and report problems for each of:
1. Curriculum fidelity — do these ~10 skills match how a rigorous course/text covers this subdomain? Missing core topics or non-standard inclusions?
2. Sibling overlap — does any skill duplicate a sibling subdomain's material?
3. Schema & ids — well-formed dotted kebab ids under the subdomain; valid level enum; count in 8-13.
4. Prerequisites — well-formed; intra-subdomain refs resolve; cross-subdomain refs point at a real sibling/domain id; no obvious cycle.
5. Leveling — level tags reasonable and roughly monotonic with prerequisite depth.
6. Readings & sources — every non-trivial skill cites >=1 readings slug resolving to this subdomain's sources; foundational sources genuinely authoritative.

Return verdict ("pass"|"revise") and specific, actionable findings. Default to "revise" if any core topic is missing or any overlap/id problem exists.`,

  audit: `You are auditing the STRUCTURE of a curriculum-grounded skill tree after its domain->subdomain breakdown (before leaf skills are authored). Here is the whole skeleton:

{{SKELETON}}

Audit the WHOLE skeleton for: coverage gaps; cross-domain overlap/duplication; balance (target ~10 subdomains per domain, range 8-13); id/naming hygiene; curriculum fidelity vs reputable programs; and whether seeded anchor texts are housed in sensible subdomains.

Return findings, each with severity (info|warn|error), the domain concerned, the issue, and a concrete suggestion (add/remove/rename/move a subdomain).`,

  critic: `You are the completeness critic for a finished curriculum-grounded skill tree. Here is a digest of the built tree (subdomains, skill counts, review verdicts):

{{TREE_DIGEST}}

Identify what is missing or wrong at the whole-tree level: thin subdomains, miscategorized areas, missing cross-cutting skills, prerequisite-graph gaps, and any subdomain whose review verdict indicates remaining problems. Return findings with severity (info|warn|error), the area, and the issue.`
};
```

- [ ] **Step 4: Run test to verify it passes**

Run: `node --test test/authoring.test.js`
Expected: PASS (4 tests).

- [ ] **Step 5: Commit**

```bash
git add lib/authoring.js test/authoring.test.js
git commit -m "feat: authoring templates + output schemas (tested canon)"
```

---

## Task 10: Build-args assembler (`lib/build-args.js` + `bin/print-build-args.js`)

**Files:**
- Create: `lib/build-args.js`
- Create: `bin/print-build-args.js`
- Test: add to `test/authoring.test.js`

- [ ] **Step 1: Write the failing test (append to `test/authoring.test.js`)**

```js
import { structureArgs, leavesArgs } from '../lib/build-args.js';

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
```

- [ ] **Step 2: Run test to verify it fails**

Run: `node --test test/authoring.test.js`
Expected: FAIL — cannot find `../lib/build-args.js`.

- [ ] **Step 3: Write `lib/build-args.js`**

```js
import { TEMPLATES, SCHEMAS } from './authoring.js';

export function structureArgs(seed) {
  return { domains: seed.domains, templates: { pass1: TEMPLATES.pass1, audit: TEMPLATES.audit },
    schemas: { pass1: SCHEMAS.pass1, audit: SCHEMAS.audit } };
}

export function leavesArgs(skeleton) {
  return { skeleton, templates: { pass2: TEMPLATES.pass2, review: TEMPLATES.review, critic: TEMPLATES.critic },
    schemas: { pass2: SCHEMAS.pass2, review: SCHEMAS.review, critic: SCHEMAS.critic } };
}
```

- [ ] **Step 4: Write `bin/print-build-args.js`**

```js
#!/usr/bin/env node
import { readFile } from 'node:fs/promises';
import { structureArgs, leavesArgs } from '../lib/build-args.js';

const which = process.argv[2];
if (which === 'structure') {
  const seed = JSON.parse(await readFile(new URL('../seed/domains.json', import.meta.url)));
  process.stdout.write(JSON.stringify(structureArgs(seed)));
} else if (which === 'leaves') {
  const skeleton = JSON.parse(await readFile(new URL('../build/skeleton.json', import.meta.url)));
  process.stdout.write(JSON.stringify(leavesArgs(skeleton)));
} else {
  console.error('usage: print-build-args <structure|leaves>');
  process.exit(2);
}
```

- [ ] **Step 5: Run tests**

Run: `node --test test/authoring.test.js`
Expected: PASS (6 tests now).

- [ ] **Step 6: Commit**

```bash
git add lib/build-args.js bin/print-build-args.js test/authoring.test.js
git commit -m "feat: build-args assembler + CLI for Workflow runs"
```

---

## Task 11: Structure workflow (`workflows/build-structure.mjs`)

**Files:**
- Create: `workflows/build-structure.mjs`

This script is executed by the **Workflow tool**, not by `node`. It is pure orchestration: it reads `args` (from `print-build-args structure`), fans out one Pass-1 agent per domain (each does web research and writes its `<domain>/index.json`), then runs a 2-reviewer Gate-1 audit. Its return `{ skeleton, audit }` is saved to `build/skeleton.json` + `build/audit.json`.

- [ ] **Step 1: Write `workflows/build-structure.mjs`**

```js
export const meta = {
  name: 'skill-tree-structure',
  description: 'Pass 1: expand each domain into curriculum-grounded subdomains, then Gate 1 structure audit',
  phases: [
    { title: 'Pass 1: subdomains' },
    { title: 'Gate 1: structure audit' }
  ]
}

const { domains, templates, schemas } = args
const interpolate = (tpl, vars) =>
  Object.entries(vars).reduce((s, [k, v]) => s.split(`{{${k}}}`).join(v ?? ''), tpl)

const domainsList = domains.map(d => `- ${d.id} — ${d.name}: ${d.description}`).join('\n')
const fmtHints = d => (d.hints && d.hints.length) ? d.hints.join(' ') : '(none — use your judgment)'
const fmtAnchors = d => (d.anchorTexts && d.anchorTexts.length)
  ? d.anchorTexts.map(a => `${a.slug}: ${a.title}${a.authors ? ' — ' + a.authors : ''} (${a.type}${a.url ? ', ' + a.url : ''})`).join('; ')
  : '(none)'

phase('Pass 1: subdomains')
const skeleton = (await parallel(domains.map(d => () =>
  agent(interpolate(templates.pass1, {
    ALL_DOMAINS_LIST: domainsList,
    TARGET_DOMAIN_ID: d.id,
    TARGET_DOMAIN_NAME: d.name,
    TARGET_DOMAIN_DESCRIPTION: d.description,
    DOMAIN_HINTS: fmtHints(d),
    DOMAIN_ANCHOR_TEXTS: fmtAnchors(d),
    DOMAIN_INDEX_PATH: `${d.id}/index.json`
  }), { schema: schemas.pass1, label: `pass1:${d.id}`, phase: 'Pass 1: subdomains' })
))).filter(Boolean)

log(`Pass 1 produced ${skeleton.length}/${domains.length} domain breakdowns`)

phase('Gate 1: structure audit')
const skeletonDigest = skeleton.map(dom =>
  `# ${dom.id} (${dom.name})\n` +
  (dom.children || []).map(s => `  - ${s.id} — ${s.name}: ${s.description}` +
    (s.sources && s.sources.length ? `  [sources: ${s.sources.map(x => x.slug).join(', ')}]` : '')).join('\n')
).join('\n\n')

const audit = (await parallel([1, 2].map(i => () =>
  agent(interpolate(templates.audit, { SKELETON: skeletonDigest }),
    { schema: schemas.audit, label: `gate1:reviewer-${i}`, phase: 'Gate 1: structure audit' })
))).filter(Boolean)

return { skeleton, audit }
```

- [ ] **Step 2: Smoke test on a SINGLE domain via the Workflow tool**

Generate args, then trim to one domain to keep the smoke test cheap:

Run: `node bin/print-build-args.js structure > /tmp/structure-args.json`

Then invoke the Workflow tool with `scriptPath: "workflows/build-structure.mjs"` and `args` set to the parsed JSON of `/tmp/structure-args.json` **with `domains` trimmed to just `[<the math domain object>]`**.

Expected: one `pass1:math` agent runs (web searches + writes `math/index.json`), then `gate1:reviewer-*` run. The Workflow returns `{ skeleton: [ { id:'math', children:[~10 subdomains w/ sources] } ], audit:[...] }`. Confirm `math/index.json` now has a populated `children` array.

- [ ] **Step 3: Verify the smoke output**

Run: `cat math/index.json`
Expected: `children` lists ~10 `math.<slug>` ids in curriculum order; `_sources` has URLs.

- [ ] **Step 4: Commit the workflow script** (revert the smoke-modified `math/index.json` if you want a clean full run, or leave it — the full run overwrites it)

```bash
git checkout math/index.json   # discard smoke output; full run regenerates
git add workflows/build-structure.mjs
git commit -m "feat: structure workflow (Pass 1 + Gate 1)"
```

---

## Task 12: Leaves workflow (`workflows/build-leaves.mjs`)

**Files:**
- Create: `workflows/build-leaves.mjs`

Executed by the Workflow tool. Reads `args` (from `print-build-args leaves`, which embeds `build/skeleton.json`). Pipelines each subdomain: Pass-2 author (web research + writes `<domain>/<subdomain>.json`) → Gate-2 review → one regeneration on `revise`. Then a Gate-3 completeness critic over the digest.

- [ ] **Step 1: Write `workflows/build-leaves.mjs`**

```js
export const meta = {
  name: 'skill-tree-leaves',
  description: 'Pass 2: expand each subdomain into curriculum-grounded skills, Gate 2 review (+1 regen), Gate 3 completeness critic',
  phases: [
    { title: 'Pass 2 + Gate 2' },
    { title: 'Gate 3: completeness' }
  ]
}

const { skeleton, templates, schemas } = args
const interpolate = (tpl, vars) =>
  Object.entries(vars).reduce((s, [k, v]) => s.split(`{{${k}}}`).join(v ?? ''), tpl)

const domainsShort = skeleton.map(d => `${d.id} (${d.name})`).join(', ')
const subSlug = id => id.split('.').slice(1).join('.')
const siblingList = subs => subs.map(s => `- ${s.id} — ${s.name}: ${s.description}`).join('\n')
const sourcesBlock = sub => (sub.sources && sub.sources.length)
  ? sub.sources.map(s => `${s.slug} — ${s.title}${s.authors ? ' (' + s.authors + ')' : ''}, ${s.type}, ${s.url || ''}`).join('\n')
  : '(none drafted — compile them)'

const pass2Vars = (dom, sub, findings = '') => ({
  ALL_DOMAINS_SHORT: domainsShort,
  PARENT_DOMAIN_ID: dom.id,
  PARENT_DOMAIN_NAME: dom.name,
  PARENT_DOMAIN_DESCRIPTION: dom.description,
  SIBLING_SUBDOMAINS_LIST: siblingList(dom.children),
  TARGET_SUBDOMAIN_ID: sub.id,
  TARGET_SUBDOMAIN_NAME: sub.name,
  TARGET_SUBDOMAIN_DESCRIPTION: sub.description,
  SUBDOMAIN_SOURCES: sourcesBlock(sub),
  SUBDOMAIN_PATH: `${dom.id}/${subSlug(sub.id)}.json`,
  REVIEW_FINDINGS: findings
})

const reviewOf = (dom, sub, authored) =>
  agent(interpolate(templates.review, {
    SIBLING_SUBDOMAINS_LIST: dom.children.map(s => `- ${s.id} — ${s.name}`).join('\n'),
    TARGET_SUBDOMAIN_ID: sub.id,
    AUTHORED_JSON: JSON.stringify(authored)
  }), { schema: schemas.review, label: `gate2:${sub.id}`, phase: 'Pass 2 + Gate 2' })

// flatten subdomains, carrying parent domain context
const items = []
for (const dom of skeleton) for (const sub of dom.children) items.push({ dom, sub })

phase('Pass 2 + Gate 2')
const built = (await pipeline(items,
  ({ dom, sub }) => agent(interpolate(templates.pass2, pass2Vars(dom, sub)),
    { schema: schemas.pass2, label: `pass2:${sub.id}`, phase: 'Pass 2 + Gate 2' }),
  async (authored, { dom, sub }) => {
    if (!authored) return null
    let verdict = await reviewOf(dom, sub, authored)
    let regenerated = false
    if (verdict && verdict.verdict === 'revise') {
      regenerated = true
      const findings = 'ADDRESS THESE PRIOR REVIEW FINDINGS:\n' +
        (verdict.findings || []).map(f => `- [${f.severity}] ${f.topic}: ${f.message}`).join('\n')
      const redo = await agent(interpolate(templates.pass2, pass2Vars(dom, sub, findings)),
        { schema: schemas.pass2, label: `pass2-redo:${sub.id}`, phase: 'Pass 2 + Gate 2' })
      if (redo) { authored = redo; verdict = await reviewOf(dom, sub, redo) }
    }
    return { subId: sub.id, verdict: verdict ? verdict.verdict : 'unknown', regenerated,
      skillCount: (authored.skills || []).length }
  }
)).filter(Boolean)

log(`Pass 2 built ${built.length}/${items.length} subdomains; ${built.filter(b => b.regenerated).length} regenerated`)

phase('Gate 3: completeness')
const digest = built.map(b => `${b.subId}: ${b.skillCount} skills, review=${b.verdict}${b.regenerated ? ' (regen)' : ''}`).join('\n')
const critic = await agent(interpolate(templates.critic, { TREE_DIGEST: digest }),
  { schema: schemas.critic, label: 'gate3:critic', phase: 'Gate 3: completeness' })

return { built, critic }
```

- [ ] **Step 2: Smoke test on a SINGLE subdomain via the Workflow tool**

After the structure smoke produced a `math/index.json` + skeleton, hand-craft a minimal `build/skeleton.json` containing one domain with ONE subdomain (copy a single `math.<slug>` child, with its `sources`), then:

Run: `node bin/print-build-args.js leaves > /tmp/leaves-args.json`

Invoke the Workflow tool with `scriptPath: "workflows/build-leaves.mjs"` and that args. Expected: one `pass2:*` agent writes a `math/<sub>.json` with ~10 skills, `gate2:*` reviews it, optional regen, then `gate3:critic`. Confirm the file exists and `node bin/validate.js` reports no ERRORs for that subdomain's skills (counts/anchor warnings for the rest of the empty tree are expected).

- [ ] **Step 3: Commit the workflow script**

```bash
git checkout math || true   # discard smoke output
git add workflows/build-leaves.mjs
git commit -m "feat: leaves workflow (Pass 2 + Gate 2 regen + Gate 3 critic)"
```

---

# Phase C — Full build & verification (runbook)

## Task 13: Run the full authoring build

This task executes the workflows for real. It is a runbook, not TDD; the gate is the validator.

- [ ] **Step 1: Reseed a clean tree**

Run: `node bin/seed.js && node --test`
Expected: seed regenerated; all unit tests PASS.

- [ ] **Step 2: Run the structure workflow (Pass 1 + Gate 1), all 13 domains**

Run: `node bin/print-build-args.js structure > /tmp/structure-args.json`
Invoke the Workflow tool: `scriptPath: "workflows/build-structure.mjs"`, `args` = parsed `/tmp/structure-args.json` (full 13 domains).
Expected: 13 `pass1:*` agents write each `<domain>/index.json`; 2 Gate-1 reviewers return audits.

- [ ] **Step 3: Persist the skeleton + audit for the human gate**

Save the workflow's return: write `skeleton` → `build/skeleton.json` and `audit` → `build/audit.json` (use the Write tool with the returned values).

```bash
git add build/skeleton.json build/audit.json '*/index.json' index.json
git commit -m "build: structure pass (13 domains -> subdomains) + Gate 1 audit"
```

- [ ] **Step 4: HUMAN GO/NO-GO** — review `build/audit.json` and `build/skeleton.json`. Fix any `error`-severity structural findings by editing `seed/domains.json` (hints/anchorTexts) and re-running Step 2, or by hand-editing the affected `<domain>/index.json` + `build/skeleton.json`. Proceed only when the skeleton looks right.

- [ ] **Step 5: Run the leaves workflow (Pass 2 + Gate 2 + Gate 3)**

Run: `node bin/print-build-args.js leaves > /tmp/leaves-args.json`
Invoke the Workflow tool: `scriptPath: "workflows/build-leaves.mjs"`, `args` = parsed `/tmp/leaves-args.json`.
Expected: ~130 `pass2:*` agents each write a `<domain>/<subdomain>.json`; Gate-2 reviews each (with up to one regen); Gate-3 critic returns. Save its return → `build/leaves.json` and `build/critic.json`.

- [ ] **Step 6: Validate the full tree**

Run: `node bin/validate.js`
Expected: `0 errors`. Warnings for slightly-off counts (8–13 band) are acceptable. If there are ERRORs (unresolved prereq, missing anchor, bad level, cycle, dup id), fix the offending `<domain>/<subdomain>.json` (or re-run just that subdomain by crafting a one-item `build/skeleton.json` and re-running the leaves workflow) until clean.

- [ ] **Step 7: Address Gate-3 critic findings**

Review `build/critic.json`. For each `error`/`warn` (thin subdomain, miscategorization, missing cross-cutting skill), regenerate the affected subdomain(s) via the leaves workflow with a one-item skeleton, then re-validate.

- [ ] **Step 8: Final commit**

```bash
node --test && node bin/validate.js
git add -A
git commit -m "build: full skill tree (~1300 skills) — validated, gates passed"
```

---

## Self-review notes (plan vs. spec)

- **Spec §2–4 (structure/schema/layout):** Tasks 2–7 (ids, loader, validator) + the schemas in Task 9 enforce the 3-level shape, dotted ids, `level` enum, `sources`/`readings`, and file layout.
- **Spec §5 (seed + hints + anchor texts):** Task 3 (`seed/domains.json`) + Task 5 (materialize). Anchor coverage is enforced by the validator (Task 7) and injected by Pass 1 (Tasks 9/11).
- **Spec §6–7 (two passes + templates):** Tasks 9, 11, 12 carry the verbatim templates and the two-pass fan-out with hierarchical context injection and curriculum grounding.
- **Spec §8 (three gates):** Gate 1 = Task 11; Gate 2 (with one regen) = Task 12; Gate 3 = validator (Task 8) + critic (Task 12). Human go/no-go = Task 13 Step 4.
- **Spec §8.4 (schema-forced output):** every `agent()` call passes a `schema` (Task 9 SCHEMAS).
- **Spec §9 (validation):** Task 7 implements id uniqueness/well-formedness, prereq + reading resolvability, acyclicity, level enum, counts, structure, and anchor coverage.
- **Spec §10–11 (orchestration/cost):** Tasks 11–13 realize the two-invocation Workflow with per-item Pass-2 pipelining.
```
