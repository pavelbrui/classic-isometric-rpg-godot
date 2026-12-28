# GitHub Pages deploy (one manual step)

The Muse GitHub App cannot write `.github/workflows/*` (403, no
workflows permission), so the ready workflow lives here as
`docs/ci/pages.yml`. To activate the playable link
https://pavelbrui.github.io/classic-isometric-rpg-godot/ :

1. On GitHub open this repo → **Add file → Create new file**, name it
   `.github/workflows/pages.yml`, paste the contents of
   `docs/ci/pages.yml`, commit to `main`.
2. That push triggers the workflow: it downloads Godot 4.7.2 +
   export templates, imports the project (translations regenerate
   from CSV), exports the Web preset (thread support off, so Pages
   needs no COOP/COEP headers) and deploys via
   configure-pages (enablement) + upload-pages-artifact + deploy-pages.
3. Every later push to `main` rebuilds and redeploys automatically.

If Pages is not auto-enabled, set **Settings → Pages → Build and
deployment → Source: GitHub Actions** once.
