# koharu-aur

Keeps the AUR package [koharu-bin](https://aur.archlinux.org/packages/koharu-bin)
in step with the latest GitHub release of
[koharu-rs/koharu](https://github.com/koharu-rs/koharu).

The package repackages upstream's own `.deb` for x86_64 (`amd64`) and aarch64
(`arm64`); see [DOC.md](DOC.md) for why the `.deb` and how `depends` was
derived.

## How it works

`.github/workflows/update.yml` runs every six hours. `scripts/render.sh` reads
the latest upstream release (asset names and SHA-256 digests from the GitHub
API), compares it with the package's current `.SRCINFO` on the AUR, and when
upstream has moved on renders `PKGBUILD.in` into a package directory, which
[github-actions-deploy-aur](https://github.com/KSXGitHub/github-actions-deploy-aur)
test-builds and pushes.

pkgrel: a new upstream version resets it to 1; a re-uploaded `.deb` of the same
version, or a forced run, bumps it by one.

## Manual runs

```sh
gh workflow run update.yml                  # check now
gh workflow run update.yml -f force=true    # republish after editing PKGBUILD.in
```

Locally: `scripts/render.sh /tmp/out`.

Needs the `AUR_PRIVATE_KEY` secret: an SSH key registered on the AUR account
that maintains the package.
