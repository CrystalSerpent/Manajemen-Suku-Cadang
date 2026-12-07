import json, os, base64
from playwright.sync_api import sync_playwright
OUT='/home/claude/msc-bengkel/docs/bukti'; URL='http://127.0.0.1:8791/'
FAKE=open('fake.js').read()
def ctx(b, email, dev=None, mode='web'):
    c=b.new_context(**(dev or {'viewport':{'width':1280,'height':800}}), device_scale_factor=2 if not dev else None) if not dev else b.new_context(**dev)
    c.route('**/*', lambda r: r.abort() if not r.request.url.startswith('http://127.0.0.1') else r.continue_())
    c.add_init_script(FAKE); c.add_init_script(f"localStorage.setItem('TEST_EMAIL',{json.dumps(email)});localStorage.setItem('msc-mode',{json.dumps(mode)})")
    return c
with sync_playwright() as p:
    b=p.chromium.launch()
    c=ctx(b,'pemilik@test.id'); pg=c.new_page(); pg.goto(URL+'#cari'); pg.wait_for_selector('#view-cari:not([hidden])')
    pg.select_option('#cari-motor','beat'); pg.fill('#cari-keluhan','rem belakang bunyi kalau direm'); pg.click('#cari-form button[type=submit]'); pg.wait_for_selector('.part-card')
    pg.screenshot(path=OUT+'/web_cari_part.png')
    pg.click('#cari-form [data-scan=cek]'); pg.fill('#scan-input', '8997001100042'); pg.press('#scan-input','Enter'); pg.wait_for_selector('#cari-cek .cek')
    pg.locator('#cari-cek').screenshot(path=OUT+'/web_cek_tidak_cocok.png')
    pg.click('#nav a[data-view=dashboard]'); pg.wait_for_selector('#keluhan-body tr')
    pg.locator('#keluhan-panel').screenshot(path=OUT+'/web_data_keluhan.png')
    cdp=c.new_cdp_session(pg); inst=cdp.send('Page.getInstallabilityErrors'); print('installability', inst)
    c.close()
    c=ctx(b,'admin@test.id',p.devices['Pixel 7'],'hp'); pg=c.new_page(); pg.goto(URL+'?app=mobile'); pg.wait_for_selector('#view-cari:not([hidden])')
    pg.select_option('#cari-motor','vario125'); pg.fill('#cari-keluhan','tarikan berat, gredek pas mulai jalan'); pg.click('#cari-form button[type=submit]'); pg.wait_for_selector('.part-card')
    pg.screenshot(path=OUT+'/hp_cari_part.png', full_page=True, clip={'x':0,'y':0,'width':412,'height':1250})
    c.close(); b.close()
nb=json.load(open('/home/claude/msc-bengkel/ml/naive_bayes_keluhan.ipynb'))
for cell in nb['cells']:
    for o in cell.get('outputs',[]):
        if o.get('output_type')=='display_data':
            open(OUT+'/ml_confusion_matrix.png','wb').write(base64.b64decode(o['data']['image/png']))
print(os.listdir(OUT))
