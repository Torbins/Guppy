# Borrowing from Firefox Gecko (source only)

`firefox/` is an upstream checkout, ignored by this repository. **Use it as a reference; do not link it; do not edit it.**

## Allowed

- **Architecture:** Gecko pipeline; `BrowsingContext`; docshell-like navigation; event targets; style→layout→paint; `nsIWebProgressListener` → `TGp...` event names as *inspiration*.
- **Algorithms:** HTML5 tokenizer/tree builder; entities; selector matching; cascade; formatting contexts; line breaking; tables; flex/grid; paint order; URL parsing; JS semantics; networking state machines. Reimplement in Pascal.
- **Data tables:** generated entity tables; element/attribute names; Unicode tables; CSS property lists; `omni`-like resources as data; test fixtures. Convert to Pascal `const`, generated `.inc`, JSON/XML resources, or test data.
- **Tests:** html5lib, Web Platform Tests, CSS tests, JS test262-style tests, Gecko reftests. Import as **data**. Do not invoke Gecko to produce expected output for GeckoPas tests.
- **Interfaces shape:** WebIDL names and semantics inspire `TGpDom`; `nsIWebNavigation`, `nsIWebProgressListener`, `nsIBaseWindow`, `nsIWebBrowserChrome`, `nsIDOMWindowUtils`, `nsIAppShellService` inspire `TGp...`, but **not** binary compatibility.

## Not allowed

- Linking `xul.dll`, `mozglue.dll`, `nss3.dll`, `gkcodecs.dll`, `lgpllibs.dll`, `libEGL`, `libGLESv2`, `dxcompiler`, `nmhproxy`, `plugin-container`.
- `XPCOM`, `nsISupports`, `nsIID`, `nsresult`, `nsCOMPtr`, `nsCOMPtrBase`, `nsAString`, `nsACString`, `nsAutoCString`, `nsString`, `nsTArray`, `nsTHashtable`, `nsRefPtr`, `already_AddRefed`, `getter_AddRefs`, `do_QueryInterface`.
- `XRE_main`, `XRE_InitEmbedding`, `XRE_GetBootstrap`, `NS_InitXPCOM`, `NS_InitXPCOM3`, `XPCOMGlueStartup`, `XRE_AddManifestLocation`.
- `@mozilla.org/embedding/*`, `@mozilla.org/appshell/*`, `@mozilla.org/scriptsecuritymanager;1` runtime services. We may read `firefox/xpfe/appshell` and `firefox/toolkit/components/browser` for **semantics**.
- `nsIURI` implementation; `nsILoadInfo`; `nsIChannel`; `nsIRequest`; `nsIStreamListener` runtime; implement `TGpUrl`, `TGpRequest`, `TGpResponse`, `TGpLoader` instead.
- `nsIWebBrowser`, `nsIWebBrowserChrome`, `nsIBaseWindow`, `nsIWidget`, `nsIDocShell`, `BrowsingContext` C++ classes as **runtime** types. Use `TGp...`.
- SpiderMonkey: `JSContext`, `JSObject`, `JSRuntime`, `jsval`, `JS::Value`, `JS::Rooted`, `JS::PersistentRooted`, `JSAutoRealm`, `JS::Evaluate`, `JS_DefineFunction`, `jsapi.h`. Implement `Gp.Js`.
- `omni.ja`, `application.ini`-driven Gecko appshell, `components.conf`, `chrome.manifest` as **runtime requirement**.
- C++ `.lib`, `.a`, `.dll`, `.so`, `.dylib` from `firefox/`.
- Private/internal Gecko APIs (`nostdcall`, `binaryname`, `notxpcom`, `CanRunScript`, `nsISupportsWeakReference`) as runtime; learn semantics only.
- Copying code without preserving license. **Gecko is MPL-2.0.** Copied/adapted files keep MPL notice + attribution; add to `NOTICE`. Bundled `firefox/third_party` components have own licenses; verify before copying.

## Gecko reference map

