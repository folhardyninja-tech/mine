# Voxtrona Music iOS (SwiftUI + Liquid Glass)

Native iOS 26+ SwiftUI port of **Voxtrona Music v5.2.7058** (`com.voxtrona.music`).

## Build unsigned `.ipa` via GitHub Actions
1. Extract this archive into the root of an empty GitHub repository so `.github/workflows/build-ipa.yml`, `project.yml`, `Info.plist`, `Sources/`, and `Resources/` sit at the top level.
2. Push via `git` or GitHub Desktop (the GitHub web uploader skips hidden `.github/` directories).
3. Open **Actions → Build Unsigned IPA → Run workflow**.
4. Download the `VoxtronaMusic-iOS-IPA` artifact containing `VoxtronaMusic-5.2.7058-unsigned.ipa` and sign/sideload with your signing tool.

## Included from APK
- `AppIcon` + 7 alternate icons (`IconClassic`, `IconClear`, `IconCyan`, `IconEmber`, `IconMidnight`, `IconSilver`, `IconViolet`) as opaque 1024×1024 RGB PNGs.
- `voxtrona_logo`, `landing_hero`, and 10 collab pack covers (`collab_cover_*.jpg`).
- Fonts: `Inter` (`Inter-Regular/Medium/SemiBold/Bold`) and `Poppins` (`FzPoppins-Regular/Medium/Bold`).
- Lottie JSON references under `Resources/Animations/`.
- YouTube JS challenge solver (`Resources/nsigsolver/`) + `po_token.html`.

## Technical Notes & `// FILL:` Hooks
- **iOS 26 SDK Required:** Uses native Liquid Glass APIs (`.glassEffect`, `GlassEffectContainer`, `.tabViewBottomAccessory`, `.tabBarMinimizeBehavior(.onScrollDown)`, `Tab(role: .search)`, `.backgroundExtensionEffect()`, `.scrollEdgeEffectStyle(.soft, for: .top)`, `.buttonStyle(.glass)`).
- **Audio DSP:** Downloaded & local files run through `AVAudioEngine` (10-band EQ, Warmth shelf, Reverb, Speed/Pitch). Remote HTTPS/HLS streams play via `AVPlayer` (iOS does not expose raw PCM taps on compressed remote `AVPlayer` items). Synthesized Ambient Soundscapes (Rain, Vinyl, Wind) run on a separate `AVAudioEngine` and work with both local and remote playback.
- **`// FILL:` markers:**
  - `InnerTubeClient.swift`: Optional YouTube Music account cookie / `SAPISIDHASH` header for personal library sync.
  - `LyricsAndSponsorServices.swift`: KuGou hash lookup & YouTube timedtext fallback (LRCLIB + SimpMusic work directly).
  - `PlaylistImporterService.swift`: Public Spotify/Apple Music metadata scraping & track matching is implemented; Spotify partner token auth is optional.
- **Verification:** Not compiled on Xcode in this Linux sandbox; run GitHub Actions to verify against your exact Xcode 26 SDK image.
