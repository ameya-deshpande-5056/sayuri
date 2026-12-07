# Bug Log: Sayuri (Oto Music+ Parity)

Date: 2026-12-07

| ID | Sev | Summary | Fix | Status |
| --- | --- | --- | --- | --- |
| B01 | S2 | `LibraryShell` drawer button tooltip changed to `'Menu'`, breaking `app_smoke_test.dart` (`find.byTooltip('More')`) | Restored `tooltip: 'More'` on the Search Pill Bar drawer `IconButton` in `library_shell.dart` | Fixed |
