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
