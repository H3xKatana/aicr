#!/usr/bin/env bash
# Runs the installers offline with the host's own tools. curl is a stand-in.
set -euo pipefail
H=$(cd "$(dirname "$0")" && pwd); T=$(mktemp -d); bad=0
for f in {before,fix2,fix3,both}/install {fix2,fix3}/tools/install_test.sh; do [[ -s "$H/$f" ]] || { echo "empty: $f"; exit 1; }; done
os=$(uname -s | tr '[:upper:]' '[:lower:]'); arch=$(uname -m)
case $arch in x86_64) arch=amd64;; aarch64) arch=arm64;; esac
echo "$(uname -sr) $arch, bash $BASH_VERSION"; for t in shasum sha256sum; do echo "$t: $(command -v $t || echo none)"; done
a=aicr_1.2.3_${os}_${arch}.tar.gz; mkdir "$T/c" "$T/good" "$T/corrupt"
printf '#!/bin/bash\necho "aicr fixture $*"\n' > "$T/c/aicr"; chmod +x "$T/c/aicr"; echo '{}' > "$T/c/aicr-attestation.sigstore.json"
tar -czf "$T/good/$a" -C "$T/c" aicr aicr-attestation.sigstore.json
sum=$(openssl dgst -sha256 "$T/good/$a" | awk '{print $NF}'); echo "$sum  $a" > "$T/good/aicr_checksums.txt"
cp "$T/good/"* "$T/corrupt/"; printf x >> "$T/corrupt/$a"
export PATH="$H/bin:$PATH" AICR_NO_COMPLETIONS=1 INSTALL_TEST_TAG=v1.2.3 INSTALL_TEST_DOWNLOADS="$T/dl"
# What the comment in install says about the host's own sha256sum on macOS.
if [[ $os == darwin ]]; then
  cd "$T/good"
  if /sbin/sha256sum -c < aicr_checksums.txt; then echo "WRONG sha256sum -c without a file passed"; bad=1; else echo "ok    sha256sum -c without a file: refused"; fi
  if /sbin/sha256sum -c - < aicr_checksums.txt; then echo "ok    sha256sum -c -: passed"; else echo "WRONG sha256sum -c - refused"; bad=1; fi
  cd "$H"
fi
# try <name> <installer> <release> <expected: installed|refused> <on|off PATH>
try() {
  local d="$T/$1" got=refused p=$PATH; [[ $5 == off ]] || p="$PATH:$d"
  if PATH=$p INSTALL_TEST_FIXTURES="$T/$3" "$BASH" "$H/$2/install" -d "$d" > "$T/log" 2>&1; then got=installed; fi
  [[ $got == refused && -e "$d/aicr" ]] && got="failed after installing"
  if [[ $got == "$4" ]]; then echo "ok    $1: $got"; else echo "WRONG $1: $got, expected $4"; bad=1; fi
  [[ $got == installed ]] || grep -E '✗|usage|not found' "$T/log" | sed 's/^/        /' || true
}
[[ $os != darwin ]] || try before-good before good refused on
try fix2-good fix2 good installed on
try fix2-corrupt fix2 corrupt refused on
try both-good-off-path both good installed off
grep -q 'export PATH' "$T/log" || { echo "WRONG no PATH advice"; bad=1; }
try both-corrupt both corrupt refused off
for f in fix2 fix3; do if command -v shasum >/dev/null; then "$BASH" "$H/$f/tools/install_test.sh" && echo "ok    $f test suite" || { echo "WRONG $f test suite"; bad=1; }; fi; done
rm -rf "$T"; exit $bad
