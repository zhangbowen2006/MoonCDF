"""Exercise real browser, Worker, Wasm, downloads and JS backend without external requests."""
from pathlib import Path
import csv
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
from playwright.sync_api import sync_playwright, expect
import netCDF4
import numpy as np

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'generated/browser'
OUT.mkdir(parents=True,exist_ok=True)
url=os.environ.get('MOONCDF_TEST_URL','http://127.0.0.1:8787')
deadline=time.monotonic()+30
while True:
    try:
        with urllib.request.urlopen(url, timeout=1) as response:
            if response.status==200:
                break
    except (urllib.error.URLError, TimeoutError):
        pass
    if time.monotonic()>=deadline:
        raise RuntimeError(f'browser test server did not become ready: {url}')
    time.sleep(0.2)
with sync_playwright() as p:
    chrome=Path('C:/Program Files/Google/Chrome/Application/chrome.exe')
    browser=p.chromium.launch(executable_path=str(chrome) if chrome.exists() else None,headless=True)
    page=browser.new_page(viewport={'width':1440,'height':1100},accept_downloads=True)
    page.add_init_script("""(() => {
      const original = File.prototype.arrayBuffer;
      File.prototype.arrayBuffer = function() {
        if (this.name !== 'delayed.nc') return original.call(this);
        window.__readStarted = true;
        return new Promise(resolve => {
          window.__releaseRead = () => original.call(this).then(resolve);
        });
      };
    })();""")
    errors=[]
    page.on('pageerror',lambda error: errors.append(str(error)))
    responses=[]
    page.on('response',lambda response: responses.append(response.url))
    page.goto(url)
    expect(page.locator('#status')).to_contain_text('引擎已就绪')
    page.locator('#file').set_input_files(str(ROOT/'generated/examples/js/climate.nc'))
    expect(page.locator('#status')).to_contain_text('已打开')
    page.locator('#variables button[data-variable="temperature"]').click()
    for axis,key,value in [(0,'count',1),(1,'start',1),(1,'count',2),(2,'start',1),(2,'count',2)]:
        page.locator(f'input[data-axis="{axis}"][data-key="{key}"]').fill(str(value))
    page.locator('button[type=submit]').click()
    expect(page.locator('#status')).to_contain_text('切片完成')
    assert page.locator('#table-body tr').count()==4
    assert page.locator('#table-body tr').nth(0).locator('td').last.inner_text()=='缺失'
    assert page.locator('#table-body tr').nth(1).locator('td').last.inner_text()=='46'
    assert page.locator('#heatmap').is_visible()
    with page.expect_download() as event: page.locator('#export-cdf').click()
    event.value.save_as(OUT/'subset.nc')
    expect(page.locator('#status')).to_contain_text('已生成区域文件')
    with netCDF4.Dataset(OUT/'subset.nc') as data:
        np.testing.assert_allclose(data['temperature'][:].filled(np.nan).reshape(-1),[np.nan,46,49,50],equal_nan=True)
    with page.expect_download() as event: page.locator('#export-csv').click()
    event.value.save_as(OUT/'slice.csv')
    rows=list(csv.reader((OUT/'slice.csv').read_text(encoding='utf-8').splitlines()))
    assert rows==[['time','latitude','longitude','value'],['0','1','1',''],['0','1','2','46'],['0','2','1','49'],['0','2','2','50']],rows
    page.screenshot(path=str(OUT/'workbench.png'),full_page=True)
    with page.expect_download() as event: page.locator('#raw-csv').click()
    event.value.save_as(OUT/'raw.csv')
    raw=(OUT/'raw.csv').read_text(encoding='utf-8')
    assert raw.splitlines()[0]=='axis_0,axis_1,axis_2,value'
    edited=OUT/'raw-edited.csv';edited.write_text(raw.replace('0,1,2,460','0,1,2,465'),encoding='utf-8')
    with page.expect_download() as event: page.locator('#import-csv').set_input_files(str(edited))
    event.value.save_as(OUT/'edited.nc')
    expect(page.locator('#status')).to_contain_text('回灌验证完成')
    with netCDF4.Dataset(OUT/'edited.nc') as data:
        data.set_auto_maskandscale(False)
        assert data['temperature'][0,1,2]==465
    with page.expect_download() as event: page.locator('#project').click()
    event.value.save_as(OUT/'projected.nc')
    expect(page.locator('#status')).to_contain_text('已生成此变量')
    with netCDF4.Dataset(OUT/'projected.nc') as data:
        assert data['temperature'].shape==(1,2,2)
    # A rejected new file must not poison the previous valid dataset in Worker.
    invalid=OUT/'invalid.nc';invalid.write_bytes(b'not netcdf')
    page.locator('#file').set_input_files(str(invalid))
    expect(page.locator('#status')).to_have_class(re.compile('error'))
    page.locator('button[type=submit]').click()
    expect(page.locator('#status')).to_contain_text('切片完成')
    assert page.locator('#table-body tr').count()==4
    page.locator('#variables button[data-variable="time"]').click()
    page.locator('button[type=submit]').click()
    expect(page.locator('#status')).to_contain_text('切片完成')
    assert '2026-12-01T00:00:00.000000' in page.locator('#table-body').inner_text()
    page.locator('#backend').select_option('js')
    expect(page.locator('#status')).to_contain_text('引擎已就绪')
    page.locator('#variables button[data-variable="temperature"]').click()
    page.locator('button[type=submit]').click()
    expect(page.locator('#status')).to_contain_text('切片完成')
    assert page.locator('#table-body tr').count()==24
    extra=OUT/'text-flags.nc'
    with netCDF4.Dataset(extra,'w',format='NETCDF3_64BIT_DATA') as data:
        data.createDimension('station',3);data.createDimension('width',8)
        label=data.createVariable('label','S1',('station','width'))
        label[:]=np.array([list('北京'.encode()+b'\0\0'),list(b'cafe\0\0\0\0'),list(b'last\0\0\0\0')],dtype='u1').view('S1')
        flags=data.createVariable('quality','u8',('station',),fill_value=np.uint64(0))
        flags[:]=[np.uint64(9223372036854775817),np.uint64(8),np.uint64(0)]
        flags.flag_meanings='high low mode'
        flags.flag_masks=np.array([9223372036854775808,1,12],dtype='u8')
        flags.flag_values=np.array([9223372036854775808,1,8],dtype='u8')
    page.locator('#file').set_input_files(str(extra))
    expect(page.locator('#status')).to_contain_text('已打开')
    page.locator('#variables button[data-variable="label"]').click()
    page.locator('button[type=submit]').click()
    expect(page.locator('#status')).to_contain_text('切片完成')
    assert '北京' in page.locator('#table-body').inner_text()
    page.locator('#variables button[data-variable="quality"]').click()
    page.locator('button[type=submit]').click()
    expect(page.locator('#status')).to_contain_text('切片完成')
    assert page.locator('#table-body tr').nth(0).locator('td').last.inner_text()=='high,low,mode'
    # Hold the actual File read across cancellation. An obsolete continuation
    # must neither open its file in the replacement Worker nor update the UI.
    page.locator('#file').set_input_files(str(ROOT/'generated/examples/js/climate.nc'))
    expect(page.locator('#status')).to_contain_text('已打开')
    delayed=OUT/'delayed.nc';delayed.write_bytes(extra.read_bytes())
    page.locator('#file').set_input_files(str(delayed))
    expect(page.locator('#cancel')).to_be_visible()
    assert page.evaluate('window.__readStarted') is True
    expect(page.locator('#file')).to_be_disabled()
    expect(page.locator('#backend')).to_be_disabled()
    page.locator('#cancel').click()
    expect(page.locator('#status')).to_contain_text('引擎已就绪')
    page.evaluate('async () => { await window.__releaseRead(); }')
    page.locator('#variables button[data-variable="temperature"]').click()
    page.locator('#physical').check()
    page.locator('button[type=submit]').click()
    expect(page.locator('#status')).to_contain_text('切片完成')
    assert page.locator('#table-body tr').count()==24
    assert page.locator('#table-body tr').nth(0).locator('td').last.inner_text()=='40'
    # A valid file without variables replaces the old file successfully, but
    # has nothing to inspect or export. Opening another file must restore use.
    empty=OUT/'empty.nc'
    with netCDF4.Dataset(empty,'w',format='NETCDF3_CLASSIC') as data:
        data.title='No variables'
    page.locator('#file').set_input_files(str(empty))
    expect(page.locator('#status')).to_contain_text('已打开 empty.nc')
    expect(page.locator('#name')).to_have_text('文件中没有变量')
    expect(page.locator('#variables button')).to_have_count(0)
    expect(page.locator('#attributes')).to_contain_text('No variables')
    for selector in ['#details','#axes','#statistics','#table-head','#table-body']:
        expect(page.locator(selector)).to_be_empty()
    for selector in ['#view','#physical','#export-csv','#raw-csv','#scan']:
        expect(page.locator(selector)).to_be_disabled()
    page.locator('#file').set_input_files(str(ROOT/'generated/examples/js/climate.nc'))
    expect(page.locator('#status')).to_contain_text('已打开 climate.nc')
    page.locator('#variables button[data-variable="temperature"]').click()
    page.locator('button[type=submit]').click()
    expect(page.locator('#status')).to_contain_text('切片完成')
    expect(page.locator('#export-csv')).to_be_enabled()
    assert not errors,errors
    assert all(response.startswith(url) for response in responses),responses
    browser.close()
checks=['Wasm Worker load','file upload and slice','missing value and heatmap','NetCDF-C validates downloaded subset','CSV keeps original indices','raw CSV edit and reimport','variable projection download','calendar view','Unicode text view','exact 64-bit flag view','failed upload preserves previous file','JavaScript backend','busy controls preserve execution context','cancelled delayed file read cannot replace restored source','empty dataset clears previous details and disables exports until reopening','no page exceptions or external network responses']
report={'passed':len(checks),'failed':0,'checks':checks}
(OUT/'report.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
print(json.dumps(report,ensure_ascii=True))
