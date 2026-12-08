#!/usr/bin/env bash
# Renders the AUR repository for koharu-bin, if upstream has moved on.
#
#   scripts/render.sh OUTDIR
#
# It reads the latest GitHub release of koharu-rs/koharu, compares it with
# what the AUR package has now, and, when they differ, writes PKGBUILD and
# .gitignore into OUTDIR. The .SRCINFO is left to whoever publishes OUTDIR
# (makepkg --printsrcinfo).
#
# The pkgrel follows these rules:
#   - a new upstream version starts again at 1;
#   - the same version with a re-uploaded .deb (checksum changed) bumps
#     pkgrel by one;
#   - FORCE=true bumps pkgrel by one even when upstream is unchanged, to
#     publish a change to the template.
#
# Needs gh (authenticated, e.g. GH_TOKEN in Actions), jq, curl and git.
# When run in GitHub Actions it writes changed=true|false and
# version=PKGVER-PKGREL to $GITHUB_OUTPUT.
set -euo pipefail

out=${1:?outdir}
pkgname=koharu-bin
upstream_repo=koharu-rs/koharu
force=${FORCE:-false}
here=$(cd "$(dirname "$0")/.." && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT

output() { [[ -n "${GITHUB_OUTPUT:-}" ]] && echo "$1=$2" >>"$GITHUB_OUTPUT"; return 0; }

gh api "repos/$upstream_repo/releases/latest" >"$work/release.json"
upver=$(jq -r .tag_name "$work/release.json")
[[ "$upver" =~ ^[0-9]+(\.[0-9]+)*$ ]] || {
	echo "::error::unexpected upstream tag '$upver'" >&2
	exit 1
}

# asset DEBARCH prints "NAME SHA256" of the release's .deb for that arch.
# Upstream's file name casing has changed before, so match it loosely.
asset() {
	jq -r --arg a "$1" '
		[.assets[] | select(.name | ascii_downcase | test("^koharu_[^_]+_\($a)\\.deb$"))]
		| if length == 1 then .[0] | "\(.name) \(.digest // "")" else empty end
	' "$work/release.json"
}

declare -A file sha
for pair in x86_64:amd64 aarch64:arm64; do
	arch=${pair%%:*} debarch=${pair##*:}
	read -r name digest < <(asset "$debarch") || {
		echo "::error::release $upver has no single $debarch .deb" >&2
		exit 1
	}
	file[$arch]=$name
	if [[ "$digest" == sha256:* ]]; then
		sha[$arch]=${digest#sha256:}
	else
		# No digest from the API: download and hash it ourselves.
		curl -fsSL --retry 3 -o "$work/$name" \
			"https://github.com/$upstream_repo/releases/download/$upver/$name"
		sha[$arch]=$(sha256sum "$work/$name" | cut -d' ' -f1)
	fi
done

# What the AUR has now.
cur_ver="" cur_rel=0 cur_sha=""
if git clone -q --depth 1 "https://aur.archlinux.org/$pkgname.git" "$work/aur" 2>/dev/null &&
	[[ -f "$work/aur/.SRCINFO" ]]; then
	srcinfo="$work/aur/.SRCINFO"
	cur_ver=$(sed -n 's/^\tpkgver = //p' "$srcinfo")
	cur_rel=$(sed -n 's/^\tpkgrel = //p' "$srcinfo")
	# Older PKGBUILDs were x86_64 only (sha256sums), newer ones per arch.
	cur_sha=$(sed -n 's/^\tsha256sums\(_x86_64\)\? = //p' "$srcinfo" | head -n1)
fi
echo "$pkgname: AUR has ${cur_ver:-nothing}-$cur_rel; upstream has $upver"

if [[ "$upver" != "$cur_ver" ]]; then
	pkgrel=1
elif [[ "${sha[x86_64]}" != "$cur_sha" || "$force" == true ]]; then
	pkgrel=$((${cur_rel%%.*} + 1))
else
	echo "$pkgname is up to date"
	output changed false
	exit 0
fi

mkdir -p "$out"
sed -e "s|@PKGVER@|$upver|" \
	-e "s|@PKGREL@|$pkgrel|" \
	-e "s|@FILE_X86_64@|${file[x86_64]}|" \
	-e "s|@FILE_AARCH64@|${file[aarch64]}|" \
	-e "s|@SHA_X86_64@|${sha[x86_64]}|" \
	-e "s|@SHA_AARCH64@|${sha[aarch64]}|" \
	"$here/PKGBUILD.in" >"$out/PKGBUILD"
cp "$here/aur.gitignore" "$out/.gitignore"

echo "$pkgname: rendered $upver-$pkgrel into $out"
output changed true
output version "$upver-$pkgrel"
