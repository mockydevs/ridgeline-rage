'use strict';
// PNG writer, 8 bits a channel. Godot unpacks these itself, far faster than a script could, and the
// row filters make smooth data (heights as high and low byte) several times smaller than plain deflate.
const zlib = require('zlib');

const TYPE = { 1: 0, 2: 4, 3: 2, 4: 6 };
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

function encode(width, height, pixels, channels, filtered = true) {
	const stride = width * channels, raw = Buffer.alloc(height * (stride + 1));
	const tries = [0, 1, 2, 4].map(() => Buffer.alloc(stride));
	for (let y = 0; y < height; y++) {
		const at = y * stride;
		let best = 0, least = Infinity;
		for (let f = 0; f < (filtered ? 4 : 1); f++) {
			let sum = 0;
			for (let i = 0; i < stride; i++) {
				const v = pixels[at + i], a = i >= channels ? pixels[at + i - channels] : 0, b = y ? pixels[at + i - stride] : 0;
				let p = 0;
				if (f === 1) p = a;
				else if (f === 2) p = b;
				else if (f === 3) {
					const c = y && i >= channels ? pixels[at + i - stride - channels] : 0;
					const q = a + b - c, pa = Math.abs(q - a), pb = Math.abs(q - b), pc = Math.abs(q - c);
					p = pa <= pb && pa <= pc ? a : pb <= pc ? b : c;
				}
				const d = (v - p) & 255;
				tries[f][i] = d;
				sum += d < 128 ? d : 256 - d;
			}
			if (sum < least) { least = sum; best = f; }
		}
		raw[y * (stride + 1)] = [0, 1, 2, 4][best];
		tries[best].copy(raw, y * (stride + 1) + 1);
	}
	const head = Buffer.alloc(13);
	head.writeUInt32BE(width);
	head.writeUInt32BE(height, 4);
	head[8] = 8;
	head[9] = TYPE[channels];
	return Buffer.concat([Buffer.from([137, 80, 78, 71, 13, 10, 26, 10]), chunk('IHDR', head),
		chunk('IDAT', zlib.deflateSync(raw, { level: 9 })), chunk('IEND', Buffer.alloc(0))]);
}

// A job for parallel.js: writes one picture.
module.exports = ({ file, width, height, pixels, channels }) => require('fs').writeFileSync(file, encode(width, height, pixels, channels));
module.exports.encode = encode;
