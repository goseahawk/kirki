// Things the shell puts into words, or reads from them: how long something
// takes, sums typed into the launcher, and the text of notifications.
// (tests/details-test.qml)

// "25 min" or "1:05" (hours and minutes)
function duration(secs) {
    const mins = Math.max(1, Math.round(secs / 60));
    if (mins < 60) return mins + " min";
    return Math.floor(mins / 60) + ":" + String(mins % 60).padStart(2, "0");
}

// A number as it is typed ("1,500.25", "1.500,25", "1 500"), for JavaScript.
// `point` is the language's decimal point.
function number(typed, point) {
    const at = Math.max(typed.lastIndexOf("."), typed.lastIndexOf(","));
    if (at < 0) return typed;
    const mark = typed[at], other = mark === "." ? "," : ".";
    const once = typed.indexOf(mark) === at;
    // The last mark is the decimal point, unless there are more of it, or it
    // is the language's other one with three digits after it
    const decimal = once && (mark === point || typed.includes(other) || !/^[1-9]\d{0,2}[.,]\d{3}$/.test(typed));
    return decimal ? typed.slice(0, at).split(other).join("") + "." + typed.slice(at + 1)
                   : typed.split(mark).join("");
}

// The answer to a sum ("12 * 4.5", "=(3+4)^2"), or null when the text isn't
// one. A date or a number below zero isn't, unless it starts with "=".
function sum(text, point) {
    const asked = /^\s*=/.test(text);
    const q = text.replace(/^\s*=/, "").replace(/=\s*$/, "").trim();
    if (!/^[\d\s+\-−*/×÷%^().,]+$/.test(q)) return null;
    if (!asked) {
        if (/^\d{4}([-./])\d{1,2}\1\d{1,2}$|^\d{1,2}([-./])\d{1,2}\2(\d{2}|\d{4})$/.test(q)) return null;
        // (something has to be worked out: a sign between two numbers)
        if (!/[\d).,]\s*[+\-−*/×÷%^]+\s*[\d(.,+\-−]/.test(q)) return null;
    }
    const expr = q.replace(/[×]/g, "*").replace(/÷/g, "/").replace(/−/g, "-")
        .replace(/[\d.,]+/g, n => number(n, point).replace(/^0+(?=\d)/, ""))
        .replace(/\^/g, "**");
    try {
        const v = Function('"use strict"; return (' + expr + ");")();
        if (typeof v !== "number" || !isFinite(v)) return null;
        // (without what computers get wrong in the last digits)
        return String(Number(v.toPrecision(15))).replace(".", point);
    } catch (e) {
        return null;
    }
}

// The text of a notification, for Text.StyledText. It may have a few tags in
// it (bold, italic, underlined, links). Apps send new lines as they are, and
// some a "<" or "&" that means just that. Pictures in it aren't loaded.
function notification(body) {
    return body.trim()
        .replace(/<img\b[^>]*>/gi, tag => {
            const alt = tag.match(/\balt\s*=\s*(?:"([^"]*)"|'([^']*)')/i);
            return alt ? alt[1] || alt[2] || "" : "";
        })
        .replace(/<(?!\/?(?:b|i|u|a|br|strong|em)(?:\s[^<>]*)?\/?>)/gi, "&lt;")
        .replace(/&(?!(?:[a-z][a-z0-9]*|#\d+|#x[0-9a-f]+);)/gi, "&amp;")
        .replace(/\r?\n/g, "<br>");
}
