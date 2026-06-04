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
