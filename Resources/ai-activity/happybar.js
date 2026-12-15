// OpenCode 2 server plugin. Forward lifecycle metadata only.
import { spawn } from "node:child_process";

const events = {
  "session.execution.started": "UserPromptSubmit",
  "session.tool.called": "PreToolUse",
  "session.execution.succeeded": "Stop",
  "session.execution.failed": "StopFailure",
  "session.execution.interrupted": "Interrupt",
};

export default {
  id: "happybar-activity",
  async setup(ctx) {
    const controller = new AbortController();
    const stream = ctx.event.subscribe({ types: Object.keys(events), signal: controller.signal });
    async function observe() {
      for await (const event of stream) {
        const data = event.properties ?? event.data ?? event;
        const child = spawn("/Applications/Happybar.app/Contents/MacOS/HappybarActivity", ["opencode"],
          { stdio: ["pipe", "ignore", "ignore"] });
        child.on("error", () => {});
        child.stdin.on("error", () => {});
        child.stdin.end(JSON.stringify({
          hook_event_name: events[event.type],
          session_id: data.sessionID ?? event.sessionID ?? data.session_id ?? "",
          tool_name: typeof data.tool === "string" ? data.tool : data.name,
        }));
      }
    }
    observe().catch(error => { if (!controller.signal.aborted) console.warn("Happybar activity stream ended", error.name); });
    return () => controller.abort();
  },
};
