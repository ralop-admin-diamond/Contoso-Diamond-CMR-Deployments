import { mkdir, readFile, writeFile } from 'node:fs/promises';
import { fileURLToPath } from 'node:url';

export async function build(outputDirectory, revision) {
  if (!/^(?:[a-f0-9]{40,64}|local-preview)$/i.test(revision)) {
    throw new Error('Build revision must be a full Git SHA or local-preview.');
  }
  const html = await readFile(new URL('./index.html', import.meta.url), 'utf8');
  if (!html.includes('__BUILD_REVISION__')) throw new Error('Revision marker is missing.');
  await mkdir(outputDirectory, { recursive: true });
  await writeFile(new URL('index.html', outputDirectory), html.replaceAll('__BUILD_REVISION__', revision));
  for (const asset of ['app.js', 'style.css']) {
    await writeFile(new URL(asset, outputDirectory), await readFile(new URL(`./${asset}`, import.meta.url)));
  }
  await writeFile(new URL('build.json', outputDirectory), JSON.stringify({ sourceCommit: revision }, null, 2));
}

if (process.argv[1] === fileURLToPath(import.meta.url)) {
  await build(new URL('./dist/', import.meta.url), process.env.BUILD_SHA || 'local-preview');
}
