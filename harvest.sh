#!/usr/bin/env bash
# Harvest REA Grammarly evidence from the lane's persistent disk and push to the repo.
set -u
ROOT=/root/builds/rea-grammarly-run
echo "===== HARVEST START ====="
date -u
echo "--- evidence dir ---"
ls -la "$ROOT/output/evidence/" 2>&1 | tee harvest_manifest.txt
echo ""
echo "--- run log tail ---"
tail -120 "$ROOT/run.log" 2>/dev/null | tee harvest_runlog_tail.txt
echo ""
echo "--- KEY EVIDENCE (truncated) ---"
for f in desktop.identify.json desktop.fuses.json desktop.asar_graph.json desktop.extract_tree.txt ff.manifest.json chrome.manifest-summary.json ff.asar_graph.json chrome.asar_graph.json; do
  p="$ROOT/output/evidence/$f"
  if [ -f "$p" ]; then
    echo "########## $f ($(wc -c <"$p") bytes) ##########"
    head -c 2000 "$p"; echo ""
  fi
done
echo ""
echo "===== COPY + COMMIT + PUSH ====="
REPO_ROOT="$(git rev-parse --show-toplevel)"
echo "REPO_ROOT=$REPO_ROOT"
cd "$REPO_ROOT"
mkdir -p evidence/output
cp -a "$ROOT/output/evidence/." evidence/output/ 2>&1 | tail
cp -a "$ROOT/run.log" evidence/run.log 2>/dev/null || true
# cap any file over 3MB
find evidence -type f -size +3M -exec sh -c 'head -c 3000000 "$1" > "$1.tmp" && mv "$1.tmp" "$1"' _ {} \;
echo "--- evidence now in repo ---"
find evidence -type f | head -40
du -sh evidence 2>/dev/null
echo "---- git status ----"
git status --short | head
git add -A
git -c user.email="vyva360@gmail.com" -c user.name="vyva360-byte" commit -m "REA Grammarly evidence harvest $(date -u +%Y%m%dT%H%M%SZ)" 2>&1 | tail
echo "---- push ----"
# Push over HTTPS with token (if provided); the lane's SSH key is read-only.
if [ -n "${GH_TOKEN:-}" ]; then
  git remote set-url origin "https://x-access-token:${GH_TOKEN}@github.com/vyva360-byte/rea-grammarly-run.git"
fi
GIT_TERMINAL_PROMPT=0 git push -f origin master 2>&1 | tail
# reset url to strip token
git remote set-url origin https://github.com/vyva360-byte/rea-grammarly-run.git
echo "---- verify ----"
git log --oneline -1
git ls-remote origin master 2>&1 | head
echo "HARVEST_DONE"
echo "===== HARVEST END ====="
