#!/bin/bash

# generate-diagrams.sh
# Automatically extracts PlantUML diagrams from markdown files and generates SVG/PNG images
#
# Usage:
#   ./scripts/generate-diagrams.sh [--check-only]
#
# Options:
#   --check-only    Only check if diagrams need updating, don't generate (useful for CI)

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

# Ensure diagrams directory exists
mkdir -p "$DIAGRAMS_DIR"

# Function to extract PlantUML blocks from markdown files
extract_plantuml_blocks() {
    local file="$1"
    local output_prefix="$2"
    
    # Use awk to extract PlantUML blocks
    awk '
        /^```plantuml/ || /^```$/ && in_plantuml {
            if ($0 == "```plantuml" || $0 == "```plantuml") {
                in_plantuml = 1
                block_num++
                next
            } else if ($0 == "```" && in_plantuml) {
                in_plantuml = 0
                print "" > output_files[block_num]
                close(output_files[block_num])
                next
            }
        }
        in_plantuml {
            if (block_num in output_files) {
                print $0 >> output_files[block_num]
            } else {
                output_files[block_num] = "'$DIAGRAMS_DIR'/'$output_prefix'-" block_num ".puml"
                print $0 > output_files[block_num]
            }
        }
    ' "$file"
}

# Function to generate diagrams from .puml files
generate_diagrams() {
    local puml_file="$1"
    
    if [[ ! -f "$puml_file" ]]; then
        return
    fi
    
    local basename="${puml_file%.puml}"
    local svg_file="${basename}.svg"
    local png_file="${basename}.png"
    
    # Check if regeneration is needed
    local need_update=false
    if [[ ! -f "$svg_file" ]] || [[ ! -f "$png_file" ]] || [[ "$puml_file" -nt "$svg_file" ]]; then
        need_update=true
    fi
    
    if [[ "$need_update" == "true" ]]; then
        if [[ "$CHECK_ONLY" == "true" ]]; then
            echo "OUTDATED: $puml_file needs regeneration"
            return 1
        fi
        
        echo "Generating diagrams for: $(basename "$puml_file")"
        plantuml -tsvg "$puml_file"
        plantuml -tpng "$puml_file"
    fi
}

# Function to extract and name PlantUML diagrams from a markdown file
process_markdown_file() {
    local md_file="$1"
    local basename=$(basename "$md_file" .md)
    
    echo "Processing $md_file..."
    
    # Create temporary file to track diagram names
    local temp_file=$(mktemp)
    local diagram_counter=1
    
    # Extract PlantUML blocks and determine their purpose from context
    awk -v diagrams_dir="$DIAGRAMS_DIR" -v basename="$basename" '
        # Look for headers before PlantUML blocks to determine diagram purpose
        /^#+.*[Cc]omponent.*[Dd]iagram/ { 
            last_header = "component-architecture"
        }
        /^#+.*[Ss]equence.*[Dd]iagram/ {
            last_header = "sequence"  
        }
        /^#+.*[Ee]xtensibility/ {
            last_header = "extensibility-component"
        }
        /^#+.*ER.*[Dd]iagram/ || /^#+.*[Dd]ata.*[Mm]odel/ {
            last_header = "er-datamodel"
        }
        /^#+.*PlantUML.*Component/ {
            last_header = "component-architecture"
        }
        /^#+.*PlantUML.*Sequence/ {
            last_header = "sequence"
        }
        /^#+.*PlantUML.*ER/ {
            last_header = "er-datamodel"
        }
        
        /^```plantuml/ || /^```$/ && in_plantuml {
            if (/^```plantuml/) {
                in_plantuml = 1
                # Determine filename based on context
                if (last_header) {
                    filename = diagrams_dir "/" basename "-" last_header ".puml"
                } else {
                    filename = diagrams_dir "/" basename "-diagram-" ++diagram_num ".puml"
                }
                next
            } else if ($0 == "```" && in_plantuml) {
                in_plantuml = 0
                close(filename)
                print filename
                filename = ""
                last_header = ""
                next
            }
        }
        
        in_plantuml && filename {
            print $0 >> filename
        }
    ' "$md_file" > "$temp_file"
    
    # Generate diagrams for each extracted .puml file
    local exit_code=0
    while IFS= read -r puml_file; do
        if [[ -n "$puml_file" && -f "$puml_file" ]]; then
            if ! generate_diagrams "$puml_file"; then
                exit_code=1
            fi
        fi
    done < "$temp_file"
    
    rm -f "$temp_file"
    return $exit_code
}

# Check if PlantUML is available
if ! command -v plantuml &> /dev/null; then
    echo "Error: plantuml is not installed or not in PATH"
    echo "On macOS, install with: brew install plantuml"
    exit 1
fi

# Find all markdown files with PlantUML blocks
cd "$PROJECT_ROOT"
markdown_files=$(find . -name "*.md" -exec grep -l '```plantuml\|@startuml' {} \; 2>/dev/null || true)

if [[ -z "$markdown_files" ]]; then
    echo "No markdown files with PlantUML diagrams found."
    exit 0
fi

echo "Found markdown files with PlantUML diagrams:"
echo "$markdown_files"
echo

# Process each markdown file
overall_exit_code=0
for md_file in $markdown_files; do
    if ! process_markdown_file "$md_file"; then
        overall_exit_code=1
    fi
done

if [[ "$CHECK_ONLY" == "true" && "$overall_exit_code" -eq 1 ]]; then
    echo
    echo "Some PlantUML diagrams are outdated and need regeneration."
    echo "Run without --check-only to update them."
elif [[ "$CHECK_ONLY" == "true" ]]; then
    echo "All PlantUML diagrams are up to date."
fi

exit $overall_exit_code