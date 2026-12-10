"""Checks the static site in website/: every local link, image, stylesheet and font
resolves to a file, and every page has a title and a description."""
import pathlib, re, sys

root = pathlib.Path(sys.argv[1] if len(sys.argv) > 1 else "website")
errors = []
for page in root.rglob("*.html"):
    html = page.read_text()
    for tag in ("<title>", 'name="description"'):
        if tag not in html:
            errors.append(f"{page}: missing {tag}")
    refs = re.findall(r'(?:href|src)="([^"]+)"', html)
    refs += re.findall(r'url\("?([^")]+)"?\)', html)
    for ref in refs:
        if re.match(r"^(https?:|mailto:|#|data:)", ref):
            continue
        path = ref.split("#")[0].split("?")[0]
        target = root / path.lstrip("/") if path.startswith("/") else page.parent / path
        if target.is_dir() or path.endswith("/"):
            target = target / "index.html"
        if not target.exists():
            errors.append(f"{page}: broken link {ref}")
for css in root.rglob("*.css"):
    for ref in re.findall(r'url\("?([^")]+)"?\)', css.read_text()):
        if not (root / ref.lstrip("/")).exists():
            errors.append(f"{css}: broken url {ref}")
print("\n".join(errors) or f"OK: {len(list(root.rglob('*.html')))} pages")
sys.exit(1 if errors else 0)
