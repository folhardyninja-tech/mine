# Voxtrona Music (YT Music Liquid Glass v2 · iOS 26/27)

Port & redesign YouTube Music bergaya **Liquid Glass** untuk iOS 26+ (iOS 27 ready), dengan dukungan **Spatial Audio DSP (`AVAudioEngine`)**, **Lossless Addon Resolver (FLAC/ALAC/WAV) + Dolby OptiView**, dan fallback otomatis ke YouTube Music AAC.

## Yang Diperbaiki & Ditambahkan di v2
1. **Koneksi YouTube Music (`InnerTubeClient.swift`)**:
   - Auto-fetch `visitorData` dari `music.youtube.com/sw.js_data` + header `X-Goog-Visitor-Id` & `X-Goog-Api-Format-Version: 1`
   - Perhitungan otomatis `Authorization: SAPISIDHASH` (CryptoKit SHA-1) saat cookie diset
   - Parser lengkap untuk `musicTwoRowItemRenderer`, `musicResponsiveListItemRenderer`, `musicCardShelfRenderer`, `playlistPanelVideoRenderer`, dan chip mood/genre
   - Error banner jelas + tombol **Test Connection** di Settings
2. **Desain Liquid Glass ala YouTube Music iOS**:
   - Menghilangkan pil kosong di atas tab bar via `.tabViewBottomAccessory(isEnabled: audio.currentTrack != nil)`
   - Header `Music`, chip mood/genre, Quick Picks, carousel album/playlist/artist + halaman `CollectionDetailView`
   - `FullPlayerView` dengan switcher kaca **Song / Lyrics / Up Next** + badge format & Spatial interaktif
3. **Lossless Streaming + Audio Quality**:
   - Pilihan kualitas: `Medium (128 kbps AAC)`, `Lossless with Dolby OptiView`, `High (YT Premium 256 kbps AAC)`, `Auto`, `Low`
   - `LosslessAddonService` untuk menarik stream FLAC/ALAC/WAV dari server addon milikmu sendiri (HTTPS maupun HTTP LAN), dengan fallback otomatis ke AAC YouTube Music & badge codec jujur
4. **Spatial Audio DSP Aktif Saat Streaming**:
   - 7 profil: `Dolby Atmos`, `Dolby Resonance`, `DIRAC LIVE`, `dts:X Ultra`, `Meridian`, `THX`, `Personal HRTF` (slider lebar kepala)
   - `StreamCacheManager` auto-buffer lagu ke cache lokal sementara agar `AVAudioEngine` (10-band EQ + voicing + early-reflection binaural delay + virtual room reverb + DynamicsProcessor limiter anti-distorsi bass) berjalan langsung saat streaming
5. **Fix Build**:
   - `nonisolated static var downloadsDirectory` & `streamCacheDirectory` di `PersistenceStore`
   - `NSAllowsLocalNetworking: true` di `Info.plist`

## Cara Build Unsigned IPA via GitHub Actions
1. Ekstrak ZIP ini lalu push seluruh isinya ke repository GitHub (timpa file lama di branch `main`).
2. Jalankan workflow **Build Unsigned IPA** di tab **Actions** (otomatis jalan pada `push` ke `main` atau manual via `workflow_dispatch`).
3. Download artifact `VoxtronaMusic-iOS-v2-IPA`, ekstrak `.zip`-nya sekali untuk mengambil `VoxtronaMusic-LiquidGlass-v2-unsigned.ipa`, lalu sign & install lewat **KSign**.
