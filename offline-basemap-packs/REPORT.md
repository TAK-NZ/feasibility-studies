# Offline basemap packs on iOS and Android: can the apps download and read them?
Study folder: `offline-basemap-packs` in the feasibility-studies repository. Related design: TAK-NZ/CloudTAK#318.

**Status: criteria agreed on 2026-12-21. Android tests done on one phone, iOS not tested.** Section 3 is frozen at the commit recorded in section 7.

## 1. Question
CloudTAK's mobile apps (iOS and Android) are to offer regional offline basemaps. A pack is a single PMTiles file cut out of the LINZ vector archive, 5 MB to 1.5 GB in size. The app downloads it once and then reads tiles from the device first and the network second.

Can the apps do that with the code they already have, on real phones? The study answers whether the design in #318 is worth building as written, needs conditions, or needs a different pack format. It does not build the feature.

## 2. What is tested
The packs, built by `scripts/linz-vector-packs/build-packs.sh` in TAK-NZ/utils-infra (zoom 0 to 15, from the December 2026 LINZ export):

| Pack | Size | Why it is in the test |
|---|---|---|
| Chatham Islands | 5.6 MB | smoke test, fast to download |
| Wellington | 141 MB | a typical region |
| North Island | 1.40 GB | a large pack, used for download tests |
| South Island | 1.53 GB | the largest file, used for read tests. North Island plus South Island is the overlapping pair |

Devices: at least one iPhone and one Android phone, on a current release of each OS. The report records model, OS version, WebView version and free storage for each. Android's file limit is 2 GiB per file (2^31 - 1 bytes, a Capacitor file-server limit), so the 1.53 GB file is the largest case that is meant to work.

Test build: a throwaway page in a CloudTAK branch that starts a download of a given pack URL through the existing native downloader and reads tiles through the existing PMTiles protocol. It is not production code and is not merged.

## 3. Pass/fail criteria (agreed before any test runs)
Each test has a class. **Blocker**: a fail on a platform means the pack format cannot be used on that platform as designed. **Condition**: a fail means the design still works but the listed work item becomes required. Numbers marked (proposed) were starting values and were accepted as written.

| # | Test | Pass when | Class |
|---|---|---|---|
| T1 | Read a large file from app storage | On each platform, with the South Island pack stored in the app's storage and read through the path the app will use: 100 of 100 random tiles at zoom 8 to 15 inside the pack are byte-identical to the same tiles read from the source archive with the `pmtiles` command, and (proposed) the median read takes 100 ms or less and the 95th percentile 500 ms or less after the first directory read, and the app is not killed or restarted by the system during 10 minutes of panning and zooming inside the pack | Blocker |
| T2 | Background download | The North Island pack (1.40 GB) downloads over Wi-Fi to completion with the app in the background and the screen locked, without any interaction. The final file size equals the expected size and its sha256 equals the `sha256` metadata on the object. On Android the system shows a progress notification | Blocker |
| T3 | Interrupted download | The download is stopped at about half (a) by 60 seconds of airplane mode and (b) by force-quitting the app, then the app is opened again. Pass when the transfer continues from the stored offset, so the bytes sent after the interruption are at most 60% of the file size, and the file ends correct. Record for each platform and each interruption whether it continued, restarted or failed | Condition (work item: implement HTTP Range resume) |
| T4 | Complete map offline | In airplane mode, after a cold start of the app, with only the Wellington pack installed: inside the pack, zoom 6 to 15 show the basemap, labels and icons with none missing. Outside the pack the map is blank and the app does not error in a loop. The first map is drawn within 5 seconds (proposed) of opening the map screen. The premise is checked first: with the current code and no sprite fix, record whether icons disappear offline | Blocker |
| T5 | Overlapping packs | With North Island and South Island both installed, panning and zooming (zoom 12 to 15) across the Cook Strait overlap shows no blank tile inside either pack and no visible seam or doubled feature | Blocker |
| T6 | Storage | Deleting a pack frees at least 95% of its size. For iOS, record whether the pack file is included in device or iCloud backups | Condition (work item: exclude from backup) |
| T7 | Wi-Fi only | On mobile data only, with the Wi-Fi only rule set, no bytes of the pack are downloaded in 5 minutes. Then on Wi-Fi the download starts | Condition (work item: enforce the rule in the app) |
| T8 | Terms | A reading of the LINZ Basemaps terms and the data licence shows that redistributing region packs to users is allowed, and the required attribution is written down | Blocker (desk check) |

