#!/usr/bin/env bash
# REA 7.2.0 Grammarly full rip - desktop + browser extensions
# Runs on AWS Build Box (Vic rule Dec 22 2026). Never on the PC.
set -u

WORKDIR=/root/builds/rea-grammarly-run
mkdir -p "$WORKDIR/staging" "$WORKDIR/output/evidence"
cd "$WORKDIR"
LOG="$WORKDIR/run.log"
exec > >(tee -a "$LOG") 2>&1

echo "=== [env] ==="
date -u +"%Y-%m-%dT%H:%M:%SZ"
node --version 2>&1 || true
npm --version 2>&1 || true
uname -a
nproc
free -h 2>/dev/null || true
df -h /root /tmp 2>/dev/null || true

echo ""
echo "=== [1] Install REA 7.2.0 (pinned) ==="
npm install -g rea-agents@7.2.0 --no-audit --no-fund 2>&1 | tail -10 || true
rea --version 2>&1 | head -5 || npx -y rea-agents@7.2.0 --version 2>&1 | head -5 || true

# Use a helper that prefers the installed bin and falls back to npx
r() {
  if command -v rea >/dev/null 2>&1; then
    rea "$@"
  else
    npx -y rea-agents@7.2.0 "$@"
  fi
}

echo ""
echo "=== [2] Download Grammarly Desktop installer (Windows) ==="
DL_WIN="https://download-windows.grammarly.com/GrammarlyInstaller.exe"
curl -sSL --retry 3 --max-time 300 -o staging/GrammarlyInstaller.exe "$DL_WIN"
ls -la staging/GrammarlyInstaller.exe
sha256sum staging/GrammarlyInstaller.exe | tee output/evidence/desktop.installer.sha256
file staging/GrammarlyInstaller.exe 2>/dev/null || head -c 16 staging/GrammarlyInstaller.exe | xxd | head -2

echo ""
echo "=== [3] inspect_desktop_application (identify runtime) ==="
r inspect-desktop-application staging/GrammarlyInstaller.exe --json 2>&1 | tee output/evidence/desktop.identify.json | head -40
echo "(...truncated full log in file...)"

echo ""
echo "=== [4] inspect_electron_fuses ==="
r inspect-electron-fuses staging/GrammarlyInstaller.exe --json 2>&1 | tee output/evidence/desktop.fuses.json | head -30

echo ""
echo "=== [5] inspect_pe_imports ==="
r inspect-pe-imports staging/GrammarlyInstaller.exe --json 2>&1 | tee output/evidence/desktop.pe_imports.json | head -30

echo ""
echo "=== [6] inspect_pe_resources ==="
r inspect-pe-resources staging/GrammarlyInstaller.exe --json 2>&1 | tee output/evidence/desktop.pe_resources.json | head -30

echo ""
echo "=== [7] inspect_file_strings (head) ==="
r inspect-file-strings staging/GrammarlyInstaller.exe --json 2>&1 | head -300 > output/evidence/desktop.strings_head.json
wc -c output/evidence/desktop.strings_head.json

echo ""
echo "=== [8] extract_artifact (unpack installer) ==="
r extract-artifact staging/GrammarlyInstaller.exe --output-root /root/builds/rea-grammarly-run/staging/extracted --json 2>&1 | tee output/evidence/desktop.extract.json | head -40
find staging/extracted -maxdepth 3 2>/dev/null | head -40
ASAR_FILE=$(find staging/extracted -name "app.asar" 2>/dev/null | head -1 || true)
echo "ASAR_FILE=$ASAR_FILE"

if [ -n "${ASAR_FILE:-}" ] && [ -f "$ASAR_FILE" ]; then
  echo ""
  echo "=== [9] analyze_javascript_application on $ASAR_FILE ==="
  r analyze-javascript-application "$ASAR_FILE" --json 2>&1 | tee output/evidence/desktop.asar.json | head -60
  echo "(...truncated full log in file...)"

  echo ""
  echo "=== [10] extract_artifact (app.asar) ==="
  r extract-artifact "$ASAR_FILE" --output-root /root/builds/rea-grammarly-run/staging/asar_extracted --json 2>&1 | tee output/evidence/desktop.asar_extract.json | head -40
  find staging/asar_extracted -maxdepth 3 2>/dev/null | head -40

  echo ""
  echo "=== [11] recover_javascript_sources (best effort, needs Wakaru) ==="
  r recover-javascript-sources --input-path staging/asar_extracted --output-directory /root/builds/rea-grammarly-run/staging/asar_sources --json 2>&1 | tee output/evidence/desktop.sources.json | head -30
  find staging/asar_sources -maxdepth 3 2>/dev/null | head -30
else
  echo "NO ASAR FOUND - installer may be NSIS/Inno; extract_artifact will have shown what it could"
fi

echo ""
echo "=== [12] Download Firefox XPI (with sha256 verify) ==="
DL_FF="https://addons.mozilla.org/firefox/downloads/file/5387167/grammarly_1-8.941.0.xpi"
EXPECTED_SHA="ca2fae7a2f428147de2a18e2d1ab46eb302712f984384c8711313b34ffe009ca"
curl -sSL --retry 3 --max-time 300 -o staging/GrammarlyFirefox.xpi "$DL_FF"
ls -la staging/GrammarlyFirefox.xpi
ACTUAL_SHA=$(sha256sum staging/GrammarlyFirefox.xpi | awk '{print $1}')
echo "expected: $EXPECTED_SHA"
echo "actual:   $ACTUAL_SHA"
if [ "$EXPECTED_SHA" = "$ACTUAL_SHA" ]; then echo "SHA MATCH"; else echo "SHA MISMATCH"; fi
echo "${ACTUAL_SHA}  staging/GrammarlyFirefox.xpi" | tee output/evidence/firefox.xpi.sha256

