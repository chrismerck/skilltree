#!/usr/bin/env node
// Bundles the whole tree into a single self-contained picker.html (open via file://).
// Each node (domain/subdomain/skill) gets a tri-state radio: none | competent | interest,
// plus a name field and a JSON export of the selected set.
import { readFile, writeFile } from 'node:fs/promises';
import { loadTree } from '../lib/load.js';

const { tree } = await loadTree(process.cwd());

const src = (x) => ({ slug: x.slug, title: x.title, authors: x.authors, type: x.type, url: x.url });
const data = {
  domains: tree.domains.map(d => ({
    id: d.id, name: d.name, description: d.description,
    anchorTexts: (d.anchorTexts || []).map(src),
    subdomains: (d._subdomains || []).map(s => ({
      id: s.id, name: s.name, description: s.description,
      sources: (s.sources || []).map(src),
      skills: (s.skills || []).map(k => ({
        id: k.id, name: k.name, level: k.level, description: k.description,
        prerequisites: k.prerequisites || [], readings: k.readings || []
      }))
    }))
  }))
};

const template = await readFile(new URL('../web/picker.template.html', import.meta.url), 'utf8');
// Escape "<" so a stray "</script>" inside any string can't break out of the inline script.
const json = JSON.stringify(data).replace(/</g, '\\u003c');
const html = template.replace('__DATA__', json);
await writeFile('picker.html', html);

const nSub = data.domains.reduce((n, d) => n + d.subdomains.length, 0);
const nSkill = data.domains.reduce((n, d) => n + d.subdomains.reduce((m, s) => m + s.skills.length, 0), 0);
console.log(`wrote picker.html (${(html.length / 1024).toFixed(0)} KB): ${data.domains.length} domains, ${nSub} subdomains, ${nSkill} skills`);
