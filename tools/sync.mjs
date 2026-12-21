import fs from "node:fs";
import path from "node:path";
import { spawn } from "node:child_process";

const ROOT = path.resolve(path.dirname(new URL(import.meta.url).pathname.replace(/^\/([A-Za-z]:)/, "$1")), "..");
const SRC = path.join(ROOT, "src");
const TARGET_STUDIO_NAME = process.env.STUDIO_NAME || "Place1";
const TARGET_STUDIO_ID = process.env.STUDIO_ID || "";
const DO_BUILD = process.argv.includes("--build");

const ROOTS = [
  { dir: "shared", service: "ReplicatedStorage", rootFolder: "Shared" },
  { dir: "server", service: "ServerScriptService", rootFolder: "Server" },
  { dir: "client", service: "StarterPlayer", subPath: ["StarterPlayerScripts"], rootFolder: "Client" },
  { dir: "world", service: "ServerStorage", rootFolder: "WorldBuilders" },
];

function walkLuau(dir, base = dir, out = []) {
  if (!fs.existsSync(dir)) return out;
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) {
      walkLuau(full, base, out);
    } else if (entry.name.endsWith(".luau")) {
      out.push({ full, rel: path.relative(base, full).replace(/\\/g, "/") });
    }
  }
  return out;
}

function luauLongString(str) {
  let eq = "";
  while (str.includes(`]${eq}]`)) eq += "=";
  return `[${eq}[\n${str}]${eq}]`;
}

function parseScriptMeta(relPath) {
  const parts = relPath.split("/");
  const file = parts.pop();
  let className = "ModuleScript";
  let name = file.slice(0, -5);
  if (file.endsWith(".server.luau")) {
    className = "Script";
    name = file.slice(0, -12);
  } else if (file.endsWith(".client.luau")) {
    className = "LocalScript";
    name = file.slice(0, -12);
  }
  return { folders: parts, name, className };
}

class McpClient {
  constructor() {
    this.proc = spawn("cmd.exe", ["/c", "cd /d %LOCALAPPDATA%\\Roblox && .\\mcp.bat"], {
      stdio: ["pipe", "pipe", "pipe"],
    });
    this.nextId = 1;
    this.pending = new Map();
    this.buf = "";
    this.proc.stdout.on("data", (chunk) => {
      this.buf += chunk.toString("utf8");
      let idx;
      while ((idx = this.buf.indexOf("\n")) !== -1) {
        const line = this.buf.slice(0, idx).trim();
        this.buf = this.buf.slice(idx + 1);
        if (!line) continue;
        try {
          const msg = JSON.parse(line);
          if (msg.id && this.pending.has(msg.id)) {
            const { resolve, reject } = this.pending.get(msg.id);
            this.pending.delete(msg.id);
            if (msg.error) reject(new Error(JSON.stringify(msg.error)));
            else resolve(msg.result);
          }
        } catch {}
      }
    });
    this.proc.stderr.on("data", () => {});
  }

  request(method, params) {
    const id = this.nextId++;
    const payload = JSON.stringify({ jsonrpc: "2.0", id, method, params }) + "\n";
    return new Promise((resolve, reject) => {
      this.pending.set(id, { resolve, reject });
      this.proc.stdin.write(payload);
    });
  }

  notify(method, params) {
    this.proc.stdin.write(JSON.stringify({ jsonrpc: "2.0", method, params }) + "\n");
  }

  async callTool(name, args) {
    const res = await this.request("tools/call", { name, arguments: args });
    if (res?.isError) {
      throw new Error(`Tool ${name} error: ${JSON.stringify(res.content)}`);
    }
    const text = (res?.content || []).map((c) => c.text || "").join("\n");
    return text;
  }

  close() {
    try { this.proc.kill(); } catch {}
  }
}

