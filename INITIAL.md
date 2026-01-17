## **Method (Draft)**

### **1\) Architecture Overview**

* **Frontend**: Next.js (React \+ TypeScript) SPA/SSR; inline **SVG** chart canvas; row-counter overlay; PWA read-mode.    
* **Backend**: Next.js API routes \+ **Prisma ORM** on **PostgreSQL**; **Auth.js (NextAuth)** for OAuth/email.    
* **Storage**: Postgres for entities; S3-compatible object store for backups/exports (optional).  
* **Export**: Primary **client-side SVG export**; **PDF** via (A) browser print-to-PDF using **Puppeteer** server fallback, or (B) client-side **svg2pdf.js** (keeps vectors).    
* **SVG optimization**: **SVGO** in build/export.    
* **Parser**: Custom knitting DSL using **Chevrotain** (TS parser toolkit).  

#### **Component Diagram — Architecture Overview**

![Architecture Component Diagram](diagrams/initial-component-architecture.svg)

<details>
<summary>View PlantUML Source</summary>

```plantuml
@startuml
skinparam componentStyle rectangle
actor Knitter as U
actor Admin as A

rectangle "Web App (Next.js)" as FE {
  component "Text Editor" as Editor
  component "Chart Canvas (SVG)" as Canvas
  component "Row Counter" as RowCounter
  component "Export (SVG/PDF)" as Exporter
  component "Auth UI" as AuthUI
}

rectangle "API (Next.js Routes)" as API {
  component "Parser Service\n(Chevrotain)" as Parser
  component "Chart Composer" as Composer
  component "RBAC" as RBAC
}

database "PostgreSQL\n(Prisma)" as DB
cloud "Object Storage\n(S3-compatible)" as S3
component "PDF Fallback\n(Puppeteer)" as PDF

U --> Editor
U --> RowCounter
U -> Exporter
Editor --> Parser
Parser --> Composer
Composer --> Canvas
AuthUI --> RBAC
API --> DB
Exporter ..> PDF : optional
Exporter ..> S3 : store exports (opt)
A --> AuthUI
A --> Editor : Admin Stitch Console
@enduml
```

</details>

---

### **2\) Data Model (MVP, Prisma/SQL)**

```
User(id PK, email UNIQUE, name, role enum['user','admin'], createdAt)
Stitch(id PK, token UNIQUE, name, description, category, consumes int, produces int,
       reversible bool, rsSymbolSvg TEXT, wsSymbolSvg TEXT, isActive bool,
       version int, createdBy FK->User, createdAt, updatedAt, supersedes FK->Stitch?)
Motif(id PK, owner FK->User, name, widthCols int, heightRows int,
      grid JSONB, // [{x,y, stitchToken, attrs?}]
      metadata JSONB, createdAt, updatedAt)
Pattern(id PK, owner FK->User, name, sourceDsl TEXT, orientation enum['flat','round'],
        compiled JSONB, // normalized IR (rows, cols, cells)
        createdAt, updatedAt, isPublic bool)
PatternBlock(id PK, pattern FK->Pattern, motif FK->Motif,
             x int, y int, repeatX int, repeatY int, flipH bool, flipV bool, order int)
RowCounter(id PK, user FK->User, pattern FK->Pattern, currentRow int, updatedAt)
ShareLink(id PK, pattern FK->Pattern, slug UNIQUE, canEdit bool, createdAt)
Version(id PK, pattern FK->Pattern, snapshot JSONB, note, createdAt) // optional MVP
```

*   
  **Symbol SVG** fields store *tiny, sanitized* inline SVG snippets (path-only; no scripts).  
* **compiled** IR is re-generated on save to guarantee consistency.

---

### **3\) Parsing & Composition**

#### **DSL (EBNF excerpt)**

