import { spawnSync } from 'node:child_process';
import { createHash } from 'node:crypto';
import { readFileSync, readdirSync, writeFileSync } from 'node:fs';
import { resolve } from 'node:path';
import { fileURLToPath } from 'node:url';

const root = fileURLToPath(new URL('../', import.meta.url));
const source = process.argv[2];
const sha256 = 'a3041811a78c361b1de50f953c805e0244951c21c5bd412f7232ef0d899af0da';
if (!source || createHash('sha256').update(readFileSync(source)).digest('hex') !== sha256) {
  throw new Error('请传入 assets/fonts/NOTICE.md 中指定的 Noto Sans SC 源文件。');
}

// Flutter 调试服务器可能不提供离线 Roboto，数字、百分号等需有本地回退。
const characters = new Set();
for (let code = 0x20; code <= 0x7e; code++) {
  characters.add(String.fromCharCode(code));
}
function collect(text) {
  for (const character of text) {
    if (character.codePointAt(0) > 127) characters.add(character);
  }
}
for (const [directory, ext] of [['lib', '.dart'], ['data', '.json']]) {
  const folder = resolve(root, directory);
  for (const file of readdirSync(folder, { recursive: true })) {
    if (!file.endsWith(ext)) continue;
    const content = readFileSync(resolve(folder, file), 'utf8');
    collect(ext === '.json' ? JSON.stringify(JSON.parse(content)) : content);
  }
}
// 另保留 GB 2312 一级汉字供自定义名称使用。
const decoder = new TextDecoder('gb18030');
for (let high = 0xb0; high <= 0xd7; high++) {
  for (let low = 0xa1; low <= (high === 0xd7 ? 0xf9 : 0xfe); low++) {
    collect(decoder.decode(Uint8Array.of(high, low)));
  }
}
const subset = spawnSync('hb-subset', [
  source,
  '--variations=wght=400',
  '--no-hinting',
  '--name-IDs=*',
  '--output-file=-',
  '--text=' + [...characters].sort().join(''),
], { maxBuffer: 8 * 1024 * 1024, stdio: ['ignore', 'pipe', 'inherit'] });
if (subset.error) throw subset.error;
if (subset.status !== 0 || !subset.stdout.length) process.exit(1);
writeFileSync(resolve(root, 'assets/fonts/EchoHan.ttf'), subset.stdout);
