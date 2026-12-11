---
name: architecture-doc
description: Write an architecture document for a feature from a fixed template (Problem, Solution, Design, API, Build order, Open questions, Research) and publish it as a Claude artifact. Use for "write an architecture doc", "design doc for X", or "break this feature down".
version: 1.0.0
---

# Purpose
Architecture docs vary wildly in quality, depth and breadth. This skill fixes the structure. `assets/template.html` is a working example document about the template itself. Copy it, replace its content with the feature's, keep its markup.

# Rules
- **Start from `assets/template.html`.** Do not write a new page. Copy it to a working file and edit that copy.
- **Keep the seven sections in order:** Problem, Solution, Design, API, Build order, Open questions, Research. Drop a section only if it truly does not apply, and say so in Solution.
- **Keep the components.** Replace text, labels and data. Do not replace a component with prose.
- **No template text may survive.** Search the final file for "template" and the example ticket ids before publishing.
- **Write short.** One idea per paragraph. Every section keeps its one-line `.sec-sum`, which is the only text visible when it is collapsed.
- **Facts come from the repo and the user.** Mark anything unverified as provisional (`.pill`/`.prov`), never as decided.
- Rebrand with the accent tokens at the top of the CSS (`--accent`, `--accent-soft` and the dark pair). Do not hard-code colours elsewhere.
- Never rely on colour alone. Pair each state with a word, glyph or border style.

# Sections
| Section | Write | Component to reuse |
|---|---|---|
| Problem | What hurts, for whom, with evidence. 2 to 4 cards and a symptom table. | `.grid3 .card`, `.tw table` |
| Solution | The approach in a few sentences, scope in and out, key decisions with reasons. | `.card`, `details.dx` for each decision |
| Design | Parts and how they connect, then each important request flow end to end. Mark what already exists versus new. | `.archsvg` diagram with legend, `.uml` sequence diagram, `details.dx` |
| API | Every endpoint a reader needs and why it exists. Request, response, errors. Types table. Tag each as Now, Extend or New. | `.eps` endpoint list with RPC/HTTP toggle, status-tag group, types `.tw` |
| Build order | Milestones, then tickets with dependencies, in the order they can be built. A locked milestone stays visible but greyed. | `.bo` graph (`.bo-node` with `data-id` and `data-dep`), `.ms`, `.ms.locked`, `.phases` |
| Open questions | Only questions that block a decision. Each has options, an owner and a date. | `.tw table` |
| Research | Prior art, sources and the alternatives you rejected, with why. | sources `.tw`, alternatives `.card` |

# Steps
1. **Gather.** Read the feature request, ticket and relevant code. Ask the user only for what you cannot find.
2. **Copy** `assets/template.html` to a working file.
3. **Fill** each section top to bottom using the table above. In the build-order graph, wires are drawn from each node's `data-dep` list of ticket ids, so keep ids unique and dependencies acyclic.
4. **Check.** Open the file in a browser if one is available: collapse and expand each section, hover and pin a build-order node, switch RPC/HTTP, switch theme. Fix layout problems before publishing.
5. **Publish** as a Claude artifact with a 2 to 4 word title, a `<title>` to match, and a `<meta name="claude:search">` line. Use this session's Artifact tool. If it is missing or fails with a login error, use the `artifact-bridge` skill. The artifact is the deliverable: a markdown file, a PR or a Docs page alone does not finish this skill.
6. **Link it to the user** in your final reply (and in the PR body, if there is one). If no route can publish (for example a cloud session with neither tool), commit the finished HTML beside the docs as `architecture.html` and end with `ARTIFACT-NEEDED: <path>` so the session that launched you publishes it and sends the link.
