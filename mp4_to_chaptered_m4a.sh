#!/bin/bash

# mp4_to_chaptered_m4a.sh
# Converts a folder of media files (MP4, MP3, M4A) to a single chaptered M4A audio file

set -euo pipefail

# Add PATH for Homebrew (Alfred runs with minimal PATH)
export PATH="/opt/homebrew/bin:/usr/local/bin:$PATH"

# Global variables
declare -a SELECTED_EXTENSIONS
FOLDER=""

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

# Strip any media extension (.mp4, .mp3, .m4a) from filename
strip_media_extension() {
    local filename="$1"
    echo "${filename%.*}"
}

# Universal prompt function that works in both terminal and non-interactive (Alfred) modes
# Usage: prompt_user <message> <default_value> <type>
# Types: "text" (returns user input), "confirm" (returns 0 for OK, exits on Cancel),
#        "choice" (returns selected number, default contains pipe-delimited options)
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
        elif [ "$type" = "choice" ]; then
            # Present numbered options
            echo "$message" >&2
            IFS='|' read -ra options <<< "$default"
            local i=1
            for option in "${options[@]}"; do
                echo "  [$i] $option" >&2
                ((i++))
            done
            echo -n "Select option [1-${#options[@]}] (default 1): " >&2
            local response
            read response
            if [ -z "$response" ]; then
                echo "1"
            else
                echo "$response"
            fi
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
        elif [ "$type" = "choice" ]; then
            # Show choice list
            IFS='|' read -ra options <<< "$default"
            local applescript_list=""
            for option in "${options[@]}"; do
                if [ -n "$applescript_list" ]; then
                    applescript_list+=", "
                fi
                local escaped_option=$(escape_for_applescript "$option")
                applescript_list+="\"$escaped_option\""
            done
            local selected
            selected=$(osascript -e "item 1 of (choose from list {$applescript_list} with prompt \"$escaped_msg\" default items {\"${options[0]}\"} without multiple selections allowed)" 2>/dev/null || echo "")
            if [ -z "$selected" ] || [ "$selected" = "false" ]; then
                error_exit "No selection made"
            fi
            # Find index of selected option
            local index=1
            for option in "${options[@]}"; do
                if [ "$option" = "$selected" ]; then
                    echo "$index"
                    return
                fi
                ((index++))
            done
            echo "1"
        else
            # text type - show input dialog
            local result
            result=$(osascript -e "text returned of (display dialog \"$escaped_msg\" default answer \"$escaped_default\")" 2>/dev/null || echo "")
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

# 2a. File Type Detection
# Sets global SELECTED_EXTENSIONS array
detect_file_types() {
    local folder="$1"

    # Count each file type (case-insensitive)
    local mp4_count=$(find "$folder" -maxdepth 1 -type f -iname "*.mp4" | wc -l | tr -d ' ')
    local mp3_count=$(find "$folder" -maxdepth 1 -type f -iname "*.mp3" | wc -l | tr -d ' ')
    local m4a_count=$(find "$folder" -maxdepth 1 -type f -iname "*.m4a" | wc -l | tr -d ' ')

    local total=$((mp4_count + mp3_count + m4a_count))

    if [ "$total" -eq 0 ]; then
        error_exit "No supported media files (MP4, MP3, M4A) found in: $folder"
    fi

    # Count how many types are present
    local types_present=0
    [ "$mp4_count" -gt 0 ] && ((types_present++))
    [ "$mp3_count" -gt 0 ] && ((types_present++))
    [ "$m4a_count" -gt 0 ] && ((types_present++))

    # If only one type, auto-select it
    if [ "$types_present" -eq 1 ]; then
        if [ "$mp4_count" -gt 0 ]; then
            SELECTED_EXTENSIONS=("mp4")
            info "Found $mp4_count MP4 file(s)"
        elif [ "$mp3_count" -gt 0 ]; then
            SELECTED_EXTENSIONS=("mp3")
            info "Found $mp3_count MP3 file(s)"
        else
            SELECTED_EXTENSIONS=("m4a")
            info "Found $m4a_count M4A file(s)"
        fi
    else
        # Multiple types found - prompt user
        local options=""
        local option_map=()

        if [ "$mp4_count" -gt 0 ]; then
            options+="MP4 only ($mp4_count files)|"
            option_map+=("mp4")
        fi
        if [ "$mp3_count" -gt 0 ]; then
            options+="MP3 only ($mp3_count files)|"
            option_map+=("mp3")
        fi
        if [ "$m4a_count" -gt 0 ]; then
            options+="M4A only ($m4a_count files)|"
            option_map+=("m4a")
        fi
        options+="All files ($total files)"
        option_map+=("all")

        # Remove trailing pipe
        options="${options%|}"

        local selection
        selection=$(prompt_user "Multiple file types found. Which would you like to process?" "$options" "choice")

        # Map selection to extensions
        local selected_idx=$((selection - 1))
        local selected_type="${option_map[$selected_idx]}"

        if [ "$selected_type" = "all" ]; then
            SELECTED_EXTENSIONS=()
            [ "$mp4_count" -gt 0 ] && SELECTED_EXTENSIONS+=("mp4")
            [ "$mp3_count" -gt 0 ] && SELECTED_EXTENSIONS+=("mp3")
            [ "$m4a_count" -gt 0 ] && SELECTED_EXTENSIONS+=("m4a")
        else
            SELECTED_EXTENSIONS=("$selected_type")
        fi
    fi
}

