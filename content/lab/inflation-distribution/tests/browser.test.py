"""Real browser checks against a temporary static publication, no server/downloads.
Requires Python Playwright and installed Chrome. Run from repository root.
"""
import json, os, sys, tempfile, unittest
from pathlib import Path
from urllib.parse import quote
from playwright.sync_api import sync_playwright
ROOT=Path(__file__).resolve().parents[4]
sys.path.insert(0,str(ROOT))
from editor import lab, thumbs

class InflationBrowserTests(unittest.TestCase):
    @classmethod
    def setUpClass(cls):
        cls.tmp=tempfile.TemporaryDirectory();pub=Path(cls.tmp.name)/'public';pub.mkdir();(pub/'site').symlink_to(ROOT/'public/site',target_is_directory=True)
        lab.publish('inflation-distribution','2026-11-14','2026-11-14T12:00:00-05:00',public_root=pub)
        cls.url=(pub/'lab/inflation-distribution/2026-11-14/index.html').as_uri()
        cls.playwright=sync_playwright().start();chrome=thumbs.chrome_path()
        if not chrome:raise RuntimeError('Chrome required for inflation browser checks')
        cls.browser=cls.playwright.chromium.launch(executable_path=chrome,headless=True,args=['--no-sandbox','--allow-file-access-from-files'])
    @classmethod
    def tearDownClass(cls):
        cls.browser.close();cls.playwright.stop();cls.tmp.cleanup()
    def setUp(self):
        self.page=self.browser.new_page(viewport={'width':1440,'height':1000},accept_downloads=True)
        self.errors=[];self.remote=[]
        self.page.on('pageerror',lambda e:self.errors.append(str(e)))
        self.page.on('request',lambda r:self.remote.append(r.url) if r.url.startswith(('http:','https:')) else None)
        self.page.goto(self.url);self.page.wait_for_function('!!window.inflationLab')
    def tearDown(self):
        self.assertEqual(self.errors,[]);self.assertEqual(self.remote,[]);self.page.close()
    def pce(self):self.page.locator('input[value=PCE]').check()
    def state(self):return self.page.evaluate('inflationLab.getState()')
    def test_latest_cpi_unavailable_preserves_month_and_explicit_recovery(self):
        self.assertEqual(self.page.locator('.density-line').count(),0)
        self.assertIn('2 of 140',self.page.locator('#ledger').inner_text())
        self.assertIn('No distribution estimated',self.page.locator('#chart-note').inner_text())
        self.assertNotIn('reduce tail',self.page.locator('#chart').inner_text())
        self.page.locator('#window-0').select_option('12')
        self.assertEqual(self.state()['periods'][0]['date'],'2026-09')
        self.page.locator('#window-0').select_option('1')
        self.page.get_by_role('button',name='Use January 2023').first.click()
        self.assertEqual(self.state()['periods'][0]['date'],'2023-01')
        self.assertEqual(self.page.locator('.density-line').count(),1)
        self.assertIn('0 missing',self.page.locator('#ledger').inner_text())
    def test_all_kernels_palettes_and_no_silent_date_switch(self):
        self.pce();self.assertEqual(self.page.locator('.density-line').count(),2)
        self.page.locator('.settings').evaluate('(e)=>e.open=true')
        for k in ['gaussian','epanechnikov','rectangular','triangular','biweight','cosine','optcosine']:
            self.page.locator('#kernel').select_option(k)
            self.assertEqual(self.page.locator('.density-line').count(),2)
            self.assertNotIn('NaN',self.page.locator('.density-line').first.get_attribute('d'))
        palettes=self.page.locator('#palette option').evaluate_all('(os)=>os.map(o=>o.value)')
        self.assertEqual(len(palettes),18)
        for p in palettes:self.page.locator('#palette').select_option(p)
        before=self.state()['periods'];self.page.locator('input[value=CPI]').check()
        self.assertEqual(before,self.state()['periods']);self.assertEqual(self.page.locator('.density-line').count(),0)
    def test_duplicate_third_comparison_and_slot_stability(self):
        self.pce();self.page.locator('#add').click()
        self.page.locator('#month-2').select_option('2026-09')
        self.assertEqual(self.page.locator('.density-line').count(),2)
        self.assertIn('Period 3 matches Period 1',self.page.locator('#ledger').inner_text())
        self.page.get_by_role('button',name='Remove Period 2').click()
        self.assertEqual([p['slot'] for p in self.state()['periods']],[0,2])
        self.page.locator('#month-2').select_option('2024-09')
        self.assertEqual(self.page.locator('.density-line').count(),2)
        self.assertEqual(self.page.locator('.density-line').last.get_attribute('data-slot'),'2')
    def test_trim_invalid_and_empty_density_states(self):
        self.pce();self.page.locator('#trim').fill('51');self.page.locator('#trim').press('Tab')
        self.assertEqual(self.state()['trim'],3)
        self.assertEqual(self.page.locator('#trim').get_attribute('aria-invalid'),'true')
        self.assertEqual(self.page.locator('.density-line').count(),2)
        self.page.locator('#trim').fill('50');self.page.locator('#trim').press('Enter')
        self.assertEqual(self.state()['trim'],50)
        self.assertEqual(self.page.locator('.density-line').count(),0)
        self.assertIn('Reduce tail exclusion',self.page.locator('#chart').inner_text())
        self.assertTrue(self.page.locator('#png').is_disabled())
    def test_history_and_shared_state(self):
        self.pce();self.page.locator('#window-0').select_option('6');self.page.go_back()
        self.assertEqual(self.state()['periods'][0]['k'],1)
        self.page.go_forward();self.assertEqual(self.state()['periods'][0]['k'],6)
        url=self.page.url;self.page.reload();self.page.wait_for_function('!!window.inflationLab')
        self.assertEqual(self.state()['measure'],'PCE');self.assertEqual(self.state()['periods'][0]['k'],6)
        self.assertEqual(self.page.url,url)
        bad={'v':1,'measure':'PCE','kernel':'unknown','trim':3,'palette':'site','periods':[{'slot':0,'date':'1900-01','k':6}]}
        self.page.goto(self.url+'#'+quote(json.dumps(bad)));self.page.wait_for_timeout(100)
        # Same-document hash navigation deliberately uses a real reload, like a shared link.
        self.page.reload();self.page.wait_for_function('!!window.inflationLab')
        self.assertEqual(self.state()['periods'][0]['date'],'1900-01')
        self.assertEqual(self.page.locator('.density-line').count(),0)
        self.assertIn('Unsupported kernel',self.page.locator('#notice').inner_text())
    def test_csv_png_exports_and_missing_status(self):
        with self.page.expect_download() as event:self.page.locator('#csv').click()
        content=Path(event.value.path()).read_text()
        self.assertIn('Missing published endpoint',content);self.assertIn('full slice unavailable',content)
        self.pce()
        with self.page.expect_download() as event:self.page.locator('#csv').click()
        text=Path(event.value.path()).read_text();self.assertIn('Retained',text);self.assertIn('Excluded by tail quantile',text)
        with self.page.expect_download() as event:self.page.locator('#png').click()
        self.assertEqual(Path(event.value.path()).read_bytes()[:8],b'\x89PNG\r\n\x1a\n')
        self.assertIn('PNG downloaded',self.page.locator('#action-status').inner_text())
    def test_exact_mobile_viewports_and_open_disclosures(self):
        self.pce()
        for width in [390,320]:
            self.page.set_viewport_size({'width':width,'height':900})
            self.page.locator('.about').evaluate('(e)=>e.open=true')
            self.page.locator('.observations').evaluate('(e)=>e.open=true')
            self.page.wait_for_timeout(50)
            metrics=self.page.evaluate('({w:innerWidth,c:document.documentElement.clientWidth,s:document.documentElement.scrollWidth,m:matchMedia("(max-width:479px)").matches})')
            self.assertEqual(metrics,{'w':width,'c':width,'s':width,'m':True})
            self.assertEqual(self.page.locator('.density-line').count(),2)
            self.assertLessEqual(self.page.locator('#chart').bounding_box()['width'],width)
            self.page.locator('#next').click();self.assertIn('Page 2',self.page.locator('#page-count').inner_text())
            self.page.locator('#prev').click()
        self.page.locator('#trim').focus();self.assertEqual(self.page.evaluate('document.activeElement.id'),'trim')

if __name__=='__main__':unittest.main(verbosity=2)
