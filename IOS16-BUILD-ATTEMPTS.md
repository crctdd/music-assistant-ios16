# iOS 16 unsigned build attempts

| 74 | 2026-11-29 | Shared bounded player lyrics repository fallback and user offset; selected-artwork history theme; history production UI regression and shared lyric tests | New branch fix/player-evidence-lyrics-theme-v74-20261129. Device evidence kept locally, not committed. Full macOS tests/build; no claim of device acceptance. |

Each new compilation push increments CFBundleVersion; failed builds consume their number. No direct re-run using an already allocated number.

| Build | Date | Changes | Execution |
| --- | --- | --- | --- |
| 55 | 2026-11-10 | iOS 16 OAuth initializer correction | Prior Actions run 42666100083 succeeded; no new device validation in this task. |
| 56 | 2026-11-10 | Chinese 557/557, opt-out synced system-media lyrics, remove launch Siri authorization; add independent macOS Kotlin/Swift tests | Allocated for this feature-branch push. Commit and definitive outcome are available in GitHub Actions for the commit containing this entry. Device IPA remains unsigned. |
| 57 | 2026-11-28 | Cast destination selection on success, integer volume wire values, consistent group controls, explicit Stop, guarded provider localization and cross-source queue isolation; 10 added regression tests | New branch fix/cast-controls-zh-20261128; macOS build/tests on push. Based exactly on successful build 56 commit 50cdeb6c77adc28724b2a80547ba361732715e34, run 42767817295. Installed device build identity has not been independently verified. No device playback commands or installation. |
| 58 | 2026-11-28 | Read-only installed provider/controller source confirmed exact translation keys (including LX radio), sync-parent-first queue resolution; prevent pager stale-page writeback; add 15 regression cases total | Build 57 run 46121791794 intentionally cancelled before completion after additional source evidence. New compilation uses 58, never reruns 57. No change to minimum OS, Sendspin transport or launch Siri fix. |
| 59 | 2026-11-28 | Remove optimistic destination selection from transfer menu itself: destination now changes exclusively on accepted API response, retaining source on failure | New full macOS build; 58 remains an independent test/compiler attempt, not rerun. |

| 65 | 2026-11-28 | Restore responsive first-version seven-key full player shared by phone/remote/group, keep compact player shared transport; move Stop/local favorites to overflow; cast playlists and group controls; authenticated-user server playback history with real ItemMapping contract | New branch fix/player-groups-history-v65-20261128. Read-only installed server source inspected. Added real JSON/group wire and production Compose layout tests. No device write tests/install. |

| 66 | 2026-11-28 | Build65 run 46154063439 failed compile: ServerMediaItem missing ItemMapping.available (the existing available belonged to ProviderMapping). Add nullable DTO field confirmed by installed server source; no behavioral rollback | New compile on same task feature branch, never rerun 65. |
