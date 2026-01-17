# PlantUML Diagrams Workflow

This document explains how to work with PlantUML diagrams in this project.

## Overview

We use PlantUML to create technical diagrams that are embedded in our documentation. The workflow consists of:

1. **Source files**: `.puml` files in the `diagrams/` directory
2. **Generated images**: SVG and PNG files automatically generated from the source
3. **Documentation**: Markdown files that reference the generated images
4. **Automation**: Scripts that regenerate images when source files change

## File Structure

```
project/
├── diagrams/                                # PlantUML source files and generated images
│   ├── initial-component-architecture.puml  # Source file
│   ├── initial-component-architecture.svg   # Generated image (used in markdown)  
│   ├── initial-component-architecture.png   # Generated image (fallback)
│   ├── initial-parse-render-sequence.puml
│   ├── initial-parse-render-sequence.svg
│   ├── initial-parse-render-sequence.png
│   ├── initial-er-datamodel.puml
│   ├── initial-er-datamodel.svg
│   ├── initial-er-datamodel.png
│   ├── spec-component-architecture.puml
│   ├── spec-component-architecture.svg
│   ├── spec-component-architecture.png
│   ├── spec-extensibility-component.puml
│   ├── spec-extensibility-component.svg
│   └── spec-extensibility-component.png
├── scripts/
│   ├── update-diagrams.sh                   # Regenerate diagrams from .puml files
│   └── install-simple-pre-commit-hook.sh    # Install automation
├── INITIAL.md                               # References diagram images
└── SPEC.md                                  # References diagram images
```

## Quick Start

### 1. Install Prerequisites
```bash
# Install PlantUML (requires Java)
brew install plantuml
```

### 2. Install Automation (Optional but Recommended)
```bash
# Install pre-commit hook for automatic regeneration
./scripts/install-simple-pre-commit-hook.sh
```

### 3. Manual Diagram Generation
```bash
# Regenerate all diagrams from .puml source files
./scripts/update-diagrams.sh

# Check if any diagrams need updating
./scripts/update-diagrams.sh --check-only
```

## Creating New Diagrams

### Step 1: Create the .puml Source File

Create a new file in the `diagrams/` directory with a descriptive name:

```bash
# Example: diagrams/new-feature-sequence.puml
```

```plantuml
@startuml
actor User
participant "Frontend" as FE
participant "API" as API
database "Database" as DB

User -> FE: Request
FE -> API: API Call
API -> DB: Query
DB --> API: Result
API --> FE: Response
FE --> User: Display
@enduml
```

### Step 2: Generate the Images

```bash
# Generate SVG and PNG for all diagrams
./scripts/update-diagrams.sh
```

This creates:
- `diagrams/new-feature-sequence.svg`
- `diagrams/new-feature-sequence.png`

### Step 3: Reference in Documentation

Add to your markdown file:

```markdown
## Sequence Diagram

![New Feature Sequence](diagrams/new-feature-sequence.svg)

<details>
<summary>View PlantUML Source</summary>

```plantuml
@startuml
actor User
participant "Frontend" as FE
participant "API" as API
database "Database" as DB

User -> FE: Request
FE -> API: API Call
API -> DB: Query
DB --> API: Result
API --> FE: Response
FE --> User: Display
@enduml
```

</details>
```

## Editing Existing Diagrams

1. **Edit the `.puml` file** (not the generated SVG/PNG)
2. **Regenerate images** (automatic if you installed the pre-commit hook)
3. **Commit all changes** (both .puml and generated files)

## Automation

### Pre-commit Hook

The pre-commit hook automatically:
- Detects when `.puml` files are modified
- Regenerates the corresponding SVG/PNG files
- Adds the updated images to your commit

```bash
# Install
./scripts/install-simple-pre-commit-hook.sh

# Uninstall
rm .git/hooks/pre-commit
```

### Manual Scripts

```bash
# Regenerate all diagrams
./scripts/update-diagrams.sh

# Check if any are outdated (useful for CI)
./scripts/update-diagrams.sh --check-only
```

### CI Integration

For continuous integration, add this to your workflow:

```yaml
- name: Check PlantUML diagrams are up to date
  run: |
    brew install plantuml
    ./scripts/update-diagrams.sh --check-only
```

## Best Practices

### Naming Convention
- Use descriptive names: `feature-component-architecture.puml`
- Include the source document: `spec-component-architecture.puml`
- Use hyphens, not underscores or spaces

### Diagram Organization
- Keep diagrams focused and not too complex
- Use consistent styling within the project
- Add titles and legends when helpful

### Version Control
- **Always commit both** `.puml` source files **and** generated images
- The source files are the authoritative version
- Generated files ensure diagrams display correctly in all contexts

### Documentation Integration
- Use SVG in markdown (better scaling, smaller files)
- Provide collapsible PlantUML source for reference
- Include descriptive alt text for accessibility

## Troubleshooting

### PlantUML Not Found
```bash
# Install PlantUML
brew install plantuml

# Verify installation
plantuml -version
```

### Diagrams Not Updating
```bash
# Force regeneration of all diagrams
rm diagrams/*.svg diagrams/*.png
./scripts/update-diagrams.sh
```

### Pre-commit Hook Issues
```bash
# Check if hook is executable
ls -la .git/hooks/pre-commit

# Reinstall
./scripts/install-simple-pre-commit-hook.sh

# Test manually
git add some-file.puml
git commit -m "test" --dry-run
```

### Diagram Syntax Errors
- Check PlantUML syntax with online editor: https://www.plantuml.com/plantuml/
- Ensure `@startuml` and `@enduml` tags are present
- Validate your diagram with: `plantuml -syntax diagrams/your-file.puml`

## PlantUML Reference

### Common Diagram Types Used in This Project

- **Component Diagrams**: System architecture
- **Sequence Diagrams**: Process flows
- **ER Diagrams**: Data models

### Useful PlantUML Resources

- [Official Documentation](https://plantuml.com/)
- [Online Editor](https://www.plantuml.com/plantuml/)
- [Syntax Guide](https://plantuml.com/guide)
- [Component Diagrams](https://plantuml.com/component-diagram)
- [Sequence Diagrams](https://plantuml.com/sequence-diagram)
- [ER Diagrams](https://plantuml.com/ie-diagram)