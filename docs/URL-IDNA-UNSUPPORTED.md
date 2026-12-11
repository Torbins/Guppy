# URL IDNA / Punycode — implemented (supersedes prior unsupported record)

**PLAN 16.c:** IDNA2008 (RFC 5891/5892/5893) + Punycode (RFC 3492) is now implemented in `Gp.Idna`/`Gp.Punycode`/`Gp.IdnaTables`, with UTS #46 domain-to-ASCII preprocessing applied in `Gp.Idna.ToAscii` and wired into `Gp.Url` host parsing for special schemes.

This file previously documented IDNA/punycode as explicitly unsupported. That record is superseded by the implementation; the implementation is regression-guarded by `GpWptUrlTests` (WHATWG URL IDNA cases url#47, 278, 291-309, 320, 500/501, 734-738, 811-813 all pass).

## What is implemented

- IDNA2008 derived property table (3117 ranges) from unicode.org Idna2008.txt, binary-search lookup (`Gp.IdnaTables`).
- Punycode RFC 3492 bootstring encoder/decoder (`Gp.Punycode`), ACE `xn--` prefix handling (`Gp.Idna`).
- `Gp.Idna.ToAscii`/`ToUnicode`/`ValidateLabel` per RFC 5891: hyphen restrictions, leading combining mark check, contextual rules (RFC 5892 Appendix A), Bidi rule (RFC 5893).
- UTS #46 domain-to-ASCII preprocessing before IDNA: fullwidth/alternate-dot normalization (U+3002, U+FF01..U+FF5E), ignored code points (U+00AD, U+200B, U+2060, U+FEFF), case folding (U+00DF preserved), mathematical alphanumeric→ASCII (U+1D400..U+1D7FF).
- Percent-decoded host validation for special schemes (rejects `:` and bare `%` introduced by decoding).
- `Gp.Url` host parsing uses IDNA ToASCII for special schemes instead of plain lowercasing.

## WPT URL IDNA conformance

`GpWptUrlTests` (WHATWG URL `urltestdata.json`): **pass 611 / fail 293 / skip 0**, regressions 0. The remaining 293 failures are unrelated URL resolution / path-encoding / host-parser cases, not IDNA.

## What remains out of scope for 16.c

Full Unicode NFC, Unicode case folding beyond simple lowercasing, full UTS #46 mapping table (transitional/deviation handling beyond the cases above), and IDNA registration checks are not implemented. Unicode in non-special-scheme hosts is not treated as IDNA.
