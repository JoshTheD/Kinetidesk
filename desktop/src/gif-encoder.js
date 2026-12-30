// Minimal pure-JavaScript GIF89a animated GIF encoder (zero native deps).
// Uses a fast 6×6×6 RGB web-safe-plus-grayscale 256-color palette and LZW compression.

(function (global) {
  function buildPalette() {
    const pal = new Uint8Array(256 * 3);
    let idx = 0;
    for (let r = 0; r < 6; r++) {
      for (let g = 0; g < 6; g++) {
        for (let b = 0; b < 6; b++) {
          pal[idx++] = Math.round((r * 255) / 5);
          pal[idx++] = Math.round((g * 255) / 5);
          pal[idx++] = Math.round((b * 255) / 5);
        }
      }
    }
    for (let i = 0; i < 40; i++) {
      const v = Math.round((i * 255) / 39);
      pal[idx++] = v;
      pal[idx++] = v;
      pal[idx++] = v;
    }
    return pal;
  }

  const PALETTE = buildPalette();

  function rgbToIndex(r, g, b) {
    // Use 6x6x6 cube quantization for speed and smooth gradients
    const ri = Math.round((r * 5) / 255);
    const gi = Math.round((g * 5) / 255);
    const bi = Math.round((b * 5) / 255);
    return ri * 36 + gi * 6 + bi;
  }

  function lzwEncode(indices, minCodeSize) {
    const clearCode = 1 << minCodeSize;
    const endCode = clearCode + 1;
    let codeSize = minCodeSize + 1;
    let nextCode = endCode + 1;
    const maxCode = 4096;

    const out = [];
    let bitBuf = 0;
    let bitCount = 0;

    function writeBits(code, size) {
      bitBuf |= code << bitCount;
      bitCount += size;
      while (bitCount >= 8) {
        out.push(bitBuf & 0xff);
        bitBuf >>= 8;
        bitCount -= 8;
      }
    }

    let dict = new Map();
    function resetDict() {
      dict.clear();
      codeSize = minCodeSize + 1;
      nextCode = endCode + 1;
    }

    writeBits(clearCode, codeSize);
    if (indices.length === 0) {
      writeBits(endCode, codeSize);
      if (bitCount > 0) out.push(bitBuf & 0xff);
      return out;
    }

    let prefix = indices[0];
    for (let i = 1; i < indices.length; i++) {
      const k = indices[i];
      const key = (prefix << 8) | k;
      if (dict.has(key)) {
        prefix = dict.get(key);
      } else {
        writeBits(prefix, codeSize);
        if (nextCode < maxCode) {
          dict.set(key, nextCode++);
          if (nextCode > (1 << codeSize) && codeSize < 12) {
            codeSize++;
          }
        } else {
          writeBits(clearCode, codeSize);
          resetDict();
        }
        prefix = k;
      }
    }
    writeBits(prefix, codeSize);
    writeBits(endCode, codeSize);
    if (bitCount > 0) out.push(bitBuf & 0xff);
    return out;
  }

  function createGIFEncoder(width, height) {
    const bytes = [];
    const writeByte = b => bytes.push(b & 0xff);
    const writeShort = v => { writeByte(v); writeByte(v >> 8); };
    const writeStr = s => { for (let i = 0; i < s.length; i++) writeByte(s.charCodeAt(i)); };

    // Header
    writeStr('GIF89a');
    writeShort(width);
    writeShort(height);
    writeByte(0xF7); // Global Color Table flag, 8-bit, 256 colors
    writeByte(0);    // Background color index
    writeByte(0);    // Pixel aspect ratio

    // Global Color Table
    for (let i = 0; i < PALETTE.length; i++) writeByte(PALETTE[i]);

    // Netscape 2.0 loop extension (infinite loop)
    writeByte(0x21); writeByte(0xFF); writeByte(0x0B);
    writeStr('NETSCAPE2.0');
    writeByte(0x03); writeByte(0x01); writeShort(0); writeByte(0x00);

    return {
      addFrame(rgbaData, delayMs) {
        const centi = Math.max(2, Math.round(delayMs / 10));
        // Graphic Control Extension
        writeByte(0x21); writeByte(0xF9); writeByte(0x04);
        writeByte(0x04); // dispose: do not dispose
        writeShort(centi);
        writeByte(0);
        writeByte(0);

        // Image Descriptor
        writeByte(0x2C);
        writeShort(0); writeShort(0);
        writeShort(width); writeShort(height);
        writeByte(0);

        // Quantize pixels
        const count = width * height;
        const indices = new Uint8Array(count);
        for (let i = 0, p = 0; i < count; i++, p += 4) {
          indices[i] = rgbToIndex(rgbaData[p], rgbaData[p + 1], rgbaData[p + 2]);
        }

        const minCodeSize = 8;
        writeByte(minCodeSize);
        const compressed = lzwEncode(indices, minCodeSize);
        for (let i = 0; i < compressed.length; i += 255) {
          const chunkLen = Math.min(255, compressed.length - i);
          writeByte(chunkLen);
          for (let j = 0; j < chunkLen; j++) writeByte(compressed[i + j]);
        }
        writeByte(0x00);
      },
      finish() {
        writeByte(0x3B); // GIF trailer
        return new Uint8Array(bytes);
      }
    };
  }

  global.DriftWallGIF = { createGIFEncoder };
})(window);
