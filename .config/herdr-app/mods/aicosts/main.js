import { View, div } from "gpui-kit";
import { v_flex, h_flex } from "gpui-base";
import { exec, theme, window, checking } from "herdr";
import { parseAnsiLine, afterMarker } from "./ansi.js";

const REFRESH_MS = 5 * 60 * 1000;
const DAYS = "1"; // aicosts argument: how many days back
const MARKER = "@@aicosts-start@@"; // printed first, so .zshrc noise can be dropped

export default class AiCosts extends View {
  init(_props, cx) {
    this.text = "Loading aicosts...";
    this.running = false;
    if (checking()) return;
    cx.timer.every(REFRESH_MS, (cx) => this.refresh(cx));
    this.refresh(cx);
  }

  refresh(cx) {
    // Skip while hidden, and never overlap a slow run.
    if (this.running || window()?.visible === false) return;
    this.running = true;
    cx.spawn(async (cx) => {
      try {
        // aicosts is a zsh function: an interactive shell loads it.
        // CLICOLOR_FORCE makes aicosts colour its piped output; ansi.js
        // turns those codes into styled text.
        const cmd = `print -r -- ${MARKER}; CLICOLOR_FORCE=1 aicosts ${DAYS}`;
        const r = await exec("zsh", ["-ic", cmd], { timeout: 120000 });
        this.text = afterMarker(r.stdout, MARKER).trim() || r.stderr.trim() || "aicosts printed nothing";
      } catch (e) {
        this.text = `aicosts failed: ${e}`;
      }
      this.running = false;
      cx.notify();
    });
  }

  render(_cx) {
    const t = theme();
    return v_flex()
      .id("aicosts-root")
      .size_full()
      .bg(t.surface)
      .p(10)
      .text_size(12)
      .text_color(t.foreground)
      .font_family("Menlo")
      .overflow_y_scrollbar()
      .children(this.text.split("\n").map((line, i) =>
        h_flex().id(`l-${i}`).whitespace_nowrap().children(styledRuns(line))));
  }
}

function styledRuns(line) {
  const runs = parseAnsiLine(line);
  if (runs.length === 0) return [div().child(" ")];
  return runs.map((run, j) => {
    let el = div().id(`r-${j}`).child(run.text);
    if (run.color) el = el.text_color(run.color);
    if (run.bold) el = el.font_bold();
    return el;
  });
}
