#!/usr/bin/env bash
# Harvest REA Grammarly evidence from the lane's persistent disk and push to the repo.
set -u
ROOT=/root/builds/rea-grammarly-run
echo "===== HARVEST START ====="
date -u
echo "--- does evidence dir exist? ---"
ls -la "$ROOT" 2>&1 | head
if [ ! -d "$ROOT/output/evidence" ]; then
  echo "MISSING $ROOT/output/evidence"
  # try to locate it
  find /root/builds -maxdepth 3 -name "run.log" 2>/dev/null | head
  find /root/builds -maxdepth 4 -name "desktop.fuses.json" 2>/dev/null | head
fi
echo ""
echo "===== EVIDENCE MANIFEST (sizes) ====="
ls -la "$ROOT/output/evidence/" 2>&1 | tee harvest_manifest.txt
echo ""
echo "===== STAGING TREE (top) ====="
find "$ROOT/staging" -maxdepth 2 2>/dev/null | tee harvest_staging_tree.txt | head -60
echo ""
echo "===== RUN LOG TAIL ====="
tail -80 "$ROOT/run.log" 2>/dev/null | tee harvest_runlog_tail.txt
echo ""
echo "===== KEY EVIDENCE (inline, truncated) ====="
for f in desktop.identify.json desktop.fuses.json desktop.pe_imports.json desktop.asar_graph.json ff.manifest.json chrome.manifest.json ff.asar_graph.json chrome.asar_graph.json desktop.sources.json ff.sources.json; do
  p="$ROOT/output/evidence/$f"
  if [ -f "$p" ]; then
    echo "########## $f ($(wc -c <"$p") bytes) ##########"
    head -c 1500 "$p"
    echo ""
  fi
done
echo ""
echo "===== COPY EVIDENCE INTO REPO ====="
cd "$(git rev-parse --show-toplevel 2>/dev/null || echo .)"
mkdir -p evidence/output
cp -a "$ROOT/output/evidence/." evidence/output/ 2>&1 | tail
# include small text artifacts + the source scripts (already here)
cp -a "$ROOT/run.log" evidence/ 2>/dev/null || true
# cap any single file over 3MB so push stays fast
find evidence/output -type f -size +3M -exec sh -c 'echo "capping $1"; head -c 3000000 "$1" > "$1.tmp" && mv "$1.tmp" "$1"' _ {} \;
du -sh evidence 2>/dev/null
echo ""
echo "===== PUSH ====="
git add -A 2>&1 | tail
git -c user.email="vyva360@gmail.com" -c user.name="vyva360-byte" commit -m "REA Grammarly evidence harvest $(date -u +%Y%m%dT%H%M%SZ)" 2>&1 | tail
# push to origin (the repo this job cloned)
git push origin HEAD 2>&1 | tail
echo "HARVEST_DONE"
echo "===== HARVEST END rc=$? ====="
