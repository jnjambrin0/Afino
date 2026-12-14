#!/usr/bin/env python3
"""Review public sources locally or wrap an already signed catalogue. No publishing."""
import argparse
import base64
import difflib
import hashlib
from html.parser import HTMLParser
import json
from pathlib import Path
import sys
import urllib.request

ROOT = Path(__file__).resolve().parents[1]
PACKS = ROOT / "Packages/PromptImproverKit/Sources/PIPrompts/Resources/Packs"
CACHE = ROOT / "build/catalog-review"


def sources():
    urls = {
        "https://developers.openai.com/api/docs/models",
        "https://developers.openai.com/api/docs/pricing",
        "https://developers.openai.com/api/docs/deprecations",
        "https://platform.claude.com/docs/en/about-claude/models/overview",
        "https://platform.claude.com/docs/en/about-claude/pricing",
        "https://platform.claude.com/docs/en/about-claude/model-deprecations",
    }
    for path in PACKS.glob("*/pack.json"):
        for source in json.loads(path.read_text())["sources"]:
            urls.add(source["url"])
    return sorted(urls)


class Page(HTMLParser):
    def __init__(self):
        super().__init__()
        self.lines = []
        self.hidden = 0

    def handle_starttag(self, tag, attrs):
        if tag in {"script", "style", "noscript", "svg", "nav"}:
            self.hidden += 1

    def handle_endtag(self, tag):
        if tag in {"script", "style", "noscript", "svg", "nav"}:
            self.hidden = max(0, self.hidden - 1)

    def handle_data(self, data):
        if not self.hidden and data.strip():
            self.lines.append(" ".join(data.split()))


def check():
    CACHE.mkdir(parents=True, exist_ok=True)
    failed = False
    for url in sources():
        path = CACHE / (hashlib.sha256(url.encode()).hexdigest() + ".txt")
        try:
            if not url.startswith("https://"):
                raise ValueError("Expected HTTPS")
            with urllib.request.urlopen(url, timeout=20) as response:
                text = response.read(8_000_001).decode("utf-8")
                if len(text.encode()) > 8_000_000:
                    raise ValueError("Source too large")
                if response.headers.get_content_type() == "text/html":
                    page = Page()
                    page.feed(text)
                    text = "\n".join(page.lines)
            if len(text) < 250:
                raise ValueError("No readable document")
            if path.exists():
                for line in difflib.unified_diff(path.read_text().splitlines(), text.splitlines(),
                                                 fromfile=url, tofile=url, lineterm=""):
                    print(line)
            else:
                print("Initial snapshot", url)
            path.with_suffix(".tmp").write_text(text)
            path.with_suffix(".tmp").replace(path)
        except (OSError, ValueError) as error:
            failed = True
            print(url, error, file=sys.stderr)
    return int(failed)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    commands = parser.add_subparsers(dest="action", required=True)
    commands.add_parser("sources")
    commands.add_parser("check")
    pack = commands.add_parser("package")
    pack.add_argument("payload", type=Path)
    pack.add_argument("signature", type=Path, help="Base64 Ed25519 signature of the exact payload")
    pack.add_argument("output", type=Path)
    args = parser.parse_args()
    if args.action == "sources":
        print("\n".join(sources()))
    elif args.action == "check":
        return check()
    else:
        raw = args.payload.read_bytes()
        json.loads(raw)
        signature = args.signature.read_text().strip()
        if len(base64.b64decode(signature, validate=True)) != 64:
            parser.error("Expected a 64-byte signature")
        data = json.dumps(dict(payload=base64.b64encode(raw).decode(), signature=signature))
        if len(data) + 1 > 512 * 1024:
            parser.error("Oversized catalogue")
        with args.output.open("x") as file:
            print(data, file=file)
        print("Verify with prompt-eval verify-catalog before publishing.")


if __name__ == "__main__":
    sys.exit(main())
