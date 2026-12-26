// Smoke test of recorder.html in headless Chromium with a fake camera, a mocked GPS
// position and synthetic orientation and motion events. It does not test a real phone.
//
//   node check-recorder.cjs            (needs the "playwright" package)
//
// CHROME=/path/to/chrome overrides the browser Playwright would pick.
const http = require('http');
const fs = require('fs');
const path = require('path');
const assert = require('assert');
const { chromium } = require(process.env.PLAYWRIGHT || 'playwright');

(async () => {
    const page_ = fs.readFileSync(path.join(__dirname, 'recorder.html'));
    const server = http.createServer((req, res) => {
        res.writeHead(200, { 'Content-Type': 'text/html' });
        res.end(page_);
    });
    await new Promise((r) => server.listen(0, '127.0.0.1', r));
    const origin = `http://127.0.0.1:${server.address().port}`;

    const browser = await chromium.launch({
        executablePath: process.env.CHROME,
        args: ['--use-fake-device-for-media-stream', '--use-fake-ui-for-media-stream']
    });
    try {
        const context = await browser.newContext({
            acceptDownloads: true,
            permissions: ['camera', 'geolocation'],
            geolocation: { latitude: -41.29, longitude: 174.78, accuracy: 5 }
        });
        const page = await context.newPage();
        const problems = [];
        page.on('pageerror', (e) => problems.push(e.message));
        page.on('console', (m) => m.type() === 'error' && problems.push(m.text()));
        const requests = [];
        page.on('request', (r) => requests.push(r.url()));

        await page.goto(origin);
        await page.click('#start');
        await page.waitForSelector('#record:not([disabled])');
        await page.waitForFunction(() => document.getElementById('preview').videoWidth > 0);

        await page.evaluate(() => {
            setInterval(() => {
                window.dispatchEvent(new DeviceOrientationEvent('deviceorientationabsolute', { alpha: 90, beta: 60, gamma: 0, absolute: true }));
                window.dispatchEvent(new DeviceMotionEvent('devicemotion', { accelerationIncludingGravity: { x: 0, y: 8.5, z: 4.9 }, interval: 16 }));
            }, 50);
        });
        await page.waitForFunction(() => document.getElementById('status').textContent.includes('30° below horizon'));

        await page.selectOption('#scenario', 'viewpoint');
        await page.fill('#note', 'smoke test');
        await page.click('#record');
        await page.waitForTimeout(3000);
        await page.click('#record');
        await page.waitForSelector('#files:not([hidden])');

        const save = async (id) => {
            const [download] = await Promise.all([page.waitForEvent('download'), page.click(id)]);
            return { name: download.suggestedFilename(), data: fs.readFileSync(await download.path()) };
        };
        const video = await save('#saveVideo');
        const log = await save('#saveLog');
        const json = JSON.parse(log.data);

        assert.match(video.name, /-viewpoint\.(mp4|webm)$/);
        assert.ok(video.data.length > 10_000, `video is only ${video.data.length} bytes`);
        assert.strictEqual(json.format, 'video-on-map/1');
        assert.strictEqual(json.note, 'smoke test');
        assert.ok(json.videoStop - json.videoStart > 2500);
        assert.ok(json.samples.orientation.length > 30);
        assert.ok(json.samples.motion.length > 30);
        assert.ok(json.samples.position.length >= 1);
        assert.strictEqual(json.samples.position[0][2], -41.29);
        for (const kind of Object.keys(json.columns)) {
            for (const row of json.samples[kind]) assert.strictEqual(row.length, json.columns[kind].length, kind);
        }
        assert.ok(!('deviceId' in json.video.settings));
        const external = requests.filter((u) => !u.startsWith(origin) && !u.startsWith('blob:'));
        assert.deepStrictEqual(external, []);
        assert.deepStrictEqual(problems.filter((p) => !p.includes('favicon')), []);

        console.log('PASS', {
            video: `${video.name} ${video.data.length} bytes`,
            orientation: json.samples.orientation.length,
            motion: json.samples.motion.length,
            position: json.samples.position.length
        });
    } finally {
        await browser.close();
        server.close();
    }
})().catch((err) => { console.error(err); process.exit(1); });
