#!/usr/bin/env node
// Assembles the whole tree into app/Interviewer/Resources/skilltree.json,
// the single read-only resource the macOS app bundles. Reuses the authoritative loader.
import { writeFile, mkdir } from 'node:fs/promises';
import { dirname } from 'node:path';
import { loadTree } from '../lib/load.js';

// Pure transform — exported so tests can assert on it without touching disk.
export function buildAppTree(tree) {
  return {
    domains: tree.domains.map(d => ({
      id: d.id, name: d.name, description: d.description,
      subdomains: (d._subdomains || []).map(s => ({
        id: s.id, name: s.name, description: s.description,
        skills: (s.skills || []).map(k => ({
          id: k.id, name: k.name, description: k.description, level: k.level
        }))
      }))
    }))
  };
}

// Run as a script (not when imported by tests).
if (import.meta.url === `file://${process.argv[1]}`) {
  const { tree } = await loadTree(process.cwd());
  const data = buildAppTree(tree);
  const out = 'app/Interviewer/Resources/skilltree.json';
  await mkdir(dirname(out), { recursive: true });
  await writeFile(out, JSON.stringify(data));
  const subs = data.domains.reduce((n, d) => n + d.subdomains.length, 0);
  const leaves = data.domains.reduce(
    (n, d) => n + d.subdomains.reduce((m, s) => m + s.skills.length, 0), 0);
  console.log(`wrote ${out}: ${data.domains.length} domains, ${subs} subdomains, ${leaves} leaves`);
}
