# apple-mcp

Native [Model Context Protocol](https://modelcontextprotocol.io) servers for Apple apps on macOS, written in Swift.
Each server is a single small binary with no dependencies beyond macOS itself, and can be installed on its own.

| Server | App | Status |
| --- | --- | --- |
| `reminders-mcp` | Reminders | Available |
| `calendar-mcp` | Calendar | Planned |
| `mail-mcp` | Mail | Planned |

They work with any MCP client that launches servers over stdio: Claude Code, Claude Desktop, and other agents.

## reminders-mcp

Lets an assistant read and manage your reminders, including the parts Apple's public API leaves out:

- Lists: create, rename, recolor, delete; open counts and the default list.
- Reminders: title, notes, due and start dates (all-day or timed), priority, alarms, repeat rules, links, completion,
  moving between lists.
- Subtasks: create, re-parent, make top-level. Completing a parent completes its subtasks; deleting it deletes them.
- Tags and flags, with a tag overview so the assistant reuses your existing tags.
- Sections inside lists: create, rename, delete, and put reminders in or take them out.
- Image attachments from files.
- Search with the Reminders smart lists (today, scheduled, flagged, overdue) plus filters for lists, text, tags,
  priority, dates and parent, sorting and paging.

### Tools

| Tool | What it does |
| --- | --- |
| `list_lists` | Lists with ids, sections, open counts and the default list |
| `list_tags` | Tags on open reminders, most used first |
| `search_reminders` | Find reminders by smart list and filters, paged |
| `get_reminders` | Full details by id, including subtasks |
| `create_reminders` | Create up to 100 reminders in one call |
| `update_reminders` | Change up to 100 reminders; `null` clears a field |
| `delete_reminders` | Delete reminders and their subtasks |
| `save_list` / `delete_list` | Create, rename, recolor or delete a list |
| `save_section` / `delete_section` | Create, rename or delete a section in a list |

Dates are local time: `YYYY-MM-DD` for a day, `YYYY-MM-DDTHH:MM` for a time. Lists and sections can be named by name
or id. Read-only tools are marked as such, and the delete tools as destructive, so clients can ask before running them.

## Install

Requires macOS 14 or later. Building needs Xcode 16 or later (Swift 6).

```bash
git clone https://github.com/pawel42/apple-mcp.git
```

```bash
cd apple-mcp && make install
```

This builds universal binaries and installs them to `~/.local/bin`. Set `PREFIX` to install elsewhere, or
`SERVERS=reminders-mcp` to install one server. Homebrew and Claude marketplace packages are planned.

### Add it to your assistant

Claude Code:

```bash
claude mcp add reminders -- ~/.local/bin/reminders-mcp
```

Claude Desktop, in `~/Library/Application Support/Claude/claude_desktop_config.json` (use your full home path):

```json
{
  "mcpServers": {
    "reminders": { "command": "/Users/you/.local/bin/reminders-mcp" }
  }
}
```

Any other MCP client: run `reminders-mcp` as a stdio server.

### Allow access to Reminders

macOS asks for permission the first time the server touches your reminders. To grant it up front, run:

```bash
~/.local/bin/reminders-mcp authorize
```

The permission belongs to the `reminders-mcp` binary itself, not to the app that launches it, so one grant covers
every assistant. You can change it in System Settings > Privacy & Security > Reminders. The binaries are ad-hoc
signed, so macOS asks again after you install a new build.

## How it works

- Everything stays on your Mac. The servers make no network requests.
- Core reminder data goes through Apple's public EventKit framework. Tags, flags, subtasks, sections, links and
  images go through ReminderKit, the private framework the Reminders app itself uses. The server checks every
  private method before calling it; if a macOS update removes one, those features report that they're unavailable
  and everything else keeps working.
- The protocol layer is a small built-in implementation of MCP (JSON-RPC over stdio), so the binary has no
  third-party dependencies. An idle server uses about 11 MB of memory and no CPU.

## Development

```text
Sources/
  MCPCore/          MCP protocol: JSON-RPC, stdio transport, server, typed tools, JSON Schema helpers
  AppleMCPKit/      Shared by all servers: dates, launcher, privacy-permission setup
  RemindersCore/    Reminders data access (EventKit + ReminderKit) behind repository protocols
  RemindersMCP/     The Reminders tools and server definition
  reminders-mcp/    The executable and its Info.plist
Tests/              Swift Testing suites for each target
```

```bash
make test
```

```bash
make lint
```

`make format` fixes formatting, and `make release` builds signed universal binaries into `dist/`.

A new server follows the same shape: a `<App>Core` target for data access, an `<App>MCP` target with one file per
tool, and a thin executable with an embedded Info.plist for its privacy prompt.

## License

MIT. See [LICENSE](LICENSE).
