# Android signing

`debug.keystore` is a **debug-only** key (alias `androiddebugkey`, password `android`, the standard Android debug values).
It's committed so that every CI build is signed with the same key. That way a new test APK installs over the old one without uninstalling first.

Never use this key for a Play Store release. Release keys must be created separately and kept out of the repo (GitHub Actions secrets).
