export function scroll(direction, focus, panes, run) {
  const terminal = focus?.terminal;
  if (!terminal || (direction !== "up" && direction !== "down")) return;

  const pane = panes.find(p => p.terminal === terminal);
  // Only Pi on the alternate screen owns its scrollback.
  if (pane?.app === "pi" && pane.scroll === null) {
    run("terminal.send_key", { terminal, keys: "cmd-" + direction });
  } else {
    run("terminal.scroll", { terminal, pages: direction === "up" ? -0.5 : 0.5 });
  }
}
