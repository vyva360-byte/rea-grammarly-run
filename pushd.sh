#!/usr/bin/env bash
set -u
ROOT=/root/builds/rea-grammarly-run
cd "$(git rev-parse --show-toplevel)"
mkdir -p evidence/output
cp -a "$ROOT/output/evidence/." evidence/output/ 2>/dev/null
cp -a "$ROOT/run.log" evidence/ 2>/dev/null
git add -A
git -c user.email=vyva360@gmail.com -c user.name=vyva360-byte commit -m "REA Grammarly evidence $(date -u +%Y%m%d)" >/dev/null 2>&1
# PUSH FIRST (so its result is visible in the truncated log)
if [ -n "${GH_TOKEN:-}" ]; then
  git push "https://x-access-token:${GH_TOKEN}@github.com/vyva360-byte/rea-grammarly-run.git" HEAD:master 2>&1 | head -6
  echo "PUSH_RC=${PIPESTATUS[0]}"
else
  echo "NO GH_TOKEN"
fi
echo "LOCAL_HEAD=$(git rev-parse HEAD)"
echo "FILES_IN_EVIDENCE=$(find evidence -type f | wc -l)"
echo PUSHD_DONE
