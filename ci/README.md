# Pipeline

`.github/workflows/game.yml`:

| Branch | What happens |
|---|---|
| `dev` | Tests |
| `testing` | Tests, then a trial release build with a throwaway key |
| `main` | Tests, then the signed release goes to Google Play |

Until the three secrets below exist, `main` only makes a trial build and shows a warning.

## One-time setup

1. In Play Console, create the app (`com.glassrush.game`) and upload the first bundle **by hand**. Google does not accept
   the first one from a pipeline. Build it with `tools/build_release.ps1`.
2. In Google Cloud, enable the *Google Play Android Developer API*, create a service account and download its JSON key.
   In Play Console > Users and permissions, invite the service account's email and give it release access to this app only.
3. Add the repository secrets (Settings > Secrets and variables > Actions):

| Secret | Value |
|---|---|
| `ANDROID_KEYSTORE_BASE64` | `glassrush-release.keystore` encoded as base64 |
| `ANDROID_KEYSTORE_PASSWORD` | The key's password |
| `PLAY_SERVICE_ACCOUNT_JSON` | The whole JSON file |

Never commit any of these: the repository is public.

## Where releases go

By default they go to the **internal testing** track as a **draft**, which you publish in Play Console. To change that, add
repository *variables*:

- `PLAY_TRACK`: `internal`, `alpha` (closed testing), `beta` (open testing) or `production`
- `PLAY_STATUS`: `draft`, or `completed` to send it out without a click (not possible until the app has been published once)

The version code is 100 + the run number. The version name is in `ci/export_presets.cfg`; other export changes made in
the editor must be copied there too (`export_presets.cfg` itself is not in git).
