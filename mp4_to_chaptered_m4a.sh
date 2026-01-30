#!/bin/bash

# mp4_to_chaptered_m4a.sh
# Converts a folder of MP4 videos to a single chaptered M4A audio file

set -euo pipefail

# Add PATH for Homebrew (Alfred runs with minimal PATH)
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

# Color output for better UX
RED='\033[0;31m'
GREEN='\033[0;32m'
YELLOW='\033[1;33m'
BLUE='\033[0;34m'
NC='\033[0m' # No Color

# Detect if running interactively (has stdin from terminal)
INTERACTIVE=false
if [ -t 0 ]; then
    INTERACTIVE=true
fi

# Escape strings for AppleScript (escape backslashes and quotes)
escape_for_applescript() {
    local text="$1"
    # Escape backslashes first, then double quotes
    echo "$text" | sed 's/\\/\\\\/g' | sed 's/"/\\"/g'
}

# Universal prompt function that works in both terminal and non-interactive (Alfred) modes
# Usage: prompt_user <message> <default_value> <type>
# Types: "text" (returns user input), "confirm" (returns 0 for OK, exits on Cancel)
prompt_user() {
    local message="$1"
    local default="$2"
    local type="$3"

    if [ "$INTERACTIVE" = true ]; then
        # Terminal mode: use standard read
        if [ "$type" = "confirm" ]; then
            local response
            echo -n "$message" >&2
            read response
            if [[ "$response" =~ ^[Nn] ]]; then
                error_exit "Aborted by user"
            fi
            return 0
        else
            # text type
            local response
            echo -n "$message" >&2
            read response
            if [ -z "$response" ]; then
                echo "$default"
            else
                echo "$response"
            fi
        fi
    else
        # Non-interactive mode (Alfred): use osascript dialogs
        local escaped_msg=$(escape_for_applescript "$message")
        local escaped_default=$(escape_for_applescript "$default")

        if [ "$type" = "confirm" ]; then
            # Show confirmation dialog
            if osascript -e "display dialog \"$escaped_msg\" buttons {\"Cancel\", \"OK\"} default button \"OK\"" >/dev/null 2>&1; then
                return 0
            else
                error_exit "Aborted by user"
            fi
        else
            # text type - show input dialog
            local result
            result=$(osascript -e "text returned of (display dialog \"$escaped_msg\" default answer \"$escaped_default\")" 2>/dev/null || echo "")
            if [ -z "$result" ] && [ -z "$default" ]; then
                error_exit "No input provided"
            fi
            echo "${result:-$default}"
        fi
    fi
}

# Temp directory for intermediate files
TEMP_DIR=$(mktemp -d)

cleanup() {
    if [ "$INTERACTIVE" = true ]; then
        echo -e "\n${BLUE}Cleaning up temporary files...${NC}" >&2
    fi
    # Only remove if TEMP_DIR exists and is not empty/root
    if [ -n "$TEMP_DIR" ] && [ -d "$TEMP_DIR" ] && [ "$TEMP_DIR" != "/" ]; then
        rm -rf "$TEMP_DIR"
    fi
}
trap cleanup EXIT SIGINT SIGTERM

error_exit() {
    local error_msg="$1"

    if [ "$INTERACTIVE" = true ]; then
        echo -e "${RED}Error: $error_msg${NC}" >&2
    else
        # Non-interactive: show macOS alert
        local escaped_msg=$(escape_for_applescript "$error_msg")
        osascript -e "display alert \"Error\" message \"$escaped_msg\" as critical" >/dev/null 2>&1
    fi
    exit 1
}

info() {
    echo -e "${BLUE}$1${NC}" >&2
}

success() {
    echo -e "${GREEN}$1${NC}" >&2
}

warning() {
    echo -e "${YELLOW}$1${NC}" >&2
}

# 1. Dependency Check
check_dependencies() {
    if ! command -v ffmpeg &> /dev/null; then
        error_exit "ffmpeg not found. Install via: brew install ffmpeg"
    fi
    if ! command -v ffprobe &> /dev/null; then
        error_exit "ffprobe not found. Install via: brew install ffmpeg"
    fi
}

