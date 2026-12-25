"""Exchange short, topic-scoped notes between Codex and Antigravity on Windows."""

import argparse
import os
import sqlite3
import sys
from contextlib import closing
from pathlib import Path


def arguments():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("agent", choices=("codex", "agy"), help="your own identity")
    parser.add_argument("topic", nargs="?", help="project or case key, omit to list unread topics")
    parser.add_argument("delta", nargs="?", help="one quoted line to send, omit to receive")
    parser.add_argument("--last", type=int, metavar="N", help="show recent history without marking it read")
    args = parser.parse_args()
    if args.topic is not None:
        if len(args.topic.split()) != 1:
            parser.error("use one project or case key")
        args.topic = args.topic.strip().casefold()
    if args.delta is not None:
        args.delta = args.delta.strip()
        if len(args.delta.splitlines()) != 1:
            parser.error("send one nonempty line")
    if args.last is not None and (args.last < 1 or not args.topic or args.delta):
        parser.error("--last requires a topic, a positive count and no outgoing message")
    return args


def send(db, agent, topic, delta):
    previous = db.execute(
        "SELECT sender, body FROM messages WHERE topic = ? ORDER BY id DESC LIMIT 1",
        (topic,),
    ).fetchone()
    if previous != (agent, delta):
        db.execute(
            "INSERT INTO messages (sender, topic, body) VALUES (?, ?, ?)",
            (agent, topic, delta),
        )


def receive(db, agent, topic):
    rows = db.execute(
        """SELECT strftime('%Y%m%d%H%M', created, 'localtime'), body FROM messages
           WHERE topic = ? AND sender != ? AND seen = 0 ORDER BY id""",
        (topic, agent),
    )
    for stamp, body in rows:
        print(stamp, body)
    sys.stdout.flush()
    db.execute(
        "UPDATE messages SET seen = 1 WHERE topic = ? AND sender != ? AND seen = 0",
        (topic, agent),
    )


def main():
    args = arguments()
    sys.stdout.reconfigure(encoding="utf-8")
    folder = Path(os.environ["LOCALAPPDATA"]) / "AgentHandoff"
    folder.mkdir(exist_ok=True)
    with closing(sqlite3.connect(folder / "messages.sqlite3", timeout=10)) as db, db:
        # Serialize duplicate checks and delivery so a concurrent send stays unread.
        db.execute("BEGIN IMMEDIATE")
        db.execute(
            """CREATE TABLE IF NOT EXISTS messages (
                id INTEGER PRIMARY KEY,
                created TEXT NOT NULL DEFAULT CURRENT_TIMESTAMP,
                sender TEXT NOT NULL,
                topic TEXT NOT NULL,
                body TEXT NOT NULL,
                seen INTEGER NOT NULL DEFAULT 0
            )"""
        )
        if not args.topic:
            for (topic,) in db.execute(
                """SELECT topic FROM messages WHERE sender != ? AND seen = 0
                   GROUP BY topic ORDER BY max(id) DESC""",
                (args.agent,),
            ):
                print(topic)
        elif args.last:
            history = db.execute(
                """SELECT strftime('%Y%m%d%H%M', created, 'localtime'), sender, body
                   FROM messages WHERE topic = ? ORDER BY id DESC LIMIT ?""",
                (args.topic, args.last),
            ).fetchall()
            for row in reversed(history):
                print(*row)
        elif args.delta:
            send(db, args.agent, args.topic, args.delta)
        else:
            receive(db, args.agent, args.topic)


if __name__ == "__main__":
    main()
