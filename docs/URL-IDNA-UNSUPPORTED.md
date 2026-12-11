# URL IDNA / Punycode — unsupported

**PLAN 16.c:** IDNA/punycode (UTS #46 subset) is **not implemented**. Step 16.c is satisfied by this explicit unsupported record plus a failing-test list, not by a conformance claim.

## What is implemented

- ASCII domain preservation + lowercasing.
- Special-scheme forbidden host code points.
- IPv4 numeric forms (short, octal, hex, overflow checks).
- IPv6 validation + canonical compression/serialization.
- Percent triplet validation + percent-decoding before special-scheme host checks.
- Stripping ASCII tab/LF/CR before URL parsing.
- Host parsing + port validation.

## What is not implemented

- UTS #46 mapping + normalization.
- Unicode NFC.
- Punycode encoding/decoding (`xn--`).
- IDNA registration/bidi/context checks.
- Fullwidth ASCII, fullwidth numeric, alternate dot separators.
- UTS #46 ignored code points.
- Unicode replacement / invalid-name checks.
- Unicode case folding.
- Unicode percent-decoded domain handling for `http` / `https` / `ftp` / `ws` / `wss` / `file`.
- Non-special Unicode host percent-encoding beyond percent triplet validation where already implemented.

Unicode in non-special-scheme hosts is not claimed as UTS #46; it is not silently treated as ASCII IDNA.

## Reproduce

```powershell
# Build/run GpWptUrlTests, then:
GpWptUrlTests.exe --verbose
```

`GpWptUrlTests` remains a **regression** test against `tests/WebPlatform/expectations/url.txt`; it does not require full WHATWG URL conformance. Current recorded run: **571 passed / 333 failed / 0 skipped**; no regressions vs prior baseline; **no conformance claim**.

## Failing-test list

Concrete `GpWptUrlTests` keys currently failing for IDNA-related reasons (not necessarily exhaustive; run `--verbose` for current output):

| Test | Case | Missing behavior |
|---|---|---|
| `url#47` | `http://é@é` | punycode hostname `xn--9ca`; separate userinfo checks |
| `url#278` | `http://GOO\u200B\u2060\uFEFFgoo.com` | UTS #46 ignored code points |
| `url#291` | `http://www.foo\u3002bar.com` | fullwidth/alternate dot normalization |
| `url#293` | `http://%ef%b7%90zyx.com` | percent-decoded invalid Unicode rejection |
| `url#294` | `https://\uFFFD` | invalid Unicode name rejection |
| `url#295` | `https://%EF%BF%BD` | percent-decoded invalid Unicode rejection |
| `url#303` | `http://\uFF27\uFF4F.com` | fullwidth ASCII normalization |
| `url#304` | `http://\uFF05\uFF14\uFF11.com` | fullwidth `%` + fullwidth digit normalization + invalid percent |
| `url#305` | `http://%ef%bc%85%ef%bc%94%ef%bc%91.com` | percent-decoded fullwidth `%` + digit + invalid percent |
| `url#306` | `http://\uFF05\uFF10\uFF10.com` | fullwidth `%` + `00` + invalid percent |
| `url#307` | `http://%ef%bc%85%ef%bc%90%ef%bc%90.com` | percent-decoded fullwidth `%` + `00` + invalid percent |
| `url#308` | `http://你好你好` | punycode `xn--6qqa088eba` |
| `url#309` | `https://faß.ExAmPlE` | punycode `xn--fa-hia.example` |
| `url#320` | `http://\uFF10\uFF38\uFF43\uFF10\uFF0E\uFF10\uFF12\uFF15\uFF10\uFF0E\uFF10\uFF11` | fullwidth numeric host + alternate dot normalization to `192.168.0.1` |
| `url#500` | `ftp://%e2%98%83` | percent-decoded snowman + punycode `xn--n3h` |
| `url#501` | `https://%e2%98%83` | percent-decoded snowman + punycode `xn--n3h` |
| `url#734` | `file://a\u00ADb/p` | UTS #46 soft-hyphen removal |
| `url#735` | `file://a%C2%ADb/p` | percent-decoded soft-hyphen removal |
| `url#736` | `file://loC\uD835\uDC00\uD835\uDC0B\uD835\uDC07\uD835\uDC28\uD835\uDC2C\uD835\uDC2D/usr/bin` | Unicode mathematical letter normalization + Windows drive handling after IDNA |
| `url#737` | `file://\u00AD/p` | reject soft-hyphen-only label after UTS #46 mapping |
| `url#738` | `file://%C2%AD/p` | percent-decoded reject soft-hyphen-only label after UTS #46 mapping |
| `url#811` | `https://a%C2%ADb/` | percent-decoded soft-hyphen removal |
| `url#812` | `https://\u00AD/` | reject soft-hyphen-only label after UTS #46 mapping |
| `url#813` | `https://%C2%AD/` | percent-decoded reject soft-hyphen-only label after UTS #46 mapping |

### `xn--` output lines from current verbose run

```text
[fail] url#47  http://\u00E9@\u00E9  -- href: got "http://\u00E9@\u00E9/" want "http://%C3%A9@xn--9ca/"
[fail] url#308  http://\u4F60\u597D\u4F60\u597D  base=http://other.com/  -- href: got "http://\u4F60\u597D\u4F60\u597D/" want "http://xn--6qqa088eba/"
[fail] url#309  https://fa\u00DF.ExAmPlE/  -- href: got "https://fa\u00DF.example/" want "https://xn--fa-hia.example/"
[fail] url#500  ftp://%e2%98%83  -- href: got "ftp://\u2603/" want "ftp://xn--n3h/"
[fail] url#501  https://%e2%98%83  -- href: got "https://\u2603/" want "https://xn--n3h/"
```
