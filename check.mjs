// Builds, then runs every check at once: all tests, both type checkers, and the compiler. Run: node check.mjs
// Needs lune, luau-lsp and luau-compile on the PATH; the workflow in .github pins their versions.
import { spawn } from 'node:child_process';
import { existsSync, mkdirSync, readdirSync, writeFileSync } from 'node:fs';
import './build.mjs';

const types = '.cache/globalTypes.d.luau'; // Roblox's API, for luau-lsp
if (!existsSync(types)) {
  let answer;
  for (const seconds of [0, 3, 6, 12, 24, 48]) { // GitHub is busy at times
    if (answer?.ok) break;
    await new Promise((resolve) => setTimeout(resolve, seconds * 1000));
    answer = await fetch('https://raw.githubusercontent.com/JohnnyMorganz/luau-lsp/1.71.0/scripts/globalTypes.d.luau');
  }
  if (!answer.ok) throw new Error(`couldn't download Roblox's types: ${answer.status}`);
  const text = await answer.text();
  mkdirSync('.cache', { recursive: true });
  writeFileSync(types, text);
}

const run = (name, command, args) => new Promise((resolve) => {
  let output = '';
  const child = spawn(command, args, { timeout: 60_000 });
  child.stdout.on('data', (data) => { output += data; });
  child.stderr.on('data', (data) => { output += data; });
  child.on('error', (error) => resolve({ name, ok: false, output: error.code === 'ENOENT' ? `${command} is not on the PATH` : String(error) }));
  child.on('close', (code) => resolve({ name, ok: code === 0, output }));
});
const analyze = ['analyze', `--definitions=${types}`, '--definitions=executor.d.luau'];
const results = await Promise.all([
  ...readdirSync('tests').filter((file) => file !== 'harness.luau').map((file) => run(file, 'lune', ['run', `tests/${file}`])),
  run('types', 'luau-lsp', [...analyze, 'src']),
  run('types, new solver', 'luau-lsp', [...analyze, '--flag:LuauSolverV2=true', 'src']),
  run('compile', 'luau-compile', ['--null', 'dist/DrawerUI.lua', 'playground.lua', 'example.lua']),
]);
for (const { name, ok, output } of results) console.log(ok ? `ok    ${name}` : `FAIL  ${name}\n${output.trim()}\n`);
process.exitCode = results.every((result) => result.ok) ? 0 : 1;
