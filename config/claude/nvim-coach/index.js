#!/usr/bin/env node
import { Server } from "@modelcontextprotocol/sdk/server/index.js";
import { StdioServerTransport } from "@modelcontextprotocol/sdk/server/stdio.js";
import {
  CallToolRequestSchema,
  ListToolsRequestSchema,
} from "@modelcontextprotocol/sdk/types.js";
import { readFileSync, readdirSync, statSync } from "fs";
import { join, relative } from "path";
import { spawnSync } from "child_process";
import { fileURLToPath } from "url";

const NVIM_CONFIG_DIR =
  process.env.NVIM_CONFIG_DIR ?? fileURLToPath(new URL("../../nvim", import.meta.url));

function getAllFiles(dir, fileList = []) {
  let entries;
  try {
    entries = readdirSync(dir);
  } catch {
    return fileList;
  }
  for (const entry of entries) {
    const fullPath = join(dir, entry);
    let stat;
    try {
      stat = statSync(fullPath);
    } catch {
      continue;
    }
    if (stat.isDirectory()) {
      getAllFiles(fullPath, fileList);
    } else if (entry.endsWith(".lua") || entry.endsWith(".md")) {
      fileList.push(fullPath);
    }
  }
  return fileList;
}

const server = new Server(
  { name: "nvim-coach", version: "1.0.0" },
  { capabilities: { tools: {} } }
);

server.setRequestHandler(ListToolsRequestSchema, async () => ({
  tools: [
    {
      name: "list_nvim_config_files",
      description:
        "List all nvim configuration files (Lua + Markdown). Use this to orient before reading specific files.",
      inputSchema: { type: "object", properties: {} },
    },
    {
      name: "read_nvim_config",
      description:
        "Read a specific nvim config file by its relative path from the nvim config root (e.g. 'lua/config/keymaps.lua'). Use list_nvim_config_files first to find valid paths.",
      inputSchema: {
        type: "object",
        properties: {
          path: {
            type: "string",
            description: "Relative path from the nvim config root directory",
          },
        },
        required: ["path"],
      },
    },
    {
      name: "search_nvim_config",
      description:
        "Search through all nvim config files for a keyword or pattern. Useful for finding where a plugin, keymap, or option is configured.",
      inputSchema: {
        type: "object",
        properties: {
          query: {
            type: "string",
            description: "Literal string or regex pattern to search for",
          },
        },
        required: ["query"],
      },
    },
    {
      name: "get_nvim_context",
      description:
        "Get the current nvim buffer context (file path, filetype, cursor position, surrounding code) last captured with <leader>nc in nvim. Use this when the user asks about what they're looking at or working on in their editor.",
      inputSchema: { type: "object", properties: {} },
    },
  ],
}));

server.setRequestHandler(CallToolRequestSchema, async (request) => {
  const { name, arguments: args } = request.params;

  if (name === "list_nvim_config_files") {
    const files = getAllFiles(NVIM_CONFIG_DIR);
    const relPaths = files.map((f) => relative(NVIM_CONFIG_DIR, f));
    return {
      content: [
        {
          type: "text",
          text:
            relPaths.length > 0
              ? relPaths.join("\n")
              : "No config files found.",
        },
      ],
    };
  }

  if (name === "read_nvim_config") {
    const requestedPath = args.path;
    // Prevent path traversal
    const fullPath = join(NVIM_CONFIG_DIR, requestedPath);
    if (!fullPath.startsWith(NVIM_CONFIG_DIR)) {
      return {
        content: [{ type: "text", text: "Access denied: path out of bounds" }],
        isError: true,
      };
    }
    try {
      const content = readFileSync(fullPath, "utf-8");
      return { content: [{ type: "text", text: content }] };
    } catch {
      return {
        content: [
          {
            type: "text",
            text: `File not found: ${requestedPath}\nRun list_nvim_config_files to see available paths.`,
          },
        ],
        isError: true,
      };
    }
  }

  if (name === "search_nvim_config") {
    const result = spawnSync(
      "rg",
      ["--with-filename", "-n", "-i", args.query, NVIM_CONFIG_DIR],
      { encoding: "utf-8" }
    );
    const output = result.stdout?.trim();
    return {
      content: [
        {
          type: "text",
          text: output || "No results found.",
        },
      ],
    };
  }

  if (name === "get_nvim_context") {
    try {
      const raw = readFileSync("/tmp/nvim-context.json", "utf-8");
      const ctx = JSON.parse(raw);
      const lines = ctx.lines
        .map((line, i) => {
          const lineNum = ctx.context_start_line + i;
          const marker = lineNum === ctx.cursor_line ? "►" : " ";
          return `${marker} ${String(lineNum).padStart(4)}: ${line}`;
        })
        .join("\n");
      const text =
        `File:     ${ctx.file}\n` +
        `Filetype: ${ctx.filetype}\n` +
        `Cursor:   line ${ctx.cursor_line}, col ${ctx.cursor_col}\n\n` +
        lines;
      return { content: [{ type: "text", text }] };
    } catch {
      return {
        content: [
          {
            type: "text",
            text: "No context captured yet. In nvim, press <leader>nc to capture the current buffer context, then ask your question.",
          },
        ],
        isError: true,
      };
    }
  }

  return {
    content: [{ type: "text", text: `Unknown tool: ${name}` }],
    isError: true,
  };
});

async function main() {
  const transport = new StdioServerTransport();
  await server.connect(transport);
}

main().catch((err) => {
  process.stderr.write(`Fatal: ${err.message}\n`);
  process.exit(1);
});
