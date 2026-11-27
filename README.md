# Crop Tool – iOS

Original APK ka `index.html` bina change ke bundled hai. `Shim.swift` Android bridge ko iOS par replace karta hai.

## .ipa kaise banayein (Mac ke bina) – GitHub Actions
1. GitHub par naya repo banayein aur is folder ki saari files push karein.
2. Repo > Actions > "Build unsigned IPA" > Run workflow.
3. Complete hone par Artifacts se `CropTool-ipa` download karein (andar `CropTool.ipa`).
4. iPhone par install: AltStore / Sideloadly (free Apple ID se sign hota hai, 7 din valid) ya paid Developer account se.

## Mac par
```
brew install xcodegen
xcodegen generate
open CropTool.xcodeproj   # Signing set karke Run / Archive
```
