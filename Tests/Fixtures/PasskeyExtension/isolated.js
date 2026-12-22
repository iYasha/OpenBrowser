// The isolated world (Bitwarden's fido2-content-script.js): carries the page's request to the extension and back.
const tag = document.createElement("script");
tag.src = chrome.runtime.getURL("tag-main.js");
(document.head || document.documentElement).appendChild(tag);
window.addEventListener("message", (event) => {
  if (event.source !== window || !event.data || event.data.kind !== "openbrowser-passkey-ask") return;
  chrome.runtime.sendMessage({ kind: "openbrowser-passkey-get", popout: new URLSearchParams(location.search).has("popout") }, (credential) => {
    window.postMessage({ kind: "openbrowser-passkey-answer", id: event.data.id, credential }, "*");
  });
});
