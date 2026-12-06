from pathlib import Path
import re
from playwright.sync_api import sync_playwright
ROOT=Path(__file__).resolve().parents[4]
OUT=ROOT/'tmp/inflation-mockups'
OUT.mkdir(parents=True,exist_ok=True)
with sync_playwright() as p:
 b=p.chromium.launch(executable_path='/Applications/Google Chrome.app/Contents/MacOS/Google Chrome',headless=True,args=['--no-sandbox','--allow-file-access-from-files'])
 page=b.new_page(viewport={'width':1440,'height':1300},device_scale_factor=1)
 errors=[]
 page.on('pageerror',lambda e:errors.append(str(e)))
 page.goto((ROOT/'public/lab/inflation-distribution/index.html').as_uri());page.wait_for_selector('#chart path');page.evaluate('document.fonts.ready')
 for width in [1440,390,320]:
  page.set_viewport_size({'width':width,'height':1000});page.wait_for_timeout(250)
  page.screenshot(path=str(OUT/('production-'+str(width)+'.png')),full_page=True)
  assert page.evaluate('document.documentElement.scrollWidth<=innerWidth'),width
  assert page.locator('.study').count()==0
  assert page.locator('#items').count()==0
  assert page.locator('h1').evaluate("e=>getComputedStyle(e).fontVariantLigatures")=='none'
 page.set_viewport_size({'width':1440,'height':1300});page.wait_for_timeout(250)
 assert page.locator('#tails').is_visible() and page.input_value('#tails')=='3'
 assert page.locator('.history-series').count()==4
 for months in ('1','3','6'):
  page.click('[data-months="'+months+'"]')
 assert page.locator('.history-series').count()==1 and page.is_disabled('[data-months="12"]')
 assert page.locator('#share-1').is_hidden()
 page.select_option('#history-range','24')
 page.focus('#history-chart');page.keyboard.press('Home')
 assert page.inner_text('#history-period').startswith(page.inner_text('#history-date'))
 page.click('#history-download')
 with page.expect_download() as download:page.click('.title-dialog button[type="submit"]')
 assert '_12m_' in download.value.suggested_filename
 download.value.save_as(OUT/'history-download.png')
 for months in ('1','3','6'):page.click('[data-months="'+months+'"]')
 page.select_option('#history-range','0')
 for window in ('1','3','6','12'):
  page.select_option('#window',window)
  assert page.locator('#results tbody tr:first-child td').first.evaluate('td=>td.firstChild.textContent')==page.inner_text('#share-'+window)
 page.focus('#history-chart');page.keyboard.press('End');assert page.inner_text('#share-12')=='Unavailable'
 assert page.inner_text('#share-1')!='Unavailable'
 before=page.inner_text('#results')
 page.locator('#chart').hover();assert 'density per pp' in page.inner_text('#chart-tip')
 page.fill('#tails','4.5');page.press('#tails','Enter');assert 'central 91%' in page.text_content('#cropnote')
 page.fill('#tails','50');page.press('#tails','Enter');assert page.get_attribute('#tails','aria-invalid')=='true'
 page.click('[data-tail="10"]');assert page.inner_text('#results')==before
 page.locator('[data-mode=count]').click();assert page.inner_text('#results')==before
 page.locator('[data-form=histogram]').click();assert page.locator('#chart rect').count()>1
 page.select_option('#side','below');page.fill('#threshold','4');page.click('#calculate');assert 'below 4%' in page.inner_text('#result-title')
 assert 'above 3%' in page.inner_text('#history-title')
 upper=page.inner_text('#results')
 page.select_option('#history-side','below');page.fill('#history-threshold','2.5');page.press('#history-threshold','Enter')
 assert 'below 2.5%' in page.inner_text('#history-title') and page.inner_text('#results')==upper
 assert page.input_value('#threshold')=='4'
 page.fill('#history-threshold','');page.click('#history-calculate');assert page.get_attribute('#history-threshold','aria-invalid')=='true'
 page.fill('#history-threshold','4');page.click('#history-calculate')
 assert page.locator('#results tbody tr:first-child td').first.evaluate('td=>td.firstChild.textContent')==page.inner_text('#share-12')
 page.fill('#threshold','');page.click('#calculate');assert page.get_attribute('#threshold','aria-invalid')=='true'
 page.fill('#threshold','3');page.click('#calculate')
 assert 'below 4%' in page.inner_text('#history-title')
 page.fill('#history-threshold','3');page.click('#history-calculate')
 page.select_option('#measure','PCE');page.select_option('#window','3');assert 'Annualized' in page.inner_text('#subtitle')
 assert page.locator('#results tbody tr:first-child td').first.evaluate('td=>td.firstChild.textContent')==page.inner_text('#share-3')
 page.select_option('#comparison','');assert page.locator('#legend .key').count()==1
 page.click('#year');assert page.locator('#legend .key').count()==2
 page.focus('#measure');page.keyboard.press('ArrowUp');page.keyboard.press('Enter')
 page.select_option('#measure','CPI');page.select_option('#window','12');page.select_option('#month','2026-10');assert page.is_visible('#unavailable');assert page.is_disabled('#download')
 page.select_option('#month','2026-09');page.locator('[data-form=density]').click()
 page.click('#download')
 with page.expect_download() as download:page.click('.title-dialog button[type="submit"]')
 download.value.save_as(OUT/'download-check.png')
 html=(ROOT/'public/lab/inflation-distribution/index.html').read_text()
 html=html.replace('<meta charset="utf-8">', '<meta charset="utf-8"><base href="'+(ROOT/'public/lab/inflation-distribution/').as_uri()+'/">')
 html=re.sub(r'(<script type="application/json" id="distribution-data">).*?(</script>)',r'\1invalid\2',html,flags=re.S)
 bad=OUT/'invalid-data.html';bad.write_text(html)
 page.goto(bad.as_uri());assert 'could not be read' in page.inner_text('#unavailable');assert page.is_disabled('#download')
 assert not errors,errors
 print('PASS: all selected desktop and mobile layouts; controls; crop/weight invariance; threshold validation; unavailable data; keyboard select; PNG download; no page errors')
 b.close()
