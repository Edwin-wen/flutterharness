#!/usr/bin/env bash
# Regenerate the Dart client from an installed Harness Host.
#
# Run after every Host upgrade. The generated output is committed, so the diff
# is the review artefact: it shows exactly which Remote contract changed.
set -euo pipefail

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
# shellcheck source=/dev/null
source "$repo_root/tool/env.sh"
use_official >/dev/null

# Descriptors live inside app.asar, which plain Dart cannot read, so extract
# them through the Electron-aware Node first.
install_dir="${DSH_DESCRIPTORS:-$(mktemp -d)}"
if [ ! -d "$install_dir" ] || [ -z "$(ls -A "$install_dir" 2>/dev/null)" ]; then
  echo "extracting descriptors to $install_dir"
  ELECTRON_RUN_AS_NODE=1 "$DSH_NODE_EXECUTABLE" -e '
    const fs = require("node:fs"), path = require("node:path");
    const src = path.resolve(process.env.DSH_INSTALL_DIR, "..");
    const dst = process.argv[1];
    for (const name of fs.readdirSync(src)) {
      const f = path.join(src, name, "lib", "typert.host.js");
      try {
        const s = fs.readFileSync(f, "utf8");
        fs.mkdirSync(path.join(dst, name, "lib"), { recursive: true });
        fs.writeFileSync(path.join(dst, name, "lib", "typert.host.js"), s);
      } catch {}
    }
  ' "$install_dir"
fi

out="$(mktemp -d)"
dart run "$repo_root/tool/gen_api/bin/gen_api.dart" --install-dir "$install_dir" --out "$out"

rm -rf "$repo_root/packages/dsh_client/lib/src/generated/namespaces"
cp -r "$out/namespaces" "$repo_root/packages/dsh_client/lib/src/generated/"
cp "$out/generated.dart" "$repo_root/packages/dsh_client/lib/generated.dart"

cd "$repo_root/packages/dsh_client"
dart analyze
echo "regenerated; review the diff under packages/dsh_client/lib/src/generated/"
