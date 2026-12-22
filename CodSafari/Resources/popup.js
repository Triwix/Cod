const api = typeof browser !== "undefined" ? browser : chrome;
const show = document.getElementById("show");
const status = document.getElementById("status");

api.storage.local.get({ showButton: true }).then((value) => { show.checked = value.showButton !== false; });
show.addEventListener("change", () => api.storage.local.set({ showButton: show.checked }));

const messages = {
  none: "No video found on this page.",
  unsupported: "This video can't float.",
  blocked: "This site didn't let the video float. Start the video, then try again, or use the video's own Picture in Picture button.",
  unconfirmed: "If the video isn't floating, start it and try again, or use its own Picture in Picture button.",
};

document.getElementById("float").addEventListener("click", async () => {
  status.textContent = "";
  try {
    const [tab] = await api.tabs.query({ active: true, currentWindow: true });
    const reply = await api.tabs.sendMessage(tab.id, { type: "cod-float-largest" });
    const outcome = reply && reply.outcome;
    if (outcome === "ok" || outcome === "stopped") { window.close(); return; }
    status.textContent = messages[outcome] || messages.none;
  } catch (_) {
    status.textContent = "Allow this extension on this website in Safari, then try again.";
  }
});