```
program      := rowDef (NEWLINE rowDef)* ;
rowDef       := ("Row" INT ( "(" ("RS"|"WS") ")" )? ":" )? ops ;
ops          := op ("," op)* ;
op           := repeat | cable | stitch ;
stitch       := (INT)? STITCH ;               // e.g., "k", "p", "yo", "2*k", "3*p2tog"
cable        := CABLE ;                        // e.g., C4B, C6F
repeat       := "[" ops "]" ("x" INT | "rep" INT "times" | "to end") ;
CABLE        := "C" INT ("F"|"B") ;
STITCH       := "k"|"p"|"yo"|"k2tog"|"ssk"|"m1L"|"m1R"|"sk2p"| ... // from Stitch catalog
```

#### **Parser choice**

We’ll build a typed lexer \+ LL parser with **Chevrotain** to get fast, deterministic parsing and good error messages; grammars live in TS, no codegen step.  

#### **Layout algorithm (bottom-up chart)**

1. **Tokenize & parse** → AST.  
2. **Lowering**: Walk AST to an **IR** stream of operations: { op, count, rs/ws }.  
3. **Row builder**:  
   * Maintain cursor and liveStitchCount.  
   * For each op, use Stitch metadata: consumes (columns taken) & produces (resulting width).  
   * **Cables**: emit no-stitch placeholders in victim columns to visualize cross; place crossing glyph at destination columns; adjust live count appropriately.  
   * **Repeats**: expand xN; for to end, repeat until cursor \== liveStitchCount.  
   * **Flat vs Round**: flip row direction on WS in flat mode; keep constant in round mode.  
4. **Validation**:  
   * Detect negative/overflow stitch counts; unmatched repeats; unknown tokens.  
   * Offer auto-fixes (e.g., suggest no-stitch where width mismatch ±1).  
5. **Render**:  
   * Map IR grid → **SVG**: one \<g\> per row; one \<use\>/\<path\> per cell; number rows/cols.  
   * Legend is auto-built from used Stitch.token → name → symbol.

#### **Sequence Diagram — Parse→Render Flow**

![Parse to Render Sequence Diagram](diagrams/initial-parse-render-sequence.svg)

<details>
<summary>View PlantUML Source</summary>

```plantuml
@startuml
actor User
participant "Text Editor" as Editor
participant "Parser" as Parser
participant "Composer" as Composer
participant "SVG Canvas" as Canvas
User -> Editor : type/edit DSL
Editor -> Parser : DSL text
Parser --> Editor : errors/warnings?
Parser -> Composer : AST
Composer -> Composer : Build IR grid\n(validate, numbers, no-stitch)
Composer --> Canvas : IR grid
Canvas -> User : Interactive chart + row highlight
@enduml
```

</details>

---

### **4\) Admin Stitch Catalog**

**Admin console** to add/modify/archive stitches:

* **Fields**: token, name, description, category, consumes, produces, reversible, rsSymbolSvg, wsSymbolSvg.  
* **Safe changes**: bump version; keep old record and mark supersedes; patterns compiled against older versions still render (IR stores stitchVersionId).  
* **Live preview**: render sample rows on RS/WS to verify crossings/width.  
* **Sanitization**: strip styles to a safe subset; prefix ids; run **SVGO** to minimize.  

---

### **5\) Row Counter (sync across text \+ chart)**

* Per-pattern **RowCounter** record {user, pattern, currentRow}.  
* UI: big “Next/Back” buttons; keyboard J/K; persists on change.  
* **Highlight**: current row shaded in SVG and scrolled into view; corresponding written row is also highlighted.  
* **Offline**: PWA caches compiled and RowCounter (localStorage) for read-mode.

---

### **6\) Export (SVG & PDF)**

* **SVG**: direct download of current chart (legend \+ pagination frames), optimized with **SVGO**.    
* **PDF (Option A — server fallback)**: headless Chrome via **Puppeteer** renders the chart page with print CSS; page.pdf() keeps vectors; use \-webkit-print-color-adjust for accurate colors.    
* **PDF (Option B — client-only)**: **svg2pdf.js** converts the in-memory SVG to a vector PDF without a round-trip.    
* **pdf-lib** is available if we later need to compose multi-page PDFs programmatically (stitch keys, covers).  

