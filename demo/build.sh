#!/bin/sh
# Builds demo/index.html: a stand-in for Koha's staff home page with the plugin's script on it
# and a pretend REST API kept in the browser, to try the notes without a Koha server.
set -eu
cd "$(dirname "$0")"
P=../plugin/Koha/Plugin/Pro/Koha/YellowSticky
node - "$P/sticky.css" "$P/sticky.js" > index.html <<'JS'
const fs = require('fs');
const css = fs.readFileSync(process.argv[2], 'utf8');
const js = fs.readFileSync(process.argv[3], 'utf8');
const tpl = fs.readFileSync('page.html', 'utf8');
const dir = require('path').join(require('path').dirname(process.argv[2]), 'i18n');
const en = JSON.parse(fs.readFileSync(dir + '/en.json', 'utf8'));
const i18n = {};
for (const f of fs.readdirSync(dir).filter((f) => f.endsWith('.json'))) {
  const t = JSON.parse(fs.readFileSync(dir + '/' + f, 'utf8'));
  for (const k of Object.keys(t)) if (t[k] === '') delete t[k];
  i18n[f.replace(/\.json$/, '')] = Object.assign({}, en, t);
}
const setup = JSON.stringify({ api: '/api/v1/contrib/yellowsticky/notes', max: 10, max_length: 500, css, i18n }).replace(/<\//g, '<\\/');
process.stdout.write(tpl.replace('/*SETUP*/', () => 'window.YellowStickySetup = ' + setup + ';').replace('/*PLUGIN*/', () => js.replace(/<\/script/gi, '<\\/script')));
JS
echo "Built demo/index.html"
