// Dev-only file server (RiftRush) for MCP-driven sync (no Rojo plugin click needed).
// Serves every Luau file of the Rojo tree as JSON: GET http://localhost:34901/files
// Studio side: tools/dev/devsync.luau (run via MCP execute_luau in Edit mode).
const http = require("http");
const fs = require("fs");
const path = require("path");

const ROOT = path.resolve(__dirname, "../..");
const PORT = 34901;
const project = JSON.parse(fs.readFileSync(path.join(ROOT, "default.project.json"), "utf8"));

// Collect { instancePath: "ReplicatedStorage/Shared", dir } pairs from the project tree.
function mounts(node, prefix, out) {
  for (const [name, child] of Object.entries(node)) {
    if (name.startsWith("$") || typeof child !== "object") continue;
    const p = prefix ? `${prefix}/${name}` : name;
    if (child.$path) out.push({ inst: p, dir: path.join(ROOT, child.$path) });
    mounts(child, p, out);
  }
  return out;
}

function classOf(file) {
  if (file.endsWith(".server.luau")) return ["Script", file.slice(0, -12)];
  if (file.endsWith(".client.luau")) return ["LocalScript", file.slice(0, -12)];
  if (file.endsWith(".luau")) return ["ModuleScript", file.slice(0, -5)];
  return null;
}

function walk(dir, inst, out) {
  for (const entry of fs.readdirSync(dir, { withFileTypes: true })) {
    const full = path.join(dir, entry.name);
    if (entry.isDirectory()) walk(full, `${inst}/${entry.name}`, out);
    else {
      const c = classOf(entry.name);
      if (c) out.push({ path: `${inst}/${c[1]}`, class: c[0], source: fs.readFileSync(full, "utf8") });
    }
  }
  return out;
}

http
  .createServer((req, res) => {
    if (req.url !== "/files") {
      res.writeHead(404).end();
      return;
    }
    const files = [];
    for (const m of mounts(project.tree, "", [])) walk(m.dir, m.inst, files);
    res.writeHead(200, { "Content-Type": "application/json" });
    res.end(JSON.stringify({ files, roots: mounts(project.tree, "", []).map((m) => m.inst) }));
  })
  .listen(PORT, () => console.log(`devsync on http://localhost:${PORT}/files`));