### HTML / parser
- `firefox/parser/html` — `nsHtml5*` tokenizer, tree builder, entities, element/attribute names; `nsHtml5NamedCharacters*`, `nsHtml5ElementName`, `nsHtml5AttributeName`, `nsHtml5AttributeEntry`, `nsHtml5HtmlAttributes`, `nsHtml5TreeBuilder`, `nsHtml5TreeOpSink`, `nsHtml5DocumentBuilder`, `nsHtml5FragmentFastPath`, `nsHtml5Tokenizer`, `nsHtml5AtomTable`.
- `firefox/parser/htmlparser`, `firefox/parser/prototype`, `firefox/parser/xml`, `firefox/parser/expat`.
- `firefox/dom/base`, `firefox/dom/html`, `firefox/dom/events`, `firefox/dom/webidl`, `firefox/dom/chrome-webidl`, `firefox/dom/bindings`, `firefox/dom/imptests`, `firefox/dom/promise`.

### CSS / style
- `firefox/layout/style`, `firefox/layout/style/test`.
- `firefox/servo`, `firefox/servo/components`, `firefox/servo/components/style`, `firefox/servo/components/selectors`, `firefox/servo/components/cssparser`, `firefox/servo/components/stylesheets`.
- `firefox/third_party/rust` where `style`/`selectors` crates are vendored. **Read source; do not link.**

### Layout / paint / text
- `firefox/layout/base`, `firefox/layout/generic`, `firefox/layout/tables`, `firefox/layout/forms`, `firefox/layout/painting`, `firefox/layout/svg`, `firefox/layout/mathml`, `firefox/layout/printing`, `firefox/layout/xul`, `firefox/layout/reftests`.
- `firefox/gfx`, `firefox/gfx/2d`, `firefox/gfx/thebes`, `firefox/gfx/skia`, `firefox/gfx/wr`, `firefox/gfx/layers`, `firefox/gfx/pixman`, `firefox/gfx/ots`.
- `firefox/gfx/harfbuzz`, `firefox/gfx/freetype2`, `firefox/gfx/graphite2`, `firefox/modules/freetype2`, `firefox/modules/woff2`, `firefox/modules/brotli`, `firefox/modules/zlib`, `firefox/modules/libjar`.
- **Not linked.** Pure-Pascal shaping/fonts are a later step.

### Networking
- `firefox/netwerk`, `firefox/netwerk/base`, `firefox/netwerk/protocol`, `firefox/netwerk/cache2`, `firefox/netwerk/cookie`, `firefox/netwerk/dns`, `firefox/netwerk/socket`, `firefox/netwerk/streamconv`, `firefox/netwerk/mime`, `firefox/netwerk/uriloader`, `firefox/uriloader`, `firefox/security/nss`, `firefox/modules/libpref`.
- **Not linked.** `Gp.Net` + OS/third-party Delphi TLS isolated.

### JavaScript
- `firefox/js/src`, `firefox/js/public`, `firefox/js/xpconnect`, `firefox/dom/bindings`, `firefox/js/src/tests`.
- **Not linked.** `Gp.Js` + test data only.

### App shell / embedding semantics
- `firefox/xpfe/appshell`, `firefox/toolkit/components/browser`, `firefox/toolkit/xre`, `firefox/widget`, `firefox/docshell`, `firefox/uriloader`.
- `nsIWindowlessBrowser`, `nsIAppShellService`, `nsIWebNavigation`, `nsIBaseWindow`, `nsIWebProgress`, `nsIWebProgressListener`, `nsIWebBrowserChrome`, `nsIAppShell`, `XREAppData`, `BootstrapConfig`, `XRE_main`, `XRE_GetBootstrap`, `nsIWidget`, `InitData`.
- **This checkout removed classic `XRE_InitEmbedding` and `@mozilla.org/embedding/browser/nsWebBrowser;1`.** We are not using it anyway; semantics only.

### Conformance data
- `firefox/testing/web-platform`, `firefox/testing/web-platform/tests`, `firefox/testing/web-platform/meta`.
- `firefox/testing/reftest`, `firefox/layout/reftests`, `firefox/parser/html`, `firefox/dom/imptests`, `firefox/js/src/tests`.

## Per-port checklist

1. Confirm license + attribution.
2. Read source + tests in `firefox/`.
3. Identify generated data vs. logic.
4. Write `docs/borrowing/<module>.md`: source path, what, reimplementation, test import, differences.
5. Convert to Pascal; no runtime linkage.
6. Add unit + conformance tests.
7. Update `NOTICE`.
8. Verify no Gecko symbol in `dumpbin /dependents`, `.dcu`, `.dpk`, `.dproj`.
