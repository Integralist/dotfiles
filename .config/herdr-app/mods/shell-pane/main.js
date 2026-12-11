import { View, div } from "gpui-kit";
import { v_flex, h_flex } from "gpui-base";
import { exec, theme, settings, window, checking, props } from "herdr";
import { parseAnsiLine, afterMarker } from "./ansi.js";
import { paneConfig, shellCommand } from "./config.js";

const MARKER = "@@shell-pane-start@@"; // printed first, so .zshrc noise can be dropped

// Runs a zsh command on an interval and shows its coloured output.
// Layout props: { "cmd": "aicosts 1", "minutes": 5 }.
export default class ShellPane extends View {
  init(_props, cx) {
    // Layout props come from props(), as in Herdr's own mods.
    this.config = paneConfig(props());
    this.text = this.config.error ?? `Loading ${this.config.cmd}...`;
    this.running = false;
    if (this.config.error || checking()) return;
    cx.timer.every(this.config.ms, (cx) => this.refresh(cx));
    this.refresh(cx);
  }

  refresh(cx) {
    // Skip while hidden, and never overlap a slow run.
    if (this.running || window()?.visible === false) return;
    this.running = true;
    cx.spawn(async (cx) => {
      try {
        // The commands are zsh functions: an interactive shell loads them.
        const cmd = shellCommand(this.config.cmd, MARKER);
        const r = await exec("zsh", ["-ic", cmd], { timeout: 120000 });
        this.text = afterMarker(r.stdout, MARKER).trim() || r.stderr.trim() || `${this.config.cmd} printed nothing`;
      } catch (e) {
        this.text = `${this.config.cmd} failed: ${e}`;
      }
      this.running = false;
      cx.notify();
    });
  }

  render(_cx) {
    const t = theme();
    return v_flex()
      .id("shell-pane-root")
      .size_full()
      .bg(t.surface)
      .p(10)
      .text_size(12)
      .text_color(t.foreground)
      .font_family(settings().font_family ?? "JetBrains Mono")
      .overflow_y_scrollbar()
      .children(this.text.split("\n").map((line, i) =>
        h_flex().id(`l-${i}`).whitespace_nowrap().children(styledRuns(line, t))));
  }
}

function styledRuns(line, t) {
  const runs = parseAnsiLine(line);
  if (runs.length === 0) return [div().child(" ")];
  return runs.map((run, j) => {
    let el = div().id(`r-${j}`).child(run.text);
    if (run.color) el = el.text_color(run.color);
    else if (run.dim) el = el.text_color(t.dim);
    if (run.bold) el = el.font_bold();
    return el;
  });
}
