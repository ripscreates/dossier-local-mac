import test from "node:test";
import assert from "node:assert/strict";
import { mkdtempSync, writeFileSync, unlinkSync, rmdirSync } from "node:fs";
import { tmpdir } from "node:os";
import { join } from "node:path";
import { selectedModel } from "./launcher.mjs";

test("model choices are local to a data folder", (t) => {
  const dir = mkdtempSync(join(tmpdir(), "dossier-test-"));
  const config = join(dir, "model.json");
  const path = join(dir, "Private folder name & spaces.gguf");
  const select = (path) => writeFileSync(config, JSON.stringify({ path }));
  t.after(() => {
    for (const file of [config, path])
      try {
        unlinkSync(file);
      } catch (e) {
        if (e.code !== "ENOENT") throw e;
      }
    rmdirSync(dir);
  });
  assert.equal(selectedModel(dir), null);
  select(null);
  assert.equal(selectedModel(dir), null);
  for (const invalid of [
    "./relative.gguf",
    "https://example.org/chat.gguf",
    join(dir, "mmproj.gguf"),
    join(dir, "missing.gguf"),
    join(dir, "chat.zip"),
  ]) {
    select(invalid);
    assert.throws(() => selectedModel(dir));
  }
  select(path);
  writeFileSync(path, "not a model");
  assert.throws(() => selectedModel(dir));
  writeFileSync(path, "GGUF");
  assert.equal(selectedModel(dir), path);
  writeFileSync(config, "{");
  assert.throws(() => selectedModel(dir));
});
