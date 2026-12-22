// Bundles src/ into dist/DrawerUI.lua, one file for loadstring. Run: node build.mjs
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';

const bundle = ['Config', 'Builder', 'BuiltinTabs', 'Gamepad', 'Overlays', 'Controller'].map((name) => { // in dependency order
  const code = readFileSync(`src/${name}.luau`, 'utf8').replace(/\r/g, '')
    .replace(/^--!strict\n/, '')
    .replace(/^local \w+ = require\(.*\)\n/gm, '')
    .replace(/^export type/gm, 'type');
  return `local ${name} = (function()\n${code}end)()\n`;
}).join('\n');
mkdirSync('dist', { recursive: true });
writeFileSync('dist/DrawerUI.lua', `-- Generated from src/ by build.mjs, don't edit\n${bundle}\nreturn Controller\n`);
