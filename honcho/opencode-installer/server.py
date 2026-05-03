import asyncio
import os
from mcp.server import Server
from mcp.server.stdio import stdio_server
from mcp.types import Tool, TextContent
from honcho import Honcho

HONCHO_BASE_URL = os.environ.get("HONCHO_BASE_URL", "http://localhost:8000")
HONCHO_WORKSPACE = os.environ.get("HONCHO_WORKSPACE", "opencode")
HONCHO_PROJECT = os.environ.get("HONCHO_PROJECT", os.path.basename(os.getcwd()))

_active_project: str | None = None


def get_active_project() -> str:
    return _active_project if _active_project is not None else HONCHO_PROJECT


honcho = Honcho(
    workspace_id=HONCHO_WORKSPACE,
    base_url=HONCHO_BASE_URL,
    api_key="local",
)

app = Server("honcho")


@app.list_tools()
async def list_tools() -> list[Tool]:
    return [
        Tool(
            name="honcho_remember",
            description=(
                "Save important context, decisions, or notes about the current project to long-term memory. "
                "Use this after completing significant work, making architectural decisions, or discovering "
                "important facts about the codebase that should be remembered in future sessions."
            ),
            inputSchema={
                "type": "object",
                "properties": {
                    "content": {
                        "type": "string",
                        "description": "The context or information to remember about this project.",
                    },
                    "project": {
                        "type": "string",
                        "description": "Project name (defaults to current directory name if not provided).",
                    },
                },
                "required": ["content"],
            },
        ),
        Tool(
            name="honcho_recall",
            description=(
                "Query long-term memory about the current project. Use this at the start of a session "
                "or when you need to recall past decisions, context, or facts about the project."
            ),
            inputSchema={
                "type": "object",
                "properties": {
                    "query": {
                        "type": "string",
                        "description": "What you want to recall, e.g. 'What architectural decisions were made?' or 'What was the last thing worked on?'",
                    },
                    "project": {
                        "type": "string",
                        "description": "Project name (defaults to current directory name if not provided).",
                    },
                },
                "required": ["query"],
            },
        ),
        Tool(
            name="honcho_set_project",
            description=(
                "Override the active project name for this session. Use this when the current directory name "
                "is not representative of the project (e.g. generic folder names like 'src' or 'app'). "
                "The override persists for the duration of this MCP server process."
            ),
            inputSchema={
                "type": "object",
                "properties": {
                    "project": {
                        "type": "string",
                        "description": "The project name to use as the peer ID in Honcho memory.",
                    },
                },
                "required": ["project"],
            },
        ),
        Tool(
            name="honcho_get_profile",
            description=(
                "Get a quick profile summary of the current project — key facts, decisions, and traits "
                "that have been consolidated over time. Faster than honcho_recall for a general overview."
            ),
            inputSchema={
                "type": "object",
                "properties": {
                    "project": {
                        "type": "string",
                        "description": "Project name (defaults to current directory name if not provided).",
                    },
                },
                "required": [],
            },
        ),
    ]


@app.call_tool()
async def call_tool(name: str, arguments: dict) -> list[TextContent]:
    global _active_project
    project_id = arguments.get("project", get_active_project())

    if name == "honcho_set_project":
        _active_project = arguments["project"]
        return [TextContent(type="text", text=f"Active project set to '{_active_project}'.")]

    if name == "honcho_remember":
        peer = await honcho.aio.peer(project_id)
        session = await honcho.aio.session(f"{project_id}-opencode")
        await session.aio.add_peers([(peer, {"observe_me": True, "observe_others": False})])
        await session.aio.add_messages([peer.message(arguments["content"])])
        return [TextContent(type="text", text=f"Saved to memory for project '{project_id}'.")]

    elif name == "honcho_recall":
        peer = await honcho.aio.peer(project_id)
        response = await peer.aio.chat(arguments["query"])
        return [TextContent(type="text", text=response)]

    elif name == "honcho_get_profile":
        project_id = arguments.get("project", get_active_project())
        peer = await honcho.aio.peer(project_id)
        response = await peer.aio.chat(
            "Give me a concise summary of this project: key facts, tech stack, recent decisions, and current state."
        )
        return [TextContent(type="text", text=response)]

    return [TextContent(type="text", text=f"Unknown tool: {name}")]


async def main():
    async with stdio_server() as (read_stream, write_stream):
        await app.run(read_stream, write_stream, app.create_initialization_options())


if __name__ == "__main__":
    asyncio.run(main())
