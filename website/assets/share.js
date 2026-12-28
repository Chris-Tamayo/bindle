// Shared binder / page viewer for https://mybinder.tamago.studio/s/?t=<token>.
// Reads the link through the API's public shared_item function, so anyone with
// the link can look. Everything from the server goes in with textContent, never as HTML.
(() => {
  const API_URL = "https://api.mybinder.tamago.studio";
  const TCGPLAYER = "https://tcgplayer-cdn.tcgplayer.com/product/";
  const TCGDEX = "https://assets.tcgdex.net/";
  const CARDCORPUS = "https://img.cardcorpus.com/s1/";
  const LAYOUTS = { pocket4: [2, 2], pocket9: [3, 3], pocket12: [3, 4], pocket16: [4, 4] };

  const $ = (id) => document.getElementById(id);
  const el = (tag, cls, text) => {
    const node = document.createElement(tag);
    if (cls) node.className = cls;
    if (text != null) node.textContent = text;
    return node;
  };

  const token = new URLSearchParams(location.search).get("t") || "";

  function fail(title, message) {
    document.title = "MyBinder";
    $("shared-kind").textContent = "Shared on MyBinder";
    $("shared-title").textContent = title;
    $("shared-meta").textContent = message;
    $("shared-actions").hidden = true;
    $("shared-note").hidden = true;
  }

  function imageURL(base) {
    if (typeof base !== "string") return null;
    if (base.startsWith(TCGPLAYER)) return base + "_400w.jpg";
    if (base.startsWith(TCGDEX)) return base + "/low.webp";
    if (base.startsWith(CARDCORPUS)) return CARDCORPUS + "480/" + base.slice(CARDCORPUS.length) + ".avif";
    return null;
  }

  function pocket(slot) {
    const card = slot && slot.card;
    const state = card ? (slot.state === "owned" ? "owned" : "wanted") : "empty";
    const cell = el("div", "pocket " + state);
    if (!card) {
      cell.setAttribute("aria-label", "Empty pocket");
      return cell;
    }
    const label = `${card.name || "Card"}${card.setName ? ", " + card.setName : ""}${card.number ? " " + card.number : ""}, ${state === "owned" ? "owned" : "wanted"}`;
    const src = imageURL(card.imageBase);
    if (src) {
      const img = el("img");
      img.src = src;
      img.alt = label;
      img.loading = "lazy";
      img.decoding = "async";
      img.referrerPolicy = "no-referrer";
      // BREAK and LEGEND photos lie on their side: stand them up, as in the app.
      // TCGplayer's "Image Coming Soon" picture is wider than any card: show the name.
      const showName = () => { img.replaceWith(el("span", "name", card.name || "Card")); };
      img.onload = () => {
        if (img.naturalWidth > img.naturalHeight * 1.6) showName();
        else if (img.naturalWidth > img.naturalHeight) img.classList.add("sideways");
      };
      img.onerror = showName;
      cell.append(img);
    } else {
      cell.append(el("span", "name", card.name || "Card"));
      cell.setAttribute("aria-label", label);
    }
    if (state === "wanted") cell.append(el("span", "tag", "Wanted"));
    return cell;
  }

  function page(p) {
    const section = el("div", "shared-page");
    const head = el("div", "shared-page-head");
    head.append(el("h2", null, p.title || "Untitled page"));
    head.append(el("span", "small", `${p.owned}/${p.filled} owned`));
    section.append(head);
    const [rows, cols] = LAYOUTS[p.layout] || LAYOUTS.pocket9;
    const grid = el("div", "pockets");
    grid.style.gridTemplateColumns = `repeat(${cols}, 1fr)`;
    const slots = (p.grid && p.grid.slots) || [];
    for (let i = 0; i < rows * cols; i++) grid.append(pocket(slots[i]));
    section.append(grid);
    return section;
  }

  function render(item) {
    const pages = item.pages || [];
    const owned = pages.reduce((n, p) => n + (p.owned || 0), 0);
    const filled = pages.reduce((n, p) => n + (p.filled || 0), 0);
    const who = item.ownerUsername ? "@" + item.ownerUsername : "A collector";
    const count = item.kind === "binder" ? `${pages.length} page${pages.length === 1 ? "" : "s"} · ` : "";
    document.title = `${item.title} · MyBinder`;
    $("shared-kind").textContent = item.kind === "binder" ? "Shared binder" : "Shared page";
    $("shared-title").textContent = item.title;
    $("shared-meta").textContent = `Shared by ${who} · ${count}${owned} of ${filled} owned`;
    $("open-app").href = "mybinder://s?t=" + encodeURIComponent(token);
    $("shared-actions").hidden = false;
    $("shared-note").hidden = false;
    const list = $("shared-pages");
    list.replaceChildren(...pages.map(page));
    if (!pages.length) list.append(el("p", "small", "No pages yet."));
  }

  if (!/^[A-Za-z0-9]{12,32}$/.test(token)) {
    fail("This link isn't complete", "Check that you copied the whole link.");
    return;
  }
  fetch(`${API_URL}/rest/v1/rpc/shared_item`, {
    method: "POST",
    headers: { "Content-Type": "application/json" },
    body: JSON.stringify({ token }),
  })
    .then((r) => (r.ok ? r.json() : Promise.reject(r.status)))
    .then((item) => {
      if (item && item.title) render(item);
      else fail("This link isn't working", "Whoever shared it may have stopped sharing, or deleted it.");
    })
    .catch(() => fail("Couldn't load this link", "Check your connection and reload the page."));
})();
