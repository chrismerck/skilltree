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
