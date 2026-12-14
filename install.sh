#!/bin/bash
# Install in this account only. Build artifacts and private data stay outside Git.
set -euo pipefail
umask 077
source_dir="$(cd "$(dirname "$0")" && pwd)"
runtime="$HOME/Library/Application Support/Dossier Local"
app="$HOME/Applications/Dossier Local.app"
revision=4810ce947a132941817d8b5eedad8906f440cb2f
fail() { echo "$*" >&2; exit 1; }
[[ $(uname -s) == Darwin && $(uname -m) == arm64 ]] || fail "Use an Apple silicon Mac."
[[ $# == 0 || ( $# == 1 && $1 == --build-only ) ]] || fail "Usage: bash install.sh [--build-only]"
check_empty() {
  for dest in "$runtime" "$app"; do
    if [[ -e "$dest" || -L "$dest" ]]; then
      fail "Existing installation found. Nothing replaced. See README for launcher updates."
    fi
  done
}
if [[ $# == 0 ]]; then check_empty; fi
if command -v brew >/dev/null && [[ -x "$(brew --prefix)/opt/node@24/bin/node" ]]; then
  export PATH="$(brew --prefix)/opt/node@24/bin:$PATH"
fi
for tool in git swiftc iconutil sips node corepack sqlite3 openssl codesign; do
  command -v "$tool" >/dev/null || fail "Missing $tool. See README for prerequisites."
done
node -e 'if (process.versions.node.split(".")[0]!=="24" || typeof require("node:crypto").argon2 !== "function") process.exit(1)' || fail "Use a recent Node.js 24 with crypto.argon2."
build="$(mktemp -d "${TMPDIR:-/tmp}/dossier-local.XXXXXXXX")"
cd "$build"
echo "Build folder: $build"
git init -q dossier
cd dossier
git fetch -q --depth=1 https://github.com/AienTech/dossier.git "$revision"
git checkout -q --detach FETCH_HEAD
[[ $(git rev-parse HEAD) == "$revision" ]] || fail "Unexpected source revision."
export NEXT_TELEMETRY_DISABLED=1 CHECKPOINT_DISABLE=1 YARN_ENABLE_TELEMETRY=0 COREPACK_ENABLE_DOWNLOAD_PROMPT=0
export YARN_NPM_REGISTRY_SERVER=https://registry.npmjs.org
unset DATABASE_URL DOSSIER_SECRET DOSSIER_PASSWORD
corepack yarn install --immutable
corepack yarn generate
corepack yarn build
bundle="$build/runtime"
mkdir -p "$bundle/Data"
cp -R .next/standalone "$bundle/server"
cp -R .next/static "$bundle/server/.next/"
cp -R public "$bundle/server/"
cp "$(command -v node)" "$bundle/node"
cp LICENSE PRIVACY.md README.md "$bundle/"
echo "$revision" > "$bundle/revision.txt"
PLAYWRIGHT_BROWSERS_PATH="$bundle" node node_modules/playwright-core/cli.js install --only-shell chromium
export DATABASE_URL="file:$bundle/Data/dossier.db"
touch "$bundle/Data/dossier.db"
node node_modules/prisma/build/index.js migrate deploy
node_modules/.bin/tsx prisma/seed.ts
sqlite3 "$bundle/Data/dossier.db" <<'SQL'
INSERT INTO Setting(key,value,updatedAt) VALUES
('updateCheck','false',strftime('%Y-%m-%dT%H:%M:%fZ','now')),
('setupGuide','{"step":"done","finished":true}',strftime('%Y-%m-%dT%H:%M:%fZ','now'));
SQL
openssl rand -hex 32 | node_modules/.bin/tsx scripts/hash-password.ts > "$bundle/Data/hash"
openssl rand -hex 32 > "$bundle/Data/secret"
cp "$source_dir/launcher.mjs" "$source_dir/Dossier.swift" "$bundle/"
cd "$build"
bash "$source_dir/package.sh" "$source_dir"
"$bundle/node" --check "$bundle/launcher.mjs"
[[ $(sqlite3 "$bundle/Data/dossier.db" 'PRAGMA integrity_check;') == ok ]] || fail "Database verification failed."
if [[ $# == 1 ]]; then
  echo "Build verified in $build. No installation changes."
  exit 0
fi
check_empty
mkdir -p "$HOME/Applications" "$HOME/Library/Application Support"
mv "$bundle" "$runtime"
mv "$build/Dossier Local.app" "$app"
echo "Installed. The temporary build folder can now be moved to Trash."
open "$app"
