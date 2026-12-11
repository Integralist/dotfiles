// Turns coloured shell output into styled runs a mod can draw.
// Understands SGR 0 (reset), 1 (bold), 2 (dim), 22 (normal intensity) and
// 38;5;N (256-colour foreground). Every other escape sequence is dropped, so
// stray codes never show as junk.
const CUBE = [0, 95, 135, 175, 215, 255];
const hex = (n) => n.toString(16).padStart(2, "0");
const PLAIN = { color: null, bold: false, dim: false };

// xterm 256-colour index to "#rrggbb". Entries 0-15 depend on the terminal's
// theme, so they are not mapped (null: keep the default text colour).
export function xterm256(n) {
  if (n >= 16 && n <= 231) {
    const i = n - 16;
    const rgb = [CUBE[Math.floor(i / 36)], CUBE[Math.floor(i / 6) % 6], CUBE[i % 6]];
    return `#${rgb.map(hex).join("")}`;
  }
  if (n >= 232 && n <= 255) {
    const v = hex(8 + (n - 232) * 10);
    return `#${v}${v}${v}`;
  }
  return null;
}

export function parseAnsiLine(line) {
  const runs = [];
  let style = PLAIN;
  let last = 0;
  const push = (text) => {
    if (text) runs.push({ text, ...style });
  };
  for (const m of line.matchAll(/\x1b\[([0-9;?]*)([A-Za-z])/g)) {
    push(line.slice(last, m.index));
    last = m.index + m[0].length;
    if (m[2] !== "m") continue;
    const codes = m[1] === "" ? [0] : m[1].split(";").map(Number);
    for (let i = 0; i < codes.length; i++) {
      if (codes[i] === 0) {
        style = PLAIN;
      } else if (codes[i] === 1) {
        style = { ...style, bold: true };
      } else if (codes[i] === 2) {
        style = { ...style, dim: true };
      } else if (codes[i] === 22) {
        style = { ...style, bold: false, dim: false };
      } else if (codes[i] === 38 && codes[i + 1] === 5) {
        style = { ...style, color: xterm256(codes[i + 2]) };
        i += 2;
      }
    }
  }
  push(line.slice(last));
  return runs;
}

// Drops shell start-up noise: returns what follows the marker line, or the
// whole text if the marker never appeared.
export function afterMarker(text, marker) {
  const at = text.indexOf(`${marker}\n`);
  return at < 0 ? text : text.slice(at + marker.length + 1);
}
