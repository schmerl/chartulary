# SPEC-1-Chartulary

## Background

You need a web app that converts knitting instructions into clean, vector charts, lets users build full patterns from reusable chart motifs, save/manage those patterns, and knit from them with a synchronized row counter. Admins must be able to extend the stitch catalog (tokens + symbols + rules) without code changes. The MVP targets desktop-first web with tablet-friendly reading.

---

## Requirements

### Must Have (MVP)
- **Instruction parsing → charting:** Parse common stitches/repeats into a grid chart with standard symbols and per-row text.
- **Chart motif library:** Reusable blocks (cables, lace motifs) that can be inserted/arranged into patterns.
- **Pattern library:** Save/load; autosave; duplicate/rename; read-only share links.
- **Row counter:** Highlights the current row in both text & chart; next/prev; persists per user/pattern.
- **Editing UX:** Side-by-side text editor and live SVG chart with bi-directional sync.
- **Export:** Download **SVG** and **PDF** (vector, print-ready), with legend and pagination.
- **Accounts & RBAC:** Email/OAuth sign-in; roles `user` and `admin`.
- **Accessibility & device support:** Keyboard ops; high-contrast theme; desktop & tablet friendly.
- **Admin stitch catalog:** Admins can add/update/archive stitches (token, name, consumes/produces, RS/WS symbols, rules) with live preview and safe versioning.

### Should Have
- **Versioning:** Pattern history + restore; “fork pattern.”
- **Customization:** Symbol set options; numbering placement; user aliases to admin stitches.
- **Orientation:** Flat vs in-the-round; row/column numbering control.
- **Interchange:** Import/export JSON pattern file (with metadata).
- **Offline read mode:** PWA caching for reading + row counter.

### Could Have (post-MVP)
- Comments/annotations; multi-language UI; colorwork; gauge/size helpers; printable worksheets.

### Non-Functional
- **Performance:** Smooth edit/render up to ~200 sts × 400 rows; exports fast.
- **Reliability:** Autosave; server backups; optimistic UI.
- **Security:** HTTPS; least-privilege; audit admin actions.
- **Print:** Defaults for Letter/A4; margins/scale controls.
- **Testing:** **100% coverage** gates in CI for backend and frontend (units/components); E2E is mandatory but excluded from coverage calculation.

---

## Method

### Architecture

- **Frontend:** Next.js (React + TypeScript). Inline **SVG** chart canvas, DSL editor, row counter, client-side SVG→PDF export (primary), PWA read mode.
- **Backend:** **FastAPI** (Python) + **SQLAlchemy 2** + **Alembic** on **PostgreSQL**.
- **Auth:** Auth.js (NextAuth) on the web side; JWT bearer to FastAPI. Roles: `user`, `admin`.
- **Server PDF fallback:** **CairoSVG** (SVG→PDF); optional HTML layouts later via WeasyPrint.
- **Storage:** Postgres for entities; optional object storage for archival exports.

#### Component Diagram — System Architecture

![System Architecture Component Diagram](diagrams/spec-component-architecture.svg)

<details>
<summary>View PlantUML Source</summary>

```plantuml
@startuml
skinparam componentStyle rectangle
actor Knitter as U
actor Admin as A

rectangle "Web App (Next.js)" as FE {
  component "DSL Editor" as Editor
  component "SVG Chart Canvas" as Canvas
  component "Row Counter UI" as RowCounter
  component "Client Export (SVG/PDF)" as Exporter
  component "Auth.js Client" as AuthUI
}

rectangle "API (FastAPI)" as API {
  component "Validation & Compile" as Compiler
  component "Stitch Admin" as StitchAdmin
  component "RBAC" as RBAC
}

database "PostgreSQL" as DB
component "Server PDF (CairoSVG)" as PDF

U --> Editor
Editor --> Compiler : compile/validate
Compiler --> Canvas : IR grid JSON
RowCounter <-- FE : local + API persist
AuthUI --> API : JWT
API --> DB
Exporter ..> PDF : fallback
A --> StitchAdmin
@enduml
```

</details>

### Data Model (PostgreSQL)

