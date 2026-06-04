#!/usr/bin/env node
// Bundles the whole tree into a single self-contained explorer.html (open via file://).
import { readFile, writeFile } from 'node:fs/promises';
import { loadTree } from '../lib/load.js';

const { tree } = await loadTree(process.cwd());

const data = {
  domains: tree.domains.map(d => ({
    id: d.id, name: d.name, description: d.description,
    subdomains: (d._subdomains || []).map(s => ({
      id: s.id, name: s.name, description: s.description,
      sources: s.sources || [],
      skills: (s.skills || []).map(k => ({
        id: k.id, name: k.name, description: k.description,
        level: k.level, prerequisites: k.prerequisites || [], readings: k.readings || []
      }))
    }))
  }))
};

const template = await readFile(new URL('../web/explorer.template.html', import.meta.url), 'utf8');
// Escape "<" so a stray "</script>" inside any string can't break out of the inline script.
const json = JSON.stringify(data).replace(/</g, '\\u003c');
const html = template.replace('__DATA__', json);
await writeFile('explorer.html', html);

const nSub = data.domains.reduce((n, d) => n + d.subdomains.length, 0);
const nSkill = data.domains.reduce((n, d) => n + d.subdomains.reduce((m, s) => m + s.skills.length, 0), 0);
console.log(`wrote explorer.html (${(html.length / 1024).toFixed(0)} KB): ${data.domains.length} domains, ${nSub} subdomains, ${nSkill} skills`);
