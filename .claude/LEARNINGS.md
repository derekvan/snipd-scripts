# LEARNINGS.md

## 🔥 Critical Patterns (Quick Reference)

| Category | Pattern | Signpost |
|----------|---------|----------|
| FFmpeg | FFMETADATA escaping | ALWAYS escape =, ;, #, \ in chapter titles |
| FFmpeg | stdin conflicts | ALWAYS use -nostdin flag when script reads stdin |
| Bash | Spaces in filenames | ALWAYS quote variables, use -print0 with find |
| Bash | read -p with pipes | NEVER use read -p with piped input, use plain read |
| Bash | Empty defaults | DON'T error on empty default values; let caller validate |
| Bash | Numeric sorting | Use Perl for natural sort (Session 10 after Session 2) |
| macOS | Bash version | AVOID mapfile (bash 3.2), use while IFS= read -r |
| macOS | BSD sort | NO -V flag; use Perl for numeric sort of filenames |

## 🆕 Recent Fixes (Last 5 Days)

### 2026-01-30 - Empty artist/album crashing non-interactive mode
**Issue**: `prompt_user` killed script when both result and default were empty, but optional fields (artist, album) legitimately have `""` as default
**Fix**: Removed `if [ -z "$result" ] && [ -z "$default" ]; then error_exit` guard — caller validates if empty is invalid
**Signpost**: DON'T validate empty values in reusable functions; let caller decide what's valid for their context

### 2026-01-30 - MP4 to Chaptered M4A Script
**Issue**: Bash script for MP4→M4A conversion with chapters, stdin handling, and metadata
**Fix**: Redirect info/success/warning to stderr; use plain `read` not `read -p` for piped input; use `sed -E` for extended regex
**Signpost**: NEVER use `read -p` with piped stdin (returns empty); ALWAYS redirect UI output to stderr in functions that return values via stdout
