import {test} from 'node:test';
import assert from 'node:assert/strict';
import {readFileSync} from 'node:fs';

test('generated workbench and build metadata use the current manifest version',()=>{
  const manifest=readFileSync(new URL('../moon.mod',import.meta.url),'utf8');
  const version=manifest.match(/^version\s*=\s*"([^"]+)"/m)?.[1];
  assert.ok(version,'moon.mod declares a version');
  const html=readFileSync(new URL('../generated/web/index.html',import.meta.url),'utf8');
  const footer=html.match(/<footer\b[^>]*>([\s\S]*?)<\/footer>/i)?.[1];
  assert.ok(footer,'generated workbench contains its visible footer');
  const footerText=footer.replace(/<[^>]*>/g,'').trim();
  assert.equal(footerText.split(' · ')[0],version);
  assert.doesNotMatch(html,/__MOONCDF_VERSION__/);
  for(const target of ['sdk','web']) {
    const metadata=JSON.parse(readFileSync(new URL(`../generated/${target}/build-info.json`,import.meta.url),'utf8'));
    assert.equal(metadata.version,version,`${target} build metadata matches moon.mod`);
  }
});
