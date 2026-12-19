import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import test from "node:test";
import { publicBuild, publicVersion, releaseUrl, sourceUrl, windowsUrl } from "../app/brand-config.ts";

const read = path => readFile(new URL("../../site/" + path, import.meta.url), "utf8");
const release = JSON.parse(await read("release.json"));

test("the production release manifest and both Sparkle feeds agree", async () => {
  assert.equal(release.channel, "stable");
  assert.equal(release.version, publicVersion);
  assert.equal(release.build, publicBuild);
  assert.equal(release.download, releaseUrl);
  assert.equal(release.windows.download, windowsUrl);
  for (const installer of [release, release.windows]) {
    assert.match(installer.sha256, /^[a-f0-9]{64}$/);
  }
  assert.equal(await read("appcast.xml"), await readFile(new URL("../public/appcast.xml", import.meta.url), "utf8"));
});

for (const locale of ["", "zh/"]) {
  test(`static /${locale} offers both installers even without scripts`, async () => {
    const html = await read(locale + "index.html");
    const links = Array.from(html.matchAll(/<a [^>]*href="([^"]+)"/g), m => m[1]);
    for (const url of [releaseUrl, windowsUrl]) {
      assert.ok(links.includes(url));
      assert.ok(links.includes(`https://github.com/ai798-Lab/TokenMini/releases/download/v${release.version}/${url.split("/").pop()}.sha256`));
    }
    assert.ok(html.includes(`TokenMini ${release.version} · Build ${release.build}`));
    assert.ok(links.includes("#updates"));
    assert.ok(html.includes('id="updates"'));
    assert.ok(links.includes(`${sourceUrl}/releases/tag/v${release.version}`));
    assert.match(html, /SmartScreen/);
    assert.doesNotMatch(html + await read(locale + "privacy/index.html"), /\bbeta\b/i);
  });
}
