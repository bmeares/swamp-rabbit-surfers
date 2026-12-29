// Only read the camera position, true heading and 35 mm equivalent focal
// length. All TIFF offsets are relative to the JPEG's Exif segment.
// Tags: https://exiftool.org/TagNames/GPS.html and EXIF.html
function photoExif(buffer) {
  const jpeg = new DataView(buffer);
  if (jpeg.byteLength < 4 || jpeg.getUint16(0) !== 0xffd8) return null;
  for (let at = 2; at + 4 <= jpeg.byteLength; ) {
    if (jpeg.getUint8(at++) !== 0xff) return null;
    while (at < jpeg.byteLength && jpeg.getUint8(at) === 0xff) at++;
    if (at + 3 > jpeg.byteLength) break;
    const marker = jpeg.getUint8(at++);
    if (marker === 0xda || marker === 0xd9) break;
    if (marker === 1 || (marker >= 0xd0 && marker < 0xd8)) continue;
    const length = jpeg.getUint16(at);
    if (length < 2 || at + length > jpeg.byteLength) break;
    if (marker === 0xe1 && length >= 16 && jpeg.getUint32(at + 2) === 0x45786966
        && jpeg.getUint16(at + 6) === 0) {
      const data = new DataView(buffer, at + 8, length - 8);
      const little = data.getUint16(0) === 0x4949;
      const u16 = offset => data.getUint16(offset, little);
      const u32 = offset => data.getUint32(offset, little);
      if ((!little && u16(0) !== 0x4d4d) || u16(2) !== 42) break;
      function entry(start, tag, type, count) {
        if (start < 8 || start + 2 > data.byteLength) return null;
        const end = start + 2 + u16(start) * 12;
        if (end > data.byteLength) return null;
        for (let i = start + 2; i < end; i += 12) {
          if (u16(i) === tag && u16(i + 2) === type && u32(i + 4) === count) return i + 8;
        }
        return null;
      }
      const exif = entry(u32(4), 0x8769, 4, 1);
      const lens = exif && entry(u32(exif), 0xa405, 3, 1);
      const camera = {mm: lens ? u16(lens) || null : null, location:null};
      const pointer = entry(u32(4), 0x8825, 4, 1);
      if (!pointer) return camera;
      const gps = u32(pointer);
      function letter(tag) {
        const ptr = entry(gps, tag, 2, 2);
        return ptr ? String.fromCharCode(data.getUint8(ptr)) : "";
      }
      function numbers(tag, n) {
        const ptr = entry(gps, tag, 5, n);
        if (!ptr) return [];
        const start = u32(ptr);
        if (start < 8 || start + 8 * n > data.byteLength) return [];
        return Array.from({length:n}, (_,i) => u32(start + 8*i) / u32(start + 8*i + 4));
      }
      function coordinate(tag, plus, minus, max) {
        const sign = letter(tag);
        const [d,m,s] = numbers(tag+1,3);
        const deg = d + m/60 + s/3600;
        if (!(deg <= max && m < 60 && s < 60)) return NaN;
        return sign === plus ? deg : sign === minus ? -deg : NaN;
      }
      const lat = coordinate(1,"N","S",90), lon = coordinate(3,"E","W",180);
      if (!Number.isFinite(lat) || !Number.isFinite(lon)) return camera;
      const [angle] = numbers(17,1);
      // Image direction is distinct from direction of travel. Magnetic
      // bearings require a correction for the place and date of the picture.
      const bearing = letter(16) === "T" && angle >= 0 && angle < 360 ? angle : null;
      camera.location = {lat, lon, bearing};
      return camera;
    }
    at += length;
  }
  return null;
}

// A 35 mm equivalent focal length describes the diagonal of a 36×24 mm
// frame. Scale the decoded (orientation-corrected) photo exactly as the
// comparison pane does, then solve for Godot's vertical angle in a 3:2 view.
function photoFov(mm, width, height, fill) {
  if (!(mm > 0 && width > 0 && height > 0)) return null;
  const scale = (fill ? Math.max : Math.min)(1.5 / width, 1 / height);
  const diagonal = Math.hypot(width, height) * scale;
  const fov = 360 / Math.PI * Math.atan(Math.hypot(36, 24) / (2 * mm * diagonal));
  return fov >= 15 && fov <= 110 ? Math.round(fov * 10) / 10 : null;
}
