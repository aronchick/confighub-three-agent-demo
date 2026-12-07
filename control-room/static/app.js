(() => {
  const connPill = document.getElementById("conn-pill");
  const hubLinks = document.getElementById("hub-links");
  const alertBanner = document.getElementById("alert-banner");
  const matrixSub = document.getElementById("matrix-sub");
  const syncSummaryPill = document.getElementById("sync-summary-pill");
  const blameTbody = document.getElementById("blame-tbody");
  const activityList = document.getElementById("activity-list");

  function esc(s) {
    return String(s ?? "").replace(/[&<>"']/g, (c) => ({
      "&": "&amp;", "<": "&lt;", ">": "&gt;", '"': "&quot;", "'": "&#39;"
    })[c]);
  }

  const AGENT_COLORS = {
    "claude-mac": "amber",
    "antigravity-mac": "blue",
    "codex-linux-box": "green",
    human: "human",
  };

  const AGENT_LABELS = {
    "claude-mac": "Claude Code",
    "antigravity-mac": "Antigravity",
    "codex-linux-box": "Codex (Linux Box)",
    human: "Human Owner",
  };

  function fmtVal(v) {
    return String(v ?? "");
  }

  function shortTime(iso) {
    if (!iso) return "";

    const d = new Date(iso);

    if (Number.isNaN(d.getTime())) return "";

    return d.toLocaleTimeString([], { hour: "2-digit", minute: "2-digit", second: "2-digit" });
  }

  function agentColorById(id) {
    return AGENT_COLORS[id] || "slate";
  }

  function agentLabelById(id) {
    return AGENT_LABELS[id] || id || "ConfigHub";
  }

  function renderHubLinks(urls) {
    if (!urls || (!urls.staging && !urls.live)) return;

    const links = [];

    if (urls.staging) links.push(`<a href="${esc(urls.staging)}" target="_blank" rel="noopener">hub.confighub.com · Staging ↗</a>`);

    if (urls.live) links.push(`<a href="${esc(urls.live)}" target="_blank" rel="noopener">Production ↗</a>`);

    if (links.length) hubLinks.innerHTML = links.join("");
  }

  function renderAlert(alert) {
    if (!alert) {
      alertBanner.hidden = true;

      return;
    }

    const isGuard = alert.kind === "guard_blocked";
    alertBanner.hidden = false;
    alertBanner.innerHTML = `
      <div class="alert-left">
        <span class="alert-badge">${isGuard ? "GUARD BLOCKED SILENT REVERT" : "RBAC BLOCKED PROD WRITE"}</span>
        <div class="alert-text">
          <strong>${esc(agentLabelById(alert.agent))} (${esc(alert.location || "Agent")}) — ${esc(alert.summary)}</strong>
          <span>${esc((alert.output || "").split("\n").slice(0, 2).join(" · "))}</span>
        </div>
      </div>
      <span class="pill pill-bad">${esc(shortTime(alert.ts) || "LIVE")}</span>
    `;
  }

  function renderMatrix(state) {
    const fields = state.fields || [];
    const pendingCount = state.pending_prod_count || 0;
    const cos = state.changeorders || [];

    if (pendingCount > 0) {
      syncSummaryPill.textContent = `⏳ ${pendingCount} pending for Production`;
      syncSummaryPill.className = "pill pill-wait";
    } else {
      syncSummaryPill.textContent = "✓ Staging & Production In Sync";
      syncSummaryPill.className = "pill pill-ok";
    }

    if (cos.length > 0 && pendingCount > 0) {
      matrixSub.innerHTML = `Pending ChangeOrder <code>${esc(cos[0].slug)}</code> proposed by <strong>${esc(cos[0].actor.label)}</strong> · waiting for CLI / hub approval`;
    } else {
      matrixSub.innerHTML = `Real-time <code>cub unit data</code> + <code>cub unit blame</code> from <code>hub.confighub.com</code>`;
    }

    blameTbody.innerHTML = fields.map((f) => {
      const guardHtml = (f.guards || []).length
        ? f.guards.map((g) => `<span class="guard-badge" title="${esc(g.label)}">🔒 ${esc(g.key)}</span>`).join(" ")
        : `<span style="color:#a8a29e">—</span>`;

      return `
        <tr class="${f.diff ? "is-diff" : ""}">
          <td class="key-cell">${esc(f.key)}</td>
          <td class="val-cell ${f.diff ? "val-diff" : ""}" title="${esc(fmtVal(f.staging_value))}">${esc(fmtVal(f.staging_value))}</td>
          <td class="val-cell" title="${esc(fmtVal(f.live_value))}">${esc(fmtVal(f.live_value))}</td>
          <td><span class="actor-badge color-${esc(f.actor.color)}">${esc(f.actor.label)}</span></td>
          <td>${guardHtml}</td>
          <td class="reason-cell" title="${esc(f.reason)}"><span class="reason-clamp">${esc(f.reason)}</span></td>
        </tr>`;
    }).join("");
  }

  function renderActivity(state) {
    const items = [];

    for (const ev of (state.events || []).slice(0, 8)) {
      items.push({
        isBlock: ev.kind === "guard_blocked" || ev.kind === "rbac_blocked",
        color: agentColorById(ev.agent),
        actor: agentLabelById(ev.agent),
        summary: ev.summary,
        meta: `${ev.location || "ConfigHub"} · ${shortTime(ev.ts)}`,
      });
    }

    if (items.length < 8) {
      for (const rev of (state.revisions || []).slice(0, 8 - items.length)) {
        items.push({
          isBlock: false,
          color: rev.actor.color,
          actor: rev.actor.label,
          summary: rev.description || `Revision #${rev.rev}`,
          meta: `${rev.space} rev #${rev.rev} · ${shortTime(rev.created_at)}`,
        });
      }
    }

    activityList.innerHTML = items.slice(0, 8).map((it) => `
      <li class="activity-item ${it.isBlock ? "is-block" : ""}">
        <span class="actor-badge color-${esc(it.color)}">${esc(it.actor)}</span>
        <div class="activity-body">
          <strong>${esc(it.summary)}</strong>
          <span>${esc(it.meta)}</span>
        </div>
      </li>
    `).join("");
  }

  function applyState(state) {
    connPill.textContent = state.connected ? "● Live · hub.confighub.com" : "● Reconnecting…";
    connPill.classList.toggle("offline", !state.connected);
    renderHubLinks(state.hub_urls);
    renderAlert(state.active_alert);
    renderMatrix(state);
    renderActivity(state);
  }

  fetch("/api/state").then((r) => r.json()).then(applyState).catch(() => {});

  const es = new EventSource("/api/stream");
  es.onmessage = (ev) => {
    try {
      applyState(JSON.parse(ev.data));
    } catch (_) {}
  };

  es.onerror = () => {
    connPill.textContent = "● Reconnecting…";
    connPill.classList.add("offline");
  };
})();
