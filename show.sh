#!/usr/bin/env bash
set -u
E=/root/builds/rea-grammarly-run/output/evidence
echo "=== DESKTOP IDENTIFY ==="
head -c 900 "$E/desktop.identify.json"
echo ""
echo "=== DESKTOP FUSES ==="
cat "$E/desktop.fuses.json" 2>/dev/null | head -c 1200
echo ""
echo "=== DESKTOP ASAR TREE ==="
cat "$E/desktop.extract_tree.txt" 2>/dev/null
echo ""
echo "=== DESKTOP SHA ==="
cat "$E/desktop.installer.sha256" 2>/dev/null
echo ""
echo "=== FF MANIFEST (head) ==="
head -c 1800 "$E/ff.manifest.json"
echo ""
echo "=== FF SHA ==="
cat "$E/firefox.xpi.sha256" 2>/dev/null
echo ""
echo "=== CHROME CRX SHA ==="
cat "$E/chrome.crx.sha256" 2>/dev/null
echo ""
echo "=== CHROME MANIFEST (head) ==="
head -c 1500 "$E/chrome.manifest-summary.json" 2>/dev/null
echo ""
echo EVIDENCE_SHOWN
