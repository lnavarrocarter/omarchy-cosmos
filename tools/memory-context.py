#!/usr/bin/env python3
"""Publish and retrieve shared Markdown sections for the Cosmos memory scene."""

import argparse
import fcntl
import hashlib
import json
import os
from pathlib import Path
import re
import sys
import tempfile
import time
import uuid

PRESETS = (
    "ringed", "storm", "amethyst", "ice", "lava", "ocean", "desert", "toxic",
    "crystal", "forge",
)
ENGINES = ("codex", "claude", "copilot", "local")
IDENTIFIER = re.compile(r"[A-Za-z0-9][A-Za-z0-9._-]{0,79}")
AUTHOR = re.compile(r"^\[(codex|claude|copilot|local)\]")
HEADING = re.compile(r"^ {0,3}(#{1,6})[ \t]+(.*)$")
FENCE = re.compile(r"^ {0,3}(`{3,}|~{3,})(.*)$")


def section(text, title):
    """Extract an exact, unique ATX heading and its subsections."""
    lines = text.splitlines()
    headings = []
    fence = ""
    for index, line in enumerate(lines):
        marker = FENCE.match(line)
        if fence:
            if marker and marker[1].startswith(fence) and not marker[2].strip():
                fence = ""
            continue
        if marker:
            fence = marker[1]
            continue
        heading = HEADING.match(line)
        if heading:
            headings.append((index, len(heading[1]), re.sub(r"[ \t]+#+[ \t]*$", "", heading[2]).strip()))
    matches = [entry for entry in headings if entry[2] == title]
    if len(matches) != 1:
        raise ValueError(f"expected one heading named {title!r}, found {len(matches)}")
    start, level, _ = matches[0]
    end = next((index for index, depth, _ in headings if index > start and depth <= level),
               len(lines))
    return "\n".join(lines[start:end]).rstrip()


def memory_id(relative, section=""):
    """Stable ID shared with memory_probe.py: a whole document uses section ""."""
    return hashlib.sha256(json.dumps([relative, section], ensure_ascii=False).encode()).hexdigest()[:20]


def author(relative):
    """The agent that owns a shared Markdown, from its [agent] file prefix."""
    match = AUTHOR.match(Path(relative).name)
    return match[1] if match else None


def project_dir(root, project):
    if not isinstance(project, str) or not IDENTIFIER.fullmatch(project):
        raise ValueError("invalid project folder name")
    path = root / project
    if path.is_symlink() or not path.is_dir():
        raise ValueError(f"no project folder named {project!r} under {root}")
    return project


def document_path(root, relative):
    parts = Path(relative).parts
    if Path(relative).is_absolute() or len(parts) < 3 or parts[1] != "agentes" or any(p in ("..", ".") for p in parts):
        raise ValueError("use a path relative to the project root: PROJECT/agentes/FILE.md")
    path = (root / relative).resolve()
    if path.suffix.lower() != ".md" or not path.is_relative_to(root / parts[0] / "agentes"):
        raise ValueError("the Markdown must be inside the project's agentes directory")
    return path


def load_snapshot(path):
    fields = ("models", "projects", "agents", "memories", "transfers")
    if not path.exists():
        return {field: [] for field in fields}
    data = json.loads(path.read_text(encoding="utf-8"))
    if not isinstance(data, dict) or any(not isinstance(data.get(field), list) for field in fields):
        raise ValueError("invalid Cosmos memory snapshot")
    return data


def save_snapshot(path, data):
    with tempfile.NamedTemporaryFile(mode="w", encoding="utf-8", dir=path.parent,
                                     prefix=".memory-", delete=False) as output:
        temp = Path(output.name)
        try:
            json.dump(data, output, ensure_ascii=False, indent=2)
            output.write("\n")
            output.flush()
            os.replace(temp, path)
        finally:
            temp.unlink(missing_ok=True)


def find(rows, identifier):
    return next((row for row in rows if row["id"] == identifier), None)


def upsert(rows, entry):
    existing = find(rows, entry["id"])
    if existing is None:
        rows.append(entry)
    else:
        existing.update(entry)


def transfer(data, kind, memory, project, *, revision=False, agent=None):
    entry = {"id": uuid.uuid4().hex, "kind": kind, "memory": memory["id"], "project": project,
             "revision": revision, "at": round(time.time(), 3)}
    if agent:
        entry["agent"] = agent
    data["transfers"].append(entry)
    data["transfers"] = data["transfers"][-128:]


def touch(agent):
    """Sessions expire in memory_probe.py when they stop reporting activity."""
    agent["seen"] = round(time.time(), 3)


