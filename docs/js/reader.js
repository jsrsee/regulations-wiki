(function () {
  var bar = document.getElementById("reader");
  if (!bar) return;
  var body = document.body, KEY = "reg-font";
  body.classList.add("reading");

  var select = bar.querySelector("select");
  Array.prototype.forEach.call(select.options, function (o) {
    if (new URL(o.value, location.href).pathname === location.pathname) o.selected = true;
  });
  select.addEventListener("change", function () { location.href = select.value; });

  function button(label, title, fn) {
    var b = document.createElement("button");
    b.type = "button"; b.textContent = label; b.title = title;
    b.addEventListener("click", fn);
    bar.querySelector(".btns").appendChild(b);
    return b;
  }
  var size = 1;
  try { size = parseFloat(localStorage.getItem(KEY)) || 1; } catch (e) {}
  function setSize(v) {
    size = Math.min(1.6, Math.max(0.8, Math.round(v * 10) / 10));
    document.documentElement.style.setProperty("--fs", size);
    try { localStorage.setItem(KEY, size); } catch (e) {}
  }
  setSize(size);
  button("가−", "글자 작게", function () { setSize(size - 0.1); });
  button("가+", "글자 크게", function () { setSize(size + 0.1); });

  var picked = button("선택 인쇄", "네모로 선택한 조문과 별표만 인쇄", function () {
    body.classList.add("print-picked"); window.print();
  });
  picked.disabled = true;
  button("전체 인쇄", "이 규정 전체 인쇄", function () { body.classList.remove("print-picked"); window.print(); });
  window.addEventListener("afterprint", function () { body.classList.remove("print-picked"); });

  document.querySelectorAll("section.art, section.annex").forEach(function (s) {
    var h = s.querySelector("h2, h3"), c = document.createElement("input");
    c.type = "checkbox"; c.className = "pick";
    c.setAttribute("aria-label", (h ? h.firstChild.textContent.trim() : "") + " 선택");
    c.addEventListener("change", function () {
      s.classList.toggle("picked", c.checked);
      var n = document.querySelectorAll(".picked").length;
      picked.disabled = !n; picked.textContent = n ? "선택 인쇄 (" + n + ")" : "선택 인쇄";
    });
    s.insertBefore(c, s.firstChild);
  });

  var toc = document.querySelector(".md-sidebar--secondary .md-sidebar__inner");
  if (toc && toc.querySelector(".md-nav .md-nav")) {
    var t = document.createElement("button");
    t.type = "button"; t.className = "toc-all"; t.textContent = "전체 펼치기";
    t.addEventListener("click", function () {
      t.textContent = body.classList.toggle("toc-open") ? "전체 접기" : "전체 펼치기";
    });
    toc.insertBefore(t, toc.firstChild);
  }
})();
