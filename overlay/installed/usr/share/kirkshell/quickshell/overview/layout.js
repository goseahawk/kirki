.pragma library

// Where the windows go in the overview: in rows, in about the order they
// have on the screen, all made smaller by the same amount (and never bigger
// than "most" times their size), as big as the room allows.
//   wins: [{ x, y, w, h }]   the windows, on the screen
//   area: { x, y, w, h }     the room for them
//   gap: space between windows; label: room under each row (for icons)
// Returns, in the order of wins: [{ x, y, scale }]
function arrange(wins, area, gap, label, most) {
    const n = wins.length;
    if (n === 0) return [];
    const middle = i => wins[i].y + wins[i].h / 2;
    const order = wins.map((w, i) => i).sort((a, b) => middle(a) - middle(b) || wins[a].x - wins[b].x);
    let best = null;
    for (let rows = 1; rows <= n; rows++) {
        const plan = split(wins, order, rows);
        if (!plan) continue;
        const scale = scaleFor(wins, plan, area, gap, label, most);
        if (!best || scale > best.scale + 1e-9) best = { rows: plan, scale: scale };
    }
    return place(wins, best, area, gap, label);
}

// The windows (top to bottom) in this many rows of about the same width,
// each row left to right as on the screen
function split(wins, order, rows) {
    let total = 0;
    for (const i of order) total += wins[i].w;
    const ideal = total / rows;
    const out = [[]];
    let width = 0;
    for (let k = 0; k < order.length; k++) {
        const i = order[k];
        const row = out[out.length - 1];
        const later = rows - out.length;
        if (row.length > 0 && later > 0 && (width + wins[i].w / 2 > ideal || order.length - k <= later)) {
            out.push([i]);
            width = wins[i].w;
        } else {
            row.push(i);
            width += wins[i].w;
        }
    }
    if (out.length !== rows) return null;
    for (const row of out) row.sort((a, b) => (wins[a].x + wins[a].w / 2) - (wins[b].x + wins[b].w / 2));
    return out;
}

function scaleFor(wins, rows, area, gap, label, most) {
    let scale = most;
    let heights = 0;
    for (const row of rows) {
        let w = 0;
        let h = 0;
        for (const i of row) {
            w += wins[i].w;
            h = Math.max(h, wins[i].h);
        }
        scale = Math.min(scale, (area.w - gap * (row.length - 1)) / w);
        heights += h;
    }
    scale = Math.min(scale, (area.h - (label + gap) * rows.length + gap) / heights);
    return Math.max(0.02, scale);
}

function place(wins, plan, area, gap, label) {
    const s = plan.scale;
    const out = new Array(wins.length);
    const heights = plan.rows.map(row => s * Math.max(...row.map(i => wins[i].h)));
    const total = heights.reduce((a, h) => a + h, 0) + (label + gap) * plan.rows.length - gap;
    let y = area.y + (area.h - total) / 2;
    plan.rows.forEach((row, r) => {
        const width = row.reduce((a, i) => a + s * wins[i].w, 0) + gap * (row.length - 1);
        let x = area.x + (area.w - width) / 2;
        for (const i of row) {
            out[i] = { x: Math.round(x), y: Math.round(y + (heights[r] - s * wins[i].h) / 2), scale: s };
            x += s * wins[i].w + gap;
        }
        y += heights[r] + label + gap;
    });
    return out;
}
