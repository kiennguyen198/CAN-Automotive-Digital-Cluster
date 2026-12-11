// Shared by Qt WebEngine (ApplicationWorld) and the TikTok kiosk (content script).
// Keep touch scrolling native. A mouse or single-pointer display also works anywhere
// on a list or a row, without requiring a scrollbar. Never intercept account forms.
(() => {
    "use strict";
    if (window.__ce437TouchInstalled || location.protocol !== "https:") return;
    const domain = location.hostname.toLowerCase();
    if (!/(^|\.)(youtube\.com|apple\.com|disneyplus\.com|netflix\.com|primevideo\.com|tiktok\.com)$/.test(domain)) return;
    if (/\/(login|sign-?in|join|auth|identity|account|checkout|challenge|captcha)(\/|$)/i.test(location.pathname)) return;
    window.__ce437TouchInstalled = true;

    const tik = domain === "www.tiktok.com";
    const controls = 'button,input,textarea,select,option,summary,iframe,[contenteditable]:not([contenteditable="false"]),[role=slider],[role=textbox],[role=scrollbar],.ytp-chrome-controls,.ytp-progress-bar-container,[id*="captcha"],[class*="captcha"]';
    const clips = '[data-e2e="browse-video"]';
    const reduced = matchMedia("(prefers-reduced-motion: reduce)");
    let drag, coast = 0, blockUntil = 0;

    const stop = () => {
        if (coast) cancelAnimationFrame(coast);
        coast = 0;
    };
    function cancel() { drag = null; stop(); }
    function container(el, horizontal, delta) {
        for (let node = el; node && node !== document.documentElement; node = node.parentElement) {
            const limit = horizontal ? node.scrollWidth - node.clientWidth : node.scrollHeight - node.clientHeight;
            if (limit < 2) continue;
            const pos = horizontal ? node.scrollLeft : node.scrollTop;
            if (delta < 0 ? pos <= 0 : pos >= limit - 1) continue;
            const style = getComputedStyle(node);
            if (/auto|scroll|overlay/.test(horizontal ? style.overflowX : style.overflowY)) return node;
        }
        const root = document.scrollingElement;
        return root && (horizontal ? root.scrollWidth > root.clientWidth : root.scrollHeight > root.clientHeight) ? root : null;
    }
    function coastList(node, axis, speed) {
        if (Math.abs(speed) < .14 || reduced.matches) return;
        let t = performance.now();
        function frame(now) {
            coast = 0;
            if (document.hidden || !node.isConnected) return;
            const step = Math.max(1, Math.min(34, now - t));
            const previous = node[axis];
            t = now;
            node[axis] += speed * step;
            speed *= Math.exp(-step / 140);
            if (Math.abs(speed) > .04 && node[axis] !== previous) coast = requestAnimationFrame(frame);
        }
        coast = requestAnimationFrame(frame);
    }
    document.addEventListener("pointerdown", e => {
        cancel();
        blockUntil = 0;
        const target = e.target;
        if (!e.isPrimary || e.button !== 0 || !target.closest || target.closest(controls)) return;
        const clip = tik && target.closest(clips);
        if (clip) {
            if (e.clientY > clip.getBoundingClientRect().bottom - 58) return;
        } else if (e.pointerType !== "mouse" || (!tik && target.closest("video,audio"))) return;
        drag = { id: e.pointerId, target, clip, startX: e.clientX, startY: e.clientY,
            prevX: e.clientX, prevY: e.clientY, speed: 0, time: e.timeStamp, moving: false };
    }, true);
    // Pointer dragging a caption should scroll just like dragging a thumbnail.
    // Text fields, sign-in forms and native selection outside a gesture stay untouched.
    document.addEventListener("selectstart", e => { if (drag && e.cancelable) e.preventDefault(); }, true);
    document.addEventListener("dragstart", e => { if (drag) e.preventDefault(); }, true);
    document.addEventListener("pointermove", e => {
        if (!drag || drag.id !== e.pointerId) return;
        if (!drag.moving) {
            const dx = drag.startX - e.clientX, dy = drag.startY - e.clientY;
            if (Math.max(Math.abs(dx), Math.abs(dy)) < 9) return;
            const horizontal = Math.abs(dx) > Math.abs(dy);
            if (drag.clip && horizontal) { cancel(); return; }
            if (!drag.clip) {
                drag.list = container(drag.target, horizontal, horizontal ? dx : dy);
                if (!drag.list) { cancel(); return; }
                drag.axis = horizontal ? "scrollLeft" : "scrollTop";
            }
            drag.moving = true;
            const selection = window.getSelection();
            if (selection && !selection.isCollapsed && drag.target.contains(selection.anchorNode))
                selection.removeAllRanges();
        }
        if (e.cancelable) e.preventDefault();
        if (drag.list) {
            const diff = drag.axis === "scrollLeft" ? drag.prevX - e.clientX : drag.prevY - e.clientY;
            const dt = Math.max(8, e.timeStamp - drag.time);
            drag.speed = .38 * drag.speed + .62 * Math.max(-1.65, Math.min(1.65, diff / dt));
            drag.list[drag.axis] += diff;
            drag.prevX = e.clientX; drag.prevY = e.clientY; drag.time = e.timeStamp;
        }
    }, {capture: true, passive: false});
    document.addEventListener("pointerup", e => {
        if (!drag || e.pointerId !== drag.id) return;
        const g = drag;
        drag = null;
        if (!g.moving) return;
        blockUntil = performance.now() + 350;
        if (g.list && e.timeStamp - g.time < 72) coastList(g.list, g.axis, g.speed);
        const dy = g.startY - e.clientY;
        if (!g.clip || !g.clip.isConnected || Math.abs(dy) < 48) return;
        const keys = dy > 0 ? ["arrow-right","arrow-down"] : ["arrow-left","arrow-up"];
        for (const key of keys) {
            const arrow = document.querySelector('button[data-e2e="' + key + '"]');
            if (arrow && !arrow.disabled && arrow.getClientRects().length) { arrow.click(); break; }
        }
    }, true);
    document.addEventListener("click", e => {
        if (e.isTrusted && e.detail && performance.now() < blockUntil) {
            e.preventDefault();
            e.stopImmediatePropagation();
            blockUntil = 0;
        }
    }, true);
    document.addEventListener("wheel", cancel, {capture: true, passive: true});
    document.addEventListener("pointercancel", cancel, true);
    document.addEventListener("visibilitychange", cancel);
    window.addEventListener("blur", cancel);
})();
