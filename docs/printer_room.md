# M111 Printer Room

M111 is a new ground-floor room beyond Lost and Found, below the north-west upper-floor lecture room. The original ground hallway is extended from z=68 to z=82; no preexisting room is removed or resized.

Use the interact key at one of the three printers. With an empty hand and a free hotbar slot, select **Browse computer and print**. The native file picker opens on your own computer. A successful job creates one personal, ungraded paper, with one reader page per converted page. Use the usual paper controls to turn pages and annotate; saved printouts can be collected again in a later session.

- PDF: local PDFium rasterization, preserving page order, diagrams and aspect ratios.
- PNG, JPEG, WebP, BMP: one page per image.
- TXT, Markdown, CSV, TSV, LOG: text pagination with form-feed page breaks.
- DOC, DOCX, ODT, RTF, PPT, PPTX, ODP, XLS, XLSX, ODS: layout conversion with an installed LibreOffice (standard installation locations on Windows, Linux, macOS). Without LibreOffice, DOCX and ODT can still use text-only conversion; for other Office files, save as PDF.
- Limits: 64 MB source file, 100 output pages, 160 MB rendered printout. Encrypted, damaged or unsupported files produce an error instead of a partial paper.

Content and filenames are stored locally per character under the Godot user-data directory. The source is copied into temporary conversion storage and removed on completion. Multiplayer uses ordinary paper metadata and ink state; private rendered pages are never part of a school RPC or another player's paper viewer. LibreOffice uses a disposable profile and disables automatic link updates and macros. Use trusted Office documents; the third-party converter is not an operating-system sandbox.

Printed pages use the existing paper reader and carried-paper rules. Saved printouts are collected at a printer after reconnecting; they are not automatically re-equipped on login. Printing uses no AI or OpenAI API.