def run(args, data):
    if args.command == "start":
        model = find(data["models"], args.model)
        if model is None or args.preset:
            upsert(data["models"], {"id": args.model, "name": args.model,
                                    "preset": args.preset or "ringed"})
        upsert(data["projects"], {"id": args.project, "name": args.project})
        upsert(data["agents"], {"id": args.agent, "name": args.name or args.agent,
                                "engine": args.engine, "model": args.model,
                                "project": args.project, "seen": round(time.time(), 3)})
        return None
    if args.command == "recall":
        return recall(args, data)
    if args.command == "end":
        data["agents"] = [row for row in data["agents"] if row["id"] != args.agent]
        return None
    agent = find(data["agents"], args.agent)
    if agent is None:
        raise ValueError("start this agent session first")
    touch(agent)
    project = agent["project"]
    if args.command == "publish":
        source = document_path(args.projects_root, args.document)
        relative = source.relative_to(args.projects_root).as_posix()
        if relative.split("/")[0] != project:
            raise ValueError("publish from the project where this agent is working")
        content = section(source.read_text(encoding="utf-8"), args.section)
        identifier = memory_id(relative, args.section)
        revision = hashlib.sha256(content.encode()).hexdigest()
        previous = find(data["memories"], identifier)
        if previous is None or previous.get("revision") != revision:
            memory = {"id": identifier, "model": previous["model"] if previous else agent["model"],
                      "project": project, "document": relative, "section": args.section,
                      "revision": revision, "author": author(relative) or agent.get("engine")}
            upsert(data["memories"], memory)
            transfer(data, "write", memory, project, revision=previous is not None,
                     agent=agent.get("engine"))
        return identifier

    memory = find(data["memories"], args.memory)
    if memory is None or "document" not in memory:
        raise ValueError("unknown Markdown memory")
    source = document_path(args.projects_root, memory["document"])
    content = section(source.read_text(encoding="utf-8"), memory["section"])
    if hashlib.sha256(content.encode()).hexdigest() != memory["revision"]:
        raise ValueError("the section changed since publication, publish it again")
    transfer(data, "read", memory, project, agent=agent.get("engine"))
    return f'{memory["document"]} / {memory["section"]}\n\n{content}'


def recall(args, data):
    """Return a shared Markdown (or one section) and record that args.agent read
    it for args.project. No session is needed; the reader's ship appears for an
    hour. The memory belongs to the document's author, from its [agent] prefix."""
    reader_project = project_dir(args.projects_root, args.project)
    source = document_path(args.projects_root, args.document)
    relative = source.relative_to(args.projects_root).as_posix()
    text = source.read_text(encoding="utf-8")
    content = section(text, args.section) if args.section else text.rstrip()
    identifier = memory_id(relative, args.section or "")
    memory = find(data["memories"], identifier) or {"id": identifier}
    memory.update({"project": relative.split("/")[0], "document": relative,
                   "section": args.section or "",
                   "revision": hashlib.sha256(content.encode()).hexdigest()})
    owner = author(relative)
    if owner:
        memory["author"] = owner
    upsert(data["memories"], memory)
    session = f"{args.agent}@{reader_project}"
    upsert(data["agents"], {"id": session, "name": session, "engine": args.agent,
                            "model": args.model, "project": reader_project,
                            "seen": round(time.time(), 3), "transient": True})
    transfer(data, "read", memory, reader_project, agent=args.agent)
    title = f" / {args.section}" if args.section else ""
    return f"{relative}{title}\n\n{content}"


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    config = Path.home() / ".config"
    parser.add_argument("--snapshot", type=Path, default=config / "cosmos" / "memory.json")
    parser.add_argument("--projects-root", type=Path, default=Path.home() / "Local" / "project")
    commands = parser.add_subparsers(dest="command", required=True)
    start = commands.add_parser("start", help="register an agent session or move it to another project")
    start.add_argument("agent")
    start.add_argument("model")
    start.add_argument("project")
    start.add_argument("--preset", choices=PRESETS)
    start.add_argument("--name")
    start.add_argument("--engine", choices=("codex", "claude", "copilot", "local"), default="local")
    commands.add_parser("end", help="remove an agent session").add_argument("agent")
    publish = commands.add_parser("publish", help="register a section in a shared Markdown")
    publish.add_argument("agent")
    publish.add_argument("document")
    publish.add_argument("section")
    read = commands.add_parser("read", help="return a registered section and record its retrieval")
    read.add_argument("agent")
    read.add_argument("memory")
    recall_cmd = commands.add_parser(
        "recall", help="return a shared Markdown or section and record the read, no session needed")
    recall_cmd.add_argument("--agent", choices=ENGINES, required=True)
    recall_cmd.add_argument("--project", required=True, help="folder of the project that uses it")
    recall_cmd.add_argument("--model", help="model of the reading session, if known")
    recall_cmd.add_argument("document", help="PROJECT/agentes/FILE.md")
    recall_cmd.add_argument("section", nargs="?", help="exact heading; omit for the whole file")
    listing = commands.add_parser("list", help="list published sections and their IDs")
    listing.add_argument("--project")
    args = parser.parse_args()
    args.projects_root = args.projects_root.expanduser().resolve()
    try:
        if args.command == "list":
            for row in load_snapshot(args.snapshot)["memories"]:
                if "document" in row and (args.project is None or row["project"] == args.project):
                    print(f'{row["id"]}\t{row["document"]}\t{row["section"]}')
            return
        args.snapshot.parent.mkdir(parents=True, exist_ok=True)
        with args.snapshot.with_suffix(".lock").open("a") as lock:
            fcntl.flock(lock, fcntl.LOCK_EX)
            data = load_snapshot(args.snapshot)
            result = run(args, data)
            save_snapshot(args.snapshot, data)
        if result is not None:
            print(result)
    except (OSError, ValueError, KeyError, TypeError) as exc:
        parser.exit(1, f"cosmos memory: {exc}\n")


if __name__ == "__main__":
    main()