echo ""
echo "=== [13] extract_artifact (XPI = zip) ==="
r extract-artifact staging/GrammarlyFirefox.xpi --output-root /root/builds/rea-grammarly-run/staging/ff_extracted --json 2>&1 | tee output/evidence/ff.extract.json | head -30
find staging/ff_extracted -maxdepth 3 2>/dev/null | head -40
# Print manifest.json if present
if [ -f staging/ff_extracted/manifest.json ]; then
  echo ""
  echo "--- FF manifest.json ---"
  head -c 4000 staging/ff_extracted/manifest.json | tee output/evidence/ff.manifest.json
fi

echo ""
echo "=== [14] analyze_javascript_application (FF unpacked) ==="
r analyze-javascript-application /root/builds/rea-grammarly-run/staging/ff_extracted --json 2>&1 | tee output/evidence/ff.asar.json | head -60
echo "(...truncated full log in file...)"

echo ""
echo "=== [15] recover_javascript_sources (FF, best effort) ==="
r recover-javascript-sources --input-path /root/builds/rea-grammarly-run/staging/ff_extracted --output-directory /root/builds/rea-grammarly-run/staging/ff_sources --json 2>&1 | tee output/evidence/ff.sources.json | head -30
find staging/ff_sources -maxdepth 3 2>/dev/null | head -30

echo ""
echo "=== [16] Chrome CRX (best effort; multiple prodversion fallbacks) ==="
EXT_ID="kbfnbcaeplbcioakkpcpgfkobkghlhen"
CRX_OK=""
for PV in "1.0.0.0" "90.0.4430.0" "100.0.4896.0" "110.0.5481.0" "120.0.6099.0"; do
  URL="https://clients2.google.com/service/update2/crx?response=redirect&os=win&arch=x64&prod=chrome&prodchannel=stable&prodversion=${PV}&x=id%3D${EXT_ID}"
  echo "trying prodversion=${PV}"
  code=$(curl -sSL --max-time 120 -w "%{http_code}" -o staging/GrammarlyChrome.crx "$URL")
  size=$(stat -c%s staging/GrammarlyChrome.crx 2>/dev/null || echo 0)
  echo "  code=$code size=$size"
  if [ "$size" -gt 100000 ] && [ "$code" = "200" ]; then
    CRX_OK="yes"
    echo "CRX OK with prodversion=${PV}"
    break
  fi
  rm -f staging/GrammarlyChrome.crx
done
if [ -n "${CRX_OK:-}" ]; then
  ls -la staging/GrammarlyChrome.crx
  sha256sum staging/GrammarlyChrome.crx | tee output/evidence/chrome.crx.sha256
  # CRX3 has a 42-byte header; REA extract_artifact may handle it or we strip it
  echo ""
  echo "=== [17] extract_artifact (CRX) ==="
  r extract-artifact staging/GrammarlyChrome.crx --output-root /root/builds/rea-grammarly-run/staging/chrome_extracted --json 2>&1 | tee output/evidence/chrome.extract.json | head -30
  if [ ! -s staging/chrome_extracted ] && [ -f staging/GrammarlyChrome.crx ]; then
    echo "CRX not extracted directly; stripping 42-byte CRX3 header"
    dd if=staging/GrammarlyChrome.crx of=staging/chrome_body.zip bs=1 skip=42 2>/dev/null
    r extract-artifact staging/chrome_body.zip --output-root /root/builds/rea-grammarly-run/staging/chrome_extracted --json 2>&1 | tee output/evidence/chrome.extract2.json | head -30
  fi
  find staging/chrome_extracted -maxdepth 3 2>/dev/null | head -40
  if [ -f staging/chrome_extracted/manifest.json ]; then
    echo ""
    echo "--- Chrome manifest.json ---"
    head -c 4000 staging/chrome_extracted/manifest.json | tee output/evidence/chrome.manifest.json
  fi
  echo ""
  echo "=== [18] analyze_javascript_application (Chrome unpacked) ==="
  r analyze-javascript-application /root/builds/rea-grammarly-run/staging/chrome_extracted --json 2>&1 | tee output/evidence/chrome.asar.json | head -60
  echo "(...truncated full log in file...)"
  echo ""
  echo "=== [19] recover_javascript_sources (Chrome, best effort) ==="
  r recover-javascript-sources --input-path /root/builds/rea-grammarly-run/staging/chrome_extracted --output-directory /root/builds/rea-grammarly-run/staging/chrome_sources --json 2>&1 | tee output/evidence/chrome.sources.json | head -30
  find staging/chrome_sources -maxdepth 3 2>/dev/null | head -30
else
  echo "Chrome CRX download did not succeed via update2/crx across prodversions. NOT TESTED."
fi

echo ""
echo "=== [20] export_evidence_bundle ==="
r export-evidence-bundle --output-path /root/builds/rea-grammarly-run/output/evidence/bundle.jsonl --overwrite 2>&1 | tee output/evidence/bundle_meta.json | head -20 || true

echo ""
echo "=== [21] evidence inventory ==="
ls -la output/evidence/
echo ""
echo "=== DONE rc=$? ==="