```sql
create type role as enum ('user','admin');
create table users (
  id serial primary key,
  email varchar(255) unique not null,
  name varchar(120),
  role role not null default 'user',
  created_at timestamptz not null default now()
);

create table stitches (
  id serial primary key,
  token varchar(64) unique not null,         -- e.g. "C4B"
  name varchar(128) not null,
  description text,
  category varchar(64),
  consumes int not null,                     -- columns consumed
  produces int not null,                     -- columns produced
  reversible boolean not null default true,
  rs_symbol_svg text not null,               -- sanitized snippet
  ws_symbol_svg text,
  is_active boolean not null default true,
  version int not null default 1,
  supersedes_id int references stitches(id),
  created_by int references users(id),
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now(),
  -- Post-MVP help fields (safe to include in MVP schema)
  help_title text,
  help_md text,
  help_examples jsonb,
  doc_url text
);

create table motifs (
  id serial primary key,
  owner_id int references users(id),
  name varchar(128) not null,
  width_cols int not null,
  height_rows int not null,
  grid jsonb not null,                       -- [{x,y,token,attrs?}]
  metadata jsonb not null default '{}'::jsonb,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create type orientation as enum ('flat','round');
create table patterns (
  id serial primary key,
  owner_id int references users(id),
  name varchar(128) not null,
  source_dsl text not null,
  orientation orientation not null default 'flat',
  compiled jsonb not null,                   -- IR grid
  is_public boolean not null default false,
  created_at timestamptz not null default now(),
  updated_at timestamptz not null default now()
);

create table pattern_blocks (
  id serial primary key,
  pattern_id int references patterns(id),
  motif_id int references motifs(id),
  x int not null, y int not null,
  repeat_x int not null default 1,
  repeat_y int not null default 1,
  flip_h boolean not null default false,
  flip_v boolean not null default false,
  "order" int not null default 0
);

create table row_counters (
  id serial primary key,
  user_id int references users(id),
  pattern_id int references patterns(id),
  current_row int not null default 1,
  updated_at timestamptz not null default now(),
  unique (user_id, pattern_id)
);

create table share_links (
  id serial primary key,
  pattern_id int references patterns(id),
  slug varchar(64) unique not null,
  can_edit boolean not null default false,
  created_at timestamptz not null default now()
);

-- Lightweight internal telemetry (no external analytics)
create table events (
  id bigserial primary key,
  ts timestamptz not null default now(),
  user_id int,
  event varchar(64) not null,
  pattern_id int,
  size_rows int,
  size_cols int,
  duration_ms int,
  ok boolean,
  meta jsonb
);
```

### Parsing & Compilation

- **DSL (user input)** → **AST** (Chevrotain/TS in FE) → **IR** (intermediate grid) with cells `{x,y,token,rs}`.
- **Rules per stitch** (from catalog): `consumes`, `produces`, directional behavior, special rendering flags (cables, no-stitch).
- **Row building algorithm:**
  1. Track `cursor` and `liveStitchCount` for each row.
  2. Expand repeats (`[ ... ] xN`, `to end`).
  3. For each op, mutate `cursor` by `consumes`; adjust `liveStitchCount += (produces - consumes)` (inc/dec).
  4. RS/WS direction: in flat mode, reverse WS cell order; in round, keep constant.
  5. Cables: emit crossing glyphs and placeholder cells as needed to visualize displacement without altering total width.
  6. Validate per row: no negative widths; unknown tokens blocked; suggest auto-fix if off by ±1 (optional).
- **Legend** is auto-built from tokens used.
- **Inline-count allowlist**: `k`, `p`, `yo`, `sl` only (others must use postfix/group repeats).
- **Repeat syntax**: both `xN` and `N times` accepted; binds to nearest stitch/group.


#### EBNF (final v1)

```ebnf
program        := row (NEWLINE row)* ;

row            := ("Row" INT ("(RS)" | "(WS)")? ":")? ops ;

ops            := op ("," op)* ;

op             := repeated | simple ;

repeated       := (group | simple_no_inline) repeat_quant ;

group          := "(" ops ")" ;

simple         := simple_inline | simple_no_inline ;

simple_inline  := SIMPLE_INLINE_STITCH INT ;           // e.g., k3, p10, yo2, sl5

simple_no_inline := STITCH ;                           // e.g., yo, k2tog, ssk, C2F, C4B

repeat_quant   := ("x" INT) | (INT "times") | "to end" ;

SIMPLE_INLINE_STITCH := "k" | "p" | "sl" | "yo" ;      // allowed inline-count atoms

STITCH         := "k" | "p" | "yo" | "sl" | "k2tog" | "ssk" | "sk2p"
                  | "m1L" | "m1R"
                  | "C" INT ("F"|"B")                  // cables like C2F, C4B, C6F
                  | /* admin-added tokens */ ;

INT            := [1-9][0-9]* ;
```

