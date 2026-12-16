import { View, div } from "gpui-kit";
import { checking, focused, nextCommand, panes, run } from "herdr";
import { scroll } from "./scroll.js";

export default class PiScroll extends View {
  init(_props, cx) {
    if (checking()) return;
    cx.spawn(async () => {
      for (;;) {
        const direction = await nextCommand();
        try {
          scroll(direction, focused(), panes(), run);
        } catch (error) {
          // A closed pane must not stop the listener for subsequent commands.
          console.log(`pi-scroll: ${error}`);
        }
      }
    });
  }

  render() { return div(); }
}
