#!/bin/bash

# update-diagrams.sh
# Simple script to regenerate PlantUML diagrams from existing .puml files
#
# Usage:
#   ./scripts/update-diagrams.sh [--check-only]
#
# This script works with manually created .puml files in the diagrams/ directory

set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PROJECT_ROOT="$(cd "$SCRIPT_DIR/.." && pwd)"
DIAGRAMS_DIR="$PROJECT_ROOT/diagrams"
CHECK_ONLY=false

# Parse command line arguments
while [[ $# -gt 0 ]]; do
    case $1 in
        --check-only)
            CHECK_ONLY=true
            shift
            ;;
        *)
            echo "Unknown option: $1"
            echo "Usage: $0 [--check-only]"
            exit 1
            ;;
    esac
done

# Check if PlantUML is available
if ! command -v plantuml &> /dev/null; then
    echo "Error: plantuml is not installed or not in PATH"
    echo "On macOS, install with: brew install plantuml"
    exit 1
fi

# Ensure diagrams directory exists
if [[ ! -d "$DIAGRAMS_DIR" ]]; then
    echo "Error: diagrams directory not found at $DIAGRAMS_DIR"
    exit 1
fi

cd "$PROJECT_ROOT"

# Find all .puml files
puml_files=$(find "$DIAGRAMS_DIR" -name "*.puml" -type f 2>/dev/null || true)

if [[ -z "$puml_files" ]]; then
    echo "No .puml files found in $DIAGRAMS_DIR"
    exit 0
fi

echo "Found PlantUML source files:"
echo "$puml_files" | sed 's|.*/||'
echo

overall_exit_code=0

# Process each .puml file
for puml_file in $puml_files; do
    basename="${puml_file%.puml}"
    svg_file="${basename}.svg"
    png_file="${basename}.png"
    
    # Check if regeneration is needed
    need_update=false
    if [[ ! -f "$svg_file" ]] || [[ ! -f "$png_file" ]] || [[ "$puml_file" -nt "$svg_file" ]]; then
        need_update=true
    fi
    
    if [[ "$need_update" == "true" ]]; then
        if [[ "$CHECK_ONLY" == "true" ]]; then
            echo "OUTDATED: $(basename "$puml_file") needs regeneration"
            overall_exit_code=1
        else
            echo "Generating diagrams for: $(basename "$puml_file")"
            if plantuml -tsvg "$puml_file" && plantuml -tpng "$puml_file"; then
                echo "  ✓ Generated $(basename "$svg_file") and $(basename "$png_file")"
            else
                echo "  ✗ Failed to generate diagrams for $(basename "$puml_file")"
                overall_exit_code=1
            fi
        fi
    else
        echo "UP-TO-DATE: $(basename "$puml_file")"
    fi
done

echo

if [[ "$CHECK_ONLY" == "true" ]]; then
    if [[ "$overall_exit_code" -eq 1 ]]; then
        echo "Some PlantUML diagrams are outdated and need regeneration."
        echo "Run without --check-only to update them."
    else
        echo "All PlantUML diagrams are up to date."
    fi
else
    if [[ "$overall_exit_code" -eq 0 ]]; then
        echo "All diagrams processed successfully!"
    else
        echo "Some diagrams failed to generate. Check the errors above."
    fi
fi

exit $overall_exit_code