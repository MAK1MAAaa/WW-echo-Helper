import { spawn } from 'node:child_process';
import { existsSync, readFileSync } from 'node:fs';
import { join } from 'node:path';
import { fileURLToPath } from 'node:url';

const configUrl = new URL('../.dart_tool/package_config.json', import.meta.url);
const isWindows = process.platform === 'win32';
const executable = isWindows ? 'flutter.bat' : 'flutter';
const config = existsSync(configUrl)
  ? JSON.parse(readFileSync(configUrl, 'utf8'))
  : {};

const configuredFlutter = config.flutterRoot
  ? join(fileURLToPath(config.flutterRoot), 'bin', executable)
  : null;
const flutter = process.env.FLUTTER_BIN ?? (
  configuredFlutter && existsSync(configuredFlutter) ? configuredFlutter : executable
);

const env = { ...process.env };
if (!env.PUB_CACHE && config.pubCache && existsSync(new URL(config.pubCache))) {
  env.PUB_CACHE = fileURLToPath(config.pubCache);
}

const child = spawn(isWindows ? `"${flutter}"` : flutter, [
  '--suppress-analytics',
  'run',
  '-d', 'web-server',
  '--web-hostname=127.0.0.1',
  '--web-port=4173',
  '--no-web-resources-cdn',
], {
  cwd: fileURLToPath(new URL('../', import.meta.url)),
  env,
  shell: isWindows,
  stdio: 'inherit',
});

child.once('error', (error) => {
  console.error(`无法启动 Flutter。请将 SDK 的 bin 加入 PATH，或通过 FLUTTER_BIN 指定 Flutter：${error.message}`);
  process.exitCode = 1;
});
child.once('exit', (code) => {
  process.exitCode = code ?? 1;
});