#### DSL semantics & examples

- **Inline counts** only for `k`, `p`, `yo`, `sl`: `k3`, `p2`, `yo5`, `sl2`.
- **Postfix repeat** for any stitch or **group**: `C2F x3`, `C2F 3 times`, `(k3, C2F) x3`.
- **Deprecated** `3*k` form will be parsed (optional) but lints to `k3`.

**Valid**
- `k3, p2, C2F x3`
- `Row 1 (RS): (k3, C2F) 3 times, p2`
- `Row 2 (WS): p to end`
- `yo, (k2tog, yo) x4, k3`
- `C2F 3 times, k3, (p2, yo) x5`

**Invalid (with suggested fixes)**
- `k2tog3` → use `k2tog x3` or `(k2tog) x3`
- `C2F3` → use `C2F x3` or `C2F 3 times`
- `k03` → leading zeros not allowed; use `k3`

#### Lexer & parser notes (Chevrotain)

- Tokenize cables as a single `STITCH` via `/C[0-9]+[FB]/`.
- Distinct token class for `SIMPLE_INLINE_STITCH` so `k3` lexes as `(SIMPLE_INLINE_STITCH, INT)`.
- `repeat_quant` normalizes `x3` and `3 times` to the same AST.
- Postfix repeat binds to the **nearest** `simple_no_inline` or **group**.

### Security & SVG Safety

- **Sanitize SVG** snippets on the server (allowlist tags/attrs; strip `<script>`, `<foreignObject>`, external refs).
- **Versioning** stitches: updates create a new row with `supersedes_id`; old remains until toggled inactive; compiled patterns keep rendering via stored token usage.

### API Surface (FastAPI)

```
GET    /health
# Stitches (admin)
GET    /stitches
POST   /stitches                  (admin)
PATCH  /stitches/{id}             (admin)
DELETE /stitches/{id}             (admin archive)

# Motifs
GET    /motifs
POST   /motifs
GET    /motifs/{id}
PATCH  /motifs/{id}
DELETE /motifs/{id}

# Patterns
GET    /patterns
POST   /patterns
GET    /patterns/{id}
PATCH  /patterns/{id}
POST   /patterns/{id}/compile     -- server revalidation/generation of IR
POST   /patterns/{id}/fork

# Row Counter
GET    /patterns/{id}/row-counter
POST   /patterns/{id}/row-counter/next
POST   /patterns/{id}/row-counter/prev
POST   /patterns/{id}/row-counter/set

# Export (server fallback)
POST   /export/pdf                -- body: { svg: string, filename?: string }
```

### Frontend UX Notes

- **Editor + Canvas:** side-by-side; inline diagnostics on parse errors.
- **Row Counter:** large buttons and keyboard shortcuts (`J/K`); row highlight overlays the chart and scrolls the text row into view.
- **Motif Composer:** drag to place, snap to grid, repeat/flip, z-order, autosave.
- **Exports:** one-click SVG; PDF via client (primary). If browser fails, call server fallback.

---

## Implementation

### Repo Structure
```
chartulary/
  apps/
    web/        # Next.js + TS
    api/        # FastAPI + SQLAlchemy + Alembic
  packages/
    schema/     # Shared types (IR, AST), OpenAPI client
  infra/
    docker-compose.yml  # web, api, postgres
```

### Local Dev
- **Docker Compose** brings up Postgres + hot-reloading web/api.
- **API**: FastAPI, SQLAlchemy 2, Alembic, Pydantic 2, jose, asyncpg, cairosvg, lxml, pytest.
- **Web**: Next.js, TypeScript, Chevrotain, Zustand, React Query, Monaco Editor, svg2pdf.js, SVGO, Playwright.

### Key Steps
1. **Bootstrap & CI:** format/lint/test gates; health endpoint.
2. **Schema & Migrations:** create tables; seed base stitches (k, p, yo, k2tog, ssk, sk2p, m1L/m1R, C4B/C4F/C6F/C6B).
3. **Auth:** NextAuth issues JWT; FastAPI verifies bearer; role guards.
4. **Admin Stitch Console:** CRUD with SVG sanitization + live preview; version bump flow.
5. **DSL Parser & IR Compiler (FE):** Chevrotain grammar, lowering rules; server re-validation on save.
6. **SVG Canvas:** performant grid render, numbering, legend; zoom/pan; high-contrast theme.
7. **Motifs & Pattern Blocks:** CRUD, place/transform motifs; autosave; share links.
8. **Row Counter + PWA Read Mode:** persisted row; offline cache of compiled IR + counter.
9. **Export:** SVG (optimized via SVGO), client PDF (svg2pdf.js), server fallback (CairoSVG) with pagination.
10. **Tests:** golden inputs, rendering snapshots, E2E flows; basic internal telemetry.

