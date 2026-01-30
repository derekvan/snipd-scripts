# Alfred Universal Actions Setup for mp4_to_chaptered_m4a.sh

## What Changed

The script now detects whether it's running in a terminal or non-interactively (like from Alfred). When run from Alfred, all prompts become macOS native dialogs via `osascript`.

## Changes Made

1. **PATH configuration** - Added Homebrew paths for Alfred's minimal environment
2. **Interactive detection** - Checks `[ -t 0 ]` to determine if stdin is a terminal
3. **Helper functions** - Added `escape_for_applescript()` and `prompt_user()`
4. **All prompts updated** - 5 interactive prompts now use `prompt_user()`:
   - Prefix pattern prompt
   - Chapter title confirmation
   - Artist metadata
   - Album metadata
   - Output path (3 prompts total including overwrite)
5. **Error handling** - Shows macOS alerts for errors in non-interactive mode
6. **Notifications** - Shows start/completion notifications when run from Alfred

## Alfred Workflow Setup (Manual Steps)

### 1. Open Alfred Preferences
- Press `⌘,` or click Alfred icon → Preferences

### 2. Create New Workflow
- Go to **Workflows** tab
- Click `+` button (bottom left)
- Select **Blank Workflow**
- Name it "MP4 to Chaptered M4A"
- Add description: "Convert MP4 videos to single chaptered M4A audio file"

### 3. Add Universal Action Trigger
- Right-click in workflow canvas → **Inputs** → **Universal Action**
- Configure:
  - **Keyword**: Leave blank (works via selection)
  - **Types**: Check **Folders** only
  - **Argument**: Set to "Selection in macOS"

### 4. Add Run Script Action
- Right-click in workflow canvas → **Actions** → **Run Script**
- Configure:
  - **Language**: `/bin/bash`
  - **Escaping**: Leave default
  - **with input as argv**: Select this option
  - **Script box**: Enter the following:

```bash
/Users/derekvan/Code/snipd\ scripts/mp4_to_chaptered_m4a.sh "$1"
```

### 5. Connect the Nodes
- Drag from the **Universal Action** output to the **Run Script** input

### 6. Save Workflow
- The workflow is automatically saved when you close preferences

## Testing

### Terminal Test (behavior unchanged)
```bash
cd "/Users/derekvan/Code/snipd scripts"
./mp4_to_chaptered_m4a.sh "/path/to/folder/with/mp4s"
```
Should show terminal prompts exactly as before.

### Non-Interactive Test (simulates Alfred)
```bash
cd "/Users/derekvan/Code/snipd scripts"
echo "" | ./mp4_to_chaptered_m4a.sh "/path/to/folder/with/mp4s"
```
Should show macOS dialogs instead of terminal prompts.

### Alfred Test
1. Navigate to a folder containing MP4 files in Finder
2. Select the folder
3. Press `⌘⌥\` (or your configured Alfred shortcut)
4. Type "MP4" to filter, select "MP4 to Chaptered M4A"
5. Should see dialogs for:
   - Prefix pattern
   - Chapter preview confirmation
   - Artist
   - Album
   - Output path
6. After clicking through, see "Processing Started" notification
7. When complete, see "Conversion Complete" notification

## Dialog Flow in Alfred Mode

1. **Prefix Pattern**: "Strip a prefix from chapter titles? Give an example (e.g., "Session 1 - ") or leave blank to skip:"
2. **Chapter Preview**: Shows all chapter titles with "Proceed with these titles?"
3. **Artist**: "Artist (optional):" (can leave blank)
4. **Album**: "Album (optional):" (can leave blank)
5. **Output Path**: "Output file path:" (defaults to album name or "combined_output.m4a")
6. **If file exists**: "File exists: filename.m4a\n\nOverwrite?" (OK/Cancel)
7. **Processing notification**: "Converting MP4s to chaptered M4A..."
8. **Completion notification**: "File saved: filename.m4a"

## Troubleshooting

### "ffmpeg not found" error
- Ensure Homebrew is installed at `/opt/homebrew` (Apple Silicon) or `/usr/local` (Intel)
- Script automatically adds these to PATH

### Dialogs not appearing
- Check that the script is executable: `chmod +x mp4_to_chaptered_m4a.sh`
- Verify Alfred has Accessibility permissions in System Settings

### Script path issues
- Use absolute path in Alfred workflow: `/Users/derekvan/Code/snipd scripts/mp4_to_chaptered_m4a.sh`
- Escape spaces with backslash: `snipd\ scripts`

### Cancel button doesn't work
- This is expected - Cancel triggers error_exit which shows an error alert
- You can modify this behavior if needed

## Features Preserved

- All terminal functionality unchanged
- Natural sorting (Session 1 before Session 10)
- Automatic audio codec detection (copy AAC, re-encode others)
- Chapter metadata with timestamps
- File overwrite protection
- Comprehensive error handling
