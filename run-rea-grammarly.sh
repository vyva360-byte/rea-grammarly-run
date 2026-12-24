#!/usr/bin/env bash
# REA 7.2.0 Grammarly FULL RIP - desktop installer + browser extensions (Chrome/Edge + Firefox)
# Runs on AWS Build Box (Vic rule Dec 22 2026). Static/clean-room: no install, no launch,
# no sign-in, no storage replay, no protection bypass. Evidence only.
set -u

ROOT=/root/builds/rea-grammarly-run
mkdir -p "$ROOT/staging" "$ROOT/output/evidence"
cd "$ROOT"
exec > >(tee -a "$ROOT/run.log") 2>&1

PASS=0; FAIL=0
ok(){ echo "[OK]   $1"; PASS=$((PASS+1)); }
no(){ echo "[FAIL] $1"; FAIL=$((FAIL+1)); }
note(){ echo "[note] $1"; }

echo "==================== ENV ===================="
date -u +"%Y-%m-%dT%H:%M:%SZ"
uname -a
echo "nproc=$(nproc)"
free -h 2>/dev/null || true
df -h /root /tmp 2>/dev/null || true
which apt-get dnf yum 2>/dev/null || true

echo ""
echo "==================== [0] Bootstrap compatible Node ===================="
# REA 7.2.0 requires Node ^22.23.4 || ^24.22.1 || >=26.12.1
node -v 2>/dev/null || true
need_node=1
if node -e "const v=process.versions.node.split('.').map(Number);const ok=(v[0]===22&&v[1]>=23&&v[2]>=4)||(v[0]===24&&v[1]>=22)||(v[0]===26&&v[1]>=12)||v[0]>26;process.exit(ok?0:1)" 2>/dev/null; then
  need_node=0; note "existing Node satisfies REA 7.2.0"
fi
if [ "$need_node" = "1" ]; then
  note "installing Node 22.23.4 (linux x64) to $ROOT/node22"
  curl -fsSL --retry 3 -o "$ROOT/node22.tar.xz" "https://nodejs.org/dist/v22.23.4/node-v22.23.4-linux-x64.tar.xz"
  mkdir -p "$ROOT/node22"
  tar -xf "$ROOT/node22.tar.xz" -C "$ROOT/node22" --strip-components=1
  export PATH="$ROOT/node22/bin:$PATH"
  node -v; npm -v
fi
node -v

echo ""
echo "==================== [1] Install REA 7.2.0 (pinned) ===================="
npm install -g rea-agents@7.2.0 --no-audit --no-fund 2>&1 | tail -8
# use the installed global bin on PATH; fallback to npx
REA="rea"
command -v rea >/dev/null 2>&1 || REA="npx -y rea-agents@7.2.0"
$REA --version 2>&1 | head -5 || true
# doctor (best effort, informative)
$REA doctor 2>&1 | head -40 || true

echo ""
echo "==================== [2] Ensure extraction tools ===================="
for t in unzip 7z 7za; do command -v $t >/dev/null 2>&1 && note "have $t" || note "missing $t"; done
if ! command -v 7z >/dev/null 2>&1 && ! command -v 7za >/dev/null 2>&1; then
  (command -v apt-get >/dev/null 2>&1 && apt-get -y install p7zip-full 2>&1 | tail -3) || \
  (command -v dnf >/dev/null 2>&1 && dnf -y install p7zip 2>&1 | tail -3) || \
  (command -v yum >/dev/null 2>&1 && yum -y install p7zip 2>&1 | tail -3) || note "7z install not available"
fi

echo ""
echo "==================== [3] Desktop installer: download + hash ===================="
DL_WIN="https://download-windows.grammarly.com/GrammarlyInstaller.exe"
curl -fsSL --retry 3 --max-time 300 -o staging/GrammarlyInstaller.exe "$DL_WIN" && ok "downloaded Windows installer" || no "Windows installer download"
if [ -f staging/GrammarlyInstaller.exe ]; then
  ls -la staging/GrammarlyInstaller.exe
  sha256sum staging/GrammarlyInstaller.exe | tee output/evidence/desktop.installer.sha256
  file staging/GrammarlyInstaller.exe 2>/dev/null || head -c 16 staging/GrammarlyInstaller.exe | xxd | head -2
fi
D_EXE="$ROOT/staging/GrammarlyInstaller.exe"

