# offline-basemap-packs
Feasibility study for TAK-NZ/CloudTAK#318: can the CloudTAK iOS and Android apps download regional LINZ vector basemap packs (single PMTiles files of 5 MB to 1.5 GB) and read them from the device to draw a complete map with no connection?

`REPORT.md` holds the question, the pass/fail criteria, the results and the recommendation. **Current state: the criteria are drafted for review and no test has run.** Scripts and the test build are added when the tests are run.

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
1. Agree the criteria in `REPORT.md` section 3, then record the freezing commit in section 7.
2. T8 (terms) is a desk check and needs no device.
3. Build the test page in a CloudTAK branch, install it on both phones, and record device, OS and WebView versions.
4. Run T1 to T7 on each phone in the order of the table, noting results in `results/` as small CSV or Markdown files that the report quotes.
5. Write section 4 and 6 of the report.

## Data and licence notes
The map data is LINZ topographic data, published under CC BY 4.0. The exact attribution text LINZ requires is recorded under test T8 in `REPORT.md`, and any figure that shows a map must carry it. The code and documents in this folder are under AGPL-3.0-only, see `LICENSE`.
