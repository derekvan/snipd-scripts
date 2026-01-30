# Media to Chaptered M4A Converter

Convert a folder of media files (MP4, MP3, M4A) into a single chaptered M4A audio file with automatic chapter markers and metadata. Perfect for creating audiobook-style files from video courses, lectures, or podcast recordings.

## Features

- **Multi-Format Support**: Process MP4, MP3, and M4A files from a single folder
- **Automatic Chapter Creation**: Each file becomes a chapter with its filename as the title
- **Smart File Type Detection**: Auto-detects file types; prompts when multiple types are present
- **Smart Sorting**: Handles natural number sorting (Session 1 before Session 10)
- **Flexible Chapter Naming**: Strip common prefixes from chapter titles
- **Audio Optimization**: Detects AAC audio and copies without re-encoding for speed
- **Metadata Support**: Add artist and album information
- **Dual Mode**: Works in terminal or as an Alfred Universal Action
- **Safe Defaults**: Prevents accidental overwrites with confirmation prompts

## Requirements

- macOS (uses AppleScript dialogs for Alfred mode)
- [ffmpeg](https://ffmpeg.org/) and ffprobe (included with ffmpeg)
- [Homebrew](https://brew.sh/) (recommended for installing ffmpeg)

## Installation

### 1. Install ffmpeg

```bash
brew install ffmpeg
```

### 2. Download the Script

```bash
git clone https://github.com/yourusername/mp4-to-chaptered-m4a.git
cd mp4-to-chaptered-m4a
chmod +x mp4_to_chaptered_m4a.sh
```

### 3. (Optional) Set up Alfred Workflow

See [Alfred Setup Guide](#alfred-workflow-setup) below.

## Usage

### Terminal Usage

```bash
./mp4_to_chaptered_m4a.sh /path/to/folder/with/media
```

The script will guide you through:

1. **File Type Selection** (if multiple types present): Choose which file types to process (MP4, MP3, M4A, or all)
2. **Prefix Pattern** (optional): Strip common prefixes from chapter titles
   - Example: `"Session 1 - "` → removes "Session N - " from all titles
3. **Chapter Preview**: Review generated chapter titles before proceeding
4. **Metadata Tags**: Add artist and album (optional)
5. **Output Path**: Choose where to save the final M4A file

### Example Terminal Session

```bash
$ ./mp4_to_chaptered_m4a.sh ~/Downloads/Course

Found 3 MP4 file(s):
  [1] Session 1 - Introduction.mp4
  [2] Session 2 - Core Concepts.mp4
  [3] Session 3 - Advanced Topics.mp4

Strip a prefix from chapter titles? Give an example (e.g., "Session 1 - ") or leave blank to skip:
> Session 1 -

Chapter title preview:

Chapter 1: "Introduction"
Chapter 2: "Core Concepts"
Chapter 3: "Advanced Topics"

Proceed with these titles? [Y/n]: y

Artist (optional): Jane Doe
Album (optional): Complete Course 2025
Output file path: [~/Downloads/Course/Complete Course 2025.m4a]

Processing input files...
  [1/3] Processing: Session 1 - Introduction.mp4 (mp4/aac, copy)... ✓
  [2/3] Processing: Session 2 - Core Concepts.mp4 (mp4/aac, copy)... ✓
  [3/3] Processing: Session 3 - Advanced Topics.mp4 (mp4/aac, copy)... ✓

Generating chapter metadata...
  Chapter 1: "Introduction" (00:00:00 - 00:15:23)
  Chapter 2: "Core Concepts" (00:15:23 - 00:32:45)
  Chapter 3: "Advanced Topics" (00:32:45 - 00:51:12)

Concatenating audio files...
✓ Concatenation complete

Creating final chaptered M4A file...
✓ Success! Output saved to: ~/Downloads/Course/Complete Course 2025.m4a
```

## Alfred Workflow Setup

For seamless integration with macOS Finder, set up an Alfred Universal Action to convert folders with a keyboard shortcut.

### Prerequisites

- [Alfred Powerpack](https://www.alfredapp.com/powerpack/) (required for workflows)

### Setup Instructions

1. **Open Alfred Preferences**
   - Press `⌘,` or click Alfred menu bar icon → Preferences

2. **Create New Workflow**
   - Go to **Workflows** tab
   - Click `+` (bottom left) → **Blank Workflow**
   - Name: "MP4 to Chaptered M4A"
   - Description: "Convert MP4 videos to single chaptered M4A audio file"
   - Click **Create**

3. **Add Universal Action**
   - Right-click canvas → **Inputs** → **Universal Action**
   - Types: Check **Folders** only
   - Argument: "Selection in macOS"

4. **Add Run Script**
   - Right-click canvas → **Actions** → **Run Script**
   - Language: `/bin/bash`
   - With input as: **argv**
   - Script:
   ```bash
   /path/to/mp4_to_chaptered_m4a.sh "$1"
   ```
   *(Replace `/path/to/` with the actual script location)*

5. **Connect Nodes**
   - Drag from Universal Action output to Run Script input

6. **Test**
   - Select a folder with MP4 files in Finder
   - Press `⌘⌥\` (or your Universal Action hotkey)
   - Type "MP4" → Select workflow
   - Complete dialogs → Watch for completion notification

### Alfred Mode Features

- **Native macOS Dialogs**: All prompts use system dialogs
- **Notifications**: Progress and completion alerts
- **No Terminal Required**: Entire workflow in GUI

## How It Works

1. **File Type Detection**: Scans folder for MP4, MP3, and M4A files; prompts if multiple types found
2. **Discovery**: Finds all selected media files and sorts them naturally by number
3. **Audio Processing**:
   - MP4: Extracts audio (copies AAC, re-encodes others to AAC 192kbps)
   - M4A: Copies AAC, re-encodes non-AAC to AAC 192kbps
   - MP3: Re-encodes to AAC 192kbps for M4A container compatibility
4. **Chapter Generation**: Creates FFMETADATA with timestamps for each file
5. **Concatenation**: Combines audio files into single stream
6. **Final Assembly**: Merges audio with chapter metadata and tags

## File Naming

The script uses filenames as chapter titles with optional prefix stripping:

| Filename | Without Prefix | With "Session N - " Stripped |
|----------|----------------|------------------------------|
| `Session 1 - Introduction.mp4` | "Session 1 - Introduction" | "Introduction" |
| `01_Getting_Started.mp4` | "01_Getting_Started" | "01_Getting_Started" |
| `Chapter 10 Advanced.mp4` | "Chapter 10 Advanced" | "Advanced" *(if using "Chapter N ")* |

**Tip**: Rename files before conversion if you want specific chapter titles.

## Troubleshooting

### "ffmpeg not found" Error

**Solution**: Install ffmpeg via Homebrew
```bash
brew install ffmpeg
```

Verify installation:
```bash
ffmpeg -version
ffprobe -version
```

### "No supported media files (MP4, MP3, M4A) found" Error

**Cause**: Script only searches the top level of the folder (not subdirectories)

**Solution**:
- Move all media files to a single folder
- Or run the script multiple times for each subfolder

### Files Not in Expected Order

**Cause**: Filenames don't contain numbers or use inconsistent numbering

**Solution**: Rename files with leading numbers:
```bash
# Bad (alphabetical sorting)
Episode A.mp4
Episode B.mp4

# Good (natural number sorting)
01 - Episode A.mp4
02 - Episode B.mp4
```

### Alfred Dialogs Don't Appear

**Solution**: Grant Accessibility permissions
1. System Settings → Privacy & Security → Accessibility
2. Add and enable Alfred

### Script Crashes on Special Characters

**Solution**: The script escapes special characters, but if issues persist:
- Avoid `=`, `;`, `#`, `\` in filenames
- Remove quotes from filenames

### Large Files Take Forever

**Explanation**: The script copies AAC audio without re-encoding (fast), but non-AAC audio must be re-encoded (slow)

**Speed Up**:
- Use source videos with AAC audio
- Or accept longer processing time for higher-quality re-encoding

## Advanced Usage

### Custom Output Directory

```bash
./mp4_to_chaptered_m4a.sh ~/Videos/Course
# At output prompt: ~/Desktop/Course.m4a
```

### Skip Metadata Tags

Just press Enter when prompted for Artist and Album to skip adding metadata.

### Automated/Scripted Usage

For automation, you can pre-answer prompts using `expect` or heredoc input:
```bash
# Example with defaults
echo -e "\n\n\n\n" | ./mp4_to_chaptered_m4a.sh ~/Videos/Course
```

Note: This bypasses the chapter preview confirmation, so verify files are correctly sorted first.

## Technical Details

- **Chapter Format**: FFMETADATA1 with millisecond precision
- **Audio Codec**: AAC (copied if source is AAC, otherwise re-encoded at 192kbps)
- **Container**: M4A (MPEG-4 Audio)
- **Metadata**: Supports standard ID3 tags (artist, album, chapters)

## Contributing

Contributions welcome! Please:

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/improvement`)
3. Test thoroughly on macOS
4. Submit a pull request

## License

MIT License - feel free to use, modify, and distribute.

## Acknowledgments

- Built with [ffmpeg](https://ffmpeg.org/)
- Inspired by the need to convert video courses into audiobook format
- Alfred workflow pattern from [Alfred documentation](https://www.alfredapp.com/help/workflows/)

## Changelog

### v1.1.0 (2026-01-30)
- Added support for MP3 and M4A input files
- Smart file type detection with automatic selection for single-type folders
- Interactive file type selection when multiple types are present
- Optimized audio processing based on input format

### v1.0.0 (2025-01-30)
- Initial release
- Terminal and Alfred modes
- Automatic chapter generation
- Prefix stripping
- Metadata support
- Natural number sorting
