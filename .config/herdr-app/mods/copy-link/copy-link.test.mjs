import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { test } from "node:test";
import { SourceTextModule, SyntheticModule } from "node:vm";

const click = { link: { kind: "url", raw: "View PR", url: "https://example.com/?a=1&b=$HOME" } };

async function setup({ checking = false, copy = async () => ({ code: 0 }) } = {}) {
  const state = new Map();
  const notices = [], commands = [], closed = [];
  const host = {
    checking: () => checking,
    closeOverlay: (id) => closed.push(id),
    exec: async (...args) => { commands.push(args); return copy(); },
    notify: (notice) => notices.push(notice),
    props: () => ({ overlay: "test-overlay" }),
    setShared: (key, value) => state.set(key, value),
    shared: (key) => state.get(key),
  };
  const mocks = { herdr: host, "gpui-kit": { View: class {}, div: () => ({}) } };
  async function load(name) {
    const source = await readFile(new URL(name, import.meta.url), "utf8");
    const mod = new SourceTextModule(source);
    await mod.link((name) => new SyntheticModule(Object.keys(mocks[name]), function () {
      for (const [key, value] of Object.entries(mocks[name])) this.setExport(key, value);
    }));
    await mod.evaluate();
    return mod.namespace;
  }
  const { default: View } = await load("main.js");
  const { handleLink } = await load("link.js");
  const arm = () => new View().init({}, { timer: { after: (_, fn) => fn() } });
  return { arm, handleLink, state, notices, commands, closed };
}

test("an unarmed link keeps its normal behavior", async () => {
  const mod = await setup();
  assert.equal(await mod.handleLink(click), "pass");
  assert.deepEqual(mod.commands, []);
});

test("arming copies the destination exactly once and closes the overlay", async () => {
  const mod = await setup();
  mod.arm();
  assert.deepEqual(mod.closed, ["test-overlay"]);
  assert.equal(await mod.handleLink({ link: { kind: "file" } }), "pass");
  assert.equal(await mod.handleLink(click), "handled");
  assert.deepEqual(mod.commands, [["/bin/sh", ["-c", 'printf "%s" "$1" | /usr/bin/pbcopy', "copy-link", click.link.url]]]);
  assert.equal(await mod.handleLink(click), "pass");
});

test("a local file link copies the decoded plain path", async () => {
  const mod = await setup();
  const path = "/Users/me/My Project";
  mod.arm();
  assert.equal(await mod.handleLink({
    link: { kind: "file", raw: "file:///Users/me/My%20Project", path },
  }), "handled");
  assert.equal(mod.commands[0][1].at(-1), path);
});

test("expired arming leaves the normal opener alone", async () => {
  const mod = await setup();
  mod.arm();
  for (const key of mod.state.keys()) mod.state.set(key, Date.now() - 1);
  assert.equal(await mod.handleLink(click), "pass");
  assert.deepEqual(mod.commands, []);
});

test("a clipboard failure reports an error without opening the link", async () => {
  for (const copy of [async () => ({ code: 1 }), async () => { throw Error("unavailable"); }]) {
    const mod = await setup({ copy });
    mod.arm();
    assert.equal(await mod.handleLink(click), "handled");
    assert.equal(mod.notices.at(-1).level, "error");
    assert.equal(await mod.handleLink(click), "pass");
  }
});

test("the Herdr check does not arm copying", async () => {
  const mod = await setup({ checking: true });
  mod.arm();
  assert.equal(await mod.handleLink(click), "pass");
  assert.equal(mod.state.size, 0);
  assert.deepEqual(mod.notices, []);
});
