(() => {
  const MENU = [
    {
      id: "birria",
      name: "Birria Quesatacos (3 pc)",
      desc: "Slow-braised beef, melted Oaxaca cheese, crisp corn tortillas, warm consommé.",
      basePrice: 14.0,
      svg: `<svg class="menu-art" viewBox="0 0 64 52" aria-hidden="true">
        <polygon points="32,4 58,18 52,44 12,44 6,18" fill="#f59e0b" stroke="#92400e" stroke-width="2.2"/>
        <polygon points="32,12 48,22 44,38 20,38 16,22" fill="#fde68a" stroke="#b45309" stroke-width="1.6"/>
        <circle cx="28" cy="26" r="3" fill="#dc2626"/><circle cx="38" cy="29" r="3" fill="#16a34a"/>
      </svg>`,
    },
    {
      id: "alpastor",
      name: "Charred Al Pastor Trio",
      desc: "Spit-roasted pork, grilled pineapple, cilantro, and house salsa verde.",
      basePrice: 12.0,
      svg: `<svg class="menu-art" viewBox="0 0 64 52" aria-hidden="true">
        <path d="M8,38 Q32,4 56,38 Z" fill="#fbbf24" stroke="#92400e" stroke-width="2.2"/>
        <circle cx="24" cy="28" r="4" fill="#dc2626"/>
        <circle cx="34" cy="24" r="4.5" fill="#16a34a"/>
        <circle cx="43" cy="29" r="4" fill="#facc15"/>
        <path d="M12,38 Q32,44 52,38" fill="none" stroke="#92400e" stroke-width="2"/>
      </svg>`,
    },
    {
      id: "churros",
      name: "Cinnamon Sugar Churros",
      desc: "Fried to order and served with warm spiced Mexican chocolate.",
      basePrice: 8.0,
      svg: `<svg class="menu-art" viewBox="0 0 64 52" aria-hidden="true">
        <rect x="18" y="8" width="7" height="24" rx="3" transform="rotate(-12 18 8)" fill="#d97706" stroke="#78350f" stroke-width="1.8"/>
        <rect x="29" y="5" width="7" height="26" rx="3" fill="#f59e0b" stroke="#78350f" stroke-width="1.8"/>
        <rect x="40" y="9" width="7" height="24" rx="3" transform="rotate(12 40 9)" fill="#d97706" stroke="#78350f" stroke-width="1.8"/>
        <polygon points="14,26 50,26 45,46 19,46" fill="#dc2626" stroke="#7f1d1d" stroke-width="2"/>
      </svg>`,
    },
  ];

  const headerEta = document.getElementById("header-eta");
  const headerBag = document.getElementById("header-bag");
  const promoBadge = document.getElementById("promo-badge");
  const promoBanner = document.getElementById("promo-banner");
  const subtitle = document.getElementById("subtitle");
  const stampBig = document.getElementById("stamp-big");
  const stampSmall = document.getElementById("stamp-small");
  const menuStatus = document.getElementById("menu-status");
  const menuGrid = document.getElementById("menu-grid");
  const cardCache = document.getElementById("card-cache");
  const cachePill = document.getElementById("cache-pill");
  const cacheVal = document.getElementById("cache-val");
  const cacheQuip = document.getElementById("cache-quip");
  const cardTimeout = document.getElementById("card-timeout");
  const timeoutPill = document.getElementById("timeout-pill");
  const timeoutVal = document.getElementById("timeout-val");
  const timeoutQuip = document.getElementById("timeout-quip");
  const cardFleet = document.getElementById("card-fleet");
  const fleetEta = document.getElementById("fleet-eta");
  const fleetVal = document.getElementById("fleet-val");
  const fleetQuip = document.getElementById("fleet-quip");
  const scooterStage = document.getElementById("scooter-stage");
  const bagSummary = document.getElementById("bag-summary");
  const btnClearBag = document.getElementById("btn-clear-bag");
  const btnOrder = document.getElementById("btn-order");
  const hero = document.getElementById("hero");

  let currentState = null;
  let prevConfigKey = null;
  let bag = {};
  let orderConfirmed = false;

  function esc(s) {
    return String(s ?? "").replace(/[&<>"']/g, (c) => ({
      "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;"
    })[c]);
  }

  function scooterSvg(isSurge) {
    const body = isSurge ? "#ea580c" : "#475569";
    const box = isSurge ? "#facc15" : "#cbd5e1";

    const streaks = isSurge
      ? `<line x1="0" y1="16" x2="9" y2="16" stroke="#ea580c" stroke-width="2" stroke-linecap="round"/>
         <line x1="2" y1="24" x2="10" y2="24" stroke="#f59e0b" stroke-width="2" stroke-linecap="round"/>`
      : "";

    return `<svg class="scooter-svg" viewBox="0 0 64 46" aria-hidden="true">
      ${streaks}
      <rect x="13" y="10" width="16" height="13" rx="2.5" fill="${box}" stroke="#1e293b" stroke-width="1.8"/>
      <path d="M16,28 L39,28 L44,14 L50,14" fill="none" stroke="${body}" stroke-width="3.5" stroke-linecap="round" stroke-linejoin="round"/>
      <path d="M14,27 Q25,20 38,27 L47,32 L14,32 Z" fill="${body}"/>
      <circle cx="19" cy="36" r="6" fill="#1e293b"/><circle cx="19" cy="36" r="2.5" fill="#e2e8f0"/>
      <circle cx="48" cy="36" r="6" fill="#1e293b"/><circle cx="48" cy="36" r="2.5" fill="#e2e8f0"/>
    </svg>`;
  }

  function etaMinutes(scooters) {
    if (scooters >= 3) return 12;

    if (scooters === 2) return 24;

    return 45;
  }

  function renderBag() {
    const cfg = currentState?.config || {};
    const disc = Number(cfg.discount_pct || 0);
    const scooters = Number(cfg.delivery_scooters || 1);

    let count = 0;
    let rawTotal = 0;

    for (const item of MENU) {
      const qty = bag[item.id] || 0;
      count += qty;
      rawTotal += qty * item.basePrice;
    }

    const finalTotal = rawTotal * (1 - disc / 100);
    const saved = rawTotal - finalTotal;

    headerBag.textContent = count > 0 ? `Bag (${count}) · $${finalTotal.toFixed(2)}` : "Bag (0)";

    if (orderConfirmed) {
      bagSummary.innerHTML = `<strong style="color:#15803d">Order confirmed!</strong> Preparing in our Mission kitchen · Est. delivery ${etaMinutes(scooters)} min`;
      btnOrder.disabled = true;
      btnClearBag.hidden = false;

      return;
    }

    if (count === 0) {
      bagSummary.textContent = "0 items · Add tacos or churros above to start your order";
      btnOrder.disabled = true;
      btnClearBag.hidden = true;
    } else {
      const saveStr = saved > 0 ? ` (saving $${saved.toFixed(2)}!)` : "";
      bagSummary.innerHTML = `<strong>${count} item${count > 1 ? "s" : ""}</strong> · Total <strong>$${finalTotal.toFixed(2)}</strong>${saveStr} · ETA ${etaMinutes(scooters)} min`;
      btnOrder.disabled = false;
      btnClearBag.hidden = false;
    }
  }

  function renderMenu(discountPct) {
    const isSale = discountPct > 0;
    menuStatus.textContent = isSale
      ? `${discountPct}% Saturday Night Flash Sale · Discount applied automatically`
      : "Freshly made to order · Click any item to add to your bag";

    menuGrid.innerHTML = MENU.map((item) => {
      const finalPrice = item.basePrice * (1 - discountPct / 100);
      const qty = bag[item.id] || 0;

      return `
        <article class="menu-card">
          <div class="menu-card-top">
            ${item.svg}
            ${isSale ? `<span class="sale-tag">${discountPct}% OFF</span>` : ""}
          </div>
          <h3 class="menu-title">${esc(item.name)}</h3>
          <p class="menu-desc">${esc(item.desc)}</p>
          <div class="menu-foot">
            <div class="price-wrap">
              ${isSale ? `<span class="price-old">$${item.basePrice.toFixed(2)}</span>` : ""}
              <span class="price-now ${isSale ? "is-sale" : ""}">$${finalPrice.toFixed(2)}</span>
            </div>
            <button type="button" class="btn-add" data-add="${item.id}">
              ${qty > 0 ? `+ Add (${qty})` : "+ Add to Bag"}
            </button>
          </div>
        </article>`;
    }).join("");

    menuGrid.querySelectorAll("[data-add]").forEach((btn) => {
      btn.addEventListener("click", () => {
        orderConfirmed = false;
        const id = btn.dataset.add;
        bag[id] = (bag[id] || 0) + 1;
        renderMenu(Number(currentState?.config?.discount_pct || 0));
        renderBag();
      });
    });
  }

  function applyState(state) {
    currentState = state;
    const cfg = state.config || {};
    const isLive = state.env === "live";
    const isSale = String(cfg.theme || "night-shift").toLowerCase() === "flash-sale";
    const disc = Number(cfg.discount_pct || 0);
    const turbo = Boolean(cfg.express_cache);
    const timeout = Number(cfg.checkout_timeout_sec || 10);
    const scooters = Math.max(1, Math.min(6, Number(cfg.delivery_scooters || 1)));

    document.title = isLive
      ? "TacoDrop — Fresh Street Tacos"
      : "TacoDrop (Staging) — Fresh Street Tacos";
    document.body.classList.toggle("theme-flash-sale", isSale);
    document.body.classList.toggle("theme-night-shift", !isSale);

    promoBadge.textContent = cfg.promo_badge || "OPEN TONIGHT";
    promoBanner.textContent = cfg.promo_banner || "Fresh Street Tacos, Delivered Hot";
    subtitle.textContent = cfg.subtitle || "";
    stampBig.textContent = disc > 0 ? `${disc}% OFF` : "OPEN NOW";
    stampSmall.textContent = disc > 0 ? "Saturday Sale" : "Mission Kitchen";

    renderMenu(disc);

    // Ops Card 1: Menu Cache
    cardCache.classList.toggle("is-turbo", turbo);
    cachePill.textContent = turbo ? "CACHE ON" : "CACHE OFF";
    cachePill.className = `ops-pill ${turbo ? "pill-green" : "pill-off"}`;
    cacheVal.textContent = turbo ? "14 ms" : "620 ms";
    cacheQuip.textContent = turbo ? "Edge menu cache active" : "Uncached database query per menu load";

    // Ops Card 2: Payment Timeout
    const highTimeout = timeout >= 30;
    cardTimeout.classList.toggle("is-boosted", highTimeout);
    timeoutPill.textContent = highTimeout ? "PEAK RUSH" : "DEFAULT";
    timeoutPill.className = `ops-pill ${highTimeout ? "pill-blue" : "pill-off"}`;
    timeoutVal.textContent = `${timeout}s`;
    timeoutQuip.textContent = highTimeout ? "Peak-rush checkout tolerance" : "Default checkout gateway timeout";

    // Ops Card 3: Active Couriers
    const isSurge = scooters >= 3;
    const eta = etaMinutes(scooters);
    headerEta.textContent = `Est. ${eta} min delivery`;
    headerEta.classList.toggle("is-fast", eta <= 15);
    cardFleet.classList.toggle("is-surge", isSurge);
    fleetEta.textContent = `EST. ${eta} MIN`;
    fleetEta.className = `ops-pill ${isSurge ? "pill-amber" : "pill-off"}`;
    fleetVal.textContent = `${scooters} ${scooters === 1 ? "Courier" : "Couriers"}`;
    fleetQuip.textContent = isSurge ? "Saturday rush dispatch active" : "Standard weeknight coverage";
    scooterStage.innerHTML = Array.from({ length: scooters }, () => scooterSvg(isSurge)).join("");

    renderBag();

    const cfgKey = JSON.stringify(cfg);

    if (prevConfigKey && prevConfigKey !== cfgKey) {
      hero.classList.remove("flash-update");
      void hero.offsetWidth;
      hero.classList.add("flash-update");
    }

    prevConfigKey = cfgKey;
  }

  btnClearBag.addEventListener("click", () => {
    bag = {};
    orderConfirmed = false;
    renderMenu(Number(currentState?.config?.discount_pct || 0));
    renderBag();
  });

  btnOrder.addEventListener("click", () => {
    orderConfirmed = true;
    renderBag();
  });

  fetch("/api/state").then((r) => r.json()).then(applyState).catch(() => {});

  const es = new EventSource("/api/stream");
  es.onmessage = (ev) => {
    try {
      applyState(JSON.parse(ev.data));
    } catch (_) {}
  };

  es.onerror = () => {};
})();