# 2. Input Validation
validate_input() {
    if [ $# -eq 0 ]; then
        error_exit "Usage: $0 <folder_path>\nDrag and drop a folder onto this script or provide path as argument."
    fi

    local folder="$1"
    if [ ! -d "$folder" ]; then
        error_exit "Folder not found: $folder"
    fi

    # Count MP4 files (case-insensitive)
    local mp4_count=$(find "$folder" -maxdepth 1 -type f \( -iname "*.mp4" \) | wc -l | tr -d ' ')
    if [ "$mp4_count" -eq 0 ]; then
        error_exit "No MP4 files found in: $folder"
    fi

    echo "$folder"
}

# 3. File Discovery & Sorting
discover_files() {
    local folder="$1"
    local file_list="$TEMP_DIR/file_list.txt"

    # Find MP4 files, sort naturally by number (handles "Session 1" before "Session 10")
    find "$folder" -maxdepth 1 -type f \( -iname "*.mp4" \) -print0 | \
        perl -0 -e '
            @files = <STDIN>;
            print sort {
                ($a_num) = $a =~ /(\d+)/;
                ($b_num) = $b =~ /(\d+)/;
                ($a_num || 0) <=> ($b_num || 0) || $a cmp $b
            } @files
        ' | \
        tr '\0' '\n' > "$file_list"

    local count=$(wc -l < "$file_list" | tr -d ' ')
    info "\nFound $count MP4 file(s):"
    local i=1
    while IFS= read -r file; do
        echo "  [$i] $(basename "$file")" >&2
        ((i++))
    done < "$file_list"
    echo "" >&2

    echo "$file_list"
}

# 4. Chapter Title Prefix Stripping
get_prefix_pattern() {
    local example_prefix
    example_prefix=$(prompt_user "Strip a prefix from chapter titles? Give an example (e.g., \"Session 1 - \") or leave blank to skip:" "" "text")

    if [ -z "$example_prefix" ]; then
        return
    fi

    # Convert digit sequences to regex pattern
    # e.g., "Session 1 - " becomes "^Session [0-9]+ - "
    local pattern=$(echo "$example_prefix" | sed 's/[0-9][0-9]*/[0-9]+/g' | sed 's/^/^/')

    echo "$pattern"
}

preview_chapter_titles() {
    local file_list="$1"
    local pattern="$2"

    if [ "$INTERACTIVE" = true ]; then
        # Terminal mode: build with \n and use echo -e
        local preview_text="Chapter title preview:\n\n"
        local i=1
        while IFS= read -r file; do
            local basename=$(basename "$file" .mp4)
            local title="$basename"

            if [ -n "$pattern" ]; then
                title=$(echo "$basename" | sed -E "s/$pattern//" | sed -E 's/^[[:space:]]+//')
            fi

            preview_text+="Chapter $i: \"$title\"\n"
            ((i++))
        done < "$file_list"

        echo -e "\n$preview_text" >&2
        prompt_user "Proceed with these titles? [Y/n]: " "" "confirm"
    else
        # Non-interactive mode: build with actual newlines for osascript
        local preview_text="Chapter title preview:"$'\n'$'\n'
        local i=1
        while IFS= read -r file; do
            local basename=$(basename "$file" .mp4)
            local title="$basename"

            if [ -n "$pattern" ]; then
                title=$(echo "$basename" | sed -E "s/$pattern//" | sed -E 's/^[[:space:]]+//')
            fi

            preview_text+="Chapter $i: \"$title\""$'\n'
            ((i++))
        done < "$file_list"

        preview_text+=$'\n'"Proceed with these titles?"
        prompt_user "$preview_text" "" "confirm"
    fi
}

# Escape special characters for FFMETADATA format
escape_metadata() {
    local text="$1"
    # Escape =, ;, #, \
    echo "$text" | sed 's/\\/\\\\/g' | sed 's/=/\\=/g' | sed 's/;/\\;/g' | sed 's/#/\\#/g'
}

# 5. Audio Extraction
extract_audio() {
    local file_list="$1"
    local audio_dir="$TEMP_DIR/audio"
    mkdir -p "$audio_dir"

    info "\nExtracting audio from MP4 files..."

    local total=$(wc -l < "$file_list" | tr -d ' ')
    local current=1
    local extracted_list="$TEMP_DIR/extracted_list.txt"
    > "$extracted_list"

    while IFS= read -r mp4_file; do
        local basename=$(basename "$mp4_file" .mp4)
        local output_file="$audio_dir/${current}_audio.m4a"

        # Detect audio codec
        local codec=$(ffprobe -v error -select_streams a:0 -show_entries stream=codec_name -of default=noprint_wrappers=1:nokey=1 "$mp4_file" 2>/dev/null || echo "")

        if [ -z "$codec" ]; then
            warning "  [$current/$total] Skipping (no audio): $(basename "$mp4_file")"
            ((current++))
            continue
        fi

        # Extract or copy audio
        if [ "$codec" = "aac" ]; then
            echo -n "  [$current/$total] Extracting: $(basename "$mp4_file") (aac, copy)... " >&2
            ffmpeg -nostdin -i "$mp4_file" -vn -c:a copy "$output_file" -y -loglevel error
        else
            echo -n "  [$current/$total] Extracting: $(basename "$mp4_file") ($codec, re-encode)... " >&2
            ffmpeg -nostdin -i "$mp4_file" -vn -c:a aac -b:a 192k "$output_file" -y -loglevel error
        fi

        echo "$output_file" >> "$extracted_list"
        echo "✓" >&2
        ((current++))
    done < "$file_list"

    echo "$extracted_list"
}

# 6. Chapter Metadata Generation
generate_chapters() {
    local file_list="$1"
    local extracted_list="$2"
    local pattern="$3"
    local metadata_file="$TEMP_DIR/metadata.txt"

    info "\nGenerating chapter metadata..."

    echo ";FFMETADATA1" > "$metadata_file"
    echo "" >> "$metadata_file"

    local cumulative_ms=0
    local chapter_num=1

    # Read both lists in parallel
    paste <(cat "$file_list") <(cat "$extracted_list") | while IFS=$'\t' read -r original_file audio_file; do
        # Get duration in milliseconds
        local duration_ms=$(ffprobe -v error -show_entries format=duration -of default=noprint_wrappers=1:nokey=1 "$audio_file" | awk '{print int($1 * 1000)}')

        local end_ms=$((cumulative_ms + duration_ms))

        # Generate chapter title
        local basename=$(basename "$original_file" .mp4)
        local title="$basename"
        if [ -n "$pattern" ]; then
            title=$(echo "$basename" | sed -E "s/$pattern//" | sed -E 's/^[[:space:]]+//')
        fi
        title=$(escape_metadata "$title")

        # Format timestamps for display
        local start_sec=$((cumulative_ms / 1000))
        local end_sec=$((end_ms / 1000))
        local start_time=$(printf "%02d:%02d:%02d" $((start_sec / 3600)) $(((start_sec % 3600) / 60)) $((start_sec % 60)))
        local end_time=$(printf "%02d:%02d:%02d" $((end_sec / 3600)) $(((end_sec % 3600) / 60)) $((end_sec % 60)))

        echo "  Chapter $chapter_num: \"$title\" ($start_time - $end_time)" >&2

        # Write chapter to metadata file
        echo "[CHAPTER]" >> "$metadata_file"
        echo "TIMEBASE=1/1000" >> "$metadata_file"
        echo "START=$cumulative_ms" >> "$metadata_file"
        echo "END=$end_ms" >> "$metadata_file"
        echo "title=$title" >> "$metadata_file"
        echo "" >> "$metadata_file"

        cumulative_ms=$end_ms
        ((chapter_num++))
    done

    echo "" >&2
    echo "$metadata_file"
}

# 7. Concatenation
concatenate_audio() {
    local extracted_list="$1"
    local concat_list="$TEMP_DIR/concat_list.txt"
    local output="$TEMP_DIR/combined.m4a"

    info "Concatenating audio files..."

    # Create concat list with proper escaping
    > "$concat_list"
    while IFS= read -r audio_file; do
        # Escape single quotes for ffmpeg concat
        local escaped=$(echo "$audio_file" | sed "s/'/'\\\\''/g")
        echo "file '$escaped'" >> "$concat_list"
    done < "$extracted_list"

    ffmpeg -nostdin -f concat -safe 0 -i "$concat_list" -c copy "$output" -y -loglevel error
    success "✓ Concatenation complete"
    echo "" >&2

    echo "$output"
}

# 8. Media Tag Prompts
get_metadata_tags() {
    local output_file="$1"

    if [ "$INTERACTIVE" = true ]; then
        info "Media tags (press Enter to skip):"
    fi

    local artist
    local album
    artist=$(prompt_user "Artist (optional):" "" "text")
    album=$(prompt_user "Album (optional):" "" "text")

    echo "$artist" > "$output_file"
    echo "$album" >> "$output_file"
}

# 9. Output Path
get_output_path() {
    local folder="$1"
    local album="$2"
    local output_file="$3"

    # Default filename
    local default_name="combined_output.m4a"
    if [ -n "$album" ]; then
        default_name="${album}.m4a"
    fi

    local default_path="$folder/$default_name"

    local output_path
    output_path=$(prompt_user "Output file path:" "$default_path" "text")

    if [ -z "$output_path" ]; then
        output_path="$default_path"
    fi

    # Check if file exists
    while [ -f "$output_path" ]; do
        # File exists, ask to overwrite
        if prompt_user "File exists: $(basename "$output_path")\n\nOverwrite?" "" "confirm" 2>/dev/null; then
            break
        else
            # User declined overwrite, ask for new path
            output_path=$(prompt_user "Enter new output path:" "" "text")
            if [ -z "$output_path" ]; then
                error_exit "No output path provided"
            fi
        fi
    done

    echo "$output_path" > "$output_file"
}

# 10. Final Assembly
assemble_final() {
    local combined_audio="$1"
    local metadata_file="$2"
    local output_path="$3"
    local artist="$4"
    local album="$5"

    info "Creating final chaptered M4A file..."

    # Build ffmpeg command with dynamic metadata
    local -a ffmpeg_args=(
        -nostdin
        -i "$combined_audio"
        -i "$metadata_file"
        -map_metadata 1
        -c copy
    )

    if [ -n "$artist" ]; then
        ffmpeg_args+=(-metadata "artist=$artist")
    fi
    if [ -n "$album" ]; then
        ffmpeg_args+=(-metadata "album=$album")
    fi

    ffmpeg_args+=("$output_path")
    ffmpeg_args+=(-y -loglevel error)

    ffmpeg "${ffmpeg_args[@]}"

    success "✓ Success! Output saved to: $output_path"
}

# Main execution
main() {
    check_dependencies

    local folder=$(validate_input "$@")
    local file_list=$(discover_files "$folder")

    local prefix_pattern=$(get_prefix_pattern)
    preview_chapter_titles "$file_list" "$prefix_pattern"

    # Get all user input upfront before processing
    local tags_file="$TEMP_DIR/tags.txt"
    get_metadata_tags "$tags_file"
    local artist=$(sed -n '1p' "$tags_file")
    local album=$(sed -n '2p' "$tags_file")

    local output_path_file="$TEMP_DIR/output_path.txt"
    get_output_path "$folder" "$album" "$output_path_file"
    local output_path=$(cat "$output_path_file")

    # Show processing notification (non-interactive only)
    if [ "$INTERACTIVE" = false ]; then
        osascript -e 'display notification "Converting MP4s to chaptered M4A..." with title "Processing Started"' >/dev/null 2>&1 &
    fi

    # Now process files without interruption
    local extracted_list=$(extract_audio "$file_list")

    # Check if any files were extracted
    if [ ! -s "$extracted_list" ]; then
        error_exit "No audio files were successfully extracted"
    fi

    local metadata_file=$(generate_chapters "$file_list" "$extracted_list" "$prefix_pattern")
    local combined_audio=$(concatenate_audio "$extracted_list")

    assemble_final "$combined_audio" "$metadata_file" "$output_path" "$artist" "$album"

    # Show completion notification (non-interactive only)
    if [ "$INTERACTIVE" = false ]; then
        local filename=$(basename "$output_path")
        osascript -e "display notification \"File saved: $filename\" with title \"Conversion Complete\"" >/dev/null 2>&1
    fi
}

main "$@"
