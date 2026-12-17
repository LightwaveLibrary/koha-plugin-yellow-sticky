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
const setup = JSON.stringify({ api: '/api/v1/contrib/yellowsticky/notes', max: 10, max_length: 500, css }).replace(/<\//g, '<\\/');
process.stdout.write(tpl.replace('/*SETUP*/', () => 'window.YellowStickySetup = ' + setup + ';').replace('/*PLUGIN*/', () => js.replace(/<\/script/gi, '<\\/script')));
JS
echo "Built demo/index.html"
