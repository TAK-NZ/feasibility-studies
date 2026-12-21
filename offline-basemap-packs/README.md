# offline-basemap-packs
Feasibility study for TAK-NZ/CloudTAK#318: can the CloudTAK iOS and Android apps download regional LINZ vector basemap packs (single PMTiles files of 5 MB to 1.5 GB) and read them from the device to draw a complete map with no connection?

`REPORT.md` holds the question, the pass/fail criteria, the results and the recommendation. **Current state: the criteria are agreed and no test has run.** Scripts and the test build are added when the tests are run.

## What you need
- One iPhone and one Android phone, with a way to install a test build on each (a debug APK, a TestFlight build).
- The `pmtiles` command line (go-pmtiles 1.30.3, the version the monthly LINZ job uses) and the AWS CLI with read access to the CloudTAK assets bucket that holds the packs.
- Free space on the phones for the largest packs (about 3 GB for both islands).

## Get the data
The packs are objects named `public/linz-vector-<id>.pmtiles` in the CloudTAK assets bucket, with the user metadata `source-date` and `sha256`. They are built by `scripts/linz-vector-packs/build-packs.sh` in TAK-NZ/utils-infra. The pack ids used here are `chatham-islands`, `wellington`, `north-island` and `south-island`.

```bash
mkdir -p data
for id in chatham-islands wellington north-island south-island; do
  aws s3 cp "s3://<assets-bucket>/public/linz-vector-${id}.pmtiles" data/
done
# the sha256 recorded on an object, to compare with the file on the device
aws s3api head-object --bucket <assets-bucket> --key public/linz-vector-north-island.pmtiles --query 'Metadata.sha256'
sha256sum data/linz-vector-north-island.pmtiles
```
`data/` is ignored by git. The four files are about 3.1 GB. The packs can also be rebuilt from the national archive with `build-packs.sh --only <id> --out data --keep`.

A device downloads a pack from a time-limited presigned URL (`aws s3 presign ... --expires-in 86400`). Keep these URLs out of the repository.

## Run order
1. Criteria: agreed and frozen, see `REPORT.md` sections 3 and 7.
2. T8 (terms) is a desk check and needs no device.
3. Build the test app (below), install it on the phone, and record device, OS and WebView versions.
4. Run T1 to T7 in the order of the table, noting results in `results/` as small CSV or Markdown files that the report quotes. Only Android is available, see `REPORT.md` section 7.
5. Write sections 4 and 6 of the report.

## Test app
The test app is the CloudTAK Android app built from the branch `study/offline-packs-device` of TAK-NZ/CloudTAK, with a "Pack Test" entry added to the main menu. It is a debug build with its own application id `nz.tak.app.packtest` and the label PackTest, so it installs next to the real app, and it keeps the same `nz.tak.app://` SSO scheme (after login Android shows an "open with" chooser once; pick PackTest). It is not for merging.

What the Pack Test page does, all through the app's own code (`utils/native-tiles.ts`, the `pmtiles` library, the Capacitor file server):
- Downloads a pack with the native downloader, with the Wi-Fi only rule switchable, and logs the progress, the events and the size of the file on disk every 2 seconds.
- Registers a finished pack when its size matches, and shows its bounds and zoom range.
- Verify sha256: hashes the stored file in 8 MiB range reads and compares with the checksum recorded on the object (T2).
- Read test: reads 100 reference tiles through the WebView file URL, compares each to the source tile's sha256, and prints the median and 95th percentile read time (T1).
- Pack mode: routes one basemap's tiles through a prototype of the per-tile pack lookup, with the network as the fallback (T4, T5).
- Copies the log to the clipboard.

Reference tiles (`results/refs-<pack>.json`, 100 per pack, zoom 8 to 15, seed 1) come from the source archive:
```bash
NODE_PATH=<CloudTAK>/app/node_modules node scripts/make-tile-refs.cjs <linz-vector-tiles.pmtiles> <west,south,east,north> 100 1 > results/refs-<pack>.json
```
Build and install (the build box needs JDK 21 and the Android SDK; the packs' time-limited presigned URLs go in `app/public/packtest/urls.json`, which is never committed):
```bash
cd <CloudTAK>/app
cp <study>/results/refs-*.json public/packtest/
npm run build && npx cap sync android
cd android && ANDROID_HOME=$HOME/Android/Sdk ./gradlew assembleDebug
# app/android/app/build/outputs/apk/debug/app-debug.apk
```
A unit test of the lookup against real packs is `app/src/packtest/lookup.spec.ts` in that branch.

## Data and licence notes
The map data is LINZ topographic data, published under CC BY 4.0. The exact attribution text LINZ requires is recorded under test T8 in `REPORT.md`, and any figure that shows a map must carry it. The code and documents in this folder are under AGPL-3.0-only, see `LICENSE`.