---

### **7\) Security / RBAC**

* **Auth**: Auth.js with email magic link \+ optional Google OAuth. **Roles**: user, admin.    
* **Access**: Users access only their content; admins manage stitches; share links are read-only by default.  
* **Sanitize SVG**: restrict to safe elements/attrs; no external refs; id prefixing to avoid collisions (SVGR/SVGO practice).  

---

### **8\) Competitive Notes (to guide UX)**

* **Stitch Fiddle**: online chart maker with knitting modes and features like error check & convert to written instructions (premium). We differentiate via **typed DSL→chart** and **admin stitch catalog** extensibility.    
* **EnvisioKnit**: desktop app includes “Chart from Written Instructions,” similar to our parser goal; we target a **web-first** workflow with share links.    
* **KnitBird/Chart Minder**: chart editors; fewer programmatic parsing tools; our focus is **bi-directional text↔chart**and libraries.  

---

### **9\) Example Stitch Rules (encoding)**

* k: consumes=1, produces=1, reversible.  
* yo: consumes=0, produces=1 (increases width).  
* k2tog: consumes=2, produces=1 (decrease).  
* C4B: consumes=4, produces=4, marks 2-over-2 cross; emits no-stitch placeholders to display crossing properly.

---

### **10\) Data Model — Entity Relationship Diagram**

![Data Model ER Diagram](diagrams/initial-er-datamodel.svg)

<details>
<summary>View PlantUML Source</summary>

```plantuml
@startuml
entity User {
  *id : uuid <<PK>>
  ---
  email : string <<UNIQUE>>
  name : string
  role : enum(user,admin)
  createdAt : timestamp
}
entity Stitch {
  *id : uuid <<PK>>
  token : string <<UNIQUE>>
  name : string
  consumes : int
  produces : int
  reversible : bool
  rsSymbolSvg : text
  wsSymbolSvg : text
  isActive : bool
  version : int
  supersedes : uuid <<FK>>
  createdBy : uuid <<FK>>
}
entity Motif {
  *id : uuid <<PK>>
  owner : uuid <<FK>>
  name : string
  widthCols : int
  heightRows : int
  grid : jsonb
}
entity Pattern {
  *id : uuid <<PK>>
  owner : uuid <<FK>>
  name : string
  sourceDsl : text
  orientation : enum(flat,round)
  compiled : jsonb
}
entity PatternBlock {
  *id : uuid <<PK>>
  pattern : uuid <<FK>>
  motif : uuid <<FK>>
  x : int
  y : int
  repeatX : int
  repeatY : int
  flipH : bool
  flipV : bool
  order : int
}
entity RowCounter {
  *id : uuid <<PK>>
  user : uuid <<FK>>
  pattern : uuid <<FK>>
  currentRow : int
  updatedAt : timestamp
}
User ||--o{ Pattern
User ||--o{ Motif
User ||--o{ RowCounter
Pattern ||--o{ PatternBlock
Stitch }o--o{ Motif : uses in grid
@enduml
```

</details>

---

### **Tech Stack Summary (MVP)**

* **Next.js 16** (app router, API routes), **TypeScript**, **Prisma 6.x** \+ **Postgres**, **Auth.js**, **Chevrotain**, **SVGO**, **Puppeteer**(fallback), **svg2pdf.js** (client).  

---

**Confirm/adjust (2 quick ones):**

1. **Stack**: Approve *Next.js \+ Postgres (Prisma) \+ Auth.js \+ Chevrotain* for MVP? (Assumption: Vercel or similar for hosting.)  
2. **PDF export**: Prefer **client-only** (svg2pdf.js) for simplicity, or **add server fallback** with Puppeteer for perfect print layout? (I suggest **both**, default client; server as backup.)

