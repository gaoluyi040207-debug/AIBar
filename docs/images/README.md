# Screenshots

The main README has commented-out slots for these images. Add a file here, then
uncomment its `<img>` tag in `README.md`.

| File | Shows | Suggested size |
| --- | --- | --- |
| `hero.png` | Floating window over another app (e.g. a code editor) | 1440 px wide |
| `floating.png` | Floating window on its own | ~920 px wide |
| `switcher.png` | Bottom bar with several account pills, one active | ~920 px wide |
| `settings.png` | Settings window listing accounts | ~920 px wide |
| `window.png` | A dedicated window with its toolbar | ~920 px wide |

## Taking clean screenshots

Use a separate copy of the app so your real accounts and chats never appear:

```bash
scripts/build.sh
cp -R build/AIBar.app /tmp/AIBarDemo.app
/usr/libexec/PlistBuddy -c "Set :CFBundleIdentifier app.aibar.AIBar.demo" /tmp/AIBarDemo.app/Contents/Info.plist
xattr -cr /tmp/AIBarDemo.app && codesign --force --sign - /tmp/AIBarDemo.app
open /tmp/AIBarDemo.app
```

Press <kbd>⌘⇧4</kbd>, then <kbd>Space</kbd>, then click the window. Check every image
for names, email addresses, avatars and chat content before committing.