echo ""
echo "==================== [4] Desktop: identify runtime + PE (REA, path-scoped) ===================="
$REA inspect-desktop-application "$D_EXE" --json 2>&1 | tee output/evidence/desktop.identify.json | head -60; note "identify rc=$?"
$REA inspect-electron-fuses "$D_EXE" --json 2>&1 | tee output/evidence/desktop.fuses.json | head -40; note "fuses rc=$?"
$REA inspect-pe-imports "$D_EXE" --json 2>&1 | tee output/evidence/desktop.pe_imports.json | head -40; note "pe_imports rc=$?"
$REA inspect-pe-resources "$D_EXE" --json 2>&1 | tee output/evidence/desktop.pe_resources.json | head -40; note "pe_resources rc=$?"
$REA inspect-file-strings "$D_EXE" --min-length 6 --json 2>&1 | head -400 > output/evidence/desktop.strings.json; note "strings bytes=$(wc -c < output/evidence/desktop.strings.json)"

echo ""
echo "==================== [5] Desktop: extract installer (7z) ===================="
mkdir -p staging/desktop_extract
if command -v 7z >/dev/null 2>&1; then
  7z x -y -o"$ROOT/staging/desktop_extract" "$D_EXE" 2>&1 | tail -15 || \
  7za x -y -o"$ROOT/staging/desktop_extract" "$D_EXE" 2>&1 | tail -15 || no "7z extract"
else
  note "no 7z; trying unzip (only works if zip-based)"
  unzip -o -q "$D_EXE" -d staging/desktop_extract 2>&1 | tail -5 || true
fi
find staging/desktop_extract -maxdepth 3 2>/dev/null | head -50 | tee output/evidence/desktop.extract_tree.txt
ASAR=$(find staging/desktop_extract -iname "app.asar" 2>/dev/null | head -1)
echo "ASAR=$ASAR"

echo ""
echo "==================== [6] Desktop: analyze JS app (REA) ===================="
if [ -n "${ASAR:-}" ] && [ -f "$ASAR" ]; then
  $REA analyze-javascript-application "$ASAR" --json 2>&1 | tee output/evidence/desktop.asar_graph.json | head -80; note "asar graph rc=$?"
  # asar extract for source recovery (custom format, not zip)
  npx -y @electron/asar extract "$ASAR" "$ROOT/staging/desktop_asar_x" 2>&1 | tail -5 || note "asar extract via npx"
  find staging/desktop_asar_x -maxdepth 3 2>/dev/null | head -50
  $REA recover-javascript-sources "$ROOT/staging/desktop_asar_x" --output-directory "$ROOT/staging/desktop_sources" --json 2>&1 | tee output/evidence/desktop.sources.json | head -40; note "sources rc=$?"
  find staging/desktop_sources -maxdepth 3 2>/dev/null | head -40
else
  note "no app.asar found; analyzer pointed at extracted dir"
  $REA analyze-javascript-application "$ROOT/staging/desktop_extract" --json 2>&1 | tee output/evidence/desktop.asar_graph.json | head -80; note "dir graph rc=$?"
fi

echo ""
echo "==================== [7] Firefox XPI: download + hash (pinned sha256) ===================="
DL_FF="https://addons.mozilla.org/firefox/downloads/file/5387167/grammarly_1-8.941.0.xpi"
EXPECTED_SHA="ca2fae7a2f428147de2a18e2d1ab46eb302712f984384c8711313b34ffe009ca"
curl -fsSL --retry 3 --max-time 300 -o staging/GrammarlyFirefox.xpi "$DL_FF" && ok "downloaded Firefox XPI" || no "Firefox XPI download"
if [ -f staging/GrammarlyFirefox.xpi ]; then
  ACTUAL_SHA=$(sha256sum staging/GrammarlyFirefox.xpi | awk '{print $1}')
  echo "expected=$EXPECTED_SHA"; echo "actual  =$ACTUAL_SHA"
  [ "$EXPECTED_SHA" = "$ACTUAL_SHA" ] && ok "FF sha256 match" || no "FF sha256 MISMATCH"
  echo "$ACTUAL_SHA  GrammarlyFirefox.xpi" | tee output/evidence/firefox.xpi.sha256
fi

echo ""
echo "==================== [8] Firefox: unpack + manifest + JS graph ===================="
mkdir -p staging/ff_ext
( command -v 7z >/dev/null 2>&1 && 7z x -y -o"$ROOT/staging/ff_ext" staging/GrammarlyFirefox.xpi 2>&1 | tail -6 ) || \
  unzip -o -q staging/GrammarlyFirefox.xpi -d staging/ff_ext 2>&1 | tail -5 || no "ff unpack"
