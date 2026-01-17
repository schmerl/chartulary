#!/bin/bash

# install-pre-commit-hook.sh
# Installs a pre-commit hook that automatically regenerates PlantUML diagrams
# when markdown files containing PlantUML are modified

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"

# Check if we're in a git repository
if [[ ! -d "$PROJECT_ROOT/.git" ]]; then
    echo "Error: Not in a git repository. Please run this from the project root."
    exit 1
fi

# Create hooks directory if it doesn't exist
mkdir -p "$PROJECT_ROOT/.git/hooks"

# Create the pre-commit hook
cat > "$PROJECT_ROOT/.git/hooks/pre-commit" << 'EOF'
#!/bin/bash

# Pre-commit hook to regenerate PlantUML diagrams when markdown files change

set -euo pipefail

# Get the project root (where .git directory is located)
PROJECT_ROOT="$(git rev-parse --show-toplevel)"
GENERATE_SCRIPT="$PROJECT_ROOT/scripts/generate-diagrams.sh"

# Check if our diagram generation script exists
if [[ ! -f "$GENERATE_SCRIPT" ]]; then
    echo "Warning: PlantUML diagram generation script not found at $GENERATE_SCRIPT"
    echo "Skipping diagram generation."
    exit 0
fi

# Get list of staged files
staged_files=$(git diff --cached --name-only --diff-filter=ACM)

# Check if any markdown files with PlantUML are being committed
plantuml_changed=false
for file in $staged_files; do
    if [[ "$file" =~ \.md$ ]] && git show :"$file" | grep -q '```plantuml\|@startuml' 2>/dev/null; then
        plantuml_changed=true
        echo "Detected changes in markdown file with PlantUML: $file"
        break
    fi
done

# Also check if any .puml files are being committed
for file in $staged_files; do
    if [[ "$file" =~ \.puml$ ]]; then
        plantuml_changed=true
        echo "Detected changes in PlantUML file: $file"
        break
    fi
done

if [[ "$plantuml_changed" == "true" ]]; then
    echo "Regenerating PlantUML diagrams..."
    
    if "$GENERATE_SCRIPT"; then
        echo "Successfully regenerated PlantUML diagrams."
        
        # Add any newly generated or updated diagram files to the commit
        find "$PROJECT_ROOT/diagrams" -name "*.svg" -o -name "*.png" | while read -r diagram_file; do
            if [[ -f "$diagram_file" ]]; then
                git add "$diagram_file" 2>/dev/null || true
            fi
        done
        
        echo "Added updated diagram files to commit."
    else
        echo "Error: Failed to regenerate PlantUML diagrams."
        echo "Please fix the issues and try committing again."
        exit 1
    fi
else
    echo "No PlantUML-related changes detected, skipping diagram generation."
fi

exit 0
EOF

# Make the hook executable
chmod +x "$PROJECT_ROOT/.git/hooks/pre-commit"

echo "Pre-commit hook installed successfully!"
echo
echo "The hook will:"
echo "  - Detect when markdown files containing PlantUML or .puml files are modified"
echo "  - Automatically regenerate diagram images (SVG/PNG)"
echo "  - Add the updated diagram files to your commit"
echo
echo "To test the hook, try modifying a PlantUML block in your markdown files and committing."
echo
echo "To uninstall the hook, simply delete: .git/hooks/pre-commit"