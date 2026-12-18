// Google’s benign test page, listed at https://testsafebrowsing.appspot.com/.
// Chromium schedules the first list request one to five minutes after startup.
// Never print request URLs or headers. They may contain an API key.
import assert from 'node:assert/strict'
import fs from 'node:fs'
import {join} from 'node:path'
import {setTimeout as wait} from 'node:timers/promises'
import {parseEnv} from 'node:util'
import {profile} from './security-profile.mjs'

// Only read the API key, never execute the file or load unrelated settings.
const local = new URL('../.env.local', import.meta.url)
if (process.env.GOOGLE_API_KEY === undefined && fs.existsSync(local)) {
    const {GOOGLE_API_KEY} = parseEnv(fs.readFileSync(local, 'utf8'))
    if (GOOGLE_API_KEY) process.env.GOOGLE_API_KEY = GOOGLE_API_KEY
}

function listStatus(log) {
    const sources = new Set()
    let status
    // NetLog is still being written during the polling loop. Ignore partial lines.
    for (const line of fs.readFileSync(log, 'utf8').split('\n')) {
        let event
        try { event = JSON.parse(line.replace(/,$/, '')) } catch { continue }
        const id = event?.source?.id
        if (!id) continue
        if (event.params?.url?.startsWith('https://safebrowsing.googleapis.com/v4/threatListUpdates:fetch')) {
            sources.add(id)
        }
        if (sources.has(id)) {
            const match = JSON.stringify(event.params ?? {}).match(/HTTP\/[\d.]+ (\d{3})/)
            if (match) status = Number(match[1])
        }
    }
    return status
}

await profile(async ({run, root, chromium}) => {
    const log = join(root, 'net.json')
    const updated = () => ['OpenBrowserListsUpdated', 'CraListsUpdated'].some(file =>
        fs.existsSync(join(chromium, 'Safe Browsing', file)))
    let warning = false
    let example = false
    await run(async ({tab, evaluate}) => {
        const deadline = Date.now() + 330000
        while (Date.now() < deadline && !updated()) {
            await wait(4000)
            if (fs.existsSync(log) && listStatus(log) >= 400) break
        }
        await tab('Page.enable')
        const url = 'https://testsafebrowsing.appspot.com/s/phishing.html'
        await tab('Page.navigate', {url})
        // Chrome's network error template uses #main-frame-error. Its security
        // interstitial has a separate template and localized warning text.
        for (let n = 0; n < 30; n++) {
            await wait(500)
            const result = await evaluate(`({
                example: !!document.body?.innerText.includes("Phishing Page Example"),
                securityPage: document.documentURI.startsWith("chrome-error:") ||
                    typeof window.certificateErrorPageController?.sendCommand === "function" ||
                    (typeof loadTimeData !== "undefined" && loadTimeData.getString?.("type") === "SAFEBROWSING"),
                visibleWarning: !!document.querySelector("body.safe-browsing .interstitial-wrapper #main-message h1")?.getClientRects().length &&
                    !!document.querySelector("#primary-button")?.getClientRects().length
            })`)
            const {frameTree: {frame}} = await tab('Page.getFrameTree')
            example = result.example
            warning = !example && result.visibleWarning && (result.securityPage || frame.unreachableUrl === url)
            if (example || warning) break
            if (n === 29) console.log("Security page", result.securityPage, "| visible warning",
                result.visibleWarning, "| navigation blocked", frame.unreachableUrl === url)
        }
    }, {netLog: true, startupTimeout: 180000})
    const status = listStatus(log)
    console.log('List update HTTP', status ?? 'unknown', '| update marker', updated(),
                '| phishing warning', warning, '| example loaded', example)
    assert(status === 200 && updated(), 'List update failed. Check the Google API key, API access and network.')
    assert(warning, example ? 'Phishing example loaded without a warning.' : 'Could not confirm the phishing warning.')
})
