# Resources

UA stylesheet, test pages, images, fonts, `data:` fixtures, local HTTP test data. No Gecko `omni.ja`. Preserve font/image licenses. Generated output goes to ignored `dist/` / `artifacts/`.

- `ua.css` — UA stylesheet (PLAN 32.a), adapted from Firefox `layout/style/res/html.css` (MPL-2.0; see its header and `NOTICE`). Embedded into `Gp.Css` builds as RCDATA `GECKOPAS_UA_CSS` via `ua.rc`/`ua.res`; after editing `ua.css`, rebuild `ua.res` with `brcc32 -r ua.rc` in this directory and recommit both.
