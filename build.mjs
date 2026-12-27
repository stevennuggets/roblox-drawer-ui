// Bundles src/ into dist/DrawerUI.lua, one file for loadstring, and points the download lines at this version's tag.
// Run: node build.mjs (check.mjs does it too)
import { mkdirSync, readFileSync, writeFileSync } from 'node:fs';

const read = (path) => readFileSync(path, 'utf8').replace(/\r/g, '');
const modules = ['Shades', 'Config', 'Dome', 'VR', 'Sounds', 'Images', 'Games', 'Avatar', 'Scenery', 'Console', 'Builder', 'Icons', 'Favorites', 'LongText', 'Cursor', 'Dashboard', 'Gamepad', 'Keys', 'Keyboard', 'Overlays', 'Arrange', 'Messages', 'Logs', 'Profiles', 'AutoLoad', 'BuiltinTabs', 'Controller']; // in dependency order
const bundle = modules.map((name) => {
  const code = read(`src/${name}.luau`)
    .replace(/^--!strict\n/, '')
    .replace(/^local \w+ = require\(.*\)\n/gm, '')
    .replace(/^export type/gm, 'type');
  return `local ${name} = (function()\n${code}end)()\n`;
}).join('\n');
mkdirSync('dist', { recursive: true });
writeFileSync('dist/DrawerUI.lua', `-- Generated from src/ by build.mjs, don't edit\n${bundle}\nreturn Controller\n`);

const version = read('src/Config.luau').match(/Version = "([\d.]+)"/)[1];
for (const file of ['README.md', 'example.lua', 'playground.lua']) {
  writeFileSync(file, read(file).replace(/(roblox-drawer-ui\/)[^/\s]+(\/dist\/DrawerUI\.lua)/g, `$1v${version}$2`));
}
