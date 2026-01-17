# PlantUML Diagram Automation Scripts

This directory contains scripts to automate the generation of PlantUML diagrams from `.puml` source files.

## Scripts Overview

### `update-diagrams.sh` ⭐ **Recommended**
Simple script that regenerates PlantUML diagrams from existing `.puml` files in the `diagrams/` directory.

**Features:**
- Works with manually created `.puml` files
- Generates both SVG and PNG versions
- Only regenerates diagrams when source changes (efficient)
- Supports `--check-only` mode for CI/validation
- Clean, predictable behavior

**Usage:**
```bash
# Regenerate all diagrams
./scripts/update-diagrams.sh

# Check if diagrams need updating (useful for CI)
./scripts/update-diagrams.sh --check-only
```

### `install-simple-pre-commit-hook.sh` ⭐ **Recommended**
Installs a git pre-commit hook that automatically regenerates diagrams when `.puml` files are modified.

**Features:**
- Detects when `.puml` files are modified
- Automatically runs diagram generation before commit
- Adds updated diagram files to the commit
- Fails the commit if diagram generation fails

**Usage:**
```bash
# Install the pre-commit hook
./scripts/install-simple-pre-commit-hook.sh

# Uninstall (if needed)
rm .git/hooks/pre-commit
```

### Legacy Scripts

#### `generate-diagrams.sh` ⚠️ **Complex/Deprecated**
Attempts to automatically extract PlantUML diagrams from markdown files. This approach is complex and can be error-prone.

#### `install-pre-commit-hook.sh` ⚠️ **Complex/Deprecated**
Pre-commit hook for the complex extraction approach.

## How It Works

### Diagram Detection and Naming
The script looks for header patterns before PlantUML blocks to intelligently name the diagrams:

- `Component Diagram` → `*-component-architecture.puml`
- `Sequence Diagram` → `*-sequence.puml`  
- `ER Diagram` or `Data Model` → `*-er-datamodel.puml`
- `Extensibility` → `*-extensibility-component.puml`

### File Structure
```
project/
├── scripts/
│   ├── generate-diagrams.sh      # Main generation script
│   ├── install-pre-commit-hook.sh # Hook installer
│   └── README.md                  # This file
├── diagrams/                      # Generated diagrams
│   ├── initial-component-architecture.puml
│   ├── initial-component-architecture.svg
│   ├── initial-component-architecture.png
│   └── ...
├── INITIAL.md                     # Source markdown files
└── SPEC.md
```

## Prerequisites

- **PlantUML**: Install with `brew install plantuml` on macOS
- **Git**: For the pre-commit hook functionality
- **Bash**: Scripts are written in Bash (compatible with zsh)

## Integration Examples

### Manual Usage
```bash
# Regenerate all diagrams
./scripts/generate-diagrams.sh

# Check if any diagrams are outdated
./scripts/generate-diagrams.sh --check-only
```

### CI Integration
```yaml
# In GitHub Actions or similar CI
- name: Check PlantUML diagrams are up to date
  run: ./scripts/generate-diagrams.sh --check-only
```

### Pre-commit Hook
```bash
# One-time setup
./scripts/install-pre-commit-hook.sh

# Now every commit will automatically:
# 1. Detect PlantUML changes in staged files
# 2. Regenerate affected diagrams
# 3. Add updated diagrams to the commit
```

## Recommended Workflow

### Initial Setup
1. Install PlantUML: `brew install plantuml`
2. Install the simple pre-commit hook: `./scripts/install-simple-pre-commit-hook.sh`

### Daily Usage
1. Create or edit `.puml` files in the `diagrams/` directory
2. Commit your changes - diagrams regenerate automatically
3. The updated SVG/PNG files are included in your commit

### Manual Regeneration
If you need to manually regenerate diagrams:
```bash
./scripts/update-diagrams.sh
```

## Troubleshooting

### PlantUML Not Found
```
Error: plantuml is not installed or not in PATH
On macOS, install with: brew install plantuml
```
**Solution**: Install PlantUML with `brew install plantuml`

### Hook Not Working
If the pre-commit hook isn't triggering:
1. Check if the hook is executable: `ls -la .git/hooks/pre-commit`
2. Reinstall: `./scripts/install-pre-commit-hook.sh`
3. Test with: `git commit --dry-run`

### Diagram Generation Fails
1. Check PlantUML syntax in your markdown files
2. Ensure the `diagrams/` directory is writable
3. Run manually to see detailed error messages: `./scripts/generate-diagrams.sh`

## Supported PlantUML Block Formats

The script recognizes these formats in markdown:

```markdown
<!-- Standard format -->
```plantuml
@startuml
' your diagram here
@enduml
```

<!-- Legacy format (also supported) -->
```
@startuml
' your diagram here  
@enduml
```