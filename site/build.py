#!/usr/bin/env python3
# Builds site/index.html (the promotional page) from site/page.html, the mascot, the logo and
# the plugin's translations, and copies the demo beside it. Run demo/build.sh first.
import base64, json, os, random, re, shutil
here = os.path.dirname(os.path.abspath(__file__))
root = os.path.dirname(here)
s = open(os.path.join(here, 'page.html'), encoding='utf-8').read()
stick = open(os.path.join(root, 'brand/stickley.svg'), encoding='utf-8').read()
s = s.replace('%%STICKLEY%%', re.search(r'<svg[^>]*>(.*)</svg>', stick, re.S).group(1).strip())
cat = os.path.join(root, 'plugin/Koha/Plugin/Pro/Koha/YellowSticky/i18n')
langs = []
for c in ['en', 'es', 'fr', 'cy', 'gd', 'ga']:
    t = json.load(open(os.path.join(cat, c + '.json'), encoding='utf-8'))
    langs.append(f'<div class="lang" lang="{c}"><q>{t["add_button"]}</q><span>{t["_language"]}</span></div>')
s = s.replace('%%LANGS%%', ''.join(langs))
random.seed(4)
s = s.replace('%%FLECKS%%', ''.join(
    f'<span class="fleck" style="left:{random.randint(20,85)}%;top:{random.randint(8,80)}%;transform:rotate({random.randint(0,90)}deg);'
    f'width:{random.randint(4,11)}px;height:{random.randint(4,11)}px;opacity:{random.choice([.5,.7,.9])}"></span>' for _ in range(22)))
logo = open(os.path.join(root, 'brand/yellowsticky-logo-light.svg'), 'rb').read()
s = s.replace('%%LOGO%%', base64.b64encode(logo).decode())
open(os.path.join(here, 'index.html'), 'w', encoding='utf-8').write(s)
shutil.copy(os.path.join(root, 'demo/index.html'), os.path.join(here, 'demo.html'))
print('Built site/index.html and site/demo.html')
