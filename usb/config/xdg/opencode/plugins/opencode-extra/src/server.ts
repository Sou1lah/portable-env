// Minimal V2 server half. OpenCode only lists a plugin as active (and serves its
// desktop `./gui-experimental` manifest to the desktop app) when it has a server
// half, so this exists to make the desktop plugin load. It does nothing else.
export default {
  id: "opencode-extra",
  setup() {},
}