---

## Milestones

**10-week MVP** (2-week sprints)

- **M0 (Week 1):** Monorepo, Docker, CI, health checks.
- **M1 (Week 2):** DB models & migrations; auth wiring; RBAC guards.
- **M2 (Week 3):** Admin stitch catalog (CRUD, sanitize, preview, versioning); seed base stitches.
- **M3 (Week 4):** DSL parser + IR compiler; server re-validation.
- **M4 (Week 5):** SVG chart renderer, legend, numbering; perf pass.
- **M5 (Week 6):** Motifs & pattern blocks; autosave.
- **M6 (Week 7):** Row counter, synced highlight; PWA read mode.
- **M7 (Week 8):** Export SVG + client PDF + server PDF; pagination.
- **M8 (Week 9):** Pattern library UI, duplicate/rename/tags; share links; light snapshot versioning.
- **M9 (Week 10):** QA, a11y, E2E; docs; beta + production deploy (Vercel web, Fly.io API/DB).

Deliverables each milestone: code merged, demo, brief docs, test report.

---

## Gathering Results

### Acceptance Criteria
- Golden tests for stockinette/rib/lace/cables/repeats (flat/round) pass with stable IR.
- Motifs compose into patterns correctly; edits propagate.
- Pattern library CRUD/autosave/duplicate/share works.
- Row counter persists and highlights in text + chart; survives reload and offline read.
- Exports (SVG/PDF) match on-screen; pagination correct; legend included.
- Admin stitches: add/update/archive with safe versioning and sanitized symbols.

### Internal KPIs (tracked via DB `events`)
- p95 chart render < 120ms (200×400), p95 compile < 60ms/edit.
- Exports: SVG < 500ms; PDF (client/server) < 2s.
- Autosave success ≥ 99.9% weekly; crash-free sessions ≥ 99.5%.

### Minimal Observability (no external analytics in MVP)
- `/log` endpoint to collect client errors (rate-limited); `/metrics-lite` JSON summary (p50/p95 durations, error rates from `events`).
- Hourly cron computes thresholds and emails ops + shows admin banner if exceeded.
- Retention: `client_logs` 7 days; `events` 30 days with nightly prune.

### Test Plan (high level)

**Golden seeds (DSL v1)**
1) `k3, p2, C2F x3`
2) `(k3, C2F) 3 times, p2`
3) `yo, (k2tog, yo) x4, k3`
4) `p to end` (flat/round variations)
5) `Row 1 (RS): k3, p2` and `Row 2 (WS): p3, k2`


- **Parser/compiler golden tests** (inputs ↔ IR).
- **Rendering snapshots** (SVG DOM).
- **Export checks** (vector content; paginated long charts).
- **Row counter E2E** (advance/back, reload, offline).
- **Security** (SVG sanitization, RBAC, share-link read-only).

---

## Addendum — Extensibility & Testing Plan for Chartulary

### A) Mobile-first large-chart handling (post-MVP ready)

**Design goals**
- Smooth pan/zoom on phones.
- Handle **very large** charts without jank.
- Keep **SVG export** perfect (vectors) while allowing fast interactions.

**MVP-era hooks to keep**
```ts
export interface IRenderer {
  mount(el: HTMLElement, ir: IRGrid): void;
  update(ir: IRGrid): void;
  highlightRow(row: number): void;
  highlightCell(x: number, y: number): void;
  getViewport(): { x: number; y: number; w: number; h: number };
  setViewport(vp: { x: number; y: number; w: number; h: number }): void;
  destroy(): void;
}
```
- **Viewport controller**: separate module managing pan/zoom (wheel, drag, pinch), with inertial scrolling on mobile. Renderer reads viewport state; the controller is shared across renderers.
- **Row/column tiling**: compile the IR into **bands** (e.g., 32 rows per band). MVP renders all at once, but band boundaries are present so **virtualization** is trivial later.
- **Stable IDs**: each cell gets a unique `cellId` (e.g., `${row}:${col}`) and stitches map to `tokenId`. Enables **hit-testing** and **lazy hydration**.

