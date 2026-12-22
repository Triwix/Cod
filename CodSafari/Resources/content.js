// Float Video with Cod — adds a small "Float" button over web videos.
// Tapping it asks Safari to play that video in Picture in Picture using the
// standard web Picture-in-Picture API. Nothing is downloaded or sent anywhere.
(() => {
  if (window.__codFloatVideo) return;
  window.__codFloatVideo = true;

  const MIN_WIDTH = 200;
  const MIN_HEIGHT = 110;
  const buttons = new Map(); // video -> host element
  const onScreen = new Set(); // videos with a button that can be seen
  let enabled = true;

  const api = typeof browser !== "undefined" ? browser : typeof chrome !== "undefined" ? chrome : null;

  const wait = (milliseconds) => new Promise((resolve) => setTimeout(resolve, milliseconds));

  function supportsPiP(video) {
    return (
      typeof video.requestPictureInPicture === "function" ||
      typeof video.webkitSetPresentationMode === "function"
    );
  }

  function isFloating(video) {
    return (
      document.pictureInPictureElement === video ||
      video.webkitPresentationMode === "picture-in-picture"
    );
  }

  // "ok", "stopped", "blocked", or "unconfirmed" when Safari was asked but
  // hasn't started floating.
  async function toggle(video) {
    try {
      if (isFloating(video)) {
        if (document.exitPictureInPicture) await document.exitPictureInPicture();
        else video.webkitSetPresentationMode("inline");
        return "stopped";
      }
      // The user asked for this video explicitly, so a page-level opt-out
      // shouldn't silently swallow the tap.
      if (video.disablePictureInPicture) video.disablePictureInPicture = false;
      if (video.paused) {
        try { await video.play(); } catch (_) { /* autoplay rules; PiP still works paused */ }
      }
      if (typeof video.requestPictureInPicture === "function") {
        await video.requestPictureInPicture();
        return "ok";
      }
      video.webkitSetPresentationMode("picture-in-picture");
      for (let i = 0; i < 10; i++) {
        if (isFloating(video)) return "ok";
        await wait(100);
      }
      return "unconfirmed";
    } catch (error) {
      flash(video, "Can't float this video");
      return "blocked";
    }
  }

  function makeButton(video) {
    const host = document.createElement("div");
    host.setAttribute("data-cod-float", "");
    host.style.cssText =
      "position:absolute;z-index:2147483647;top:0;left:0;pointer-events:none;";
    const root = host.attachShadow({ mode: "closed" });
    const style = document.createElement("style");
    style.textContent = `
      button {
        pointer-events: auto;
        display: flex; align-items: center; gap: 6px;
        font: 600 13px -apple-system, system-ui, sans-serif;
        color: #fff; background: rgba(0,0,0,.62);
        border: 1px solid rgba(255,255,255,.28); border-radius: 999px;
        padding: 7px 12px; min-height: 32px;
        -webkit-backdrop-filter: blur(12px); backdrop-filter: blur(12px);
      }
      button:active { transform: scale(.96); }
      svg { width: 15px; height: 15px; }
      .note { pointer-events:none; margin-top:6px; font: 500 12px -apple-system, system-ui;
        color:#fff; background:rgba(0,0,0,.62); border-radius:8px; padding:4px 8px; display:none; }
    `;
    const button = document.createElement("button");
    button.type = "button";
    button.setAttribute("aria-label", "Float this video in Picture in Picture");
    button.innerHTML =
      '<svg viewBox="0 0 24 24" fill="none" stroke="currentColor" stroke-width="2" aria-hidden="true">' +
      '<rect x="2.5" y="4.5" width="19" height="15" rx="2.5"/>' +
      '<rect x="11.5" y="11" width="8" height="6" rx="1.2" fill="currentColor" stroke="none"/></svg>' +
      "<span>Float</span>";
    const note = document.createElement("div");
    note.className = "note";
    button.addEventListener("click", (event) => {
      event.preventDefault();
      event.stopPropagation();
      toggle(video);
    }, true);
    root.append(style, button, note);
    host.__codNote = note;
    document.documentElement.appendChild(host);
    return host;
  }

  function flash(video, message) {
    const host = buttons.get(video);
    if (!host) return;
    host.__codNote.textContent = message;
    host.__codNote.style.display = "block";
    setTimeout(() => { host.__codNote.style.display = "none"; }, 2200);
  }

  function place(video, host) {
    if (!onScreen.has(video)) { host.style.display = "none"; return; }
    const rect = video.getBoundingClientRect();
    const visible =
      enabled && rect.width >= MIN_WIDTH && rect.height >= MIN_HEIGHT &&
      rect.bottom > 0 && rect.right > 0 &&
      rect.top < innerHeight && rect.left < innerWidth &&
      !document.fullscreenElement && !video.webkitDisplayingFullscreen;
    host.style.display = visible ? "block" : "none";
    if (!visible) return;
    host.style.transform =
      `translate(${Math.round(rect.left + scrollX + 10)}px, ${Math.round(rect.top + scrollY + 10)}px)`;
  }

  // A live collection: reading its length is cheap, so pages without
  // videos cost almost nothing.
  const videoElements = document.getElementsByTagName("video");
  let timer = null;

  // Off-screen videos need no layout work. This says when one comes into
  // view; without it, every video counts as on screen.
  const visibility = typeof IntersectionObserver === "function"
    ? new IntersectionObserver((entries) => {
        for (const entry of entries) {
          if (entry.isIntersecting && buttons.has(entry.target)) onScreen.add(entry.target);
          else onScreen.delete(entry.target);
        }
        schedule();
      })
    : null;

  function addButton(video) {
    buttons.set(video, makeButton(video));
    if (visibility) visibility.observe(video);
    else onScreen.add(video);
  }

  function removeButton(video) {
    if (visibility) visibility.unobserve(video);
    onScreen.delete(video);
    const host = buttons.get(video);
    buttons.delete(video);
    if (host) host.remove();
  }

  function scan() {
    if (enabled) {
      for (const video of videoElements) {
        if (!buttons.has(video) && supportsPiP(video)) addButton(video);
      }
    }
    for (const [video, host] of [...buttons]) {
      if (!enabled || !video.isConnected) removeButton(video);
      else place(video, host);
    }
    // Poll for layout changes only while there are buttons to keep in place.
    const needsTimer = onScreen.size > 0;
    if (needsTimer && timer === null) timer = setInterval(schedule, 1500);
    if (!needsTimer && timer !== null) { clearInterval(timer); timer = null; }
  }

  let scheduled = false;
  function schedule() {
    if (scheduled) return;
    scheduled = true;
    requestAnimationFrame(() => { scheduled = false; scan(); });
  }

  if (api && api.storage && api.storage.local) {
    api.storage.local.get({ showButton: true }).then((value) => {
      enabled = value.showButton !== false;
      updateObserver();
      schedule();
    }).catch(() => {});
    api.storage.onChanged.addListener((changes) => {
      if (changes.showButton) { enabled = changes.showButton.newValue !== false; updateObserver(); schedule(); }
    });
  }

  if (api && api.runtime && api.runtime.onMessage) {
    // Every frame hears this, and the popup gets the first answer. A frame
    // with a video answers with what happened. The top page answers for a page
    // without one, after giving any embedded player time to answer first.
    api.runtime.onMessage.addListener((message) => {
      if (!message || message.type !== "cod-float-largest") return;
      const area = (element) => {
        const rect = element.getBoundingClientRect();
        return rect.width * rect.height;
      };
      const isTop = window.top === window;
      const videos = [...document.querySelectorAll("video")]
        .filter((video) => isTop || area(video) >= MIN_WIDTH * MIN_HEIGHT)
        .sort((a, b) => area(b) - area(a));
      const largest = videos.find(supportsPiP);
      if (largest) {
        return toggle(largest).then(async (outcome) => {
          // Another frame may still succeed.
          if (!isTop && outcome !== "ok" && outcome !== "stopped") await wait(1500);
          return { outcome };
        });
      }
      if (!isTop) return;
      const outcome = videos.length ? "unsupported" : "none";
      const hasPlayer = [...document.querySelectorAll("iframe")]
        .some((frame) => area(frame) >= MIN_WIDTH * MIN_HEIGHT);
      return (hasPlayer ? wait(4000) : Promise.resolve()).then(() => ({ outcome }));
    });
  }

  // Only do work when it can matter: Float is on and the page has videos
  // (or buttons to hide).
  function scheduleIfRelevant() {
    if ((enabled && videoElements.length > 0) || buttons.size > 0) schedule();
  }

  function scheduleIfOnScreen() {
    if (onScreen.size > 0) schedule();
  }

  let observer = null;
  function updateObserver() {
    if (enabled && observer === null) {
      observer = new MutationObserver(scheduleIfRelevant);
      observer.observe(document.documentElement, { childList: true, subtree: true });
    } else if (!enabled && observer !== null) {
      observer.disconnect();
      observer = null;
    }
  }

  addEventListener("scroll", scheduleIfOnScreen, { passive: true });
  addEventListener("resize", scheduleIfOnScreen);
  document.addEventListener("fullscreenchange", scheduleIfRelevant);
  document.addEventListener("webkitpresentationmodechanged", scheduleIfRelevant, true);
  updateObserver();
  scheduleIfRelevant();
})();
