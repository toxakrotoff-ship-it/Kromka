# Building the guides

GitHub Pages serves the checked-in HTML in `docs/guide/`. Edit `docs/guide.en.md`, `docs/guide.ru.md`, `docs/releases.en.md`, `docs/releases.md` or the relevant sections of the two project READMEs. Keep the chapter IDs in `build.js` stable so links from Homebrew and the language switch keep working.

Run these commands from the repository root with Node.js 20 or later.

```sh
npm --prefix scripts/guides ci
npm --prefix scripts/guides run build
npm --prefix scripts/guides test
```

Commit the generated pages alongside the Markdown changes. The test checks the generated HTML against its sources and verifies fragment links.
