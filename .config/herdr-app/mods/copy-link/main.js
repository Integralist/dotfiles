import { View, div } from "gpui-kit";
import { checking, closeOverlay, notify, props, setShared } from "herdr";

export default class CopyLink extends View {
  init(_props, cx) {
    if (checking()) return;
    const { overlay } = props();
    setShared("copy-link.expires", Date.now() + 15_000);
    notify({ title: "Command-click a link to copy it", timeout: 4000 });
    // Let Herdr finish opening the overlay before closing it.
    if (overlay) cx.timer.after(1, () => closeOverlay(overlay));
  }

  render() { return div(); }
}
