// Shows the linked article, annex or regulation in a small card while a link is hovered or focused.
(function () {
  var content = document.querySelector(".md-content");
  if (!content || !window.fetch) return;
  var pages = {}, card = null, current = null, openTimer, closeTimer, token = 0;

  function linkOf(node) {
    var a = node.closest && node.closest("a");
    if (!a || !(content.contains(a) || (card && card.contains(a)))) return null;
    if (a.classList.contains("headerlink") || a.classList.contains("row")) return null;
    var raw = a.getAttribute("href");
    if (!raw) return null;
    var url = new URL(raw, document.baseURI);
    return url.origin === location.origin && /\/reg\/[\d-]+\/$/.test(url.pathname) ? { a: a, url: url } : null;
  }

  function load(path) {
    if (!pages[path]) {
      pages[path] = fetch(path).then(function (r) {
        if (!r.ok) throw new Error(r.status);
        return r.text();
      }).then(function (t) { return new DOMParser().parseFromString(t, "text/html"); });
      pages[path].catch(function () { delete pages[path]; });
    }
    return pages[path];
  }

  function copy(node, base) {
    var c = document.importNode(node, true);
    c.querySelectorAll(".headerlink").forEach(function (x) { x.remove(); });
    c.querySelectorAll("a[href]").forEach(function (x) { x.href = new URL(x.getAttribute("href"), base).href; });
    [c].concat(Array.prototype.slice.call(c.querySelectorAll("[id]"))).forEach(function (x) { x.removeAttribute("id"); });
    return c;
  }

  function build(doc, url) {
    var base = url.origin + url.pathname, box = document.createElement("div");
    var id = decodeURIComponent(url.hash.slice(1)), target = id && doc.getElementById(id);
    var head = document.createElement("p"), h1 = doc.querySelector("article h1");
    head.className = "preview-title";
    head.textContent = h1 ? h1.firstChild.textContent.trim() : "";
    box.appendChild(head);
    var part = target && target.closest("section");
    if (!part) {
      var meta = doc.querySelector("article .meta");
      if (meta) { var m = copy(meta, base); m.className = "preview-meta"; box.appendChild(m); }
      part = doc.querySelector("article section.art");
    }
    if (part) box.appendChild(copy(part, base));
    return box;
  }

  function place(rect, x) {
    var gap = 8, w = card.offsetWidth, h = card.offsetHeight, vw = document.documentElement.clientWidth, vh = window.innerHeight;
    var below = vh - rect.bottom - gap, above = rect.top - gap;
    var top = below >= h || below >= above ? rect.bottom + gap : rect.top - gap - h;
    card.style.top = Math.max(gap, Math.min(top, vh - h - gap)) + "px";
    card.style.left = Math.max(gap, Math.min(x - 40, vw - w - gap)) + "px";
  }

  function close() {
    clearTimeout(openTimer); clearTimeout(closeTimer); token++;
    if (card) card.remove();
    if (current) current.removeAttribute("aria-describedby");
    card = current = null;
  }

  function open(link, x) {
    var mine = ++token;
    load(link.url.pathname).then(function (doc) {
      if (mine !== token) return;
      var body = build(doc, link.url);
      if (card) card.remove();
      card = document.createElement("div");
      card.id = "link-preview"; card.className = "md-typeset"; card.setAttribute("role", "tooltip");
      card.appendChild(body); document.body.appendChild(card);
      if (current) current.removeAttribute("aria-describedby");
      current = link.a; current.setAttribute("aria-describedby", "link-preview");
      // A wrapped link has one box per line: use the line under the pointer.
      var rects = Array.prototype.slice.call(link.a.getClientRects()), rect = link.a.getBoundingClientRect();
      if (rects.length > 1 && x !== null) rect = rects.filter(function (r) { return x.y >= r.top - 2 && x.y <= r.bottom + 2; })[0] || rect;
      place(rect, x ? x.x : rect.left + 40);
    }).catch(function () { /* the link itself still works */ });
  }

  function later() { clearTimeout(openTimer); clearTimeout(closeTimer); closeTimer = setTimeout(close, 250); }

  if (window.matchMedia("(hover: hover)").matches) {
    document.addEventListener("mouseover", function (e) {
      if (card && card.contains(e.target)) { clearTimeout(closeTimer); clearTimeout(openTimer); return; }
      var link = linkOf(e.target);
      if (!link) return;
      clearTimeout(closeTimer);
      if (link.a === current) return;
      clearTimeout(openTimer);
      var at = { x: e.clientX, y: e.clientY };
      openTimer = setTimeout(function () { open(link, at); }, 200);
    });
    document.addEventListener("mouseout", function (e) {
      if (linkOf(e.target) || (card && card.contains(e.target))) later();
    });
  }
  content.addEventListener("focusin", function (e) {
    var link = e.target.matches(":focus-visible") && linkOf(e.target);
    if (link) { clearTimeout(closeTimer); open(link, null); }
  });
  content.addEventListener("focusout", later);
  document.addEventListener("keydown", function (e) { if (e.key === "Escape") close(); });
  window.addEventListener("scroll", function () { if (card) close(); }, { passive: true });
  document.addEventListener("click", close);
})();
