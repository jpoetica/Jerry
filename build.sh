set -eu
app="$HOME/Applications/Jerry.app/Contents"
cd "$(dirname "$0")"
mkdir -p "$app/MacOS" "$app/Resources"
swiftc -j 5 -O Scenes.swift Native.swift Journal.swift Prism.swift Stage.swift Live.swift Effects.swift Articulation.swift Attention.swift Room.swift Finish.swift Playground.swift WindowShare.swift Music.swift -o "$app/MacOS/Jerry"
mkdir -p "$app/Resources/Arcade"
cp Arcade/{index.html,play.js,chess.js,chess-LICENSE.txt,style.css} "$app/Resources/Arcade/"
cp Jerry.txt Prism.metal Jerry.png "$app/Resources/"
cat > "$app/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<plist version="1.0"><dict>
<key>CFBundleIdentifier</key><string>local.companion.Jerry</string>
<key>CFBundleName</key><string>Jerry</string>
<key>CFBundleExecutable</key><string>Jerry</string>
<key>CFBundlePackageType</key><string>APPL</string>

<key>CFBundleVersion</key><string>14.0</string>
<key>CFBundleShortVersionString</key><string>14.0</string>
<key>NSCameraUsageDescription</key><string>לחיצה על מצלמה מאפשרת לדמות לעקוב אחרי תנועות הראש. המעקב מקומי. שיתוף תמונות עם OpenAI דורש הפעלה נפרדת. לחיצה נוספת מכבה את המצלמה.</string>
<key>NSMicrophoneUsageDescription</key><string>בשיחה חיה השמע נשלח ל־OpenAI עד לניתוק. בהודעה קולית התמלול מקומי והטקסט נשלח לעוזר ולשיחת Codex.</string>
</dict></plist>
PLIST
xattr -cr "$app"
codesign --force --sign - "$HOME/Applications/Jerry.app"
