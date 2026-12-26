# AI Explore — SeekZip

Small low-risk ideas built on the `ai-explore` branch (base:
`feature/extract-conflicts-search`, CI #188). Nothing here is
merged to main until Manh picks it; picked items then get real
docs and their line here is removed. Dropped items note the
dropped commit.

| # | Idea | Why | Commit | How to test | CI |
|---|------|-----|--------|-------------|----|
| 1 | Copy Name in entry context menu | Only Copy Path existed; name is the common need | 320d048b | Right-click entry → Copy Name → paste | #189 green |
| 2 | Per-entry compression ratio in inspector | Packed size alone does not show how well it compressed | 320d048b | Select entry, inspector shows "Packed … (27%)" | #189 green |
| 3 | Archive file size in inspector archive card | Compare on-disk archive vs contents at a glance | 320d048b | Open archive, no selection, inspector card | #189 green |
| 4 | Recent archives in command palette (⌘K) | Reopen by typing, no menu digging | 320d048b | ⌘K, type part of a recent archive name, Enter | #189 green |
| 5 | Entry count in status bar when idle | Basic orientation without selecting anything | 320d048b | Open archive, status bar bottom right | #189 green |
