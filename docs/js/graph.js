(function () {
  var box = document.getElementById("reg-graph");
  if (!box) return;
  var data = JSON.parse(box.dataset.graph), NS = "http://www.w3.org/2000/svg";
  var colors = ["#7e57c2", "#c2185b", "#1e88e5", "#00897b", "#f4511e", "#b59a00", "#6d4c41"];
  var W = 1000, H = 640, by = {}, near = {};
  data.nodes.forEach(function (n, i) {
    var a = i * 2.39996, r = 40 * Math.sqrt(i + 1);
    n.x = W / 2 + r * Math.cos(a) * 1.4; n.y = H / 2 + r * Math.sin(a); n.vx = n.vy = 0; n.deg = 0;
    by[n.id] = n; near[n.id] = {}; near[n.id][n.id] = true;
  });
  data.links.forEach(function (l) {
    by[l.s].deg++; by[l.t].deg++; near[l.s][l.t] = near[l.t][l.s] = true;
  });

  // Small force layout: nodes repel, links pull, everything drifts to the centre.
  for (var step = 0; step < 500; step++) {
    var cool = 1 - step / 500;
    data.nodes.forEach(function (a) {
      data.nodes.forEach(function (b) {
        if (a === b) return;
        var dx = a.x - b.x, dy = (a.y - b.y) * 1.6, d2 = dx * dx + dy * dy + 1, f = 9000 / d2;
        var d = Math.sqrt(d2); a.vx += dx / d * f; a.vy += dy / d * f;
      });
      a.vx += (W / 2 - a.x) * 0.012; a.vy += (H / 2 - a.y) * 0.02;
    });
    data.links.forEach(function (l) {
      var a = by[l.s], b = by[l.t], dx = b.x - a.x, dy = b.y - a.y, d = Math.sqrt(dx * dx + dy * dy) || 1, f = (d - 150) * 0.004;
      a.vx += dx / d * f; a.vy += dy / d * f; b.vx -= dx / d * f; b.vy -= dy / d * f;
    });
    data.nodes.forEach(function (n) {
      n.vx *= 0.6; n.vy *= 0.6;
      n.x = Math.min(W - 70, Math.max(70, n.x + n.vx * cool)); n.y = Math.min(H - 40, Math.max(25, n.y + n.vy * cool));
    });
  }

  function el(name, attrs, parent) {
    var e = document.createElementNS(NS, name);
    for (var k in attrs) e.setAttribute(k, attrs[k]);
    parent.appendChild(e); return e;
  }
  var svg = el("svg", { viewBox: "0 0 " + W + " " + H, role: "group", "aria-label": "규정 연결 그래프" }, box);
  var lines = data.links.map(function (l) {
    return { l: l, e: el("line", { x1: by[l.s].x, y1: by[l.s].y, x2: by[l.t].x, y2: by[l.t].y }, svg) };
  });
  var dots = data.nodes.map(function (n) {
    var a = el("a", { href: "../reg/" + n.id + "/" }, svg), r = 5 + Math.sqrt(n.deg) * 2;
    el("circle", { cx: n.x, cy: n.y, r: r, fill: colors[n.group % colors.length] }, a);
    el("text", { x: n.x, y: n.y + r + 12 }, a).textContent = n.name;
    function on() {
      dots.forEach(function (d) { d.e.classList.toggle("off", !near[n.id][d.n.id]); });
      lines.forEach(function (q) { q.e.classList.toggle("off", q.l.s !== n.id && q.l.t !== n.id); });
    }
    function off() { svg.querySelectorAll(".off").forEach(function (x) { x.classList.remove("off"); }); }
    a.addEventListener("mouseenter", on); a.addEventListener("mouseleave", off);
    a.addEventListener("focus", on); a.addEventListener("blur", off);
    return { n: n, e: a };
  });

  var legend = document.createElement("div"); legend.className = "legend";
  data.groups.forEach(function (g, i) {
    var s = document.createElement("span"), dot = document.createElement("i");
    dot.style.background = colors[i % colors.length]; s.appendChild(dot); s.appendChild(document.createTextNode(g)); legend.appendChild(s);
  });
  box.parentNode.insertBefore(legend, box.nextSibling);
})();
