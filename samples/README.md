# Samples

All samples are single-file programs (forms built in code; no .dfm/.fmx
resources) with explicit unit paths, compiled like the tests: from the
sample directory with
`dcc64 -B -Q -NSSystem;System.Win;Winapi;Vcl;Vcl.Imaging;FMX;Data <Sample>.dpr`
(run it from the sample's own directory so the relative unit paths
resolve). No Gecko runtime.

- `VclBrowser/VclBrowserSample.dpr` — `TGeckoPasBrowser` (VCL) filling
  a form with an address bar (back/go); the caption tracks the page
  title via `OnTitleChange`. Scripts run during load.
- `FmxBrowser/FmxBrowserSample.dpr` — the FMX sibling
  `TGeckoPasBrowserFmx` with the same shell shape.
- `HeadlessScreenshot/HeadlessScreenshot.dpr` — console program over
  the framework-free `TGpBrowser` core: loads HTML (script mutates the
  DOM, `console.log` goes to stdout via `OnConsole`), evaluates JS,
  and writes a PNG screenshot. Usage: `HeadlessScreenshot [out.png]`
  (default `headless.png` in the current directory).

The controls and the core share the API from `docs/SCOPE.md` (step 53):
`Navigate`, `LoadHTML`/`SetHTML`, `Back`/`Forward`/`Reload`, `EvalJS`,
`GetHTML`, `InsertCSS`, `SaveScreenshot`, and `OnLoad`, `OnDOMReady`,
`OnLocationChange`, `OnProgress`, `OnConsole`, `OnError`,
`OnTitleChange` events. Try `data:text/html,<h1>hi</h1>` or a local
`file:` URL in the address bar.

Both controls expose `Window`, the current document's `TGpWindow`.
Reacquire it after navigation. Its `Location.Href` and inner dimensions
follow the document and control viewport.

Assign `OnAlert`, `OnConfirm`, `OnPrompt`, or `OnPrint` to handle those
page requests in the application. Confirm and prompt cancel by default;
the prompt handler receives the initial text in `AValue` and sets
`AAccepted` to return it. For links targeting a new window and Delphi
calls to `Window.Open`, `OnBlankWindowRequest` receives the resolved URL,
target, and features. Set `AHandled` if the application opens its own tab
or window. Otherwise the engine uses its browsing-context handling.