async function main() {
  const mcp = new McpClient();
  try {
    await mcp.request("initialize", {
      protocolVersion: "2024-11-05",
      capabilities: {},
      clientInfo: { name: "6gen2-sync", version: "0.1.0" },
    });
    mcp.notify("notifications/initialized", {});

    const studiosRaw = await mcp.callTool("list_roblox_studios", {});
    const parsed = JSON.parse(studiosRaw);
    const studios = parsed.studios || [];
    const target = studios.find((s) =>
      (TARGET_STUDIO_ID && s.id === TARGET_STUDIO_ID) ||
      (!TARGET_STUDIO_ID && s.name === TARGET_STUDIO_NAME)
    );
    if (!target) {
      throw new Error(`Target studio not found. Available: ${studios.map((s) => `${s.name} (${s.id})`).join(", ")}`);
    }
    if (target.name.toLowerCase().includes("6gen.rbxl")) {
      throw new Error(`Refusing to write to ${target.name}!`);
    }
    console.log(`Connected to Studio: ${target.name} (${target.id}) [${target.mode}]`);

    let count = 0;
    for (const rootCfg of ROOTS) {
      const files = walkLuau(path.join(SRC, rootCfg.dir));
      for (const f of files) {
        const meta = parseScriptMeta(f.rel);
        const source = fs.readFileSync(f.full, "utf8");
        const folderPath = [...(rootCfg.subPath || []), rootCfg.rootFolder, ...meta.folders];
        const pathLua = folderPath.map((p) => JSON.stringify(p)).join(", ");
        const code = `
local svc = game:GetService(${JSON.stringify(rootCfg.service)})
local cur: Instance = svc
for _, seg in { ${pathLua} } do
  local nxt = cur:FindFirstChild(seg)
  if not nxt then
    local folder = Instance.new("Folder")
    folder.Name = seg
    folder.Parent = cur
    nxt = folder
  end
  cur = nxt
end
local existing = cur:FindFirstChild(${JSON.stringify(meta.name)})
if existing and existing.ClassName ~= ${JSON.stringify(meta.className)} then
  existing:Destroy()
  existing = nil
end
if not existing then
  existing = Instance.new(${JSON.stringify(meta.className)})
  existing.Name = ${JSON.stringify(meta.name)}
  existing.Parent = cur
end
(existing :: any).Source = ${luauLongString(source)}
return "OK: " .. existing:GetFullName()
`;
        const out = await mcp.callTool("execute_luau", {
          studio_id: target.id,
          datamodel_type: "Edit",
          code,
        });
        count++;
        console.log(`[${count}] ${out.trim()}`);
      }
    }

    if (DO_BUILD) {
      console.log("Running World Builders in Edit mode...");
      const buildSteps = [
        { label: "Cleanup default Baseplate", code: `
local bp = workspace:FindFirstChild("Baseplate")
if bp then bp:Destroy() end
local sl = workspace:FindFirstChild("SpawnLocation")
if sl then sl:Destroy() end
return "Cleaned defaults"
` },
        { label: "BuildLightingAndAtmosphere", code: `
local mod = game:GetService("ServerStorage"):WaitForChild("WorldBuilders"):WaitForChild("BuildLightingAndAtmosphere")
local B = require(mod:Clone())
if typeof(B) == "table" and B.build then B.build() elseif typeof(B) == "function" then B() end
return "Lighting & Atmosphere built"
` },
        { label: "BuildQuarter", code: `
local mod = game:GetService("ServerStorage"):WaitForChild("WorldBuilders"):WaitForChild("BuildQuarter")
local B = require(mod:Clone())
if typeof(B) == "table" and B.build then B.build() elseif typeof(B) == "function" then B() end
return "St. Laurent Lock Quarter built"
` },
        { label: "BuildLabs", code: `
local mod = game:GetService("ServerStorage"):WaitForChild("WorldBuilders"):WaitForChild("BuildLabs")
local B = require(mod:Clone())
if typeof(B) == "table" and B.build then B.build() elseif typeof(B) == "function" then B() end
return "Royal Exhibition Pavilion (5 Labs) built"
` },
      ];
      for (const step of buildSteps) {
        const out = await mcp.callTool("execute_luau", {
          studio_id: target.id,
          datamodel_type: "Edit",
          code: step.code,
          timeout: 300,
        });
        console.log(`[BUILD] ${step.label}: ${out.trim()}`);
      }
    }
    console.log("Sync complete!");
  } finally {
    mcp.close();
  }
}

main().catch((err) => {
  console.error(err);
  process.exit(1);
});
