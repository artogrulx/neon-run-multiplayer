// Copies the published game and the 3D engine into the app before building.
const fs = require('fs'), path = require('path'), crypto = require('crypto');
const out = path.join(__dirname, 'app');
fs.mkdirSync(out, { recursive: true });
const game = fs.readFileSync(path.join(__dirname, '..', 'game', 'latest.html'));
const version = /NEON_RUN_VERSION = "([0-9.]+)"/.exec(game.toString('utf8'))[1];
fs.writeFileSync(path.join(out, 'game.html'), game);
fs.writeFileSync(path.join(out, 'game.json'), JSON.stringify({ version, sha256: crypto.createHash('sha256').update(game).digest('hex') }));
fs.copyFileSync(path.join(__dirname, 'node_modules', 'three', 'build', 'three.module.js'), path.join(out, 'three.module.js'));
console.log('Bundled game ' + version);
