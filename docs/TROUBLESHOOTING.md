# Troubleshooting

Hard-bug lessons, newest first. Updated 2026-12-17.

## Engine updates ship with the app, never download in-app (2026-12-16)

Bundled engines (7zz, lsar/unar) are pinned by version and SHA-256
in the packaging script and update with SeekZip releases. No
in-app engine download button: App Store bans downloading
executable code, and a pinned hash would make the button pointless
anyway. Settings, Engines shows the bundled version, a read-only
check for a newer engine, and a link to official releases.