# 2b. Input Validation
# Sets global FOLDER variable
validate_input() {
    if [ $# -eq 0 ]; then
        error_exit "Usage: $0 <folder_path>\nDrag and drop a folder onto this script or provide path as argument."
    fi

    FOLDER="$1"
    if [ ! -d "$FOLDER" ]; then
        error_exit "Folder not found: $FOLDER"
    fi

    # Detect and select file types (sets SELECTED_EXTENSIONS global)
    detect_file_types "$FOLDER"
}

# 3. File Discovery & Sorting
discover_files() {
    local folder="$1"
    local file_list="$TEMP_DIR/file_list.txt"

    # Build find predicates dynamically from SELECTED_EXTENSIONS
    if [ "${#SELECTED_EXTENSIONS[@]}" -eq 0 ]; then
        error_exit "No file types selected"
    fi

    local find_predicates=""
    for ext in "${SELECTED_EXTENSIONS[@]}"; do
        if [ -n "$find_predicates" ]; then
            find_predicates+=" -o "
        fi
        find_predicates+="-iname \"*.$ext\""
    done

    # Find files, sort naturally by number (handles "Session 1" before "Session 10")
    eval "find \"$folder\" -maxdepth 1 -type f \\( $find_predicates \\) -print0" | \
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

    # Build file type description
    local type_desc=""
    if [ "${#SELECTED_EXTENSIONS[@]}" -eq 1 ]; then
        type_desc=$(echo "${SELECTED_EXTENSIONS[0]}" | tr '[:lower:]' '[:upper:]')
    else
        type_desc="media"
    fi

    info "\nFound $count $type_desc file(s):"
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
    local file_list="$1"
    local first_file first_basename prompt_text

    # Extract first filename (sans extension) to show as context
    first_file=$(head -n 1 "$file_list")
    first_basename=$(basename "$first_file")
    first_basename="${first_basename%.*}"  # Remove extension

    # Build prompt with first filename shown
    prompt_text="First file: \"$first_basename\"\nStrip a prefix from chapter titles? Give an example (e.g., \"Session 1 - \") or leave blank to skip:"

    local example_prefix
    example_prefix=$(prompt_user "$prompt_text" "" "text")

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
            local basename=$(strip_media_extension "$(basename "$file")")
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
            local basename=$(strip_media_extension "$(basename "$file")")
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

    info "\nProcessing input files..."

    local total=$(wc -l < "$file_list" | tr -d ' ')
    local current=1
    local extracted_list="$TEMP_DIR/extracted_list.txt"
    > "$extracted_list"

    while IFS= read -r input_file; do
        local output_file="$audio_dir/${current}_audio.m4a"

        # Detect file extension
        local ext="${input_file##*.}"
        ext=$(echo "$ext" | tr '[:upper:]' '[:lower:]') # Convert to lowercase

        # Detect audio codec
        local codec=$(ffprobe -v error -select_streams a:0 -show_entries stream=codec_name -of default=noprint_wrappers=1:nokey=1 "$input_file" 2>/dev/null || echo "")

        if [ -z "$codec" ]; then
            warning "  [$current/$total] Skipping (no audio): $(basename "$input_file")"
            ((current++))
            continue
        fi

        # Process based on file type
        if [ "$ext" = "mp4" ]; then
            # MP4: Strip video, copy or re-encode audio
            if [ "$codec" = "aac" ]; then
                echo -n "  [$current/$total] Processing: $(basename "$input_file") (mp4/aac, copy)... " >&2
                ffmpeg -nostdin -i "$input_file" -vn -c:a copy "$output_file" -y -loglevel error
            else
                echo -n "  [$current/$total] Processing: $(basename "$input_file") (mp4/$codec, re-encode)... " >&2
                ffmpeg -nostdin -i "$input_file" -vn -c:a aac -b:a 192k "$output_file" -y -loglevel error
            fi
        elif [ "$ext" = "m4a" ]; then
            # M4A: Copy if AAC, re-encode if not
            if [ "$codec" = "aac" ]; then
                echo -n "  [$current/$total] Processing: $(basename "$input_file") (m4a/aac, copy)... " >&2
                ffmpeg -nostdin -i "$input_file" -c:a copy "$output_file" -y -loglevel error
            else
                echo -n "  [$current/$total] Processing: $(basename "$input_file") (m4a/$codec, re-encode)... " >&2
                ffmpeg -nostdin -i "$input_file" -c:a aac -b:a 192k "$output_file" -y -loglevel error
            fi
        elif [ "$ext" = "mp3" ]; then
            # MP3: Always re-encode to AAC for M4A container compatibility
            echo -n "  [$current/$total] Processing: $(basename "$input_file") (mp3, re-encode)... " >&2
            ffmpeg -nostdin -i "$input_file" -c:a aac -b:a 192k "$output_file" -y -loglevel error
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
        local basename=$(strip_media_extension "$(basename "$original_file")")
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

    validate_input "$@"
    local file_list=$(discover_files "$FOLDER")

    local prefix_pattern=$(get_prefix_pattern "$file_list")
    preview_chapter_titles "$file_list" "$prefix_pattern"

    # Get all user input upfront before processing
    local tags_file="$TEMP_DIR/tags.txt"
    get_metadata_tags "$tags_file"
    local artist=$(sed -n '1p' "$tags_file")
    local album=$(sed -n '2p' "$tags_file")

    local output_path_file="$TEMP_DIR/output_path.txt"
    get_output_path "$FOLDER" "$album" "$output_path_file"
    local output_path=$(cat "$output_path_file")

    # Show processing notification (non-interactive only)
    if [ "$INTERACTIVE" = false ]; then
        osascript -e 'display notification "Converting files to chaptered M4A..." with title "Processing Started"' >/dev/null 2>&1 &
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
