import { createWriteStream } from 'node:fs';
import { mkdir, rename, rm } from 'node:fs/promises';
import { dirname, resolve } from 'node:path';
import { randomUUID } from 'node:crypto';
import { Readable, Transform } from 'node:stream';
import { pipeline } from 'node:stream/promises';
import { pathToFileURL } from 'node:url';

const BASE = 'https://api.greenscreenmemes.app/v1/';
const COLORS = { green: '0x00ff00', blue: '0x0000ff', red: '0xff0000', none: null };
const MAX_BYTES = 80 * 1024 * 1024;

function metadata(item) {
  if (!item || typeof item.id !== 'string' || !item.id || typeof item.name !== 'string')
    throw new Error('GSM invalid clip metadata');
  if (!Object.hasOwn(COLORS, item.chromaKeyColor)) throw new Error('GSM unknown chroma color');
  return { id: item.id, name: item.name, description: item.description ?? '',
    tags: Array.isArray(item.tags) ? item.tags : [], durationSeconds: item.durationSeconds,
    chromaKeyColor: item.chromaKeyColor, keyColor: COLORS[item.chromaKeyColor],
    source: 'green-screen-memes', rightsStatus: 'unverified', publicationAllowed: false };
}

export function createGsmClient({ key = process.env.GSM_API_KEY, fetchImpl = fetch } = {}) {
  if (typeof key !== 'string' || !key.trim()) throw new Error('GSM_API_KEY is missing');
  async function request(path, params = {}) {
    const url = new URL(path, BASE);
    for (const [k, v] of Object.entries(params)) if (v !== undefined) url.searchParams.set(k, String(v));
    let response;
    try {
      response = await fetchImpl(url, { headers: { Authorization: 'Bearer ' + key },
        redirect: 'error', signal: AbortSignal.timeout(20000) });
    } catch { throw new Error('GSM network failure'); }
    if (response.status === 429) throw new Error('GSM limit reached (429); stop and check usage');
    if (!response.ok) throw new Error('GSM API HTTP ' + response.status);
    try { return await response.json(); } catch { throw new Error('GSM invalid JSON response'); }
  }
  async function search(query, { limit = 10, cursor, color } = {}) {
    if (typeof query !== 'string' || !query.trim()) throw new Error('GSM search query is required');
    if (!Number.isInteger(limit) || limit < 1 || limit > 100) throw new Error('GSM limit must be 1..100');
    if (color !== undefined && !Object.hasOwn(COLORS, color)) throw new Error('GSM invalid color');
    const result = await request('memes', { q: query, limit, cursor, color });
    if (!Array.isArray(result.data)) throw new Error('GSM invalid search response');
    return { data: result.data.map(metadata), total: result.total, nextCursor: result.nextCursor ?? null };
  }
  async function usage() { return request('usage'); }
  async function download(id, destination) {
    if (typeof id !== 'string' || !id || id === '.' || id === '..') throw new Error('GSM clip ID required');
    const result = await request('memes/' + encodeURIComponent(id));
    const item = result.data ?? result;
    const info = metadata(item);
    if (info.id !== id) throw new Error('GSM clip ID mismatch');
    let url;
    try { url = new URL(item.videoUrl); } catch { throw new Error('GSM invalid video link'); }
    if (url.protocol !== 'https:' || url.username || url.password ||
        !(url.hostname === 'greenscreenmemes.app' || url.hostname.endsWith('.greenscreenmemes.app')))
      throw new Error('GSM unexpected media host');
    let response;
    try { response = await fetchImpl(url, { redirect: 'error', signal: AbortSignal.timeout(120000) }); }
    catch { throw new Error('GSM media request failed'); }
    if (!response.ok || !response.body) throw new Error('GSM media HTTP ' + response.status);
    if (!/^video\/mp4(?:;|$)/i.test(response.headers.get('content-type') ?? ''))
      throw new Error('GSM media is not MP4');
    if (Number(response.headers.get('content-length')) > MAX_BYTES) throw new Error('GSM media too large');
    const output = resolve(destination);
    if (!output.endsWith('.mp4')) throw new Error('GSM destination must end in .mp4');
    await mkdir(dirname(output), { recursive: true });
    const tmp = output + '.' + randomUUID() + '.partial';
    let bytes = 0;
    try {
      await pipeline(Readable.fromWeb(response.body), new Transform({ transform(chunk, _, cb) {
        bytes += chunk.length;
        cb(bytes > MAX_BYTES ? new Error('GSM media too large') : null, chunk);
      }}), createWriteStream(tmp, { flags: 'wx', mode: 0o600 }));
      if (bytes === 0) throw new Error('GSM empty media');
      await rename(tmp, output);
    } catch { await rm(tmp, { force: true }); throw new Error('GSM media write failed'); }
    return { ...info, bytes };
  }
  return { search, usage, download };
}

async function main() {
  const [command, arg, extra] = process.argv.slice(2);
  const client = createGsmClient();
  if (command === 'check') {
    const result = await client.search('shocked', { limit: 1 });
    if (!result.data.length) throw new Error('GSM smoke search returned no clips');
    await client.usage();
    console.log('GSM authentication, search and usage: OK (0 downloads)');
  } else if (command === 'search') {
    console.log(JSON.stringify(await client.search(arg, { limit: extra === undefined ? 10 : Number(extra) }), null, 2));
  } else if (command === 'download') {
    if (!extra) throw new Error('GSM explicit output path required');
    console.log(JSON.stringify(await client.download(arg, extra), null, 2));
  } else throw new Error('Usage: gsm.mjs check | search QUERY [LIMIT] | download ID OUTPUT.mp4');
}
if (process.argv[1] && import.meta.url === pathToFileURL(resolve(process.argv[1])).href)
  main().catch(error => { console.error(error.message.startsWith('GSM ') ? error.message : 'GSM operation failed'); process.exitCode = 1; });
