---
title: Finalise graphify graph after cleanup
status: done
created: 2026-11-11
updated: 2026-11-11
area: tooling
---
## Request
Finalise the graphify-out graphs.

## Actions
- `graphify update . --force`: re-extracted 12 changed code files, pruned moved/deleted files (thesis docs, prototypes, analyzer dump).
- Relabelled all 144 communities (dominant source file + manual names for mixed ones); regenerated GRAPH_REPORT.md, graph.json, graph.html.
- Health check: 0 dangling edges, 0 collapsed edges, 1 missing-endpoint edge, 1 self-loop.

## Outcome
`graphify-out/`: 2,822 nodes, 4,263 edges, 144 communities, 203 files. No nodes from moved files remain. Previous graph backed up by graphify in `graphify-out/2026-11-11/`.

## Follow-ups
- 70 files (xml, plist, config) have no graphify extractor and are not in the graph.
