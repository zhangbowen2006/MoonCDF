"""Exercise real browser, Worker, Wasm, downloads and JS backend without external requests."""
from pathlib import Path
import csv
import json
import os
import re
import sys
from playwright.sync_api import sync_playwright, expect
import netCDF4
import numpy as np

ROOT=Path(__file__).resolve().parents[1]
OUT=ROOT/'generated/browser'
OUT.mkdir(parents=True,exist_ok=True)
url=os.environ.get('MOONCDF_TEST_URL','http://127.0.0.1:8787')
with sync_playwright() as p:
    chrome=Path('C:/Program Files/Google/Chrome/Application/chrome.exe')
    browser=p.chromium.launch(executable_path=str(chrome) if chrome.exists() else None,headless=True)
    page=browser.new_page(viewport={'width':1440,'height':1100},accept_downloads=True)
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
    # A rejected new file must not poison the previous valid dataset in Worker.
    invalid=OUT/'invalid.nc';invalid.write_bytes(b'not netcdf')
    page.locator('#file').set_input_files(str(invalid))
    expect(page.locator('#status')).to_have_class(re.compile('error'))
    page.locator('button[type=submit]').click()
    expect(page.locator('#status')).to_contain_text('切片完成')
    assert page.locator('#table-body tr').count()==4
    page.locator('#backend').select_option('js')
    expect(page.locator('#status')).to_contain_text('引擎已就绪')
    page.locator('#variables button[data-variable="temperature"]').click()
    page.locator('button[type=submit]').click()
    expect(page.locator('#status')).to_contain_text('切片完成')
    assert page.locator('#table-body tr').count()==24
    assert not errors,errors
    assert all(response.startswith(url) for response in responses),responses
    browser.close()
report={'passed':8,'failed':0,'checks':['Wasm Worker load','file upload and slice','missing value and heatmap','NetCDF-C validates downloaded subset','CSV keeps original indices','failed upload preserves previous file','JavaScript backend','no page exceptions or external network responses']}
(OUT/'report.json').write_text(json.dumps(report,ensure_ascii=False,indent=2)+'\n',encoding='utf-8')
print(json.dumps(report,ensure_ascii=True))
