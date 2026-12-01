"""Check local documentation links and the discoverable skills in a clean clone."""
import re
from pathlib import Path

import yaml

root = Path(__file__).resolve().parents[1]
skills = sorted((root / ".agents/skills").glob("*/SKILL.md"))
assert skills, "Missing repository skills"
for skill in skills:
    _, frontmatter, body = skill.read_text(encoding="utf-8").split("---", 2)
    meta = yaml.safe_load(frontmatter)
    assert meta["name"] == skill.parent.name and meta["description"] and body.strip(), skill

documents = list(root.glob("*.md"))
for directory in (".agents", "docs", "evidence", "terraform", "iam"):
    documents.extend((root / directory).rglob("*.md"))
for doc in documents:
    for link in re.findall(r"\]\(([^)]+)\)", doc.read_text(encoding="utf-8")):
        path = link.split("#", 1)[0]
        if path and "://" not in path:
            assert (doc.parent / path).is_file(), f"{doc.relative_to(root)}: {link}"
print(f"Checked {len(skills)} skills and local file links in {len(documents)} documents.")
