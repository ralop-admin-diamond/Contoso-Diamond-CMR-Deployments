import { test } from 'node:test';
import assert from 'node:assert/strict';
import { mkdtemp, readFile, rm } from 'node:fs/promises';
import { tmpdir } from 'node:os';
import { join, sep } from 'node:path';
import { pathToFileURL } from 'node:url';
import { build } from '../examples/hello-runtime/build.mjs';

test('build records the exact selected source revision in both app and provenance', async () => {
  const directory = await mkdtemp(join(tmpdir(), 'cmr-build-'));
  try {
    const revision = 'a'.repeat(40);
    await build(pathToFileURL(`${directory}${sep}`), revision);
    const html = await readFile(join(directory, 'index.html'), 'utf8');
    assert.ok(html.includes(revision));
    assert.ok(!html.includes('__BUILD_REVISION__'));
    assert.equal(JSON.parse(await readFile(join(directory, 'build.json'), 'utf8')).sourceCommit, revision);
    for (const asset of ['app.js', 'style.css']) {
      assert.ok(html.includes(`./${asset}`));
      assert.ok((await readFile(join(directory, asset))).length > 0);
    }
  } finally {
    await rm(directory, { recursive: true, force: true });
  }
});

test('build rejects ambiguous revisions and injected markup', async () => {
  for (const revision of ['main', 'latest', 'abc1234', '<script>bad()</script>']) {
    await assert.rejects(build(new URL('file:///unused/'), revision), /full Git SHA/);
  }
});
