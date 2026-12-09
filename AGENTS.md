# Yoru — project notes for coding agents (Codex, Claude Code)

Same content as CLAUDE.md; keep the two files in step.

Yoru is a personal iOS anime app: a Flutter fork of AniBee
(github.com/sezkc16/anibee) by Toji, renamed and redesigned. The owner
builds it on his own Mac (Apple silicon) and sideloads the unsigned IPA
with Feather. He writes in Croatian; answer in Croatian.

## Build

- Local build (the normal way): `./build_ipa_mac.sh` from the repo root.
  It binds the Go torrent engine (`engine/`, gomobile, skipped when
  `engine/` is unchanged), runs `flutter pub get`, `flutter build ios
  --release --no-codesign`, and zips `Yoru-<version>-unsigned.ipa`.
- Before pulling, run `git checkout -- .`: every build rewrites
  `ios/Runner.xcodeproj/project.pbxproj`, which otherwise blocks `git pull`.
- Flutter 3.47.7, Go from `engine/go.mod`, Xcode + CocoaPods.
- When a build fails with Flutter's generic "Development Team" message,
  the real error is hidden. Run
  `flutter build ios --release --no-codesign -v 2>&1 | grep -iE "error[: ]|\.dart:[0-9]+" | grep -v "^\[" | head -40`.
- `codemagic.yaml` and `.github/workflows/ios.yml` also build, but the
  local Mac build is what the owner uses. Commits carry `[skip ci]`.
- Bump `version:` in `pubspec.yaml` for every release (the IPA name and
  the in-app update check use it).

## App identity

- Name Yoru, bundle ID `com.filipkos.yoru`, crescent-moon icon. It
  installs beside the original AniBee. The `anibee://` login callback
  and AniBee backup format are kept on purpose.
- Update check and remote logo point at `filipkos4/Yoru`.

## Design (approved by the owner)

- 3.0.0 Apple TV style: true black page, neutral white chrome (default
  accent `White` in `kAccentOptions`; other accents still selectable),
  system SF font, rounded corners (`AppRadius`), pill Play buttons,
  frosted bottom bar, and pages that glow in the poster's colour
  (`lib/widgets/poster_tint.dart`: `PosterTint`, `PosterGlow`; hero art
  fades out with a ShaderMask so the glow shows through).
- Mockups live in a Claude Design canvas ("AniBee redizajn"); the app
  should match it. Icons come from `lib/widgets/line_icon.dart`
  (`YoruIcons`, SVG paths copied from the mockups).
- Bottom navigation is a full-width bar (`GlassNavBar._buildBar`).
- Home: full-bleed hero, Continue Watching, My List, Top 10 today, Airing
  today, Trending, Because you watched…, Popular, genre tiles, Top Rated,
  Newest, Airing Soon, Movies — live from AniList
  (`AniListService.fetchBrowse / fetchRecommendations / fetchSchedule`),
  bundled `mockCatalogue()` as offline fallback.
- Episodes default to thumbnail cards; long series page through ranges.
- Long-press an episode (card or grid cell) → Play / Mark as watched /
  Mark as unwatched / download. Manual "unwatched" lives in
  `SettingsStore.unwatchedEpisodes` and beats every inferred watched state.

## Language

- `lib/l10n.dart`: Settings → Language (Automatic / Hrvatski / English).
  Strings are keyed by their English text: wrap UI text in `t('…')` or
  `tr('…')` and add the Croatian to `_hr`. Never inside a `const`
  context (const widgets, `static const` lists): drop the `const` or
  translate at display time. Duplicate map keys break the build.

## Fixes worth knowing

- Subtitles: the track picked in the player's Subtitles panel is
  remembered by label (`SettingsStore.subtitleMemory`, 'off' = off) and
  applied to every next episode before the Settings language
  (`rememberedSubtitleTrack` in `lib/player/trailer_player.dart`).

- Audio: every episode load resets the audio track to Auto
  (`TrailerPlayer.loadStream`), and HLS masters whose audio is a
  separate `#EXT-X-MEDIA TYPE=AUDIO` rendition are played as the master
  (`MiruroResolver.hasSeparateAudio`), else episodes were silent.
