# Installing into the Mac project path

The archive is a new source scaffold. It has not been copied to the user's Mac by this execution environment.

To replace `/Volumes/external/LikeDo` without retaining the old client, run `./install_clean_on_mac.sh` from the extracted archive on the Mac. The script:

1. Verifies macOS and that `/Volumes/external` is mounted.
2. Displays the exact target path and creates no backup.
3. Requires typing `DELETE` before removal.
4. Copies this clean scaffold into the target.
5. Runs `flutter create --platforms=android,ios --org com.example .` and `flutter pub get`.

This is intentionally destructive. Do not run it if the external drive or target path is not the intended one.
