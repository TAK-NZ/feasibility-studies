#!/usr/bin/env node
/*
* Reference tiles for the T1 read test. Picks random tiles at zoom 8 to 15 inside a pack's
* bounding box that exist in the SOURCE archive, and writes the sha256 of each tile's bytes as the
* pmtiles library returns them (decompressed). The app reads the same tiles from the downloaded
* pack and compares hashes, so a pass means the pack read through the phone's WebView is
* byte-identical to the source.
*
* Usage: NODE_PATH=<app>/node_modules node make-tile-refs.cjs <source.pmtiles> <west,south,east,north> <count> <seed> > refs.json
* Needs the pmtiles npm package (4.x, the version the app uses).
*/
const fs = require('node:fs');
const crypto = require('node:crypto');
const { PMTiles } = require('pmtiles');

class FileSource {
    constructor(path) {
        this.path = path;
        this.fd = fs.openSync(path, 'r');
    }
    getKey() {
        return this.path;
    }
    async getBytes(offset, length) {
        const buffer = Buffer.alloc(length);
        fs.readSync(this.fd, buffer, 0, length, offset);
        return { data: buffer.buffer.slice(buffer.byteOffset, buffer.byteOffset + length) };
    }
}

function mulberry32(seed) {
    return function () {
        seed |= 0;
        seed = (seed + 0x6D2B79F5) | 0;
        let t = Math.imul(seed ^ (seed >>> 15), 1 | seed);
        t = (t + Math.imul(t ^ (t >>> 7), 61 | t)) ^ t;
        return ((t ^ (t >>> 14)) >>> 0) / 4294967296;
    };
}

function tileOf(lon, lat, z) {
    const n = 2 ** z;
    const x = Math.floor((lon + 180) / 360 * n);
    const rad = lat * Math.PI / 180;
    const y = Math.floor((1 - Math.asinh(Math.tan(rad)) / Math.PI) / 2 * n);
    return [x, y];
}

async function main() {
    const [source, bbox, countArg, seedArg] = process.argv.slice(2);
    if (!source || !bbox) {
        console.error('Usage: make-tile-refs.cjs <source.pmtiles> <west,south,east,north> <count> <seed>');
        process.exit(2);
    }
    const [west, south, east, north] = bbox.split(',').map(Number);
    const count = Number(countArg || 100);
    const rand = mulberry32(Number(seedArg || 1));
    const archive = new PMTiles(new FileSource(source));
    const tiles = [];
    const seen = new Set();
    let attempts = 0;
    while (tiles.length < count && attempts < count * 2000) {
        attempts++;
        const z = 8 + Math.floor(rand() * 8);
        const lon = west + rand() * (east - west);
        const lat = south + rand() * (north - south);
        const [x, y] = tileOf(lon, lat, z);
        const key = `${z}/${x}/${y}`;
        if (seen.has(key)) continue;
        seen.add(key);
        const tile = await archive.getZxy(z, x, y);
        if (!tile) continue;
        tiles.push({ z, x, y, sha256: crypto.createHash('sha256').update(Buffer.from(tile.data)).digest('hex') });
    }
    if (tiles.length < count) {
        console.error(`Only found ${tiles.length} tiles after ${attempts} attempts`);
        process.exit(1);
    }
    process.stdout.write(JSON.stringify({ bbox: [west, south, east, north], seed: Number(seedArg || 1), tiles }) + '\n');
}

main().catch((err) => {
    console.error(err);
    process.exit(1);
});
