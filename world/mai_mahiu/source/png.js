'use strict';
// Minimal PNG writer (8 bit RGB or RGBA).
const fs = require('fs');
const zlib = require('zlib');

const table = new Int32Array(256).map((_, n) => {
	let c = n;
	for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
	return c;
});

function chunk(type, data) {
	const body = Buffer.concat([Buffer.from(type), data]);
	let crc = -1;
	for (const byte of body) crc = table[(crc ^ byte) & 255] ^ (crc >>> 8);
	const out = Buffer.alloc(body.length + 8);
	out.writeUInt32BE(data.length);
	body.copy(out, 4);
	out.writeUInt32BE((~crc) >>> 0, body.length + 4);
	return out;
}

function writePng(file, width, height, pixels, channels = 3) {
	const stride = width * channels;
	const raw = Buffer.alloc(height * (stride + 1));
	for (let y = 0; y < height; y++) pixels.copy(raw, y * (stride + 1) + 1, y * stride, (y + 1) * stride);
	const head = Buffer.alloc(13);
	head.writeUInt32BE(width);
	head.writeUInt32BE(height, 4);
	head[8] = 8;
	head[9] = channels === 4 ? 6 : 2;
	fs.writeFileSync(file, Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]),
		chunk('IHDR', head), chunk('IDAT', zlib.deflateSync(raw)), chunk('IEND', Buffer.alloc(0))]));
}

module.exports = { writePng };
