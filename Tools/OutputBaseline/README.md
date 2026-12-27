# Output baseline

Shows whether a change to the conversion pipeline changes what Unboxed produces.

The tool compiles the app's own source files (symlinked in `Sources/OutputBaseline/App`), converts a set of synthetic MBOX files and writes down the result: message fields, decoded bodies, attachments, attributed text, PDF page counts, page text, links, ZIP contents and a hash of every rendered page.

```bash
./run.sh check main          # seconds
./run.sh check page-limit    # minutes; one email at the 3,000-page limit
```

`baseline/` was recorded on macOS 26.7.1 from Unboxed 1.2.0 (commit 8baf408). Page hashes and some layout can change with the macOS version or fonts; set `NO_PIXELS=1` to leave the hashes out.

The baseline describes what the app does, including the behavior listed in `KNOWN_ISSUES.md`. Record it again only when an output change is intended.
