// A release-specific URL bypasses caches owned by older Flutter service workers.
const fs = require('node:fs');
const path = require('node:path');
const { createHash } = require('node:crypto');

const project = path.resolve(__dirname, '..');
const output = path.resolve(process.argv[2] || path.join(project, 'build/hosting'));
if (!output.startsWith(path.join(project, 'build') + path.sep)) {
  throw new Error('Release output must stay inside the project build directory.');
}
const version = JSON.parse(fs.readFileSync(path.join(output, 'version.json'), 'utf8'));
const digest = createHash('sha256').update(fs.readFileSync(path.join(output, 'main.dart.js'))).digest('hex');
const release = `${version.build_number}-${digest.slice(0, 16)}`;
if (!/^[\w-]+$/.test(release)) throw new Error('Invalid release identifier.');

const bootstrapPath = path.join(output, 'flutter_bootstrap.js');
const bootstrap = fs.readFileSync(bootstrapPath, 'utf8');
const configMatch = bootstrap.match(/_flutter\.buildConfig = (\{[^\n]*\});/);
if (!configMatch) throw new Error('Flutter build configuration was not found.');
const config = JSON.parse(configMatch[1]);
let updated = false;
for (const build of config.builds) {
  if (build.mainJsPath) {
    build.mainJsPath = `${build.mainJsPath.split('?')[0]}?release=${release}`;
    updated = true;
  }
}
if (!updated) throw new Error('JavaScript application entry point was not found.');

const indexPath = path.join(output, 'index.html');
const index = fs.readFileSync(indexPath, 'utf8');
const script = /src="flutter_bootstrap\.js(?:\?[^"]*)?"/;
if (!script.test(index)) throw new Error('Flutter bootstrap script was not found.');
fs.writeFileSync(bootstrapPath, bootstrap.replace(configMatch[0], `_flutter.buildConfig = ${JSON.stringify(config)};`));
fs.writeFileSync(indexPath, index.replace(script, `src="flutter_bootstrap.js?release=${release}"`));
console.log(`Web release URLs ready: ${release}`);