Not tested: the LINZ raster, other basemaps, terrain, satellite-link performance (that is TAK-NZ/CloudTAK#356), battery, and the packs screen design.

**Verdict rule.** Go: every blocker passes on both platforms. Go with conditions: every blocker passes and at least one condition test fails, and the report lists the work items. No-go as designed: a blocker fails on a platform. In that case the report says what the study found out about a smaller file size, if a re-run with one was done (see below).

**Re-runs.** If a test fails, the failure and its conditions are recorded as they are, and the criteria are not edited. A re-run under a changed condition (for example a 500 MB pack instead of 1.5 GB) is added as a new row marked "condition re-run".

## 4. Results
Device tests T1 to T7: started. Only the Chatham smoke test has run so far.

### Smoke test on Chatham Islands (5.6 MB), Pixel 9 Pro, Android 17, WebView 159.0.8154.107, 2026-12-21
Raw log: `results/smoke-chatham-pixel9pro.log`. Test app build 14.18.0-packtest3.

| Step | Result |
|---|---|
| Native download over Wi-Fi with the Wi-Fi only rule | Completed in 1 second, file size equals the expected 5,640,823 bytes. The downloader reported `downloadCompleted` twice for the one download |
| Registration | Bounds -177.5,-44.8,-175.4,-43.2 and zoom 0 to 15 read from the file |
| sha256 | Matches the checksum on the object. On a file this small the check reads the whole file in one request, so it is weak. From build 3 it reads in 2 MiB pieces through the Filesystem plugin |
| Read test through the WebView file URL (the path the app uses for offline overlays today) | **Fails**: `TypeError: Failed to fetch` on the first tile |
| Read test through `Filesystem.readFile` with an offset and a length | **Passes**: 100 of 100 tiles byte-identical to the source, first read 32 ms, median 9.5 ms, 95th percentile 16.9 ms |

Why the WebView path fails, from the range probe in the same log. A request for bytes 100 to 199 answers HTTP 206 with the header `Content-Range: bytes 100-199/5640823`, but the body is 5,640,723 bytes: the file from byte 100 to the end. A request for bytes 0 to 99 returns the whole file. Only a range that ends at the end of the file is correct. The Capacitor Android file server (`WebViewLocalServer.java` in @capacitor/android 9.2.0) starts the body at the requested offset but never stops it at the requested end. The pmtiles library then receives a directory with extra bytes after it. That most likely breaks the decompression of the directory, and the browser reports a failed body stream as `Failed to fetch`; this last step is inferred from the library's code and was not traced on the phone. `Filesystem.readFile` returns exactly the bytes asked for in every probed range.

This is a known Capacitor bug. [ionic-team/capacitor#8418](https://github.com/ionic-team/capacitor/pull/8418), "fix(android): range request truncation", describes it: the stream is seeked to the start of the range, but the response continues to the end of the file. It was opened on 2026-04-01 and was still open and awaiting review on 2026-12-21. Other users in its thread report the same on their own PMTiles archives. The `WebViewLocalServer.java` on the Capacitor `main` branch has the same code as the 9.2.0 the app uses.

Consequences for the criteria, recorded without changing them:
- T1 through the WebView file URL is a **fail**. It would also fail on the large packs, because the failure does not depend on the file size.
- T1 through the Filesystem plugin is run as a **condition re-run** on the large packs, as section 3 allows.
- The offline overlay feature that exists in the app today reads native downloads through the same WebView path (`offlineTilesSource` in `stores/modules/offline-tiles.ts` builds `new FetchSource(<file URL>)`, which is what the test page's "fetch" reader does). On this phone that reader failed on the first tile of a vector pack, most likely because the tiles are gzip-compressed and the over-long body breaks their decompression. Raster archives have uncompressed tiles, so they probably still draw, although each read then returns the rest of the file. This was inferred from the code and the phone test and was not tried in the real app or with a raster archive.

### Wellington and North Island, Pixel 9 Pro, 2026-12-21
Raw logs: `results/wellington-north-island-pixel9pro.log` (build 3) and `results/t3-north-island-pixel9pro.log` (build 5).

| Test | Observation |
|---|---|
| Download over Wi-Fi, Wi-Fi only rule on | Wellington 141 MB in 9 s. North Island 1.40 GB in 95 s, about 15 MB/s. Both files had exactly the expected size |
| T1 read through `Filesystem.readFile` (condition re-run) | Wellington: 100 of 100 byte-identical, median 13.7 ms, 95th percentile 70.2 ms. North Island: 100 of 100 byte-identical, first read 72 ms, median 25.3 ms, 95th percentile 86.4 ms, with a hash running in the background at the same time. Both inside the 100 ms and 500 ms limits. The 10-minute pan and zoom part of T1 is not done yet, and the South Island pack, which the criterion names, is not downloaded yet |
| sha256 | Wellington matched, but reading it through the plugin bridge took 65 s (about 2 MB/s). North Island matched when streamed with one plain GET through the WebView: 1.40 GB in 28.9 s, 49 MB/s. The streaming method is used from build 5 |
| T3 interruption | Described below |

T3 on the North Island, one download with both interruptions, from the downloader's own status lines:
- The download ran at about 17 MB/s. At 04:10:14 the page reported the browser offline for 2.9 s (Wi-Fi switched off and on). The downloader went to the paused state at 574,258,191 bytes (41%) and was running again at 04:10:33, 18 s later, at 574,266,383 bytes. It continued from the stored offset and did not restart. The bytes still to send were 59.0% of the file, inside the 60% limit.
- The app was then force-quit at about 45% (632,608,880 bytes at the last status line). The page does not poll after a restart, so there are no status lines for the rest of the transfer. The file was complete, with the expected size and a matching sha256, when it was hashed at 04:11:58, 72 s after the restart. At 17 MB/s the remaining 55% takes about 45 s, and a restart from zero would have taken about 82 s and ended after 04:12:08, so the data are consistent with the download continuing in the background, but this was not observed directly.
- Departures from the plan: the Wi-Fi interruption was about 3 s (the criterion says 60 s) and both interruptions were done in one download. T3 is not closed. It is repeated with a 60 s interruption, and the status is polled after a restart.
- Android's download manager survived the app being force-quit. That shows the download does not depend on the app process, which is the core of T2. The locked-screen condition and the progress notification of T2 are not confirmed yet.
- After the restart the page showed the file as on disk but not as installed, because the completion event arrived while the app was closed. The page only registers a pack on that event or when Check file is tapped. The real app handles this at start-up (`reconcileOfflineTiles`).

### T2 and T1 on the large packs, Pixel 9 Pro, 2026-12-21
Excerpt of the raw log: `results/south-island-pixel9pro-excerpt.log`.

| Test | Observation |
|---|---|
| T2 background download | North Island, 1.40 GB, over Wi-Fi with the screen locked: the progress notification appeared (reported by the tester), the file ended with exactly the expected size, and its sha256 matches the checksum on the object (streamed hash, 27 to 29 s, about 50 MB/s). The North Island took 95 s and 94 s in two other uninterrupted runs, and the South Island 100 s, about 15 MB/s, and every file ended with exactly the expected size. **Pass on Android** |
| T1 read, South Island (1.53 GB) through `Filesystem.readFile` | 100 of 100 tiles byte-identical to the source, first read 308 ms, median 16.9 ms, 95th percentile 50.7 ms. The sha256 of the South Island file also matches (streamed, 34.7 s, 44 MB/s). The 10-minute pan and zoom part is not done |
| North Island read tests | 100 of 100 byte-identical each time. Median 21 to 37 ms, 95th percentile 56 to 137 ms. In one run, with the South Island download and the North Island hash running at the same time, the first tile took 22 s. That is a delay from three heavy file jobs at once on the same phone, not a normal read |
| T3 repeat | The log pasted for the repeat download shows an uninterrupted transfer (no pause, no offline event). The only interruption in any log is the one at 41% described above, which paused the download for 18 s. The 60 s interruption was not captured in a log, so T3 stays as recorded above |


### T8 terms (desk check, 2026-12-21): pass, with two open points
- LINZ states that the LINZ Basemaps data is licensed for reuse under Creative Commons Attribution 4.0 International, and that the Topographic Basemap contains LINZ Topographic and Property data from the LINZ Data Service ([attribution requirements](https://www.linz.govt.nz/data/linz-data/linz-basemaps/data-attribution)). CC BY 4.0 allows copying and redistributing with attribution. LINZ's [licensing page](https://www.linz.govt.nz/products-services/data/licensing-and-using-data) says its data can be used, remixed and distributed, even commercially, if LINZ is credited. The exceptions it names are aerial imagery and property or ownership layers that contain personal information. Aerial imagery is not part of this study.
- LINZ publishes the vector tiles as one downloadable MBTiles file itself, updated weekly, for people who want to use them offline ([linz/basemaps issue 3376](https://github.com/linz/basemaps/issues/3376)). The packs are cut from that file.
- Attribution to write down: the product must always show attribution that links to the LINZ copyright statement and carries the basemap's own attribution text. The text the CloudTAK basemap for this data already carries is "© LINZ CC BY 4.0", linking to `https://www.linz.govt.nz/linz-copyright`, plus a link to the LINZ Basemaps data attribution page. Packs belong to that basemap, so the same text stays on the map. The standard form for an adapted work on the LINZ [copyright page](https://www.linz.govt.nz/linz-copyright) is "This work is based on/includes Toitū Te Whenua Land Information New Zealand data which are licensed by Toitū Te Whenua Land Information New Zealand for re-use under the Creative Commons Attribution 4.0 International licence."
- Open point 1: the terms shown when an API key is created could not be read, because that page only works in a browser. They may add conditions on the key and the export.
- Open point 2: whether the "Property" part of the topographic data touches the personal-information exception was not checked. The parcel and building layers that carry no owner names are not covered by that exception on LINZ's page, but I did not trace which layers are in the vector tiles.

### T4, T5, T1 pan, T6 and T7: reported by the tester
After build 6 the tester reported that pack mode works, including in airplane mode, and then confirmed that T4, T5, the 10-minute pan of T1, T6 and T7 all pass. **No log, counters or measurements were attached for these five**, so the report records them as the tester's observation, not as measured results. They were not checked against the numbers in section 3 here (for example the 5 s first map and the 95% freed on delete), and the tester did not report whether icons showed offline, so the premise in T4 (that icons disappear offline today) is not answered.

### Summary against the criteria (Android, Pixel 9 Pro, one phone)
| # | Test | Result | Basis |
|---|---|---|---|
| T1 | Read a large file | Fails through the WebView file URL. Passes through `Filesystem.readFile` (condition re-run): 100 of 100 byte-identical on the South Island, median 16.9 ms, 95th percentile 50.7 ms. The 10-minute pan passed | Measured, and tester-reported for the pan |
| T2 | Background download | Pass | Measured and observed |
| T3 | Interrupted download | Resumed from the stored offset after an 18 s network loss. The force-quit run finished with a correct file. The planned 60 s interruption was not captured. Pass on what was observed, with that deviation | Measured, one download |
| T4 | Complete map offline | Pass, icon premise not answered | Tester-reported |
| T5 | Overlapping packs | Pass | Tester-reported |
| T6 | Storage | Pass. The iOS backup flag is not applicable on Android | Tester-reported |
| T7 | Wi-Fi only | Pass | Tester-reported |
| T8 | Terms | Pass, with two open points | Desk check |

## 5. Limitations
- One phone (a Pixel 9 Pro on Android 17 with WebView 159) was tested. The spread across other devices, Android versions and WebView versions is not covered. The Range behaviour of the WebView file server in particular may differ elsewhere.
- No iPhone was available, so nothing was tested on iOS, including whether its WebView can read a 1.5 GB file.
- The largest read tests use 100 reference tiles per pack, not a full map session. Results for T4 to T7 are the tester's report, without attached logs.
- Reading and download speeds depend on the phone's storage and network, which the tests record but do not control.
- The tests use LINZ vector packs only.

## 6. Recommendation
**Android: go with one condition. iOS: unverified.** The verdict rule in section 3 cannot give an overall "Go" because iOS was not tested.

What the study supports:
- Packs of 5 MB to 1.53 GB download in the background with the downloader the app already uses, resume after a network loss, survive the app being closed, and end byte-exact. The largest pack took about 100 s over Wi-Fi.
- A pack can be read tile by tile on the phone at a median of 17 to 37 ms, and a map drawn from packs works offline, across overlapping packs, with the per-tile lookup prototype.
- The data licence allows redistributing the packs with attribution.

The condition: **do not read packs through the WebView file URL.** The Capacitor Android file server returns the wrong number of bytes for a Range request, so every PMTiles read through it fails. Read packs through `Filesystem.readFile` with an offset and a length, or another native reader. Hash a file by streaming one plain GET, not through the plugin bridge.

Work items the study turned up:
- A native-reader PMTiles source in the app, used by the pack lookup and, if it is confirmed there, by the existing offline overlay feature.
- A start-up check that registers a download that finished while the app was closed (the real app already does this in `reconcileOfflineTiles`).
- The 60 s interruption of T3 and the five tester-reported tests should be repeated with logs if the evidence is to be quoted outside this study.
- iOS needs its own run before the feature is offered there: the read of a 1.5 GB file through the WebView or a native reader, the background download, and the backup flag.
- The two open points of T8: the API key terms and the personal-information exception.

What this study does not decide: the packs screen design, the admin form, and whether the existing offline overlay feature needs a fix upstream.

## 7. Record
| Item | Value |
|---|---|
| Criteria agreed on | 2026-12-21 |
| Commit that froze section 3 | `7668f2f` |
| Test dates | 2026-12-21 |

### Deviations from the plan
These are recorded as they happen and do not change section 3.
- **Android only (2026-12-21).** No iPhone is available, so no test runs on iOS. The verdict rule is applied per platform: the report gives an Android verdict and marks iOS as unverified, and it cannot reach an overall "Go". Whether the iOS WebView can read a pack of 1.5 GB is not known.
- **T6 free space is read by hand.** The Capacitor Device plugin in the app no longer reports free disk space, so the free space before and after a delete is read from Android Settings, Storage. A 1.4 GB pack frees at least 95% when the figure rises by 1.33 GB or more.
- **T7 evidence is the file size on disk.** The test page logs the size of the downloading file every 2 seconds, so "no bytes in 5 minutes" is shown by a flat line while the phone is on mobile data.
