# Known issues

Current behavior that loses, changes or hides content in the PDFs. None of it is fixed yet. Issues in reading mail and converting HTML are listed in MailboxKit's `KNOWN_ISSUES.md`.

- **Tall table cells lose text.** When one cell of a bordered table is taller than a page, everything past the first page of that cell is missing from the PDF, with no notice. The fixture "Table row taller than a page" shows it: 95 of 150 lines are missing.
- **Merged text attachments are cut at 5,000 characters.** The PDF shows `...[truncated]`.
- **Merged images that cannot be decoded** show only their file name, with no explanation.
- **Emails stop at 3,000 pages.** The last page's footer says so. Layout time grows with the square of the page count, so very long emails also take minutes.
- **A stalled layout ends the email early.** If text cannot be placed even after tables are flattened, the rest is dropped with no notice. This comes from reading the code; no test message has triggered it.
- **Dates have no time zone** and depend on the settings of the Mac that made the PDF.
- **BCC recipients are not shown.**
- **Links are live annotations.** The PDF contains the full address even when the visible text does not show it.
- **Preview search** does not cover CC or attachments and reads only the first million characters of each body. The preview itself shows at most 300,000 characters of a body.
