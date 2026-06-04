#!/usr/bin/env node
import { readFile } from 'node:fs/promises';
import { materializeSeed } from '../lib/seed.js';

const seed = JSON.parse(await readFile(new URL('../seed/domains.json', import.meta.url)));
await materializeSeed(seed, process.cwd());
console.log(`seeded ${seed.domains.length} domains: ${seed.domains.map(d => d.id).join(', ')}`);
