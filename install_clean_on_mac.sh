#!/bin/bash
set -euo pipefail

TARGET="/Volumes/external/LikeDo"
SOURCE="$(cd "$(dirname "$0")" && pwd)"

if [[ "$(uname -s)" != "Darwin" ]]; then
  echo "This installer is intended for macOS."
  exit 1
fi
if [[ ! -d "/Volumes/external" ]]; then
  echo "The expected external volume /Volumes/external is not mounted. Nothing was deleted."
  exit 1
fi
printf '\nThis will permanently delete the existing directory:\n  %s\nNo backup will be created.\n' "$TARGET"
printf 'Type DELETE to continue: '
read -r CONFIRM
if [[ "$CONFIRM" != "DELETE" ]]; then
  echo "Cancelled. Nothing was deleted."
  exit 0
fi
rm -rf "$TARGET"
mkdir -p "$TARGET"
rsync -a --exclude='.DS_Store' "$SOURCE/" "$TARGET/"
cd "$TARGET"
flutter create --platforms=android,ios --org com.example .
flutter pub get
printf '\nClean LikeDo Flutter project created at %s\n' "$TARGET"
printf 'Next: configure SUPABASE_URL and SUPABASE_PUBLISHABLE_KEY using --dart-define.\n'
