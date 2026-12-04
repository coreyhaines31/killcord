// The /demo/ page: a web copy of Kill Cord's panel and caps audit, on the app's own sample data
// (KillCordCore DemoData) plus one estimated reading. Everything lives in this page's memory: no storage,
// no network, nothing saved. Wording follows the app's SpendText, BalanceText and CapsCatalog.
(function () {
  'use strict';

  const START = 9 * 60 + 24; // Monday 9:24 AM, in minutes since Monday midnight
  const DAYS = ['Mon', 'Sun', 'Sat', 'Fri', 'Thu', 'Wed', 'Tue'];

  // "9:24a" today, "Sun 11:42p" this week, or a fixed date label for anything older.
  function clock(t) {
    if (typeof t === 'string') return t;
    const daysBack = t < 0 ? Math.ceil(-t / 1440) : 0;
    const m = ((t % 1440) + 1440) % 1440;
    const h = Math.floor(m / 60), min = m % 60;
    const text = (h % 12 === 0 ? 12 : h % 12) + (min === 0 ? '' : ':' + String(min).padStart(2, '0')) + (h < 12 ? 'a' : 'p');
    return daysBack ? DAYS[daysBack] + ' ' + text : text;
  }
  function money(n) {
    return '$' + n.toLocaleString('en-US', { minimumFractionDigits: 2, maximumFractionDigits: 2 });
  }
  function esc(s) {
    return String(s).replace(/[&<>"]/g, (c) => ({ '&': '&amp;', '<': '&lt;', '>': '&gt;', '"': '&quot;' })[c]);
  }
  function list(names) {
    if (names.length < 3) return names.join(' and ');
    return names.slice(0, -1).join(', ') + ', and ' + names[names.length - 1];
  }

  const STALE = {
    slept: 'Your Mac was asleep, so Kill Cord wasn’t checking. It checks again shortly after wake.',
    overdue: 'No successful check for a while.'
  };

  // Connections, in the app's demo order. checked = minutes since Monday midnight (negative = earlier days).
  function connections() {
    return [
      { id: 'anthropic', provider: 'Anthropic', name: 'Anthropic', mark: 'm-anthropic', checked: START - 3, today: 18.42, month: 212.07 },
      { id: 'anthropic-2', provider: 'Anthropic', name: 'Client work', mark: 'm-anthropic', checked: START - 3, today: 6.10, month: 48.95 },
      { id: 'google', provider: 'Google Cloud and Gemini', name: 'Google Cloud and Gemini', mark: 'm-google', checked: START - 40, today: 4.90, month: 61.33,
        notes: ['Google Cloud and Gemini data current through ' + clock(START - 420) + '.',
          'Google’s billing export runs hours behind, typically up to a day, with no guarantee. Today’s number usually reads low.'] },
      { id: 'openai', provider: 'OpenAI', name: 'OpenAI', mark: 'm-openai', checked: START - 3, today: 2.15, month: 37.80 },
      { id: 'vercel', provider: 'Vercel', name: 'Vercel', mark: 'm-vercel', checked: START - 20, today: null, month: 24.00 },
      { id: 'cloudflare', provider: 'Cloudflare', name: 'Cloudflare', mark: 'm-cloudflare', checked: START - 70, stale: 'overdue', today: null, month: 3.18,
        monthLabel: 'Billing period from Nov 19', error: 'Cloudflare asked Kill Cord to slow down. Trying again in 5 minutes.', transient: true },
      { id: 'retell', provider: 'Retell AI', name: 'Retell AI', letter: 'R', beta: true, checked: START - 5, today: 0.86, month: 14.20, estimate: true },
      { id: 'twilio', provider: 'Twilio', name: 'Twilio', mark: 'm-twilio', checked: null, today: null, month: null,
        error: 'Twilio rejected the key. It may be revoked, expired, or the wrong kind: Kill Cord needs an API key or Auth Token.' },
      { id: 'neon', provider: 'Neon', name: 'Neon', mark: 'm-neon', checked: START - 9, usage: [['Compute', '41.7 CU-hours'], ['Root branch storage', '0.82 GB-months']] },
      { id: 'dataforseo', provider: 'DataForSEO', name: 'DataForSEO', letter: 'D', checked: START - 4,
        balance: { label: 'Balance', value: '$41.25 left', details: ['$50.00 deposited.', '$8.75 used.', 'Prepaid: it doesn’t reset. Top it up on the provider’s site.'] } },
      { id: 'firecrawl', provider: 'Firecrawl', name: 'Firecrawl', letter: 'F', checked: START - 6,
        balance: { label: 'Left this period', value: '2,140 credits left', details: ['Resets Dec 14.'] } },
      { id: 'truelist', provider: 'Manual', name: 'Truelist', letter: 'T', manual: { plan: 'Starter, $49.00 a month', renews: 'Renews Dec 10', allowance: '10,000 credits a month included' } }
    ];
  }

  function isMoney(c) { return !c.manual && !c.balance && !c.usage; }

  // The caps audit: the app's catalog for these providers, with its demo marks and readings.
  const CAPS = [
    { provider: 'Anthropic', mark: 'm-anthropic', controls: [
      { id: 'anthropic.org-spend-limit', name: 'Organization spend limit', kind: 'hard', api: false,
        summary: 'A monthly dollar limit for the whole organization. Past it, API requests fail until the next month or until you raise it.',
        steps: ['Open Settings › Spend limits in the Claude Console.', 'Set a monthly limit for the organization below your tier’s limit.', 'Save, then mark this done.'],
        caveat: 'Anthropic’s API can’t read this setting for Console organizations, so Kill Cord trusts your mark. Re-check it now and then.',
        console: 'https://platform.claude.com/settings/spend-limits', docs: 'https://platform.claude.com/docs/en/api/rate-limits' },
      { id: 'anthropic.workspace-limit', name: 'Workspace spend limit', kind: 'hard', api: false,
        summary: 'Put production keys in their own workspace with its own monthly limit, so one runaway app can’t use the whole organization’s budget.',
        steps: ['Create a workspace for each app or environment under Settings › Workspaces.', 'Move that app’s API keys into it.', 'Under Settings › Spend limits, pick the workspace and set its limit.'],
        caveat: 'The Default Workspace can’t have a spend limit, which is why keys belong in another one.',
        console: 'https://platform.claude.com/settings/workspaces', docs: 'https://platform.claude.com/docs/en/manage-claude/workspaces' }
    ] },
    { provider: 'Google Cloud and Gemini', mark: 'm-google', connected: true, controls: [
      { id: 'google.spend-cap', name: 'Spend cap budget', kind: 'hard', api: true,
        summary: 'A monthly budget for one project and one service (Gemini API, Vertex AI, or Cloud Run) that pauses that service when estimated spend passes it.',
        steps: ['Open Billing › Budgets & alerts and create a budget.', 'Scope it to one project and one service, such as the Gemini API.', 'Turn on the spend cap, set the monthly amount, and save.'],
        caveat: 'Google says enforcement isn’t instant and overages are billed. Add your billing account ID in Settings › Providers so Kill Cord can check it.',
        console: 'https://console.cloud.google.com/billing/budgets', docs: 'https://docs.cloud.google.com/billing/docs/how-to/budgets-spend-caps' },
      { id: 'google.aistudio-project-cap', name: 'AI Studio project spend cap', kind: 'hard', api: false,
        summary: 'A monthly cap for a Gemini API project, set in Google AI Studio.',
        steps: ['Open the Spend page in Google AI Studio and pick the project.', 'Set a Monthly spend cap and save.'],
        caveat: 'Google calls this experimental: it can lag about 10 minutes, and batch work can overshoot. The spend cap budget above is the sturdier control.',
        console: 'https://aistudio.google.com/spend', docs: 'https://aistudio.google.com/docs/billing' },
      { id: 'google.budget-alerts', name: 'Budget alerts', kind: 'alert', api: true,
        summary: 'A budget that emails billing admins at thresholds you choose, across any projects and services.',
        steps: ['Open Billing › Budgets & alerts and create a budget for the billing account.', 'Set thresholds, for example 50%, 90%, and 100%, and save.'],
        caveat: 'Google: an alerts-only budget doesn’t cap usage or spending.',
        console: 'https://console.cloud.google.com/billing/budgets', docs: 'https://docs.cloud.google.com/billing/docs/how-to/budgets' }
    ] },
    { provider: 'OpenAI', mark: 'm-openai', connected: true, controls: [
      { id: 'openai.hard-limit', name: 'Organization hard limit', kind: 'hard', api: true,
        summary: 'A monthly spend limit for the organization, with “Enforce a hard limit” turned on. Past it, API requests are refused.',
        steps: ['Open Settings › Organization › Limits.', 'Set a monthly spend limit and check Enforce a hard limit.', 'Save.'],
        caveat: 'OpenAI says enforcement isn’t instantaneous, so spend can slightly exceed the limit.',
        console: 'https://platform.openai.com/settings/organization/limits', docs: 'https://developers.openai.com/api/docs/guides/spend-limits' },
      { id: 'openai.project-limit', name: 'Project spend limits', kind: 'hard', api: false,
        summary: 'A hard monthly limit on each project, so one app’s keys can’t spend the organization’s whole budget.',
        steps: ['In platform settings, switch to the project.', 'Open the project’s Limits › Spend and set a hard limit.', 'Repeat for each project with live keys.'],
        caveat: 'Kill Cord checks only the organization limit over the API. Project limits are your mark.',
        console: 'https://platform.openai.com/settings/organization/limits', docs: 'https://developers.openai.com/api/docs/guides/spend-limits' },
      { id: 'openai.spend-alert', name: 'Spend alerts', kind: 'alert', api: false,
        summary: 'Email when monthly spend crosses an amount you choose. Traffic continues.',
        steps: ['On Settings › Organization › Limits, add an alert below your hard limit.'], caveat: null,
        console: 'https://platform.openai.com/settings/organization/limits', docs: 'https://developers.openai.com/api/docs/guides/spend-limits' }
    ] },
    { provider: 'Vercel', mark: 'm-vercel', controls: [
      { id: 'vercel.pause-production', name: 'Spend Management: pause production', kind: 'partial', api: false,
        summary: 'A team or project budget that pauses production deployments when it’s reached. Visitors see a 503 until you resume.',
        steps: ['Open team Settings › Billing and choose Spend Management.', 'Set a budget for the team or a project.', 'Turn on pausing production deployments when the budget is reached.'],
        caveat: 'Pro and Enterprise Flex only. Spend is checked every few minutes. It doesn’t stop AI Gateway, v0, or storage charges, and paused projects must be resumed by hand.',
        console: 'https://vercel.com/', docs: 'https://vercel.com/docs/spend-management' },
      { id: 'vercel.budget-notifications', name: 'Spend Management notifications', kind: 'alert', api: false,
        summary: 'Web and email notifications at 50%, 75%, and 100% of a budget, and SMS at 100%.',
        steps: ['Set a budget in Spend Management. Notifications come with it; check who receives them.'],
        caveat: 'Vercel has no API to read Spend Management settings, so Kill Cord trusts your mark.',
        console: 'https://vercel.com/', docs: 'https://vercel.com/docs/spend-management' }
    ] },
    { provider: 'Cloudflare', mark: 'm-cloudflare', connected: true, controls: [
      { id: 'cloudflare.spend-limit', name: 'Spend Management limit', kind: 'hard', api: true,
        summary: 'A spend limit for Workers or Durable Objects that blocks those operations until the next billing period or until you change it.',
        steps: ['Open Billing › Spend Management.', 'Add a limit for Workers (and Durable Objects, if you use them) that blocks usage.', 'Add the email alert too; dashboard limits have none by default.'],
        caveat: 'Cloudflare: metering delays and work in progress can let spend pass the limit. It covers Workers and Durable Objects only.',
        console: 'https://dash.cloudflare.com/', docs: 'https://developers.cloudflare.com/billing/manage/spend-management/' },
      { id: 'cloudflare.budget-alert', name: 'Budget alerts', kind: 'alert', api: false,
        summary: 'Email when projected spend for the billing period crosses an amount. Pay-as-you-go only.',
        steps: ['Open Billing › Billable Usage and create a budget alert.'], caveat: 'Informational only. It’s recalculated daily.',
        console: 'https://dash.cloudflare.com/', docs: 'https://developers.cloudflare.com/billing/manage/budget-alerts/' }
    ] },
    { provider: 'Twilio', mark: 'm-twilio', connected: true, controls: [
      { id: 'twilio.usage-trigger', name: 'Usage trigger on total spend', kind: 'alert', api: true,
        summary: 'A trigger on the Total Price category that calls a webhook when daily or monthly spend crosses an amount.',
        steps: ['In the Console, open Billing and Usage › Usage and Spend › Usage Triggers.', 'Create a trigger on Total Price, triggered by price, recurring daily or monthly.', 'Point it at a webhook that alerts you (or suspends the account).'],
        caveat: 'Twilio has no native hard spend cap. Triggers notify; they stop nothing on their own.',
        console: 'https://console.twilio.com/', docs: 'https://www.twilio.com/docs/usage/api/usage-trigger' }
    ] },
    { provider: 'Neon', mark: 'm-neon', connected: true, controls: [
      { id: 'neon.spending-threshold', name: 'Spending threshold', kind: 'alert', api: true,
        summary: 'A monthly amount for the organization. Admins get email at 80% and 100%.',
        steps: ['Pick the organization, open Billing, and find the Spending limit card.', 'Enable it and enter a monthly amount.'],
        caveat: 'Neon says it only sends alerts; projects keep running.',
        console: 'https://console.neon.tech/app/billing', docs: 'https://neon.com/docs/introduction/spending-limit' },
      { id: 'neon.project-quotas', name: 'Project consumption quotas', kind: 'hard', api: false,
        summary: 'Per-project limits on compute time, written data, and transfer. Past them, the project’s computes are suspended until the next billing period.',
        steps: ['Set quotas on each project with the Neon API (PATCH /projects/{id}, settings.quota).', 'Also cap autoscaling: set each compute’s maximum size in the project’s settings.'],
        caveat: 'Quotas are in usage units, not dollars, and each update replaces the whole quota object.',
        console: 'https://console.neon.tech/app/billing', docs: 'https://neon.com/docs/guides/consumption-limits' }
    ] },
    { provider: 'Supabase', mark: 'm-supabase', controls: [
      { id: 'supabase.spend-cap', name: 'Spend Cap', kind: 'partial', api: false,
        summary: 'On the Pro plan, stops usage-based charges for covered items (egress, storage, MAU, and more) once you pass the plan’s quota.',
        steps: ['Open the organization’s Billing page and find Cost Control.', 'Make sure the Spend Cap is on.'],
        caveat: 'Compute, custom domains, IPv4, PITR, and some other items bill even with the cap on. Supabase has no API for it, so Kill Cord trusts your mark.',
        console: 'https://supabase.com/dashboard', docs: 'https://supabase.com/docs/guides/platform/cost-control' }
    ] }
  ];
  const KIND = { hard: 'Hard stop', partial: 'Partial stop', alert: 'Alert only' };
  const controls = {};
  CAPS.forEach((p) => p.controls.forEach((c) => { controls[c.id] = c; c.group = p; }));

  // Marks the person made (with a time) and what provider APIs last said, like CapAuditState.
  function initialAudit() {
    return {
      marks: {
        'anthropic.org-spend-limit': { kind: 'done', at: START - 3 * 1440 },
        'supabase.spend-cap': { kind: 'done', at: 'Oct 22', recheck: true }
      },
      readings: {
        'openai.hard-limit': { on: true, detail: 'OpenAI reports a hard limit of $100.00 a month.', at: START },
        'google.spend-cap': { on: false, detail: 'Google reports no spend cap budget on this billing account.', at: START }
      }
    };
  }

  let state;
  function reset() {
    state = { now: START, period: 'today', asleep: false, checking: false, open: {}, conns: connections(),
      audit: initialAudit(), capsOpen: false, capsProvider: null, stepsOpen: {} };
  }

  // An API reading wins over a mark unless the mark is newer, as in CapAuditState.status(of:now:).
  function status(c) {
    const mark = state.audit.marks[c.id];
    const reading = c.api ? state.audit.readings[c.id] : null;
    const markAt = mark && typeof mark.at === 'number' ? mark.at : (mark ? -Infinity : null);
    if (reading && (markAt === null || reading.at >= markAt)) {
      if (reading.on) return { light: 'go', done: true, attention: false, text: reading.detail };
      if (mark && mark.kind === 'na') return { light: 'off', done: true, attention: false, text: 'Marked not needed.', na: true };
      return { light: 'ca', done: false, attention: true, text: reading.detail, off: true };
    }
    if (!mark) return { light: 'off', done: false, attention: true, text: 'Not done yet.' };
    if (mark.kind === 'na') return { light: 'off', done: true, attention: false, text: 'Marked not needed.', na: true };
    if (mark.recheck) return { light: 'ca', done: true, attention: true, recheck: true, text: 'You marked this done ' + clock(mark.at) + '. Check it’s still on.' };
    return { light: 'go', done: true, attention: false, marked: true, text: 'Done. You marked it ' + clock(mark.at) + '.' };
  }
  function progress(group) {
    const s = group.controls.map(status);
    const done = s.filter((x) => x.done).length, attention = s.filter((x) => x.attention).length;
    return { done, total: s.length, attention, complete: done === s.length && attention === 0 };
  }
  function groupLight(p) { return p.complete ? 'go' : p.done === 0 ? 'off' : 'ca'; }
  function groupLine(p) {
    if (p.complete) return 'All ' + p.total + ' done';
    return p.done + ' of ' + p.total + ' done' + (p.attention > 0 && p.done > 0 ? ', ' + p.attention + ' to check' : '');
  }

  // Freshness for one connection, as SpendText.freshness and staleReason word it.
  function freshness(c) {
    if (c.manual) return { live: false, line: 'Not live: entered by you', manual: true };
    if (c.checked === null) return { live: false, line: 'Not checked yet' };
    const reason = state.asleep ? 'slept' : c.stale;
    if (reason) return { live: false, line: 'Last checked ' + clock(c.checked) + ', not live', reason: STALE[reason] };
    return { live: true, line: 'Checked ' + clock(c.checked) };
  }

  function summary() {
    let today = 0, month = 0;
    const stale = [], missing = [], seen = {};
    let estimates = false;
    state.conns.filter(isMoney).forEach((c) => {
      const f = freshness(c);
      if (c.checked === null) { if (!seen[c.provider]) missing.push(c.provider); seen[c.provider] = true; return; }
      if (c.today !== null) today += c.today; else if (!seen[c.provider]) { missing.push(c.provider); }
      if (c.month !== null) month += c.month;
      if (!f.live && stale.indexOf(c.provider) < 0) stale.push(c.provider);
      if (c.estimate) estimates = true;
      seen[c.provider] = true;
    });
    const notes = [];
    if (stale.length) notes.push('* Includes numbers that aren’t live: ' + list(stale) + '.');
    if (missing.length) notes.push('Today leaves out ' + list(missing) + ' (not reported yet or not read).');
    if (estimates) notes.push('Includes estimates.');
    notes.push('Balances are what’s left, not spend, so they’re not in these totals.');
    notes.push('Plans you entered by hand aren’t live and aren’t in these totals.');
    notes.push('Each provider’s day and month follow its own billing clock.');
    const star = stale.length ? '*' : '';
    return { today: money(today) + star, month: money(month) + star, notes };
  }

  function markSvg(c) {
    return c.mark
      ? '<span class="pmark" aria-hidden="true"><svg viewBox="0 0 10 10"><use href="#' + c.mark + '"/></svg></span>'
      : '<span class="pmark" aria-hidden="true">' + esc(c.letter) + '</span>';
  }
  const CHEVRON = '<svg viewBox="0 0 12 12" aria-hidden="true"><path d="M4.5 2.5 8 6l-3.5 3.5" fill="none" stroke="currentColor" stroke-width="1.8" stroke-linecap="round" stroke-linejoin="round"/></svg>';

  function amount(label, value) {
    return '<span><small>' + esc(label) + '</small>' + esc(value) + '</span>';
  }
  function spendText(c, which) {
    const v = which === 'today' ? c.today : c.month;
    if (c.checked === null) return 'Not read yet';
    if (v === null) return 'Not reported yet';
    return money(v) + (c.estimate ? ' (estimate)' : '');
  }
  // The one figure a closed card shows: the period the menu bar is set to, or what the card is about.
  function glance(c) {
    if (c.manual) return c.manual.renews;
    if (c.balance) return c.balance.value;
    if (c.usage) return 'Usage only';
    return spendText(c, state.period);
  }

  function card(c) {
    const f = freshness(c);
    const open = !!state.open[c.id];
    const light = f.manual ? '<span class="led-l off">Not live</span>'
      : '<span class="led-l ' + (f.live ? 'go' : 'ca') + '">' + (f.live ? 'Checked' : 'Not live') + '</span>';
    let body = '';
    if (c.manual) {
      body += '<div class="kc-pair">' + amount(c.manual.plan, c.manual.renews) + '</div><p class="kc-note">' + esc(c.manual.allowance) + '</p>';
    } else {
      if (c.balance) {
        body += '<div class="kc-pair">' + amount(c.balance.label, c.balance.value) + '</div>';
        c.balance.details.forEach((d) => { body += '<p class="kc-note">' + esc(d) + '</p>'; });
      } else if (c.usage) {
        body += '<p class="kc-note">Usage this month (Neon reports usage, not dollars)</p><div class="kc-usage">';
        c.usage.forEach((u) => { body += '<span>' + esc(u[0]) + '</span><b>' + esc(u[1]) + '</b>'; });
        body += '</div>';
      } else {
        body += '<div class="kc-pair">' + amount('Today', spendText(c, 'today')) + amount(c.monthLabel || 'This month', spendText(c, 'month')) + '</div>';
      }
      if (f.reason) body += '<p class="kc-note">' + esc(f.reason) + '</p>';
      (c.notes || []).forEach((n) => { body += '<p class="kc-note">' + esc(n) + '</p>'; });
      if (c.error) {
        body += '<p class="kc-err">' + esc(c.error) + '</p>';
        if (!c.transient) body += '<button type="button" class="b sm" data-say="fix">Fix in Settings…</button>';
      }
    }
    return '<div class="kc-prov kc-card' + (open ? ' open' : '') + '">'
      + '<button type="button" class="kc-toggle" data-open="' + c.id + '" aria-expanded="' + open + '" aria-controls="body-' + c.id + '">'
      + '<span class="tw">' + CHEVRON + '</span>'
      + '<span class="kc-head"><b>' + markSvg(c) + esc(c.name) + (c.beta ? '<span class="kc-beta">Beta</span>' : '') + '</b>' + light + '</span>'
      + '<span class="kc-line"><span class="kc-sub">' + esc(f.line) + '</span>' + (open ? '' : '<span class="kc-glance">' + esc(glance(c)) + '</span>') + '</span>'
      + '</button>'
      + '<div class="kc-body" id="body-' + c.id + '"' + (open ? '' : ' hidden') + '>' + body + '</div></div>';
  }

  function subtotal(provider, rows) {
    const today = rows.reduce((s, c) => s + (c.today || 0), 0), month = rows.reduce((s, c) => s + (c.month || 0), 0);
    return '<div class="kc-subtotal"><span class="kc-subname">' + markSvg(rows[0]) + '<span><b>' + esc(provider) + '</b><small>' + rows.length + ' accounts</small></span></span>'
      + '<span class="kc-subamt"><small>Today</small>' + money(today) + '</span><span class="kc-subamt"><small>This month</small>' + money(month) + '</span></div>';
  }

  function panel() {
    const s = summary();
    const status = state.asleep ? 'Asleep, not live' : state.checking ? 'Checking…' : 'Local monitoring';
    const attention = CAPS.reduce((n, g) => n + progress(g).attention, 0);
    let cards = '';
    const groups = [];
    state.conns.forEach((c) => {
      const g = groups.find((x) => x.provider === c.provider && c.provider !== 'Manual');
      if (g) g.rows.push(c); else groups.push({ provider: c.provider, rows: [c] });
    });
    groups.forEach((g) => {
      if (g.rows.length > 1) cards += subtotal(g.provider, g.rows);
      g.rows.forEach((c) => { cards += card(c); });
    });
    const bar = state.period === 'today' ? s.today : s.month;
    return '<div class="kc-bar"><span class="kc-item" aria-label="Kill Cord in the menu bar: ' + esc(bar) + '"><svg viewBox="0 0 18 18" aria-hidden="true"><use href="#g-kill"/></svg>' + esc(bar) + '</span><span aria-hidden="true">Mon ' + esc(clock(state.now).replace('a', ' AM').replace('p', ' PM')) + '</span></div>'
      + '<div class="pop light kc-pop kc-live' + (state.asleep ? ' unlit' : '') + '" style="--acc:var(--st)">'
      + '<div class="fas"><div class="fh"><span class="np"><i></i>KILL CORD</span><span class="kc-status"><span class="ts">' + status + '</span>'
      + '<span class="tbar"><button type="button" class="tbi" id="refresh" aria-label="Refresh spend"' + (state.asleep || state.checking ? ' disabled' : '') + '>↻</button></span></span></div>'
      + '<div class="tiles"><div' + (state.period === 'today' ? ' class="on"' : '') + '><span class="k2">Today</span><b>' + esc(s.today) + '</b></div><div' + (state.period === 'month' ? ' class="on"' : '') + '><span class="k2">This month</span><b>' + esc(s.month) + '</b></div></div>'
      + s.notes.map((n) => '<p class="ln">' + esc(n) + '</p>').join('')
      + '<div class="labs"><span class="lo">Sample data</span><span class="ls">API spend monitor</span></div></div>'
      + '<div class="kc-scroll">' + cards
      + '<div class="kc-caps"><p class="sect"><span>Native spending caps</span></p>'
      + '<button type="button" class="kc-capsbtn" id="caps-row" aria-haspopup="dialog"><span class="led-l ' + (attention ? 'ca' : 'go') + '">' + (attention ? attention + ' to review' : 'Nothing to review') + '</span><span class="chev" aria-hidden="true">›</span></button>'
      + '<p class="ln">Review provider limits. Kill Cord does not stop spending.</p></div></div>'
      + '<div class="pf"><button type="button" data-say="settings">Settings… <span class="kbd">⌘,</span></button><button type="button" data-say="quit">Quit Kill Cord <span class="kbd">⌘Q</span></button></div>'
      + '</div>';
  }

  function capsWindow() {
    const group = CAPS.find((g) => g.provider === state.capsProvider) || CAPS[0];
    const p = progress(group);
    const canCheck = group.connected && group.controls.some((c) => c.api);
    let html = '<div class="kc-wbar"><span class="kc-dots" aria-hidden="true"><i></i><i></i><i></i></span><h2 id="caps-audit-title">Caps audit</h2><button type="button" class="b sm" id="caps-close">Done</button></div>';
    html += '<div class="kc-wtabs" role="tablist" aria-label="Providers">';
    CAPS.forEach((g) => {
      const gp = progress(g), on = g === group;
      html += '<button type="button" role="tab" id="tab-' + g.controls[0].id.split('.')[0] + '" aria-selected="' + on + '" tabindex="' + (on ? 0 : -1) + '" data-caps="' + esc(g.provider) + '">'
        + markSvg(g) + '<span><b>' + esc(g.provider) + '</b><small class="led-l ' + groupLight(gp) + '">' + esc(groupLine(gp)) + '</small></span></button>';
    });
    html += '</div><div class="kc-wbody" role="tabpanel" aria-labelledby="tab-' + group.controls[0].id.split('.')[0] + '">';
    html += '<div class="kc-whead"><h3>' + esc(group.provider) + ' caps</h3><span class="led-l ' + groupLight(p) + '">' + (p.complete ? 'All done' : p.done + ' of ' + p.total + ' done') + '</span>'
      + '<p>Your provider’s own caps are what stop a runaway bill. Turn each one on in the provider’s console, then mark it here. Kill Cord asks you to look again after 30 days.</p></div>';
    if (canCheck) {
      html += '<div class="kc-check"><span><b>Check with your key</b><small>' + esc(group.provider) + '’s API can confirm some of these. Kill Cord also checks every 6 hours.</small></span>'
        + '<button type="button" class="b sm" id="check-now"' + (state.checking ? ' disabled' : '') + '>' + (state.checking ? 'Checking…' : 'Check Now') + '</button></div>';
    }
    group.controls.forEach((c) => {
      const s = status(c);
      const stepsOpen = state.stepsOpen[c.id] !== undefined ? state.stepsOpen[c.id] : s.attention;
      let marks = '';
      if (!s.done || s.off) marks = '<button type="button" class="b sm" data-mark="na" data-cap="' + c.id + '">Not Needed</button><button type="button" class="b sm pri" data-mark="done" data-cap="' + c.id + '">Mark Done</button>';
      else if (s.recheck) marks = '<button type="button" class="b sm pri" data-mark="done" data-cap="' + c.id + '">Still On</button><button type="button" class="b sm" data-mark="undo" data-cap="' + c.id + '">Undo</button>';
      else if (s.marked || s.na) marks = '<button type="button" class="b sm" data-mark="undo" data-cap="' + c.id + '">Undo</button>';
      html += '<article class="kc-cap"><div class="kc-captitle"><span class="led-l ' + s.light + '"></span><b>' + esc(c.name) + '</b>'
        + '<span class="kc-chips"><span class="kc-chip ' + c.kind + '">' + KIND[c.kind] + '</span><span class="kc-chip">' + (c.api ? 'Kill Cord can check' : 'You mark it') + '</span></span></div>'
        + '<p>' + esc(c.summary) + '</p>'
        + '<details data-steps="' + c.id + '"' + (stepsOpen ? ' open' : '') + '><summary>How to turn it on</summary><ol>' + c.steps.map((x) => '<li>' + esc(x) + '</li>').join('') + '</ol>'
        + (c.caveat ? '<p class="kc-caveat">' + esc(c.caveat) + '</p>' : '') + '</details>'
        + '<p class="kc-capstatus"><span class="led-l ' + s.light + '"></span>' + esc(s.text) + '</p>'
        + '<div class="kc-capacts"><button type="button" class="b sm' + (s.done ? '' : ' pri') + '" data-say="console" data-cap="' + c.id + '">Open Setting</button>'
        + '<a class="b sm" href="' + esc(c.docs) + '" target="_blank" rel="noopener">Read Docs</a><span class="kc-gap"></span>' + marks + '</div></article>';
    });
    html += '<p class="demo-say in-win" id="caps-say" aria-live="polite"></p></div>';
    return html;
  }

  const panelEl = document.getElementById('demo-panel');
  const capsEl = document.getElementById('caps-audit');
  const controlsEl = document.getElementById('demo-controls');
  const sayEl = document.getElementById('panel-say');

  function say(text, inCaps) {
    const el = inCaps ? document.getElementById('caps-say') : sayEl;
    if (el) el.textContent = text;
  }

  function render(focusSelector) {
    const scroll = panelEl.querySelector('.kc-scroll');
    const top = scroll ? scroll.scrollTop : 0;
    panelEl.innerHTML = panel();
    panelEl.querySelector('.kc-scroll').scrollTop = top;
    capsEl.hidden = !state.capsOpen;
    if (state.capsOpen) {
      const said = document.getElementById('caps-say');
      const keep = said ? said.textContent : '';
      capsEl.innerHTML = capsWindow();
      document.getElementById('caps-say').textContent = keep;
    }
    controlsEl.querySelectorAll('[data-period]').forEach((b) => b.setAttribute('aria-pressed', String(b.dataset.period === state.period)));
    const sw = document.getElementById('sleep-switch');
    sw.setAttribute('aria-checked', String(state.asleep));
    sw.querySelector('.demo-switch-text').textContent = state.asleep ? 'Asleep' : 'Awake';
    if (focusSelector) {
      const el = document.querySelector(focusSelector);
      if (el) el.focus();
    }
  }

  function refresh(message) {
    state.checking = true;
    render('#refresh');
    say('Checking every connected provider…');
    const started = state;
    setTimeout(() => {
      if (state !== started) return; // the demo was reset while checking
      state.now += 1;
      state.checking = false;
      state.conns.forEach((c) => {
        if (c.manual || c.checked === null) return;
        c.checked = state.now;
        delete c.stale;
        if (c.transient) { delete c.error; delete c.transient; }
      });
      render();
      say(message || 'Checked just now. In the app, ↻ reads each provider’s billing API with your key. Twilio stays red: its sample key is rejected, and Fix in Settings… is how you’d replace it.');
    }, 1200);
  }

  const MESSAGES = {
    settings: 'In the app, Settings opens: Providers (connect keys), Alerts, the Caps audit, and General, where “Menu bar shows” lives.',
    quit: 'In the app, this quits Kill Cord. It stops checking until you open it again.',
    fix: 'In the app, this opens Settings › Providers at Twilio, where you paste a working key. It’s stored in your Keychain.'
  };

  document.addEventListener('click', (event) => {
    const t = event.target.closest('button');
    if (!t) return;
    if (t.dataset.open) {
      state.open[t.dataset.open] = !state.open[t.dataset.open];
      render('[data-open="' + t.dataset.open + '"]');
      return;
    }
    if (t.id === 'refresh') { refresh(); return; }
    if (t.dataset.say === 'console') {
      const c = controls[t.dataset.cap];
      say('In the app, this opens ' + c.console.replace('https://', '') + ' in your browser so you can turn on “' + c.name + '”. Kill Cord never changes a cap for you.', true);
      return;
    }
    if (t.dataset.say) { say(MESSAGES[t.dataset.say]); return; }
    if (t.dataset.period) {
      state.period = t.dataset.period;
      render();
      say('The menu bar now shows ' + (state.period === 'today' ? 'today’s' : 'this month’s') + ' total, and closed cards show that period.');
      return;
    }
    if (t.id === 'sleep-switch') {
      if (state.asleep) {
        state.asleep = false;
        refresh('Awake again. Kill Cord checks about 10 seconds after wake, and every number is live once its check succeeds.');
      } else {
        state.asleep = true;
        render();
        say('Asleep. Kill Cord doesn’t check while your Mac sleeps, so every number now says it isn’t live, and the totals carry a *.');
      }
      return;
    }
    if (t.id === 'caps-row' || t.id === 'open-caps') {
      state.capsOpen = true;
      if (!state.capsProvider) {
        const first = CAPS.find((g) => progress(g).attention > 0);
        state.capsProvider = (first || CAPS[0]).provider;
      }
      render();
      capsEl.scrollIntoView({ behavior: matchMedia('(prefers-reduced-motion: reduce)').matches ? 'auto' : 'smooth', block: 'start' });
      capsEl.querySelector('[aria-selected="true"]').focus({ preventScroll: true });
      return;
    }
    if (t.id === 'caps-close') {
      state.capsOpen = false;
      render('#caps-row');
      return;
    }
    if (t.dataset.caps) {
      state.capsProvider = t.dataset.caps;
      render('[data-caps="' + t.dataset.caps + '"]');
      return;
    }
    if (t.dataset.mark) {
      const c = controls[t.dataset.cap];
      if (t.dataset.mark === 'undo') delete state.audit.marks[c.id];
      else {
        state.now += 1; // a mark made now is newer than any earlier reading
        state.audit.marks[c.id] = { kind: t.dataset.mark, at: state.now };
      }
      delete state.stepsOpen[c.id];
      render('[data-cap="' + c.id + '"]');
      say(t.dataset.mark === 'undo' ? 'Mark removed.'
        : t.dataset.mark === 'na' ? 'Marked not needed. In the app, marks stay on your Mac.'
          : 'Marked done. In the app, the mark stays on your Mac, and Kill Cord asks you to look again after 30 days.', true);
      return;
    }
    if (t.id === 'check-now') {
      state.checking = true;
      render('#check-now');
      const started = state;
      setTimeout(() => {
        if (state !== started) return;
        state.checking = false;
        const group = CAPS.find((g) => g.provider === state.capsProvider);
        let note = 'Checked with your key just now.';
        group.controls.forEach((c) => {
          const r = state.audit.readings[c.id];
          if (r) {
            r.at = state.now + 1;
            if (!r.on) note = 'Checked just now. ' + group.provider + '’s API still says this cap is off, and what the provider says wins over a mark.';
          }
        });
        if (group.provider === 'Twilio') note = 'Twilio rejected the sample key, so nothing could be confirmed. Fix the key in Settings › Providers.';
        state.now += 1;
        render('#check-now');
        say(note + ' In this demo, the readings are sample data.', true);
      }, 1000);
      return;
    }
    if (t.id === 'reset-demo') {
      const wasOpen = state.capsOpen, provider = state.capsProvider;
      reset();
      state.capsOpen = wasOpen;
      state.capsProvider = provider;
      render();
      say('Back to the start.');
    }
  });

  // Steps disclosure: remember what the visitor opened across re-renders.
  document.addEventListener('toggle', (event) => {
    const d = event.target;
    if (d.dataset && d.dataset.steps) state.stepsOpen[d.dataset.steps] = d.open;
  }, true);

  // Arrow keys move between provider tabs.
  capsEl.addEventListener('keydown', (event) => {
    if (!event.target.matches('[role="tab"]') || ['ArrowRight', 'ArrowLeft', 'ArrowDown', 'ArrowUp'].indexOf(event.key) < 0) return;
    event.preventDefault();
    const i = CAPS.findIndex((g) => g.provider === state.capsProvider);
    const step = event.key === 'ArrowRight' || event.key === 'ArrowDown' ? 1 : -1;
    state.capsProvider = CAPS[(i + step + CAPS.length) % CAPS.length].provider;
    render('[data-caps="' + state.capsProvider + '"]');
  });

  reset();
  // Wide screens have room beside the panel, so the caps audit starts open there.
  if (matchMedia('(min-width: 881px)').matches) {
    state.capsOpen = true;
    state.capsProvider = CAPS.find((g) => progress(g).attention > 0).provider;
  }
  controlsEl.hidden = false;
  render();
  say('Click any provider to open it.');
})();
