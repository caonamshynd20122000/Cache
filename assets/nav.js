(function () {
  const ROOT = document.documentElement.dataset.root || "./";
  const PAGE = document.documentElement.dataset.page || "overview";
  const SECTION = document.documentElement.dataset.section || "arch";

  const ARCH_GROUPS = [
    {
      title: "00 · System Overview",
      items: [
        { id: "overview", label: "System Architecture", sub: "v6a_ws", href: "index.html", badge: "DONE", cls: "tb-done" }
      ]
    },
    {
      title: "01 · Top & TileLink Wrappers",
      items: [
        { id: "arch-wrap", label: "l1_dcache_wrapper", href: "arch/l1_dcache_wrapper.html", badge: "SPEC", cls: "tb-spec" },
        { id: "arch-tltop", label: "cache_system_tl_top", href: "arch/cache_system_tl_top.html", badge: "SPEC", cls: "tb-spec" },
        { id: "arch-chc", label: "tl_channel_c_engine", href: "arch/tl_channel_c_engine.html", badge: "SPEC", cls: "tb-spec" }
      ]
    },
    {
      title: "02 · Core Cache Submodules",
      items: [
        { id: "arch-ctrl", label: "cache_controller_nb", href: "arch/cache_controller_nb.html", badge: "SPEC", cls: "tb-spec" },
        { id: "arch-darr", label: "data_array", href: "arch/data_array.html", badge: "DONE", cls: "tb-done" },
        { id: "arch-mem", label: "mem_model / BRAM", href: "arch/data_array.html#s-bram", badge: "DONE", cls: "tb-done" },
        { id: "arch-tag", label: "custom_tag_array", href: "arch/tag_array.html", badge: "SPEC", cls: "tb-spec" },
        { id: "arch-mshr", label: "tl_mshr", href: "arch/tl_mshr.html", badge: "SPEC", cls: "tb-spec" },
        { id: "arch-fsm", label: "fsm_nb", href: "arch/fsm_nb.html", badge: "SPEC", cls: "tb-spec" },
        { id: "arch-wsd", label: "way_shutdown_ctrl", href: "arch/way_shutdown_ctrl.html", badge: "SPEC", cls: "tb-spec" }
      ]
    }
  ];

  const UPGRADE_GROUPS = [
    {
      title: "00 · Upgrade Overview",
      items: [
        { id: "up-road", label: "4-Phase Roadmap (v6b-v7)", href: "upgrades/roadmap.html", badge: "PLAN", cls: "tb-done" }
      ]
    },
    {
      title: "Phase 1 (v6b) · Modified Modules",
      items: [
        { id: "up-v6b-darr", label: "data_array (v6a -> v6b)", href: "upgrades/v6b_data_array.html", badge: "DONE", cls: "tb-done" },
        { id: "up-v6b-mem", label: "mem_model_sdp / BRAM", href: "upgrades/v6b_mem_sdp.html", badge: "DONE", cls: "tb-done" },
        { id: "up-v6b-ctrl", label: "cache_controller_nb", href: "upgrades/v6b_pending.html#ctrl", badge: "NEXT", cls: "tb-next" },
        { id: "up-v6b-tag", label: "tag_array + nb_evict", href: "upgrades/v6b_pending.html#tag", badge: "NEXT", cls: "tb-next" },
        { id: "up-v6b-mshr", label: "tl_mshr + CWF Bypass", href: "upgrades/v6b_pending.html#mshr", badge: "NEXT", cls: "tb-next" },
        { id: "up-v6b-tl", label: "cache_system_tl_top", href: "upgrades/v6b_pending.html#tl", badge: "NEXT", cls: "tb-next" }
      ]
    },
    {
      title: "Phase 2-4 · Future Phases",
      items: [
        { id: "up-v6c", label: "Phase 2 (v6c): ATD Bypass", href: "upgrades/roadmap.html#p2", badge: "PLAN", cls: "tb-spec" },
        { id: "up-v6d", label: "Phase 3 (v6d): 2x Pump", href: "upgrades/roadmap.html#p3", badge: "PLAN", cls: "tb-spec" },
        { id: "up-v7",  label: "Phase 4 (v7): Multi-Tile", href: "upgrades/roadmap.html#p4", badge: "PLAN", cls: "tb-spec" }
      ]
    }
  ];

  // Apply saved theme & language immediately (zero-flicker before paint)
  if (localStorage.getItem("vtcpu_theme") === "dark") {
    document.documentElement.setAttribute("data-theme", "dark");
  }
  const savedLang = localStorage.getItem("vtcpu_lang") === "en" ? "en" : "vi";
  document.documentElement.setAttribute("data-lang", savedLang);
  document.documentElement.setAttribute("lang", savedLang);

  function renderTree(activeSection, filterText) {
    const groups = activeSection === "upgrades" ? UPGRADE_GROUPS : ARCH_GROUPS;
    const q = (filterText || "").trim().toLowerCase();
    const kicker = activeSection === "upgrades" ? "UPGRADES · MODIFIED MODULES" : "ARCHITECTURE · v6a_ws RTL";
    const title = activeSection === "upgrades" ? "Upgrade Proposals" : "L1 D-Cache Hierarchy";
    document.getElementById("tree-kicker").textContent = kicker;
    document.getElementById("tree-title").textContent = title;

    const container = document.getElementById("tree-scroll");
    container.innerHTML = "";
    groups.forEach(g => {
      const matched = g.items.filter(it => !q || it.label.toLowerCase().includes(q));
      if (!matched.length) return;
      const gDiv = document.createElement("div");
      gDiv.className = "tree-group";
      gDiv.innerHTML = `<div class="tree-group-title">${g.title}</div>`;
      matched.forEach(it => {
        const a = document.createElement("a");
        a.className = "tree-link" + (it.id === PAGE ? " active" : "");
        a.href = ROOT + it.href;
        a.innerHTML = `<span class="mname">${it.label}</span><span class="tbadge ${it.cls}">${it.badge}</span>`;
        gDiv.appendChild(a);
      });
      container.appendChild(gDiv);
    });
  }

  window.addEventListener("DOMContentLoaded", () => {
    const rail = document.createElement("aside");
    rail.className = "rail";
    rail.innerHTML = `
      <a class="rail-logo" href="${ROOT}index.html" title="VtCPU L1D Docs">L1D</a>
      <div class="rail-label">SECTIONS</div>
      <div class="rail-list">
        <a class="rail-btn ${SECTION === 'arch' ? 'active' : ''}" id="rail-arch" href="${ROOT}index.html">
          <span class="rail-btn-code">ARCH</span>
          <span class="rail-btn-sub">v6a_ws</span>
        </a>
        <a class="rail-btn ${SECTION === 'upgrades' ? 'active' : ''}" id="rail-upgr" href="${ROOT}upgrades/v6b_data_array.html">
          <span class="rail-btn-code">UPGR</span>
          <span class="rail-btn-sub">v6b→v7</span>
        </a>
      </div>
      <div class="rail-div"></div>
      <div class="rail-label">QUICK</div>
      <div class="rail-list">
        <button class="rail-btn" id="btn-switch-tree" title="Toggle Tree View">
          <span class="rail-btn-code">TREE</span>
          <span class="rail-btn-sub">Switch</span>
        </button>
      </div>
    `;

    const tree = document.createElement("aside");
    tree.className = "tree";
    tree.innerHTML = `
      <div class="tree-head">
        <div class="tree-kicker" id="tree-kicker"></div>
        <div class="tree-title" id="tree-title"></div>
      </div>
      <div class="tree-search-wrap">
        <input class="tree-search" id="tree-search" type="text" placeholder="Filter modules..." />
      </div>
      <div class="tree-scroll" id="tree-scroll"></div>
    `;

    document.body.prepend(tree);
    document.body.prepend(rail);

    let shownSection = SECTION;
    renderTree(shownSection, "");

    document.getElementById("tree-search").addEventListener("input", e => {
      renderTree(shownSection, e.target.value);
    });
    document.getElementById("btn-switch-tree").addEventListener("click", () => {
      shownSection = shownSection === "arch" ? "upgrades" : "arch";
      renderTree(shownSection, document.getElementById("tree-search").value);
    });

    const themeBtn = document.getElementById("theme-toggle");
    if (themeBtn) {
      themeBtn.addEventListener("click", () => {
        const html = document.documentElement;
        if (html.getAttribute("data-theme") === "dark") {
          html.removeAttribute("data-theme");
          localStorage.setItem("vtcpu_theme", "light");
        } else {
          html.setAttribute("data-theme", "dark");
          localStorage.setItem("vtcpu_theme", "dark");
        }
      });
    }

    function applyLang(lang) {
      const normalized = lang === "en" ? "en" : "vi";
      document.documentElement.setAttribute("data-lang", normalized);
      document.documentElement.setAttribute("lang", normalized);
      localStorage.setItem("vtcpu_lang", normalized);
      document.querySelectorAll(".lang-btn").forEach(btn => {
        btn.classList.toggle("active", btn.dataset.lang === normalized);
      });
      const searchInput = document.getElementById("tree-search");
      if (searchInput) {
        searchInput.placeholder = normalized === "en" ? "Filter modules..." : "Lọc module...";
      }
    }

    applyLang(document.documentElement.getAttribute("data-lang") || "vi");
    document.querySelectorAll(".lang-btn").forEach(btn => {
      btn.addEventListener("click", () => applyLang(btn.dataset.lang));
    });
  });
})();
