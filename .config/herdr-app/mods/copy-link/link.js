import { exec, notify, setShared, shared } from "herdr";

export async function handleLink({ link }) {
  const expires = shared("copy-link.expires");
  const destination = link.kind === "file" ? link.path : link.url;
  if (!destination || typeof expires !== "number" || Date.now() >= expires) return "pass";
  setShared("copy-link.expires", null);
  try {
    const result = await exec("/bin/sh", ["-c", 'printf "%s" "$1" | /usr/bin/pbcopy', "copy-link", destination]);
    if (result.code !== 0) throw new Error("pbcopy failed");
    notify({ title: "Link copied", level: "success" });
  } catch {
    notify({ title: "Could not copy the link", level: "error" });
  }
  return "handled";
}
