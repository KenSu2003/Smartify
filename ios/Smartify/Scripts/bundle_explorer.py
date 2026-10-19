#!/usr/bin/env python3
"""Adapt the accepted v13 concept for a local, explorer-only WKWebView."""
from pathlib import Path
import base64
import hashlib
import json
import shutil
import subprocess
import os
import re

root = Path(__file__).resolve().parents[1]
source = root.parents[1]/'demos/iphone-demo'
output = root/'Resources/Explorer'; output.mkdir(parents=True,exist_ok=True)
runtime = Path(os.environ.get('SMARTIFY_NODE_MODULES', str(Path.home()/'.cache/codex-runtimes/codex-primary-runtime/dependencies/node/node_modules')))
lucide = runtime/'lucide'
shutil.copyfile(lucide/'dist/umd/lucide.min.js', output/'lucide.min.js')
shutil.copyfile(lucide/'LICENSE', output/'LUCIDE-LICENSE.txt')

def replace_once(text, before, after):
    assert text.count(before)==1, before
    return text.replace(before,after)

app = (source/'app.js').read_text()
app = re.sub(r'(<div class="sf-welcome-credit"><p>Developed by</p><div>).*?(</div></div>)',
             r'\1<span>Smartify team</span>\2', app)
app = re.sub(r'Developed by<br>[^<]*</p>', 'Developed by<br>Smartify team</p>', app)
app = replace_once(app, "let state=C.restore(stored?.state),settings=restoreSettings(stored?.settings);", "let state=C.createState(),settings=restoreSettings(null);state.screen='explore';")
app = replace_once(app, 'let welcomeVisible=!settings.welcomeSeen,', 'let welcomeVisible=false,')
app = replace_once(app, "${backToolbar('Explore bracelet','home')}", '')
app = replace_once(app, 'const a=button.dataset.action;', "const a=button.dataset.action;if(!['inspect-mode','inside-view','select-part','trace-pulse','choose-pattern','play','restart','details'].includes(a)&&!a.startsWith('model-'))return;")
app = replace_once(app, 'function dispatch(event){state=C.reduce(state,event);persist();render();}', "function dispatch(event){state=C.reduce(state,event);state.screen='explore';render();}")
app = replace_once(app, 'render();if(welcomeVisible)startIntro();', "window.smartifySetLargeText=value=>{settings.largeText=!!value;render();};render();")
(output/'app.js').write_text(app)
for name in ['core','appearance','hardware','experience','comparison','bracelet']:
    shutil.copyfile(source/f'{name}.js', output/f'{name}.js')
photo = 'data:image/jpeg;base64,'+base64.b64encode((source/'assets/prototype-oct14.jpg').read_bytes()).decode()
(output/'prototype.js').write_text((source/'prototype.js').read_text().replace('__PROTOTYPE_PHOTO__',photo))
css=(source/'styles.css').read_text()+'''
html,body{margin:0;background:#0c0e12;color:#f0f3fa}body{padding-bottom:24px}
#smartify-iphone-demo{padding:12px 0 0}
#smartify-iphone-demo .sf-screen{border-radius:0;min-height:0;overflow:visible}
#smartify-iphone-demo .sf-content{min-height:0}
#smartify-iphone-demo .sf-page{padding:0 20px}
#smartify-iphone-demo a{color:inherit;pointer-events:none;text-decoration:none}
'''
(output/'styles.css').write_text(css)
scripts=['lucide.min','core','appearance','hardware','prototype','experience','comparison','bracelet','app']
html='''<!doctype html><html lang="en"><head><meta charset="utf-8"><meta name="viewport" content="width=device-width,initial-scale=1"><meta http-equiv="Content-Security-Policy" content="default-src 'none'; script-src 'self'; style-src 'self' 'unsafe-inline'; img-src data:; connect-src 'none'; font-src 'none'; frame-src 'none'"><title>Smartify bracelet explorer</title><link rel="stylesheet" href="styles.css"></head><body><div id="smartify-iphone-demo" lang="en"><div class="sf-screen" data-screen="explore"><div class="sf-content"></div><div class="sf-modal-host"></div><div class="sf-toast-host" role="status"></div></div><div class="sf-announcement" aria-live="polite" aria-atomic="true"></div></div>'''
html+=''.join(f'<script src="{name}.js"></script>' for name in scripts)+'</body></html>'
(output/'index.html').write_text(html)
for name in scripts: subprocess.run(['node','--check',str(output/f'{name}.js')],check=True)
manifest={name:hashlib.sha256((source/name).read_bytes()).hexdigest() for name in ['app.js','bracelet.js','styles.css','prototype.js','assets/prototype-oct14.jpg']}
(output/'source-manifest.json').write_text(json.dumps({'source':'accepted v13 concept','sha256':manifest},indent=2)+'\n')
print('Bundled offline explorer; JavaScript syntax checks passed.')
