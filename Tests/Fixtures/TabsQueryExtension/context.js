document.addEventListener('openbrowser-context-request', async (event) => {
  let result;
  try {
    result = await chrome.runtime.sendMessage({ type: 'context', label: event.detail });
  } catch (error) {
    result = `error: ${error.message}`;
  }
  document.dispatchEvent(new CustomEvent('openbrowser-context-result', { detail: result }));
});
document.addEventListener('openbrowser-discard-request', async (event) => {
  let result;
  try {
    result = await chrome.runtime.sendMessage({ type: 'discard', n: event.detail });
  } catch (error) {
    result = `discard ${event.detail}: error ${error.message}`;
  }
  document.dispatchEvent(new CustomEvent('openbrowser-discard-result', { detail: result }));
});
document.addEventListener('openbrowser-index-request', async (event) => {
  let result;
  try {
    result = await chrome.runtime.sendMessage({ type: 'index', label: event.detail });
  } catch (error) {
    result = `index ${event.detail}: error ${error.message}`;
  }
  document.dispatchEvent(new CustomEvent('openbrowser-index-result', { detail: result }));
});
