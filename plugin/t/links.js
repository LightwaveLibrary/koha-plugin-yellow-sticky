// Which web addresses in a note become links, and where they go. Run: node plugin/t/links.js
'use strict';
const assert = require('assert');
global.window = {};
global.document = { documentElement: { lang: 'en' }, readyState: 'complete', body: null };
const { splitLinks } = require('../Koha/Plugin/Pro/Koha/YellowSticky/sticky.js');

// [note text, [[shown, href], …]]; a lone string means the link shows and goes to the same address
const cases = [
  ['See https://koha-community.org/manual?a=1&b=2#top today', ['https://koha-community.org/manual?a=1&b=2#top']],
  ['http://example.org', ['http://example.org']],
  ['HTTPS://Example.org', ['HTTPS://Example.org']],
  ['www.example.org/hours', [['www.example.org/hours', 'http://www.example.org/hours']]],
  ['Printer: 192.168.1.20', [['192.168.1.20', 'http://192.168.1.20']]],
  ['10.0.0.5:8080/admin?x=1.', [['10.0.0.5:8080/admin?x=1', 'http://10.0.0.5:8080/admin?x=1']]],
  ['10.0.0.5: the printer', [['10.0.0.5', 'http://10.0.0.5']]],
  ['https://10.0.0.5:8443/', ['https://10.0.0.5:8443/']],
  ['http://localhost:8081 and\nwww.b.org', ['http://localhost:8081', ['www.b.org', 'http://www.b.org']]],
  // punctuation around an address
  ['Go to https://example.org/a.', ['https://example.org/a']],
  ['(see www.example.org)', [['www.example.org', 'http://www.example.org']]],
  ['"https://example.org/a", he said', ['https://example.org/a']],
  ['https://en.wikipedia.org/wiki/Koha_(software)', ['https://en.wikipedia.org/wiki/Koha_(software)']],
  ['(https://en.wikipedia.org/wiki/Koha_(software)).', ['https://en.wikipedia.org/wiki/Koha_(software)']],
  // not addresses
  ['Koha 24.05.06 is out', []],
  ['Version 1.2.3.4.5', []],
  ['999.1.1.1', []],
  ['10.0.0.1@example.org', []],
  ['maria@www.example.org', []],
  ['www. and https:// alone, or https://...', []],
  ['javascript:alert(1)', []],
  ['Call 555.123.4567', []],
  ['<b>bold</b>', []],
];
for (const [body, want] of cases) {
  const parts = splitLinks(body);
  assert.strictEqual(parts.map((p) => p.text).join(''), body, 'nothing lost: ' + body);
  assert.deepStrictEqual(parts.filter((p) => p.href).map((p) => [p.text, p.href]),
    want.map((w) => (typeof w === 'string' ? [w, w] : w)), body);
}
console.log('ok - ' + cases.length + ' notes');
