#!/bin/bash

# install-simple-pre-commit-hook.sh
# Installs a simple pre-commit hook that regenerates PlantUML diagrams
# when .puml files are modified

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

# Pre-commit hook to regenerate PlantUML diagrams when .puml files change

set -euo pipefail

# Get the project root (where .git directory is located)
PROJECT_ROOT="$(git rev-parse --show-toplevel)"
UPDATE_SCRIPT="$PROJECT_ROOT/scripts/update-diagrams.sh"

# Check if our diagram update script exists
if [[ ! -f "$UPDATE_SCRIPT" ]]; then
    echo "Warning: PlantUML diagram update script not found at $UPDATE_SCRIPT"
    echo "Skipping diagram generation."
    exit 0
fi

# Get list of staged files
staged_files=$(git diff --cached --name-only --diff-filter=ACM)

# Check if any .puml files are being committed
puml_changed=false
for file in $staged_files; do
    if [[ "$file" =~ \.puml$ ]]; then
        puml_changed=true
        echo "Detected changes in PlantUML file: $file"
        break
    fi
done

if [[ "$puml_changed" == "true" ]]; then
    echo "Regenerating PlantUML diagrams..."
    
    if "$UPDATE_SCRIPT"; then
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
    echo "No .puml files modified, skipping diagram generation."
fi

exit 0
EOF

# Make the hook executable
chmod +x "$PROJECT_ROOT/.git/hooks/pre-commit"

echo "Simple pre-commit hook installed successfully!"
echo
echo "The hook will:"
echo "  - Detect when .puml files are modified"
echo "  - Automatically regenerate diagram images (SVG/PNG)"
echo "  - Add the updated diagram files to your commit"
echo
echo "Workflow:"
echo "  1. Edit .puml files in the diagrams/ directory"
echo "  2. Commit your changes - diagrams regenerate automatically"
echo "  3. The updated SVG/PNG files are included in your commit"
echo
echo "To manually regenerate diagrams: ./scripts/update-diagrams.sh"
echo "To uninstall the hook: rm .git/hooks/pre-commit"