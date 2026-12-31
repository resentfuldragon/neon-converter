# Putting Neon Converter on GitHub

Once this is done, anyone can read the code, **Fork** it, **Download ZIP** of the source, or download the
ready-to-run app from **Releases**.

## 1. One-time setup

1. Create a free account at <https://github.com> (or sign in).
2. Tell Git who you are (use the name/email you want shown on your commits):

   ```powershell
   git config --global user.name "Your Name"
   git config --global user.email "you@example.com"
   ```

## 2. Create the repository on GitHub

1. Go to <https://github.com/new>.
2. Repository name: `neon-converter` · Visibility: **Public**.
3. Leave **Add a README**, **.gitignore** and **license** all *unticked* (the project already has them,
   and an empty repo makes the first push simple).
4. Click **Create repository** and keep the page open — it shows your repo URL,
   e.g. `https://github.com/YOUR-NAME/neon-converter.git`.

## 3. Upload the code

Open PowerShell **in the project folder** (the one containing `main.py`) and run:

```powershell
git init
git add .
git commit -m "Neon Converter v1.1.0"
git branch -M main
git remote add origin https://github.com/YOUR-NAME/neon-converter.git
git push -u origin main
```

The first push opens a browser window to sign in to GitHub. `.venv`, `build` and `dist` are ignored, so
only the source (about 100 KB) is uploaded.

## 4. Add the license file

The app uses PyMuPDF, which is licensed AGPL-3.0, so the project should be too:

1. On your repo page click **Add file → Create new file**.
2. Type `LICENSE` as the file name; a **Choose a license template** button appears — click it.
3. Pick **GNU Affero General Public License v3.0** → **Review and submit** → **Commit changes**.
4. Back in PowerShell, pull it down so your copy matches: `git pull`

## 5. Publish a downloadable app (Release)

Releases are built and published on GitHub's servers by the **Build and release** workflow
(`.github/workflows/release.yml`); you don't need a build PC.

1. Bump `__version__` in `neonconvert/__init__.py` (e.g. `1.3.0` → `1.3.1`) and commit it to `main`.
2. Tag that commit with the same version and push the tag:

   ```bash
   git tag v1.3.1
   git push origin v1.3.1
   ```

3. Watch it in the **Actions** tab (≈ 45–60 minutes). It runs every test, builds the installers, tests them
   (the `.deb` on clean Ubuntu 22.04/24.04/26.04 and Debian 12, the AppImage and `.tar.gz` without admin rights,
   and a silent install → run → uninstall of the Windows setup), and only then creates the GitHub Release with:

   | File | For |
   |---|---|
   | `NeonConverter-Setup-Windows-x64.exe` | Windows 10/11 setup (Start menu, optional Desktop and "Send to" shortcuts, uninstall from Settings → Apps) |
   | `neon-converter-linux-amd64.deb` | Ubuntu, Debian, Linux Mint |
   | `NeonConverter-Linux-x86_64.AppImage` | any 64-bit Linux, no admin rights |
   | `NeonConverter-Linux-x86_64.tar.gz` | portable folder + `install.sh` (no admin rights) |
   | `SHA256SUMS.txt` | checksums of the files above |

   If the tag doesn't match `__version__`, the run stops before building anything.

The file names never change, so these links always download the newest release (use them on a website):

```
https://github.com/resentfuldragon/neon-converter/releases/latest/download/NeonConverter-Setup-Windows-x64.exe
https://github.com/resentfuldragon/neon-converter/releases/latest/download/neon-converter-linux-amd64.deb
https://github.com/resentfuldragon/neon-converter/releases/latest/download/NeonConverter-Linux-x86_64.AppImage
https://github.com/resentfuldragon/neon-converter/releases/latest/download/NeonConverter-Linux-x86_64.tar.gz
https://github.com/resentfuldragon/neon-converter/releases/latest/download/SHA256SUMS.txt
```

Note: these `github.com/.../releases` links only work for everyone while the repository is **public**. If the
repository is made private, release files are no longer downloadable by visitors, so host copies of the files
somewhere else (for example on your own website or a storage bucket) and link there instead. The installers
themselves don't depend on GitHub: they download nothing when installed or run.

To re-publish an existing tag (e.g. after fixing the workflow), open **Actions → Build and release → Run
workflow** and choose the tag under **Use workflow from**. Run it on a branch instead to just build and test
(the files appear under the run's **Artifacts**).

**Code signing:** the Windows installer isn't signed yet, so SmartScreen warns on first run ("More info → Run
anyway"). When you have a code-signing certificate, add it as repository secrets `WINDOWS_CERT_PFX_BASE64`
and `WINDOWS_CERT_PASSWORD` (Settings → Secrets and variables → Actions); the marked "CODE SIGNING" step in
`release.yml` then signs the installer.

Because the release bundles Calibre, FFmpeg, Pandoc, MuPDF and other GPL/AGPL software, keep
`THIRD-PARTY-LICENSES.txt` in the repo and in the app: it tells people where to get each one's source code,
which those licenses require when you share binaries.

## 6. What other people can do

- **Download the app:** the links above, or the Releases page. Windows: run the setup. Ubuntu/Debian/Mint:
  double-click the `.deb`. Any Linux: run the AppImage.
- **Download the code:** green **Code** button → **Download ZIP**.
- **Fork it:** **Fork** button (top right) makes their own copy to change; they can send improvements back
  with a Pull Request.

## Updating later

```bash
git add .
git commit -m "Describe what changed"
git push
# new download: bump __version__ in neonconvert/__init__.py, commit, then
git tag v1.3.1 && git push origin v1.3.1
```
