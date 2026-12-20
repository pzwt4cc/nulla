<div align="center">
  <img src="assets/nulla.svg" alt="Nulla" width="128" />
  <h1 align="center">Nulla</h1>
  <p>
    <strong>Nulla Text Editor — minimalist code editor for scripts and configs on Linux and Windows</strong>
  </p>
  <p>
    Hybrid C++ / Qt 6 Quick (QML) shell paired with a memory-safe Rust core engine (<code>nulla_core</code>) and a monochrome Material 3 outlined interface.
  </p>
  <p>
    <a href="https://github.com/pzwt4cc/nulla/releases/latest">Releases (Linux &amp; Windows .msi)</a>
    &nbsp;·&nbsp;
    <a href="#screenshots">Screenshots</a>
    &nbsp;·&nbsp;
    <a href="#install">Install</a>
    &nbsp;·&nbsp;
    <a href="#features">Features</a>
    &nbsp;·&nbsp;
    <a href="LICENSE">MIT License</a>
  </p>
</div>

---

## Screenshots

<table>
  <tr>
    <td align="center">
      <strong>Minimal (Default) · Dark</strong><br /><br />
      <img src="assets/screenshots/minimal-dark.png" alt="Nulla text editor minimal default layout dark theme" />
    </td>
    <td align="center">
      <strong>Minimal (Default) · Light</strong><br /><br />
      <img src="assets/screenshots/minimal-light.png" alt="Nulla text editor minimal default layout light theme" />
    </td>
  </tr>
  <tr>
    <td align="center">
      <strong>Expanded · Dark</strong><br /><br />
      <img src="assets/screenshots/expanded-dark.png" alt="Nulla text editor expanded layout dark theme" />
    </td>
    <td align="center">
      <strong>Expanded · Graphite</strong><br /><br />
      <img src="assets/screenshots/expanded-graphite.png" alt="Nulla text editor expanded layout graphite theme" />
    </td>
  </tr>
</table>

## Install

### Windows

Download `Nulla-<version>-win64.msi` from [GitHub Releases](https://github.com/pzwt4cc/nulla/releases/latest) and run the installer. Includes optional Start Menu / Desktop shortcuts, `PATH` registration, Explorer context menu, and Open With integration.

### Linux

**Prebuilt packages (`x86_64`, from [GitHub Releases](https://github.com/pzwt4cc/nulla/releases/latest)):**

- **AppImage (any distro):** download `nulla-<version>-x86_64.AppImage`, run `chmod +x` and launch it (bundles Qt 6.8).
- **Debian / Ubuntu / Mint / Pop!\_OS (`.deb`):** `sudo apt install ./nulla_<version>_amd64.deb` (bundles Qt 6.8 into `/opt/nulla`).
- **Fedora / RHEL / openSUSE (`.rpm`):** `sudo dnf install ./nulla-<version>-1.x86_64.rpm` (bundles Qt 6.8 into `/opt/nulla`).
- **Portable archive (`.tar.gz`):** download `nulla-<version>-linux-x86_64.tar.gz` (requires Qt 6 runtime packages: `qt6-base`, `qt6-declarative`, `qt6-svg`), unpack, and run `./nulla`.

**Build from source:**

Dependencies: `gcc`, `make`, `pkgconf`, `cargo`, `qt6-base`, `qt6-declarative`, `qt6-svg`.

```sh
make
./nulla [file...]
sudo make install
```

**Arch Linux (`PKGBUILD` in repo):**

```sh
cd package/arch
makepkg -si
```

Or using the local prebuilt binary package (`PKGBUILD-bin`):

```sh
cd package/arch
makepkg -p PKGBUILD-bin -si
```

## Features

- Hybrid architecture: C++17 / Qt 6 Quick UI + custom viewport-only renderer (`NullaEditorView`) backed by a Rust static engine (`nulla_core`) for memory-safe paged storage, UTF-8 handling, sparse syntax checkpoints, search/replace, and undo/redo on multi-megabyte and single-line minified files
- Multi-tab workspace (`Ctrl+T`, `Ctrl+W`, `Ctrl+Tab`, `Ctrl+Shift+Tab`, `Ctrl+1..9`, drag & drop) with Minimal and Expanded layouts, sidebar explorer (`Ctrl+Shift+O`, `Ctrl+B`), and breadcrumb bar
- Open, edit, and save files (`Ctrl+O`, `Ctrl+S`, `Ctrl+Shift+S`) with unsaved-changes guard
- Search, Replace, and Go to Line (`Ctrl+F`, `Ctrl+H`, `Ctrl+G`, `F3`, `Shift+F3`)
- Complete editing shortcuts (`Ctrl+Z/Y/Shift+Z`, `Ctrl+X/C/V/A`, `Ctrl+D`, `Ctrl+L`, `Ctrl+Shift+K`, `Ctrl+/`, `Alt+Up/Down`, `Ctrl+Enter`, `Tab`/`Shift+Tab`) with Cyrillic layout support
- Custom monochrome Material 3 outlined UI with adaptive DE/WM/Windows window controls and `F11` fullscreen
- Dark, Graphite, Light, and adaptive System themes (follows `matugen`, `pywal`, GTK/KDE/qt6ct on Linux and Light/Dark + DWM accent color on Windows)
- 13 complete UI languages (`Settings → Language`) and live syntax highlighting + indent guides for 16 languages with searchable picker
- Smooth zoom control (`Ctrl++`, `Ctrl+-`, `Ctrl+0`, `Ctrl+Wheel`) and smooth wheel scrolling

## Automated Releases & Windows MSI

### Automated CI (GitHub Actions)

Workflow [.github/workflows/release.yml](.github/workflows/release.yml) builds `Nulla-<version>-win64.msi` (`windows-latest`) plus `nulla-<version>-x86_64.AppImage`, `nulla_<version>_amd64.deb`, `nulla-<version>-1.x86_64.rpm`, and `nulla-<version>-linux-x86_64.tar.gz` (`ubuntu-24.04` + Qt 6.8) automatically:

- on every push to `main` (download from **Actions → Release Builds → Artifacts**);
- on tags matching `v*` (attaches installers, packages, and `.sha256` checksums directly to **GitHub Releases**);
- manually via **Actions → Release Builds → Run workflow** (or `gh workflow run release.yml`).

### Local Windows Build

Requires Qt 6 (`qtdeclarative`, `qtshadertools`, `qtsvg`), Rust toolchain (`cargo`), MSVC + CMake + Ninja, and WiX Toolset 5 (`WixToolset.UI.wixext`).

```powershell
.\package\windows\build-msi.ps1
```

The installer appears in `dist\Nulla-0.4.14-win64.msi` with selectable install location and optional components (Start Menu shortcut, Desktop shortcut, `PATH`, Explorer context menu, and Open With registration).

## License

MIT — see [LICENSE](LICENSE).
