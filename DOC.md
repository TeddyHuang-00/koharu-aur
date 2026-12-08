# koharu-bin design rationale

## 0.66.4: raw binary → .deb extraction

Upstream stopped publishing the raw `koharu_linux_x64` binary. Release 0.66.4
ships only package formats: .deb, .rpm (Linux), .msi/.exe (Windows), .dmg/.app
(macOS). The .deb is used because `latest.json` (Tauri updater) declares it the
canonical linux-x86_64 artifact.

The deb is extracted wholesale with bsdtar (two steps: ar member `data.tar.gz`,
then its contents) in `package()`. This preserves:

- `/usr/bin/koharu` symlink → `../share/koharu/koharu`
- the CEF/Chromium bundle (`libcef.so`, `.pak` files, locales) in `/usr/share/koharu/`
- `libkoharu-torch.so`
- upstream's own .desktop file and 3 icon sizes (replaces the previous custom
  single-size files, which were byte-identical for the desktop entry)

`makedepends=("libarchive")` provides bsdtar. makepkg does not auto-extract
.deb (ar archive), so extraction happens in `package()`.

## depends

From `readelf -d` on `/usr/share/koharu/koharu` (NEEDED → Arch package):

| NEEDED | package |
|--------|---------|
| libgtk-3.so.0 | gtk3 |
| libgdk_pixbuf-2.0.so.0 | gdk-pixbuf2 |
| libgio/glib/gobject-2.0 | glib2 |
| libfontconfig.so.1 | fontconfig |
| libssl.so.3, libcrypto.so.3 | openssl |
| libstdc++.so.6, libgcc_s.so.1 | gcc-libs |
| libc.so.6, libm.so.6 | glibc (base, implicit) |

Matches the deb's own `Depends: libgtk-3-0` (Debian merges the glib stack into
it). Note the old 0.61.x raw binary was WebKitGTK-based (needed libwebkit2gtk
etc.); the CEF rewrite has fewer system deps. `libkoharu-torch.so` links
libtorch/libtorch_cpu/libc10 which are NOT shipped in the deb — loaded at
runtime by the app itself (same situation as before, upstream's concern).

## Known limitation

`chrome-sandbox` ships without setuid (dpkg postinst would normally set it).
Extraction drops the mode as non-root, so Chromium's sandbox is unavailable;
the app must run with its fallback (`--no-sandbox` or similar). Identical
behavior to the deb on Debian without its postinst.
