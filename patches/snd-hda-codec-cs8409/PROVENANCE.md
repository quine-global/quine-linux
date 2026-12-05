# Provenance: vendored `snd-hda-codec-cs8409` source

## Origin

- Upstream project: [`egorenar/snd-hda-codec-cs8409`](https://github.com/egorenar/snd-hda-codec-cs8409)
  (out-of-tree Linux HDA codec driver adding Apple Cirrus CS8409/CS42L42/CS42L83
  support beyond what's in mainline).
- Actual source vendored here comes from a fork/branch with Linux 6.17+ HDA
  API compatibility work, not yet merged upstream:
  [`daviddoll/snd-hda-codec-cs8409`](https://github.com/daviddoll/snd-hda-codec-cs8409),
  branch `kernel-6.17-hda-compat`, submitted as
  [PR #30](https://github.com/egorenar/snd-hda-codec-cs8409/pull/30)
  ("Port out-of-tree CS8409 driver for Linux 6.17+ HDA API") — open, unmerged
  as of the date below.
- **Pinned commit:** `14e00de4290e090afd7632bc6d5c724131a19e7b`
  (2026-04-04, "Port for Linux 6.17+ HDA codec API and modpost fixes").
- **Date vendored:** 2026-09-26.

## Why vendored instead of fetched at build time

This is an unmerged personal-fork branch, not a stable upstream release —
it can be force-pushed, renamed, or deleted with no notice. Vendoring a
verbatim copy here (original SPDX headers untouched) makes the quine-linux
build offline-capable, immune to that repo's fate, and keeps the
corresponding source actually present in this repo's own git history
alongside the binary it produces, which is the most direct way to satisfy
GPL-2.0-or-later's source-availability obligation.

## What's in `vendor/`

All 16 files from the pinned commit, unmodified:

```
Makefile, README.md, .gitignore,
hda_auto_parser.h, hda_generic.h, hda_jack.h, hda_local.h,
patch_cirrus_apple.h, patch_cirrus_boot84.h, patch_cirrus_hda_generic_copy.h,
patch_cirrus_new84.h, patch_cirrus_real84.h, patch_cirrus_real84_i2c.h,
patch_cs8409-tables.c, patch_cs8409.c, patch_cs8409.h
```

## License

`GPL-2.0-or-later` (verified directly from the SPDX headers present in the
vendored files, e.g. `patch_cs8409.c`, `patch_cirrus_apple.h`,
`patch_cs8409.h`, `hda_generic.h`). One file, `patch_cs8409-tables.c`, carries
`GPL-2.0-only` specifically — the combined work is distributed here under
`GPL-2.0-or-later` for the files that specify it, and `GPL-2.0-only` for that
one file, matching each file's own original header.

## Our changes

The actual functional fix lives as a separate patch, applied on top of this
vendored tree at image-build time, not folded into the vendored copy:

- `0001-imac19-2-force-intmike-adc-nid-fallback.patch` — see
  `../../docs/imac19-2-mic-fix.md` for the full root-cause writeup.
- `0002-linux-7.1-7.3-hda-abi.patch` — keeps the vendored copies of the
  kernel's internal HDA headers in step with the kernel built for. The
  structs change in stable updates too, and backports are uneven, so it
  goes by what the kernel has, not its version: the patched `Makefile`
  detects each change and passes a `-D` flag (it prints which, "kernel
  features:"):
  - `CS8409_SHARE_SPDIF_KCTL`: `struct hda_multi_out` ends with
    `share_spdif_kctl` (7.1 on, and 7.0.y; not 6.12.y or 6.18.y). It's in
    an internal header kernel-devel doesn't ship, so the Makefile looks
    for the field's name in the installed `snd-hda-codec.ko`'s BTF (and
    stops if the module, or its BTF, isn't there). Without it the module
    still built, but its `hda_gen_spec`, which embeds `hda_multi_out`, was
    8 bytes shorter than the kernel's generic parser's, every field from
    `multiout` on at another offset: images built against 7.1 to 7.3.5
    (7.2.11 and 7.3.4 in December 2026) shipped that mismatch.
  - `CS8409_JACKTBL_LIST`: `codec->jacktbl` is a linked list (`jacktbl`,
    `jacktbl_last`, `jacktbl_used`, and `next` in `struct hda_jack_tbl`)
    instead of a `snd_array` (7.3.6 on, and 6.12.y and 6.18.y; not 7.3.4
    or 7.2.y). From `include/sound/hda_codec.h`. The copied jack routines
    in `patch_cirrus_apple.h` then walk and grow it as the kernel's
    `jack.c` does, so the kernel frees the driver's entries like its own.
    Without it 7.3.6 failed to compile.

  Checked 2026-12-05 against Fedora's 6.17.1, 7.2.11, 7.3.4 and 7.3.6
  (aarch64): each built, and `sizeof` of `hda_multi_out`, `hda_gen_spec`,
  `hda_jack_tbl` and the offset of `hda_gen_spec.autocfg` equal the
  kernel's own headers' (`sound/hda/common/`, `sound/hda/codecs/generic.h`
  at that tag).

**When the kernel changes**, diff the kernel's `sound/hda/common/hda_local.h`,
`hda_jack.h`, `hda_auto_parser.h` and `sound/hda/codecs/generic.h` between
the old and the new tag: any change to a struct in them changes this
module's ABI with the kernel without breaking its build.

Keeping "what upstream wrote" (this directory) and "what we changed" (the
`.patch` file) separate makes it trivial to re-diff against a future upstream
merge of PR #30, and to drop this vendoring entirely once/if that lands.
