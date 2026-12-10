import test from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, readFile, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join } from 'node:path';
import { createGsmClient } from './gsm.mjs';

const clip = { id: 'abc', name: 'Shocked cat', tags: ['shocked'], durationSeconds: 5,
  chromaKeyColor: 'green', videoUrl: 'https://api.greenscreenmemes.app/media/a?signature=private' };
const json = value => new Response(JSON.stringify(value), { headers: { 'content-type': 'application/json' } });

test('search encodes query, uses bearer, strips signed URLs and does not download', async () => {
  let calls = 0;
  const client = createGsmClient({ key: 'fake-token', fetchImpl: async (url, options) => {
    calls++; assert.equal(url.pathname, '/v1/memes'); assert.equal(url.searchParams.get('q'), 'side eye & cat');
    assert.equal(options.headers.Authorization, 'Bearer fake-token'); return json({data:[clip], total:1});
  }});
  const result = await client.search('side eye & cat');
  assert.equal(calls, 1); assert.equal(result.data[0].keyColor, '0x00ff00');
  assert.equal(result.data[0].publicationAllowed, false);
  assert.ok(!JSON.stringify(result).includes('signature'));
});
test('429 does not retry or disclose response contents', async () => {
  let calls = 0;
  const client = createGsmClient({ key:'fake-token', fetchImpl: async () => {
    calls++; return new Response('fake-token', {status:429});
  }});
  await assert.rejects(client.search('cat'), /limit reached/); assert.equal(calls,1);
});
test('download requests only selected ID, sends no API key to media, writes MP4', async () => {
  const dir = await mkdtemp(join(tmpdir(),'gsm-test-'));
  try {
    let calls = 0;
    const client = createGsmClient({key:'fake-token', fetchImpl: async (url, options) => {
      calls++;
      if (calls === 1) { assert.equal(url.pathname,'/v1/memes/abc'); return json(clip); }
      assert.equal(options.headers,undefined);
      return new Response('fake-mp4',{headers:{'content-type':'video/mp4'}});
    }});
    const file = join(dir,'clip.mp4');
    const result = await client.download('abc',file);
    assert.equal(await readFile(file,'utf8'),'fake-mp4'); assert.equal(calls,2);
    assert.ok(!JSON.stringify(result).includes('signature'));
  } finally { await rm(dir,{recursive:true,force:true}); }
});
test('unexpected media host is rejected before fetch', async () => {
  let calls = 0;
  const client = createGsmClient({key:'fake-token',fetchImpl:async () => {
    calls++;return json({...clip,videoUrl:'https://example.com/file.mp4'});
  }});
  await assert.rejects(client.download('abc','test.mp4'), /unexpected media host/);
  assert.equal(calls,1);
});
test('missing key and invalid query fail locally', async () => {
  assert.throws(()=>createGsmClient({key:''}), /missing/);
  const client = createGsmClient({key:'fake-token',fetchImpl:async()=>{throw new Error('should not call')}});
  await assert.rejects(client.search(''),/query/);
});
