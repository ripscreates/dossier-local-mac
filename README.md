# Dossier Local for Mac

Run [Dossier](https://github.com/AienTech/dossier) on an Apple silicon Mac. Pick a GGUF chat model in Finder, then use a browser to edit your résumé, track applications and draft letters from pasted job descriptions. The launcher starts the app and local AI server together and signs your browser in with a one-time link.

This community launcher builds [Dossier 1.16.0 from pinned source](https://github.com/AienTech/dossier/tree/4810ce947a132941817d8b5eedad8906f440cb2f). It uses SQLite, a local Chromium print engine and optional [llama.cpp](https://github.com/ggml-org/llama.cpp). Each installation starts with an empty profile and generates its own secrets. Bring your own model or start without AI.

## Install

You need an Apple silicon Mac, an internet connection during installation and several GB of free space for the build, plus space for a model. Tested on macOS 15 with Node 24, Corepack and llama.cpp build 9370. The installer runs under your user account. Read the scripts before running them.

1. Install the Xcode Command Line Tools with `xcode-select --install` if needed. Wait for installation to finish.
2. Install a current Node.js 24 with Corepack. With [Homebrew](https://brew.sh), run `brew install node@24`. The installer looks for Homebrew’s version first. If Corepack is missing, install it with `brew install corepack`. For local AI, run `brew install llama.cpp`.
3. Choose **Code → Download ZIP** on this repository and unzip it, or clone it with Git. In Terminal, type `cd ` with a trailing space, drag the extracted folder into Terminal and press Return.
4. Run the installer.

```sh
bash install.sh
```

The installer fetches the exact upstream commit, uses its locked dependencies, builds the server, downloads Chromium for PDFs, initializes the database and compiles a locally signed Mac app. It refuses to overwrite an existing installation. You can move the printed temporary build folder to Trash after installation. Keep llama.cpp installed if you use AI.

## Choose a model

On first launch, click **Choose GGUF…** and pick the main file of a trusted, llama.cpp-compatible chat model. Use a model that fits in unified memory with a 32,768-token context. The model stays where you put it. For a hidden directory, press **⇧⌘G** in the file dialog and enter the folder path. External drives must be mounted when you open the app.

- To change models, right-click the **Dossier Local** Dock icon and choose **Choose Local Model…**. Save the selection, finish any active work, quit and reopen the launcher. The saved path appears in that same dialog.
- **Use Without AI** skips the local model process. Editing, application tracking and PDF export still work.
- Dossier displays the stable model alias `dossier-local`. If you previously saved a provider in the web app, that setting overrides launcher defaults. For local AI, select **Settings → AI provider → Local**, use `http://127.0.0.1:43732`, select `dossier-local` and test the connection. Changing the file picker does not clear a hosted provider you saved manually.
- Choose a GGUF language model, not a projector, LoRA adapter, model directory or cloud identifier. The launcher checks the file header. Compatibility, available memory and structured output quality depend on the model.

## Use it offline

Open **Dossier Local** from Spotlight or your home Applications folder. The first model load can take a minute. Use **Profile → Import from a resume** with a text-based PDF, DOCX or Markdown file, or enter details manually. Review the extracted facts. Set your target levels and workplace preferences before scoring positions.

| Task | Works offline |
| --- | --- |
| Edit a profile, choose a theme, export PDFs, track applications | Yes |
| Parse a résumé, score pasted text, draft a résumé or letter | With a working local model |
| Retrieve job posts, refresh startups, sync Gmail or Calendar, use hosted AI | Requires internet and the relevant setup |

Open the app again for a fresh sign-in link. Closing a browser tab leaves the services running. Quit from the Dock to stop both. The model sleeps after five minutes of inactivity.

## Privacy and backups

The web app listens on `127.0.0.1:43731` and the optional AI service on `127.0.0.1:43732`. The launcher disables usage reporting, starts with job sources and daily update checks off, and points the project notice and portal catalog requests to an inactive local address. Downloadable portals are unavailable under these defaults. Updates are manual.

These defaults do not block all internet access. Online features you enable may send information to third parties. See [Dossier’s privacy documentation](https://github.com/AienTech/dossier/blob/4810ce947a132941817d8b5eedad8906f440cb2f/PRIVACY.md). Use a trusted personal account. Anyone using your unlocked session can launch the app. The model API is available to other local processes, and the database is a regular SQLite file.

- Export from **Settings → Your data**. For a full backup, use **Show Data Folder** from the Dock menu, quit the app and copy the entire folder to protected storage. It includes the database, secrets, backups and the private model preference.
- Keep the Data folder, exports, logs, browser sign-in links and screenshots out of Git and issue reports. Use fictional data to reproduce bugs.
- If startup fails, check that both ports are free. In Finder, press **⇧⌘G** and enter `~/Library/Application Support/Dossier Local` to find `startup.log`. If a model fails, try a smaller compatible model or launch without AI.

## Development and updates

Run `node --test test.mjs` with Node 24 to test model selection. Run `bash install.sh --build-only` for an isolated build with a new empty database. It prints the temporary folder and leaves the installed app alone.

For launcher-only updates with the **same Dossier revision**, back up your Data folder and quit the old app. Compare the revision.txt files in the installed support folder and the newly built runtime. Replace the app in `~/Applications` with the built app and copy the matching launcher.mjs and Dossier.swift into the existing support folder. Keep the existing Data folder. A different upstream revision may require database migrations. This installer does not perform in-place upgrades.

To uninstall, quit the launcher and move `~/Applications/Dossier Local.app` to Trash. The support folder remains so you can recover your data. Back it up before removing it.

## Credits and license

The Dossier app and icon come from [AienTech/dossier](https://github.com/AienTech/dossier) during the build. This independent launcher is distributed under [AGPL-3.0-only](LICENSE), matching the upstream project. The upstream source remains unchanged. Models are supplied separately under their respective licenses.
