// What a shell-pane needs from its layout props.
const DEFAULT_MINUTES = 5;

// props: { cmd: "aicosts 1", minutes?: 10 }. cmd is required; minutes must be
// a number of at least 1, else the default applies.
export function paneConfig(props) {
  const cmd = typeof props?.cmd === "string" ? props.cmd.trim() : "";
  if (!cmd) {
    return { error: 'shell-pane needs a "cmd" prop, e.g. { "cmd": "aicosts 1" }' };
  }
  const minutes = Number.isFinite(props.minutes) && props.minutes >= 1 ? props.minutes : DEFAULT_MINUTES;
  return { cmd, ms: minutes * 60 * 1000 };
}

// Printed marker first, so the mod can drop .zshrc noise; CLICOLOR_FORCE makes
// the command colour its piped output (ansi.js turns that into styled text).
export function shellCommand(cmd, marker) {
  return `print -r -- ${marker}; CLICOLOR_FORCE=1 ${cmd}`;
}