find staging/ff_ext -maxdepth 3 2>/dev/null | head -50 | tee output/evidence/ff.tree.txt
[ -f staging/ff_ext/manifest.json ] && { head -c 5000 staging/ff_ext/manifest.json | tee output/evidence/ff.manifest.json; ok "FF manifest captured"; } || no "FF manifest"
$REA analyze-javascript-application "$ROOT/staging/ff_ext" --json 2>&1 | tee output/evidence/ff.asar_graph.json | head -80; note "ff graph rc=$?"
$REA recover-javascript-sources "$ROOT/staging/ff_ext" --output-directory "$ROOT/staging/ff_sources" --json 2>&1 | tee output/evidence/ff.sources.json | head -30; note "ff sources rc=$?"
find staging/ff_sources -maxdepth 3 2>/dev/null | head -30

echo ""
echo "==================== [9] Chrome/Edge CRX: best-effort download ===================="
EXT_ID="kbfnbcaeplbcioakkpcpgfkobkghlhen"
CRX_OK=0
for PV in "120.0.6099.0" "110.0.5481.0" "100.0.4896.0" "90.0.4430.0" "1.0.0.0"; do
  URL="https://clients2.google.com/service/update2/crx?response=redirect&os=win&arch=x64&prod=chrome&prodchannel=stable&prodversion=${PV}&x=id%3D${EXT_ID}"
  code=$(curl -fsSL --max-time 120 -o staging/GrammarlyChrome.crx -w "%{http_code}" "$URL" 2>/dev/null)
  size=$(stat -c%s staging/GrammarlyChrome.crx 2>/dev/null || echo 0)
  echo "prodversion=$PV code=$code size=$size"
  if [ "${size:-0}" -gt 100000 ] && [ "$code" = "200" ]; then CRX_OK=1; break; fi
  rm -f staging/GrammarlyChrome.crx
done
if [ "$CRX_OK" = "1" ]; then
  ls -la staging/GrammarlyChrome.crx
  sha256sum staging/GrammarlyChrome.crx | tee output/evidence/chrome.crx.sha256
  # CRX3 = 42-byte header + zip. Try REA/7z direct; else strip header and unzip.
  mkdir -p staging/chrome_ext
  if command -v 7z >/dev/null 2>&1; then 7z x -y -o"$ROOT/staging/chrome_ext" staging/GrammarlyChrome.crx 2>&1 | tail -5 || true; fi
  if [ -z "$(find staging/chrome_ext -maxdepth 1 -type f 2>/dev/null)" ]; then
    dd if=staging/GrammarlyChrome.crx of=staging/chrome_body.zip bs=1 skip=42 2>/dev/null
    ( command -v 7z >/dev/null 2>&1 && 7z x -y -o"$ROOT/staging/chrome_ext" staging/chrome_body.zip 2>&1 | tail -5 ) || unzip -o -q staging/chrome_body.zip -d staging/chrome_ext 2>&1 | tail -5 || true
  fi
  find staging/chrome_ext -maxdepth 3 2>/dev/null | head -50 | tee output/evidence/chrome.tree.txt
  [ -f staging/chrome_ext/manifest.json ] && { head -c 5000 staging/chrome_ext/manifest.json | tee output/evidence/chrome.manifest.json; ok "Chrome manifest captured"; } || no "Chrome manifest"
  $REA analyze-javascript-application "$ROOT/staging/chrome_ext" --json 2>&1 | tee output/evidence/chrome.asar_graph.json | head -80; note "chrome graph rc=$?"
  $REA recover-javascript-sources "$ROOT/staging/chrome_ext" --output-directory "$ROOT/staging/chrome_sources" --json 2>&1 | tee output/evidence/chrome.sources.json | head -30; note "chrome sources rc=$?"
  find staging/chrome_sources -maxdepth 3 2>/dev/null | head -30
else
  no "Chrome CRX download (best-effort); will be NOT TESTED"
fi

echo ""
echo "==================== [10] Evidence bundle + inventory ===================="
$REA export-evidence-bundle --output-path "$ROOT/output/evidence/bundle.jsonl" --overwrite 2>&1 | tee output/evidence/bundle_meta.json | head -20 || note "export-evidence-bundle (best-effort)"
echo ""
echo "--- evidence files ---"
ls -la output/evidence/
echo ""
echo "==================== SUMMARY: PASS=$PASS FAIL=$FAIL ===================="
echo "BUILD_BOX_DONE rc=0"
