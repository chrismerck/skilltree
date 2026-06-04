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
