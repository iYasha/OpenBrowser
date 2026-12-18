// The extension keeps an offscreen document, as many do (a clipboard or audio helper), for as long as OpenBrowser runs.
chrome.offscreen.createDocument({ url: "offscreen.html", reasons: ["LOCAL_STORAGE"], justification: "scenario fixture" }).catch(() => {});