**Post-MVP rendering options**
- **Virtualized SVG**: mount `<g>` groups only for visible bands; recycle groups on scroll (pure vectors).
- **Hybrid canvas overlay**: draw grid & inactive symbols to `<canvas>` for speed; keep an **SVG overlay** for selections/highlights; SVG export remains vector-perfect.
- **GPU-friendly transforms**: render bands in their own layers and move with CSS transform for smooth 60fps pan/zoom.

### B) Stitch popovers (hover/touch from chart **or** text)

**Data model additions (safe to include now)**
Add help fields on `Stitch` for admin-authored documentation:

```sql
-- Safe to include in MVP schema
alter table stitches
  add column if not exists help_title text,
  add column if not exists help_md text,           -- sanitized Markdown
  add column if not exists help_examples jsonb,    -- optional usage snippets
  add column if not exists doc_url text;           -- optional external link
```

**Interaction model**
- **Web (pointer):** hover → 300ms delay tooltip; click to “pin”.
- **Mobile (touch):** tap cell → popover; long-press over text row token → same.
- **A11y:** keyboard focusable cells/tokens; `Enter` to open, `Esc` to close; ARIA `role="dialog"`.

**Hit testing**
- Maintain a **cell index** (`Map<cellId, {x,y,token,row,col}>`) shared by chart and text views so either side can request a popover. The index lives with the IR in state, not inside the renderer.

#### Extensibility Architecture

![Extensibility Component Diagram](diagrams/spec-extensibility-component.svg)

<details>
<summary>View PlantUML Source</summary>

```plantuml
@startuml
skinparam componentStyle rectangle
component "ViewportController" as VP
component "IR (bands/cell index)" as IR
component "SVGRenderer (MVP)" as SVGR
component "VirtualizedSVGRenderer (later)" as VSVGR
component "HybridCanvasSVGRenderer (later)" as HCSR
component "PopoverService" as POP

IR --> SVGR
VP --> SVGR
IR --> VSVGR
VP --> VSVGR
IR --> HCSR
VP --> HCSR
SVGR --> POP
VSVGR --> POP
HCSR --> POP
@enduml
```

</details>

### C) Shift-left testing with **100% coverage** (backend & frontend)

**Coverage gates (CI)**
- **Frontend** (React/Next): Istanbul thresholds **100/100/100/100** (statements/branches/functions/lines).
- **Backend** (FastAPI): `pytest --cov` with **100%** statements & branches; exclude generated code (migrations, stubs).

**Frontend strategy**
- **Unit (fast):** parser/compiler golden tests (DSL ↔ AST/IR); layout, banding, viewport math (property tests).
- **Component tests:** chart canvas visible-cell counts; row/cell highlight; (behind flag) popover Markdown sanitized.
- **E2E (Playwright):** create → render → row counter → export; mobile viewport suite (iPhone/Android). Visual snapshots for regressions.
- **A11y:** Lighthouse CI + axe checks; keyboard/screen reader flows for popovers.

**Backend strategy**
- **API contract tests:** FastAPI `TestClient` / httpx AsyncClient against OpenAPI snapshots.
- **RBAC:** admin-only stitch endpoints; SVG sanitization rejects unsafe content.
- **Compiler validation:** rejects unknown/inactive tokens; per-row width invariants.
- **Property-based tests (Hypothesis):** random stitch/repeat sequences maintain width math (allowing inc/dec semantics).
- **PDF fallback:** feed known SVG samples → validate resulting PDFs (structure or hash).

**Tooling & workflow**
- **Pre-commit:** typecheck (TS & mypy), format, lint, run fast unit tests with coverage locally.
- **CI:** unit + component shards; Playwright E2E in a separate job; coverage must remain 100% for units/components.
- **Testing seams:** parser/layout as **pure modules**; renderer behind interface; popover service isolated for easy mocking.

### D) Minimal MVP changes to support future features (no scope creep)
1. Adopt the **IR bands** and **Renderer interface** now.
2. Add `help_title`, `help_md`, `help_examples`, `doc_url` fields to **Stitch** now (UI may ignore until post-MVP).
3. Keep a shared **cell index** in state (already useful for row highlight).
4. Enforce **100% coverage gates** in CI from day one (E2E separate from coverage).

